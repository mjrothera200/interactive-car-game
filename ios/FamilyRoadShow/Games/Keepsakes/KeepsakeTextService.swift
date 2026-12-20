import Foundation
import MLXLMCommon

/// What a keepsake format needs from the game's text. Some formats have room for all of it (a newspaper page); others
/// need it retold much shorter (a postcard), which the on-device model does (Matt's call, Dec 20: the one place the
/// model retells game text, and only for a keepsake; the game itself is still the template's text, RULE 1).
enum KeepsakeTextNeed {
    /// The game's own text, as it is.
    case full
    /// The game's text retold by the on-device model for this format. A reply that fails the checks, or no model
    /// (Simulator, a phone under 8 GB), means the game's own text cut at a whole sentence (`fallbackCharacters`).
    case retold(KeepsakeRetelling)
}

struct KeepsakeRetelling {
    /// What to write, after the game's text: "Write a postcard note about it from the family, in three or four short
    /// sentences…". `{starring}` and `{place}` are filled in.
    var instruction: String
    /// The start of the reply, written for the model (prefill), and kept as the start of the text: "Dear friends,".
    var prefill: String
    var wordRange: ClosedRange<Int>
    var maxTokens: Int = 140
    var fallbackCharacters: Int
}

/// Retells a finished game's text for a keepsake format with the on-device model, checks it, and keeps it for the
/// rest of the session so the preview and the shared picture match. Every call and verdict goes into the game's
/// Markup export (Markup Mode).
@MainActor
final class KeepsakeTextService {
    static let shared = KeepsakeTextService()
    private var cache: [String: String] = [:]

    static let systemPrompt = "Keep everything clean, gentle and suitable for readers of all ages. You write short, warm, funny notes for a family keepsake. Answer with the note only: no title, no list, no explanation."
    static let temperatures: [Float] = [0.6, 0.9]
    static let maxGameCharacters = 3_000

    /// The text for `layout`: the game's own for `.full`, a retelling for `.retold`.
    func text(for layout: KeepsakeLayout, content: KeepsakeContent, gameID: RoadGame.ID, appState: AppState) async -> String {
        guard case .retold(let retelling) = layout.textNeed else { return content.text }
        let key = "\(gameID.uuidString)|\(layout.id)"
        if let cached = cache[key] { return cached }
        let (text, log) = await retell(content, with: retelling)
        cache[key] = text
        appState.appendToMarkup(gameID, title: "KEEPSAKE TEXT (\(layout.name))", lines: log)
        return text
    }

    func forget(_ gameID: RoadGame.ID) {
        cache = cache.filter { !$0.key.hasPrefix(gameID.uuidString) }
    }

    private func retell(_ content: KeepsakeContent, with r: KeepsakeRetelling) async -> (String, [String]) {
        let fallback = content.shortened(to: r.fallbackCharacters)
        var log: [String] = []
        #if targetEnvironment(simulator)
        log.append("skipped: the on-device model doesn't run in the Simulator; using the game's text, shortened")
        return (fallback, log)
        #else
        guard DeviceCapability.meetsFreeTierHardwareRequirement else {
            log.append("skipped: this device has too little memory for the model; using the game's text, shortened")
            return (fallback, log)
        }
        let instruction = r.instruction
            .replacingOccurrences(of: "{starring}", with: content.starringLine.isEmpty ? "the family" : content.starringLine)
            .replacingOccurrences(of: "{place}", with: content.destination ?? content.tripName ?? "the trip")
        let prompt = "Here is a short, silly story a family made together:\n\n"
            + String(content.text.prefix(Self.maxGameCharacters)) + "\n\n" + instruction
        log.append("question: " + prompt.replacingOccurrences(of: "\n", with: " | "))
        log.append("reply starts (prefill): \(r.prefill)")
        for (index, temperature) in Self.temperatures.enumerated() {
            let started = Date()
            let continued: String
            do {
                continued = try await MLXModelProvider.shared.respond(
                    continuing: r.prefill, to: prompt, instructions: Self.systemPrompt,
                    generateParameters: GenerateParameters(maxTokens: r.maxTokens, temperature: temperature))
            } catch {
                log.append("try \(index + 1): the model failed (\(error.localizedDescription))")
                break
            }
            log.append(String(format: "try %d (temperature %.1f, %.1f s) reply: %@", index + 1, temperature,
                              Date().timeIntervalSince(started), continued.replacingOccurrences(of: "\n", with: " | ")))
            switch Self.checked(r.prefill + continued, wordRange: r.wordRange) {
            case .success(let text):
                log.append("  kept")
                return (text, log)
            case .failure(let problem):
                log.append("  threw out (\(problem.reason))")
            }
        }
        log.append("using the game's text, shortened")
        return (fallback, log)
        #endif
    }

    struct Problem: Error { let reason: String }

    /// The reply tidied (markdown gone, cut after the last whole sentence) and checked: length, the safety screen, and
    /// no leftovers from the prompt.
    static func checked(_ reply: String, wordRange: ClosedRange<Int>) -> Result<String, Problem> {
        var text = reply.replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "#", with: "")
        text = text.components(separatedBy: .newlines).map(\.trimmedText).filter { !$0.isEmpty }.joined(separator: " ")
        // Cut after the last full stop, "!" or "?", so a reply that ran out of tokens doesn't end mid-sentence.
        if let end = text.lastIndex(where: { ".!?".contains($0) }) { text = String(text[...end]) }
        let words = text.split(separator: " ").count
        if words < wordRange.lowerBound { return .failure(Problem(reason: "too short (\(words) words)")) }
        if words > wordRange.upperBound { return .failure(Problem(reason: "too long (\(words) words)")) }
        let lower = text.lowercased()
        // Whole phrases only: "sure" would also catch "treasure" and "make sure".
        if ["here is", "here's", "story:", "postcard:", "caption:", "panel 1", "panel one"].contains(where: { lower.contains($0) }) {
            return .failure(Problem(reason: "talks about the task"))
        }
        if text.contains("{") || text.contains("<") { return .failure(Problem(reason: "has markup")) }
        if let category = LocalLLMGuard.screenOutput(text) { return .failure(Problem(reason: "blocked (\(category.rawValue))")) }
        return .success(text)
    }
}
