import Foundation
import MLXLMCommon

/// Fits each player's word to its slot as soon as it's collected (Matt, Dec 23): "washing machine" in a "more than one"
/// slot becomes "washing machines", "cheese" after a/an becomes "some cheese", "dance" in an -ing slot becomes
/// "dancing". The on-device model gets the real sentence, filled in so far, as a prefill up to the blank and finishes
/// it with the player's word in the right form.
///
/// The model only reshapes the player's word; it never writes story text (RULE 1). Code checks every answer: the same
/// words in the same order, at most one word with a changed ending (only for slot types that take one), "some" in front
/// only where the template adds a/an to a noun, and the safety check. Anything else keeps the word as said or typed.
/// "Unchanged" is an expected answer. Every call goes to the Markup Mode export ("WORD FITTING").
enum SillyStoryWordFitter {
    struct Fitted: Equatable {
        /// The word as said or typed.
        let original: String
        /// The word to put in the story (the original when nothing changed).
        let text: String
        /// "model" (changed), "unchanged", or "kept" (the model's answer was thrown out, or no model).
        let source: String
        let log: [String]
    }

    /// Where the word goes: the sentence up to the blank (the prefill) and the rest of it.
    struct Context {
        var before: String
        var after: String
    }

    static let systemPrompt = "You fit a player's word into a sentence. Keep the player's exact word. Only change its form when the sentence needs it: one or more than one, the -ing form, or a, an or some in front. Never add other words. If it already fits, use it as it is."
    nonisolated static let maxTokens = 10
    nonisolated static let temperature: Float = 0.2

    /// What the slot needs, for the question.
    static func need(for slot: SillyStoryTemplate.WordSlot, withArticle: Bool) -> String {
        let type = slot.type.lowercased()
        var need: String
        switch type {
        case "plural noun": need = "It must be more than one (plural)."
        case "noun": need = "It is one thing."
        case "verb-ing": need = "It must be the -ing form of a verb, like running."
        case "verb": need = "It must be the plain form of a verb, like run."
        case "adverb": need = "It must describe how something is done, like quickly."
        case "adjective": need = "It is a describing word."
        default: need = "It is a word or two."
        }
        if withArticle && type == "noun" { need += " Put a, an or some in front, whichever fits." }
        return need
    }

    /// Slot types where one word may change its ending.
    static func allowsEndingChange(_ type: String) -> Bool {
        ["noun", "plural noun", "verb", "verb-ing", "adverb"].contains(type.lowercased())
    }

    @MainActor
    static func fit(_ word: String, slot: SillyStoryTemplate.WordSlot, withArticle: Bool, context: Context) async -> Fitted {
        let original = word
        let bare = SillyStoryRenderer.droppingArticle(word)
        var log = ["[\(slot.key)] (\(slot.type)\(withArticle ? ", a/an in front" : "")) word: \"\(original)\""]
        #if targetEnvironment(simulator)
        log.append("  skipped: no on-device model in the Simulator")
        return Fitted(original: original, text: original, source: "kept", log: log)
        #else
        let prefill = context.before.trimmingCharacters(in: .whitespaces)
        let sentence = (prefill.isEmpty ? "" : prefill + " ") + "___" + context.after
        let prompt = "The sentence: \(sentence.trimmedText)\nThe player's word for the blank is \"\(bare)\". \(need(for: slot, withArticle: withArticle)) Finish the sentence using the player's word."
        log.append("  question: " + prompt.replacingOccurrences(of: "\n", with: " | "))
        log.append("  reply starts (prefill): \(prefill)")
        let started = Date()
        let raw: String
        do {
            raw = try await MLXModelProvider.shared.respond(
                continuing: prefill, to: prompt, instructions: systemPrompt,
                generateParameters: GenerateParameters(maxTokens: maxTokens, temperature: temperature))
        } catch {
            log.append("  the model failed (\(error.localizedDescription)); keeping \"\(original)\"")
            return Fitted(original: original, text: original, source: "kept", log: log)
        }
        log.append(String(format: "  reply (%.1f s): %@", Date().timeIntervalSince(started), raw.replacingOccurrences(of: "\n", with: " | ")))
        let candidate = blank(from: raw, after: context.after)
        switch checked(candidate, word: bare, slot: slot, withArticle: withArticle) {
        case .success(let text):
            if text.lowercased() == bare.lowercased() {
                log.append("    unchanged")
                return Fitted(original: original, text: original, source: "unchanged", log: log)
            }
            log.append("    fitted: \"\(original)\" → \"\(text)\"")
            return Fitted(original: original, text: text, source: "model", log: log)
        case .failure(let problem):
            log.append("    threw out \"\(candidate)\" (\(problem.reason)); keeping \"\(original)\"")
            return Fitted(original: original, text: original, source: "kept", log: log)
        }
        #endif
    }

    /// The part of the reply that fills the blank: up to where the template's own words pick up again, or the first
    /// punctuation.
    static func blank(from reply: String, after: String) -> String {
        // The small model sometimes bolds the word ("**chowder**"): markdown marks aren't part of it.
        var text = reply.replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "*", with: "")
            .replacingOccurrences(of: "_", with: "").trimmingCharacters(in: .whitespaces)
        let afterWords = after.lowercased().split(whereSeparator: { !$0.isLetter && $0 != "'" }).prefix(2).joined(separator: " ")
        if !afterWords.isEmpty, let range = text.lowercased().range(of: " " + afterWords) {
            text = String(text[..<range.lowerBound])
        } else if !afterWords.isEmpty, text.lowercased().hasPrefix(afterWords) {
            text = ""
        }
        if let stop = text.firstIndex(where: { ".,!?;:\"“”()".contains($0) }) { text = String(text[..<stop]) }
        return text.trimmingCharacters(in: .whitespaces)
    }

    struct Problem: Error { let reason: String }

    /// The model's blank, if it is the player's word in a form the slot allows. Returns the text to store: "some" kept
    /// in front; a/an dropped (the renderer adds the right one).
    static func checked(_ candidate: String, word: String, slot: SillyStoryTemplate.WordSlot, withArticle: Bool) -> Result<String, Problem> {
        var words = candidate.split(separator: " ").map(String.init)
        guard !words.isEmpty else { return .failure(Problem(reason: "empty")) }
        var some = false
        if let first = words.first?.lowercased(), ["a", "an", "some", "the"].contains(first),
           word.lowercased().split(separator: " ").first.map(String.init) != first {
            guard withArticle, first != "the" else { return .failure(Problem(reason: "added \"\(first)\" where the story has none")) }
            some = first == "some"
            if some && slot.type.lowercased() != "noun" { return .failure(Problem(reason: "\"some\" only goes before a noun")) }
            words.removeFirst()
        }
        let given = word.split(separator: " ").map { String($0) }
        guard words.count == given.count else { return .failure(Problem(reason: "different words")) }
        var changed = 0
        for (new, old) in zip(words, given) where new.lowercased() != old.lowercased() {
            guard sameWordNewEnding(new.lowercased(), old.lowercased()) else { return .failure(Problem(reason: "changed \"\(old)\" to \"\(new)\"")) }
            changed += 1
        }
        if changed > 1 { return .failure(Problem(reason: "changed more than one word")) }
        if changed == 1, !allowsEndingChange(slot.type) { return .failure(Problem(reason: "a \(slot.type) keeps its form")) }
        // The player's own spelling and capitals, with only the changed ending from the model.
        let fitted = zip(words, given).map { new, old in new.lowercased() == old.lowercased() ? old : new.lowercased() }.joined(separator: " ")
        let text = (some ? "some " : "") + fitted
        guard InputSafety.isAllowed(text) else { return .failure(Problem(reason: "safety check")) }
        return .success(text)
    }

    /// "machine" → "machines", "berry" → "berries", "dance" → "dancing", "run" → "running", "mouse" → "mice":
    /// the same word with only its ending changed.
    static func sameWordNewEnding(_ new: String, _ old: String) -> Bool {
        if irregular[old] == new || irregular[new] == old { return true }
        let shared = zip(new, old).prefix(while: { $0 == $1 }).count
        guard shared >= 2 else { return false }
        let oldTail = String(old.dropFirst(shared)), newTail = String(new.dropFirst(shared))
        return isEnding(oldTail, stem: old.prefix(shared)) && isEnding(newTail, stem: new.prefix(shared))
    }

    /// What may differ at the end of the word: plural, -ing, -ed and -ly endings ("cat" → "car" is not one).
    static func isEnding(_ tail: String, stem: Substring) -> Bool {
        if endings.contains(tail) { return true }
        // A doubled last letter before -ing or -ed: run → running, hop → hopped.
        if let last = stem.last, tail == "\(last)ing" || tail == "\(last)ed" { return true }
        return false
    }

    static let endings: Set<String> = ["", "s", "es", "e", "y", "ie", "ies", "i", "ing", "ed", "d", "ly", "ily", "le", "ely", "ally"]

    static let irregular: [String: String] = [
        "mouse": "mice", "goose": "geese", "foot": "feet", "tooth": "teeth", "child": "children", "man": "men",
        "woman": "women", "person": "people", "ox": "oxen", "cactus": "cacti", "die": "dice",
        "swim": "swimming", "run": "running", "be": "being", "lie": "lying", "tie": "tying"
    ]
}

/// The fitting for one round: starts a fit as each word comes in, keeps the results, and gives the final words.
/// Shared by text mode (`SillyStoryPlayView`) and Audio Mode (`AudioModeController`).
@MainActor
final class SillyStoryWordFitting {
    let template: SillyStoryTemplate
    let trip: Trip?
    let players: [Player]
    let casting: [String: Player?]
    let askedOf: [String: Player]
    let short: Bool
    /// The template choices, picked once here so the sentences the model sees match the finished story.
    private(set) var picks: [String: String]
    private var tasks: [String: Task<SillyStoryWordFitter.Fitted, Never>] = [:]
    private var results: [String: SillyStoryWordFitter.Fitted] = [:]
    /// The word each fit was started for, so the same word (back, then forward again) isn't fitted twice.
    private var started: [String: String] = [:]
    /// Words not sent to the model because they are the template's own examples, for the log.
    private var skipped: [String: String] = [:]

    init(template: SillyStoryTemplate, trip: Trip?, players: [Player], casting: [String: Player?],
         askedOf: [String: Player], short: Bool, picks: [String: String]) {
        self.template = template
        self.trip = trip
        self.players = players
        self.casting = casting
        self.askedOf = askedOf
        self.short = short
        self.picks = picks
        self.picks = renderer(words: [:]).render().picks
    }

    func renderer(words: [String: String]) -> SillyStoryRenderer {
        let flavor = trip.flatMap { SillyStoryFlavorStore.shared.current(for: $0) } ?? SillyStoryFlavor()
        return SillyStoryRenderer(template: template, trip: trip, players: players, casting: casting, words: words,
                                  askedOf: askedOf, picks: picks, flavor: flavor, short: short)
    }

    /// Starts fitting `word` for `slotKey`. `words` is every word so far, as said or typed. An example word (the
    /// template's own) needs no fitting.
    func fit(_ word: String, slotKey: String, words: [String: String]) {
        if started[slotKey] == word { return }
        started[slotKey] = word
        tasks[slotKey]?.cancel()
        tasks[slotKey] = nil
        results[slotKey] = nil
        skipped[slotKey] = nil
        guard let slot = template.wordSlots.first(where: { $0.key == slotKey }) else { return }
        if slot.allExamples.contains(word) {
            skipped[slotKey] = "[\(slotKey)] (\(slot.type)) word: \"\(word)\" is one of the template's examples, so it already fits; not asked"
            return
        }
        guard let found = sentence(for: slotKey, words: fittedWords(words)) else { return }
        let task = Task { await SillyStoryWordFitter.fit(word, slot: slot, withArticle: found.withArticle, context: found.context) }
        tasks[slotKey] = task
        Task {
            let fitted = await task.value
            if self.tasks[slotKey] == task { self.results[slotKey] = fitted }
        }
    }

    /// The words to put in the story, waiting for any fit still running (usually none).
    func finalWords(_ words: [String: String]) async -> [String: String] {
        for (key, task) in tasks where results[key] == nil {
            let fitted = await task.value
            if tasks[key] == task { results[key] = fitted }
        }
        return fittedWords(words)
    }

    /// `words` with each finished fit in place of the word it fitted.
    func fittedWords(_ words: [String: String]) -> [String: String] {
        var out = words
        for (key, fitted) in results where words[key] == fitted.original { out[key] = fitted.text }
        return out
    }

    /// For the Markup Mode export, in slot order.
    var logLines: [String] {
        let lines = template.wordSlots.flatMap { slot in results[slot.key]?.log ?? skipped[slot.key].map { [$0] } ?? [] }
        return lines.isEmpty ? ["(no words fitted)"] : lines
    }

    /// The text after its last sentence break (". ", "! ", "? ", or one followed by a closing quote), or all of it.
    static func sentenceStart(of text: String) -> String {
        let chars = Array(text)
        var start = 0
        for i in chars.indices where ".!?".contains(chars[i]) {
            var j = i + 1
            if j < chars.count, "\"”".contains(chars[j]) { j += 1 }
            if j < chars.count, chars[j] == " " { start = j + 1 }
        }
        return String(chars[start...])
    }

    /// The sentence around the slot's first use, filled in with the words so far (examples where none yet).
    private func sentence(for slotKey: String, words: [String: String]) -> (context: SillyStoryWordFitter.Context, withArticle: Bool)? {
        let withArticle = template.story.contains { $0.contains("{a:word.\(slotKey)}") }
        let rendering = renderer(words: words).render()
        for paragraph in rendering.paragraphs {
            guard let index = paragraph.firstIndex(where: { $0.kind == .word && $0.tag == slotKey }) else { continue }
            var before = paragraph[..<index].map(\.text).joined()
            // From the start of the sentence: after the LAST ". ", "! ", "? " (or one followed by a closing quote).
            before = Self.sentenceStart(of: before)
            var after = paragraph[(index + 1)...].map(\.text).joined()
            if let end = after.firstIndex(where: { ".!?".contains($0) }) { after = String(after[...end]) }
            return (context: SillyStoryWordFitter.Context(before: before, after: after), withArticle: withArticle)
        }
        return nil
    }
}
