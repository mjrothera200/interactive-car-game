import Foundation
import MLXLMCommon

/// Gives each finished game its own title from the on-device model, so the games in My Games can be told apart instead
/// of every round sharing its template's or game's name. Any game can use it: it takes the game's finished output as
/// plain text, a few words of what that output is ("a short, silly story", "a round of road trip trivia"), the
/// players' words worth using in the title, a title to avoid, and a fallback.
///
/// This is the one place the model writes anything that's not a list, and it's still not game content (RULE 1: the
/// template owns the story). The title is checked like a flavor phrase; a reply that fails, or no model (Simulator, a
/// phone under 8 GB), means the fallback. Every call and verdict comes back in `log` for the Markup Mode export.
enum GameTitleService {
    struct Request {
        /// The finished game's output as plain text.
        var output: String
        /// What the output is, for the question: "a short, silly story".
        var outputKind: String
        /// Players' words the title may use ("llama", "pickles"); at most four are offered.
        var hintWords: [String] = []
        /// A title the model must not give back (the template's).
        var avoid: String?
        /// Used when the model can't give a good title.
        var fallback: String
    }

    struct Titled {
        let title: String
        /// "model" or "fallback".
        let source: String
        let log: [String]
    }

    static let systemPrompt = "Keep everything clean, gentle and suitable for readers of all ages. You answer only with one short, funny title."
    nonisolated static let maxTokens = 24
    nonisolated static let temperatures: [Float] = [0.7, 1.0]
    static let wordRange = 2...9
    static let maxLength = 60
    /// The most output sent to the model, so a long game can't crowd its context.
    static let maxOutputCharacters = 3_000

    @MainActor
    static func title(for request: Request) async -> Titled {
        let fallback = request.fallback
        var log = ["[title] fallback: \(fallback)" + (request.avoid.map { " · avoid: \($0)" } ?? "")]
        #if targetEnvironment(simulator)
        log.append("  skipped: the on-device model doesn't run in the Simulator; using \"\(fallback)\"")
        return Titled(title: fallback, source: "fallback", log: log)
        #else
        guard DeviceCapability.meetsFreeTierHardwareRequirement else {
            log.append("  skipped: this device has too little memory for the model; using \"\(fallback)\"")
            return Titled(title: fallback, source: "fallback", log: log)
        }
        let prompt = question(for: request)
        log.append("  question: " + prompt.replacingOccurrences(of: "\n", with: " | "))
        for (index, temperature) in temperatures.enumerated() {
            let started = Date()
            let raw: String
            do {
                raw = try await MLXModelProvider.shared.respond(
                    to: prompt, instructions: systemPrompt, history: [],
                    generateParameters: GenerateParameters(maxTokens: maxTokens, temperature: temperature))
            } catch {
                log.append("  try \(index + 1): the model failed (\(error.localizedDescription))")
                break
            }
            log.append(String(format: "  try %d (temperature %.1f, %.1f s) reply: %@", index + 1, temperature,
                              Date().timeIntervalSince(started), raw.replacingOccurrences(of: "\n", with: " | ")))
            switch checked(raw, avoid: request.avoid) {
            case .success(let title):
                log.append("    kept: \(title)")
                return Titled(title: title, source: "model", log: log)
            case .failure(let problem):
                log.append("    threw out (\(problem.reason))")
            }
        }
        log.append("  using the fallback: \"\(fallback)\"")
        return Titled(title: fallback, source: "fallback", log: log)
        #endif
    }

    static func question(for request: Request) -> String {
        let output = String(request.output.prefix(maxOutputCharacters))
        let words = request.hintWords.filter { !$0.isEmpty }.prefix(4)
        let wordHint = words.isEmpty ? "" : " Try to use one of these words from it: \(words.joined(separator: ", "))."
        let avoid = request.avoid.map { " Don't call it \"\($0)\"." } ?? ""
        return "Here is \(request.outputKind):\n\n\(output)\n\nWrite a funny new title for it, three to seven words long.\(wordHint)\(avoid) Don't give away the ending or the twist, such as who did it. Answer with the title only."
    }

    struct Problem: Error { let reason: String }

    /// The first line of the reply, tidied ("Title: \"The Llama Heist.\"" -> "The Llama Heist"), if it reads as a title.
    static func checked(_ reply: String, avoid: String?) -> Result<String, Problem> {
        guard var text = reply.components(separatedBy: .newlines).map({ $0.trimmedText }).first(where: { !$0.isEmpty }) else {
            return .failure(Problem(reason: "empty"))
        }
        text = text.replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "#", with: "")
        for prefix in ["title:", "new title:", "funny title:", "here's a title:", "here is a title:"] where text.lowercased().hasPrefix(prefix) {
            text = String(text.dropFirst(prefix.count))
        }
        text = text.trimmingCharacters(in: CharacterSet(charactersIn: " \"'“”‘’.,;:*-"))
        let words = text.split(separator: " ")
        guard wordRange.contains(words.count) else { return .failure(Problem(reason: words.count < wordRange.lowerBound ? "too short" : "too long")) }
        guard text.count <= maxLength else { return .failure(Problem(reason: "too long")) }
        if let avoid, text.lowercased() == avoid.lowercased() { return .failure(Problem(reason: "same as the title to avoid")) }
        let lower = text.lowercased()
        if ["sure", "okay", "here", "certainly", "i "].contains(where: { lower.hasPrefix($0) }) { return .failure(Problem(reason: "not a title")) }
        if let category = LocalLLMGuard.screenOutput(text) { return .failure(Problem(reason: "blocked (\(category.rawValue))")) }
        return .success(text.prefix(1).uppercased() + text.dropFirst())
    }
}

// MARK: - Silly Story

extension GameTitleService {
    /// A finished Silly Story's request: the whole story, the players' words, not the template's title, and a fallback
    /// made from the template and a player's noun.
    static func sillyStoryRequest(story: String, template: SillyStoryTemplate, words: [String: String]) -> Request {
        Request(output: story, outputKind: "a short, silly story",
                hintWords: template.wordSlots.compactMap { words[$0.key] },
                avoid: template.title,
                fallback: sillyStoryFallback(template: template, words: words))
    }

    /// The template's title with one of the players' nouns: "The Great Snack Heist and the Llama".
    static func sillyStoryFallback(template: SillyStoryTemplate, words: [String: String]) -> String {
        let nouns = template.wordSlots.filter { $0.type.contains("noun") }.compactMap { words[$0.key] }.filter { !$0.isEmpty }
        guard let word = nouns.randomElement() else { return template.title }
        let shown = word.split(separator: " ").map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " ")
        return "\(template.title) and the \(shown)"
    }
}
