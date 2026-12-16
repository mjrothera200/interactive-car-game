import Foundation

/// Live conclusion suggestions via OpenAI's Responses API
/// (`/v1/responses`) — the Responses-API counterpart of
/// `OpenAIConclusionSuggestionService`.
///
/// Chains onto the story's own `previous_response_id`
/// (`StoryTitleContext.previousResponseID`) the same way
/// `OpenAIResponsesTitleGenerationService` does — see that file's own doc
/// comment for the full reasoning (why chaining here scales, why it falls
/// back to a full-text call, and why it deliberately never becomes the new
/// head of the story's chain).
struct OpenAIResponsesConclusionSuggestionService: ConclusionSuggestionService {
    let client: OpenAIClient
    /// GPT-6.2 Sol — see `OpenAIResponsesStoryTextGenerationService.model`'s
    /// doc comment for the full reasoning behind this (was `gpt-4o-mini`).
    var model = "gpt-6.2-sol"
    /// See `OpenAIResponsesStoryTextGenerationService.reasoningEffort` —
    /// same default, same reasoning.
    var reasoningEffort = "medium"

    private static let instructions = "You suggest concrete, story-grounded ways an interactive fiction story could conclude, following the reply format asked for exactly."

    func generateConclusionSuggestions(context: StoryTitleContext) async throws -> SuggestionsResult {
        let result = try await callResponses(context: context)
        OpenAIDiagnostics.logUsageCSV(storyName: context.storyName, usage: result.usage, callSite: "suggestConclusions")
        OpenAIDiagnostics.logCacheDiagnostics(storyName: context.storyName, callSite: "suggestConclusions", diagnostics: result.promptCacheDiagnostics)
        // The chained call answers in the story's JSON shape; the unchained fallback answers one idea per line.
        let replyLines = OpenAIResponsesStoryTextGenerationService.suggestionsFromJSONReply(result.text)
            ?? result.text.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
        let suggestions = replyLines
            .map { cleaned(Substring($0)) }
            .filter { !$0.isEmpty }
        guard !suggestions.isEmpty else {
            print("\(OpenAIDiagnostics.logTag) generateConclusionSuggestions (Responses): no usable suggestions after parsing. Raw reply: \(result.text)")
            throw OpenAIClient.ClientError(category: .server, diagnosticMessage: "OpenAI returned no conclusion suggestions.")
        }
        if AppConfig.logPlotPrompts, context.setup?.richDetails?.usesThreeJobSuggestions == true {
            print("[PlotPlan] ending ideas in the model's order (the ending it was heading for, an ending with a cost, a different resolution): \(suggestions.prefix(3).map { "\"\($0)\"" }.joined(separator: " | "))")
        }
        return SuggestionsResult(
            suggestions: context.setup?.richDetails?.usesThreeJobSuggestions == true
                ? PlotPromptText.shuffled(Array(suggestions.prefix(3)))
                : Array(suggestions.prefix(3)),
            tokensUsed: result.totalTokens,
            usage: result.usage.map {
                TokenUsageBreakdown(
                    inputTokens: $0.input_tokens ?? 0,
                    cachedTokens: $0.input_tokens_details?.cached_tokens ?? 0,
                    cacheWriteTokens: $0.input_tokens_details?.cache_write_tokens ?? 0
                )
            }
        )
    }

    /// Picks between the cheap chained path and a full-text replay — see
    /// `OpenAIResponsesTitleGenerationService.callResponses(context:)`'s
    /// own doc comment for the full reasoning, duplicated here rather than
    /// shared so this file stays self-contained.
    /// Sent as this call's `metadata` — see `OpenAIResponsesStoryTextGenerationService
    /// .requestMetadata(for:)`'s own doc comment for the full reasoning
    /// behind these same three fields; duplicated here (and in
    /// `OpenAIResponsesTitleGenerationService`) rather than shared, same
    /// "this file stays self-contained" convention this file already
    /// follows for `looksLikeInvalidPreviousResponse(_:)`.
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
        if let previousResponseID = context.previousResponseID, let setup = context.setup {
            do {
                // Sent exactly like a story-writing call (same instructions, reply schema, effort and verbosity,
                // all from the story service) so OpenAI reuses the story's cache -- see
                // `OpenAIResponsesStoryTextGenerationService.askAboutStory`.
                return try await OpenAIResponsesStoryTextGenerationService(client: client, model: model)
                    .askAboutStory(setup: setup, previousResponseID: previousResponseID, task: chainedPrompt(context: context))
            } catch let error as OpenAIClient.ClientError where Self.looksLikeInvalidPreviousResponse(error) {
                print("\(OpenAIDiagnostics.logTag) generateConclusionSuggestions (Responses): previous_response_id '\(previousResponseID)' was rejected as invalid/expired — falling back to a full-text call. (\(error.diagnosticMessage))")
            }
        }
        return try await client.responsesCompletion(
            input: .text(fullTextPrompt(context: context)),
            instructions: Self.instructions,
            previousResponseID: nil,
            model: model,
            reasoningEffort: reasoningEffort,
            metadata: requestMetadata(for: context)
        )
    }

    /// The paragraph that says what the three ending ideas should be like. A story written with a flow (a Short or Long
    /// Story, any genre) asks for three different jobs (`PlotPromptText.endingIdeasParagraph`); every
    /// other story keeps the wording it always had.
    private func endingIdeasParagraph(for context: StoryTitleContext) -> String {
        if context.setup?.richDetails?.usesThreeJobSuggestions == true {
            if context.genreName == StoryGenreCategory.romance.rawValue {
                return PlotPromptText.endingIdeasParagraph + " " + PlotPromptText.romanceEndingIdeasNote
            }
            return PlotPromptText.endingIdeasParagraph
        }
        return """
Each suggestion should read the way a reader would phrase their own idea for how the story wraps up (e.g. "The hero finally makes peace with their rival"), grounded specifically in what's already happened — never generic, and no two suggestions resolving the story the same way.
"""
    }

    /// Used when chaining onto `context.previousResponseID` — deliberately
    /// omits `context.fullText` entirely, since the server already has the
    /// whole story from the chain.
    private func chainedPrompt(context: StoryTitleContext) -> String {
        """
        Based on everything that has happened in this story so far, suggest exactly three distinct, concrete ways this \(context.genreWord) story could conclude. Hero: \(context.heroName). Setting: \(context.setting).

        \(endingIdeasParagraph(for: context))

        Do not write any story now. Reply in the usual JSON, but with "story" set to an empty string, "chapterTitle", "recap" and "partLine" set to empty strings, and "suggestions" set to exactly these three ideas (3 strings, no numbering, no quotation marks) instead of ideas for what happens next.
        """
    }

    /// Used when there's no id to chain from (or a chained attempt was
    /// just rejected) — resends the full story text so the model has
    /// everything it needs in a single, unchained call.
    private func fullTextPrompt(context: StoryTitleContext) -> String {
        """
        Suggest exactly three distinct, concrete ways this \(context.genreWord) story could conclude. Hero: \(context.heroName). Setting: \(context.setting).

        Full story text so far:
        \(context.fullText)

        \(endingIdeasParagraph(for: context))

        Reply with ONLY the three suggestions, one per line, no numbering, no bullets, no quotation marks, no extra commentary.
        """
    }

    /// OpenAI's exact error code for an unrecognized or expired
    /// `previous_response_id` isn't something this app has confirmed
    /// end-to-end — same reasoning as
    /// `OpenAIResponsesStoryTextGenerationService
    /// .looksLikeInvalidPreviousResponse`, duplicated here rather than
    /// shared so this file stays self-contained.
    private static func looksLikeInvalidPreviousResponse(_ error: OpenAIClient.ClientError) -> Bool {
        if error.code == "previous_response_not_found" { return true }
        return error.diagnosticMessage.lowercased().contains("previous response")
    }

    /// Strips common list-formatting artifacts ("1. ", "- ", surrounding
    /// quotes) in case the model doesn't follow the "no numbering" ask
    /// exactly — same helper `OpenAIConclusionSuggestionService` uses.
    private func cleaned(_ line: Substring) -> String {
        var result = String(line).trimmingCharacters(in: .whitespaces)
        if let range = result.range(of: #"^[\d]+[\.\)]\s*"#, options: .regularExpression) {
            result.removeSubrange(range)
        }
        result = result.trimmingCharacters(in: CharacterSet(charactersIn: "-•\"“”' "))
        return result
    }
}
