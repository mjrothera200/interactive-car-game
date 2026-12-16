import Foundation

/// Live title suggestions via OpenAI's Responses API (`/v1/responses`) —
/// the Responses-API counterpart of `OpenAITitleGenerationService`.
///
/// A stand-alone call: it resends the story text (or, early in a story, the little there is) and is never chained onto
/// the story's `previous_response_id`. It used to chain, answering in the story's reply shape with the titles in the
/// `suggestions` field, but the story's instructions define that field as three ideas for what happens next, and right
/// after the opening the model returned ideas instead of titles (Dec 5, 2026 Fantasy run), which then became the story's
/// name. A plain request for three titles, one per line, has no such field to confuse it. The reply is also checked: a
/// line that reads like a sentence is thrown away (see `looksLikeTitle(_:)`).
///
/// Never touches the story's own chain: it sends no `previous_response_id` and reports no response id back, so a title
/// reply never becomes part of what the model sees as "the story so far".
struct OpenAIResponsesTitleGenerationService: TitleGenerationService {
    let client: OpenAIClient
    /// GPT-6.2 Sol — see `OpenAIResponsesStoryTextGenerationService.model`'s
    /// doc comment for the full reasoning behind this (was `gpt-4o-mini`).
    var model = "gpt-6.2-sol"
    /// See `OpenAIResponsesStoryTextGenerationService.reasoningEffort` —
    /// same default, same reasoning; title suggestions are a much smaller
    /// task than story prose, so `medium` here is arguably generous, but
    /// kept consistent with the other two Responses-API services rather
    /// than tuned differently per call type for now.
    var reasoningEffort = "medium"

    private static let instructions = "You suggest short, evocative titles for interactive fiction stories, following the reply format asked for exactly."

    func generateTitleSuggestions(context: StoryTitleContext) async throws -> SuggestionsResult {
        let result = try await callResponses(context: context)
        OpenAIDiagnostics.logUsageCSV(storyName: context.storyName, usage: result.usage, callSite: "suggestTitles")
        OpenAIDiagnostics.logCacheDiagnostics(storyName: context.storyName, callSite: "suggestTitles", diagnostics: result.promptCacheDiagnostics)
        // One title per line. A line that is really a sentence (an idea for what happens next, say) is not a title.
        let titles = result.text.split(separator: "\n", omittingEmptySubsequences: true)
            .map { cleaned($0) }
            .filter { !$0.isEmpty && Self.looksLikeTitle($0) }
            // The prompt asks the model to stay under the limit itself, but
            // this is enforced regardless — a title this app can't display
            // without truncating somewhere isn't a valid suggestion.
            .map { $0.truncatedTitle() }
        guard !titles.isEmpty else {
            print("\(OpenAIDiagnostics.logTag) generateTitleSuggestions (Responses): no usable titles after parsing. Raw reply: \(result.text)")
            throw OpenAIClient.ClientError(category: .server, diagnosticMessage: "OpenAI returned no title suggestions.")
        }
        return SuggestionsResult(suggestions: Array(titles.prefix(3)), tokensUsed: result.totalTokens, usage: result.usage.map {
            TokenUsageBreakdown(
                inputTokens: $0.input_tokens ?? 0,
                cachedTokens: $0.input_tokens_details?.cached_tokens ?? 0,
                cacheWriteTokens: $0.input_tokens_details?.cache_write_tokens ?? 0
            )
        })
    }

    /// Sent as this call's `metadata` — see `OpenAIResponsesStoryTextGenerationService
    /// .requestMetadata(for:)`'s own doc comment for the full reasoning
    /// behind these same three fields; duplicated here rather than shared,
    /// so this file stays self-contained.
    private func requestMetadata(for context: StoryTitleContext) -> [String: String] {
        var metadata = [
            "device_id": DeviceIdentity.identifier,
            "app_version": AppEnvironmentInfo.appVersion
        ]
        if let storyType = context.storyType {
            metadata["story_type"] = storyType.rawValue
        }
        return metadata
    }

    private func callResponses(context: StoryTitleContext) async throws -> OpenAIClient.ResponsesResult {
        try await client.responsesCompletion(
            input: .text(fullTextPrompt(context: context)),
            instructions: Self.instructions,
            previousResponseID: nil,
            model: model,
            reasoningEffort: reasoningEffort,
            metadata: requestMetadata(for: context)
        )
    }

    /// Sends the story text so far so the model has everything it needs in a single, unchained call.
    private func fullTextPrompt(context: StoryTitleContext) -> String {
        """
        Suggest exactly three distinct, evocative titles for this \(context.genreWord) story. Hero: \(context.heroName). Setting: \(context.setting).

        Full story text so far:
        \(context.fullText)

        A title names the story, in a few words. It is not a sentence, and it is not an idea for what should happen next.

        Reply with ONLY the three titles, one per line, no numbering, no bullets, no quotation marks, no extra commentary. Each title must be at most \(RoadGame.maxTitleLength) characters.
        """
    }

    /// True for something that reads like a title: a few words, no full stop. Anything longer, or ending like a sentence,
    /// is an idea or a description and is thrown away rather than offered (or used) as the story's name.
    private static func looksLikeTitle(_ text: String) -> Bool {
        guard text.count <= 60, text.split(separator: " ").count <= 9 else { return false }
        return !text.hasSuffix(".") && !text.contains(". ")
    }

    /// Strips common list-formatting artifacts ("1. ", "- ", surrounding
    /// quotes) in case the model doesn't follow the "no numbering" ask
    /// exactly — same helper `OpenAITitleGenerationService` uses.
    private func cleaned(_ line: Substring) -> String {
        var result = String(line).trimmingCharacters(in: .whitespaces)
        if let range = result.range(of: #"^[\d]+[\.\)]\s*"#, options: .regularExpression) {
            result.removeSubrange(range)
        }
        result = result.trimmingCharacters(in: CharacterSet(charactersIn: "-•\"“”' "))
        return result
    }
}
