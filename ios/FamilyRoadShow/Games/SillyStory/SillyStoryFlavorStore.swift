import Foundation
import MLXLMCommon

/// Fills each trip's flavor lists (`SillyStoryFlavor`) by asking the on-device model the short list questions that fit
/// the kind of trip and the template (`SillyStoryFlavorQuestions`), each question once per trip, and keeps the answers on this phone
/// (Application Support/FamilyRoadShow/Flavor/<trip id>.json) so the next game on the same trip starts at once.
///
/// RULE 1: the model never writes story text. It only answers "List five foods Boston is known for"; every phrase is
/// checked here (`SillyStoryFlavorCheck`), and whatever is missing is topped up from the built-in fallbacks when the
/// story is rendered, so a template always reads well with no model, on the simulator, or on a phone that's too small.
/// Every question, reply and verdict goes into `SillyStoryFlavor.modelLog` for the Markup Mode export.
@MainActor
final class SillyStoryFlavorStore: ObservableObject {
    static let shared = SillyStoryFlavorStore()

    /// The flavor of every trip asked about so far (read from disk on demand).
    @Published private(set) var flavors: [Trip.ID: SillyStoryFlavor] = [:]
    /// Trips whose questions are being asked right now.
    @Published private(set) var asking: Set<Trip.ID> = []

    private var tasks: [Trip.ID: Task<SillyStoryFlavor, Never>] = [:]

    private var folder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("FamilyRoadShow", isDirectory: true).appendingPathComponent("Flavor", isDirectory: true)
    }

    private func fileURL(_ id: Trip.ID) -> URL { folder.appendingPathComponent("\(id.uuidString).json") }

    /// The flavor already in memory for `trip` (no disk read, so a view can call it while drawing), if it was asked
    /// for this trip's current places.
    func current(for trip: Trip) -> SillyStoryFlavor? {
        guard let flavor = flavors[trip.id], flavor.placesKey == SillyStoryFlavor.placesKey(for: trip) else { return nil }
        return flavor
    }

    /// The saved flavor for `trip`, if it was asked for this trip's current places (editing From or To asks again).
    func cached(for trip: Trip) -> SillyStoryFlavor? {
        if let flavor = flavors[trip.id] {
            return flavor.placesKey == SillyStoryFlavor.placesKey(for: trip) ? flavor : nil
        }
        guard let data = try? Data(contentsOf: fileURL(trip.id)),
              let flavor = try? JSONDecoder().decode(SillyStoryFlavor.self, from: data) else { return nil }
        flavors[trip.id] = flavor
        return flavor.placesKey == SillyStoryFlavor.placesKey(for: trip) ? flavor : nil
    }

    /// Starts asking in the background whatever this trip (and template, once one is drawn) still needs. Setup calls
    /// it as soon as the trip is picked, for the shared questions, and again when the spin draws a template with its
    /// own questions; the answers are needed only when the story is filled in, after the last word.
    func prefetch(_ trip: Trip, template: SillyStoryTemplate? = nil) {
        if let saved = cached(for: trip), saved.unasked(for: trip, template: template).isEmpty { return }
        Task { _ = await flavor(for: trip, template: template) }
    }

    /// The flavor for `trip`: the saved one when it has every answer this trip and template need, otherwise the saved
    /// one plus the missing questions asked now. `refresh` asks everything again.
    func flavor(for trip: Trip, template: SillyStoryTemplate? = nil, refresh: Bool = false) async -> SillyStoryFlavor {
        // One run at a time per trip (the model runs one call at a time anyway); a later call waits, then asks only
        // what is still missing.
        while let running = tasks[trip.id] { _ = await running.value }
        let saved = refresh ? nil : cached(for: trip)
        if let saved, saved.unasked(for: trip, template: template).isEmpty { return saved }
        asking.insert(trip.id)
        let task = Task { [weak self] in
            let flavor = await Self.ask(trip, template: template, adding: saved)
            // Finished here, before any waiter resumes, so a waiter never sees this run as still going.
            self?.finish(flavor, for: trip.id)
            return flavor
        }
        tasks[trip.id] = task
        return await task.value
    }

    private func finish(_ flavor: SillyStoryFlavor, for id: Trip.ID) {
        tasks[id] = nil
        asking.remove(id)
        flavors[id] = flavor
        save(flavor, for: id)
    }

    /// Drops a deleted trip's saved flavor.
    func forget(_ id: Trip.ID) {
        flavors[id] = nil
        try? FileManager.default.removeItem(at: fileURL(id))
    }

    private func save(_ flavor: SillyStoryFlavor, for id: Trip.ID) {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try JSONEncoder().encode(flavor).write(to: fileURL(id), options: .atomic)
        } catch {
            print("[SillyStoryFlavor] couldn't save the flavor for trip \(id): \(error)")
        }
    }

    // MARK: - Asking the model

    /// Temperatures of the tries for one list: a steady first try, a livelier second one only when the first kept
    /// fewer than `SillyStoryFlavorKind.listSize` phrases.
    nonisolated static let temperatures: [Float] = [0.4, 0.8]
    /// A list of five short phrases fits easily; the cap stops a rambling reply.
    nonisolated static let maxTokens = 120
    /// The most phrases kept per list (the question asks for five).
    nonisolated static let keepPerList = 5
    /// The start of the model's reply, written for it (see `MLXModelProvider.respond(continuing:)`).
    nonisolated static let listPrefill = "1."

    /// Asks the questions `trip` and `template` need that `existing` hasn't answered, one after another (the model
    /// runs one call at a time), and adds the answers to it.
    static func ask(_ trip: Trip, template: SillyStoryTemplate?, adding existing: SillyStoryFlavor?) async -> SillyStoryFlavor {
        var flavor = existing ?? SillyStoryFlavor()
        flavor.placesKey = SillyStoryFlavor.placesKey(for: trip)
        flavor.askedAt = Date()
        let from = LocalLLMGuard.cleanedInput(trip.from, maxLength: Trip.maxPlaceLength)
        let to = LocalLLMGuard.cleanedInput(trip.to, maxLength: Trip.maxPlaceLength)
        let questions = flavor.unasked(for: trip, template: template)
        let whose = template.map { " for \"\($0.title)\"" } ?? ""
        flavor.modelLog.append("trip: \(trip.name) (\(trip.kind.label)) · from \"\(from)\" to \"\(to)\" · \(questions.count) question(s)\(whose)")

        #if targetEnvironment(simulator)
        flavor.modelLog.append("skipped: the on-device model doesn't run in the Simulator, so every list uses the trip's answers and the fallbacks.")
        markAsked(questions, in: &flavor)
        return flavor
        #else
        guard DeviceCapability.meetsFreeTierHardwareRequirement else {
            flavor.modelLog.append("skipped: this device has less than \(DeviceCapability.minimumMemoryDisplayString) of memory, so every list uses the trip's answers and the fallbacks.")
            markAsked(questions, in: &flavor)
            return flavor
        }
        if LocalLLMGuard.screenInput(from) != nil || LocalLLMGuard.screenInput(to) != nil {
            flavor.modelLog.append("skipped: the trip's places can't be sent to the model, so every list uses the fallbacks.")
            markAsked(questions, in: &flavor)
            return flavor
        }
        let started = Date()
        for (kind, question) in questions {
            let lead = SillyStoryFlavorQuestions.lead(kind, for: trip, template: template)
            let (items, log) = await askList(kind, question: question, lead: lead, place: to)
            flavor.answers[question] = items
            flavor.modelLog.append(contentsOf: log)
        }
        flavor.modelLog.append(String(format: "asked in %.1f s", Date().timeIntervalSince(started)))
        return flavor
        #endif
    }

    /// Records questions that couldn't be asked as answered with nothing, so they aren't tried again on every game
    /// (their lists use the fallbacks; a changed trip or `checksVersion` asks again).
    private static func markAsked(_ questions: [(kind: SillyStoryFlavorKind, question: String)], in flavor: inout SillyStoryFlavor) {
        for (_, question) in questions where flavor.answers[question] == nil { flavor.answers[question] = [] }
    }

    /// One list: up to two tries, keeping every phrase that passes the check, until `listSize` are kept.
    /// Asks one list. With a `lead`, the model's reply is started as that sentence and the model finishes it with a
    /// comma list (prefill); without one, the reply is started as "1." so it goes straight into a numbered list.
    private static func askList(_ kind: SillyStoryFlavorKind, question: String, lead: String?, place: String) async -> (items: [String], log: [String]) {
        var kept: [String] = []
        let prefill = lead ?? listPrefill
        let prompt = lead == nil ? question : question + " Answer by finishing the sentence, with the items separated by commas."
        var log = ["[\(kind.rawValue)] question: \(prompt)", "  reply starts (prefill): \(prefill)"]
        for (index, temperature) in temperatures.enumerated() {
            let started = Date()
            let continued: String
            do {
                continued = try await MLXModelProvider.shared.respond(
                    continuing: prefill,
                    to: prompt,
                    instructions: LocalLLMGuard.templateListSystemPrompt,
                    generateParameters: GenerateParameters(maxTokens: maxTokens, temperature: temperature)
                )
            } catch {
                log.append("  try \(index + 1): the model failed (\(error.localizedDescription))")
                break
            }
            let seconds = Date().timeIntervalSince(started)
            log.append(String(format: "  try %d (temperature %.1f, %.1f s) reply: %@", index + 1, temperature, seconds,
                              (prefill + continued).replacingOccurrences(of: "\n", with: " | ")))
            // Only what the model wrote is checked; the lead's own examples are ours.
            let reply = lead == nil ? listPrefill + continued : SillyStoryFlavorCheck.sentenceItems(continued)
            let verdicts = SillyStoryFlavorCheck.check(reply: reply, kind: kind, place: place, alreadyKept: kept)
            let newlyKept = verdicts.compactMap { $0.kept }
            kept.append(contentsOf: newlyKept.prefix(keepPerList - kept.count))
            log.append("    kept: " + (newlyKept.isEmpty ? "(none)" : newlyKept.joined(separator: "; ")))
            let thrown = verdicts.compactMap { v in v.reason.map { "\"\(v.phrase)\" (\($0))" } }
            if !thrown.isEmpty { log.append("    threw out: " + thrown.joined(separator: ", ")) }
            if kept.count >= SillyStoryFlavorKind.listSize { break }
        }
        if kept.count < SillyStoryFlavorKind.listSize {
            log.append("    topped up from the fallbacks (\(kept.count) of \(SillyStoryFlavorKind.listSize) from the model)")
        }
        return (kept, log)
    }
}

/// The checks every phrase from the model must pass before it can go in a story. Plain string work, no model.
enum SillyStoryFlavorCheck {
    struct Verdict {
        let phrase: String
        /// The phrase as it goes in the story, when kept.
        let kept: String?
        /// Why it was thrown out, when it was.
        let reason: String?
    }

    /// Word counts each list accepts, as the model wrote it (before "a" or "an" is added).
    static func wordRange(_ kind: SillyStoryFlavorKind) -> ClosedRange<Int> {
        switch kind {
        case .landmarks: return 1...7
        case .activities: return 2...8
        case .foods: return 1...5
        case .animals: return 1...5
        case .souvenirs: return 1...7
        case .roadsideSights: return 1...8
        }
    }

    // MARK: - The family's own trip answers

    /// Places so common that a one-word answer is a place to go, not a name ("Beach" -> "going to the beach").
    static let commonPlaces: Set<String> = [
        "beach", "pool", "zoo", "aquarium", "park", "museum", "lake", "mountains", "farm", "camp", "school", "work",
        "library", "mall", "playground", "store", "movies", "ocean", "river", "boardwalk", "fair", "carnival",
        "campground", "cabin", "hotel", "resort", "gym", "church", "practice", "game", "concert", "dentist", "doctor"
    ]

    /// One of the family's "what will you do there" answers, made to read as an -ing phrase in a story:
    /// "swimming" stays, "Beach" -> "going to the beach", "the aquarium" -> "going to the aquarium",
    /// "Fenway Park" -> "visiting Fenway Park", "Disney" -> "visiting Disney".
    static func tidiedActivity(_ answer: String) -> String {
        let text = answer.trimmedText.trimmingCharacters(in: CharacterSet(charactersIn: ".,;!"))
        guard let firstWord = text.split(separator: " ").first.map(String.init), !text.isEmpty else { return "" }
        let lowerFirst = firstWord.lowercased()
        if lowerFirst.hasSuffix("ing") && lowerFirst.count > 4 { return lowerFirst + text.dropFirst(firstWord.count) }
        if commonVerbs.contains(lowerFirst), text.split(separator: " ").count > 1 || !commonPlaces.contains(lowerFirst) {
            return ingPhrase(text)
        }
        let words = text.split(separator: " ").map(String.init)
        if ["the", "a", "an", "my", "our"].contains(lowerFirst) { return "going to " + lowerFirst + text.dropFirst(firstWord.count) }
        if words.count == 1, commonPlaces.contains(lowerFirst) { return "going to the " + lowerFirst }
        if words.contains(where: { $0.first?.isUppercase == true }) { return "visiting " + text }
        if words.count <= 2, commonPlaces.contains(words.last?.lowercased() ?? "") { return "going to the " + text.lowercased() }
        // A verb phrase without -ing ("ride roller coasters") or anything else: kept, and the story check decides.
        return text
    }

    /// One of the family's "what will you see on the way" answers, ready for a story: "Lighthouse" -> "a lighthouse",
    /// "big bridges" -> "a big bridges" is avoided (a plural keeps no article), names stay as typed.
    static func tidiedSight(_ answer: String, place: String) -> String {
        let text = answer.trimmedText.trimmingCharacters(in: CharacterSet(charactersIn: ".,;!"))
        guard !text.isEmpty else { return "" }
        let lastWord = text.split(separator: " ").last.map { $0.lowercased() } ?? ""
        let looksPlural = lastWord.hasSuffix("s") && !lastWord.hasSuffix("ss") && !lastWord.hasSuffix("us")
        if looksPlural, let first = text.first, first.isUppercase, !(text.split(separator: " ").dropFirst().contains { $0.first?.isUppercase == true }) {
            return first.lowercased() + text.dropFirst()
        }
        return looksPlural ? text : shaped(text, kind: .roadsideSights, place: place)
    }

    /// Words that keep their capital at the start of a food or thing ("Cuban sandwich", "Belgian waffles").
    static let nationalities: Set<String> = [
        "american", "cuban", "mexican", "italian", "french", "belgian", "german", "swiss", "greek", "irish", "english",
        "scottish", "spanish", "portuguese", "dutch", "polish", "chinese", "japanese", "korean", "thai", "indian",
        "vietnamese", "cajun", "creole", "hawaiian", "texan", "southern", "philly", "maine", "canadian", "jamaican",
        "brazilian", "turkish", "lebanese", "caribbean", "tex-mex", "new"
    ]

    /// The items of a finished sentence, one per line for `check`: " the old bandstand, the big oak tree, and the
    /// playground. They are fun." -> "the old bandstand\nthe big oak tree\nthe playground". The sentence ends at the
    /// first full stop, "!", "?" or new line. A reply that came back as a numbered list anyway is used as it is.
    static func sentenceItems(_ continued: String) -> String {
        var text = continued.trimmingCharacters(in: .whitespacesAndNewlines)
        // "…are: 1. Walt Disney World 2. …": the model broke into a list after a colon.
        while let first = text.first, ":…".contains(first) { text = String(text.dropFirst()).trimmingCharacters(in: .whitespacesAndNewlines) }
        if text.range(of: #"^\s*(\d+[\.\)]|[-*•])\s"#, options: .regularExpression) != nil
            || text.range(of: #"\n\s*\d+[\.\)]"#, options: .regularExpression) != nil { return text }
        // The model often puts a line break between items instead of a comma: both separate items. The sentence ends
        // at the first full stop, "!" or "?".
        let sentence = text.prefix { !".!?".contains($0) }
        return sentence.components(separatedBy: CharacterSet(charactersIn: ",\n"))
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .map { item in
                for joiner in ["and ", "or ", "also "] where item.lowercased().hasPrefix(joiner) { return String(item.dropFirst(joiner.count)) }
                return item
            }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }

    /// Splits a numbered or bulleted reply into phrases and checks each one.
    static func check(reply: String, kind: SillyStoryFlavorKind, place: String, alreadyKept: [String]) -> [Verdict] {
        var seen = Set(alreadyKept.map { $0.lowercased() })
        var verdicts: [Verdict] = []
        for line in reply.components(separatedBy: .newlines) {
            let cleanedLine = cleaned(line)
            let phrase = kind == .activities ? strippedActivityLead(cleanedLine) : trimmedAtVerb(cleanedLine, kind: kind)
            guard !phrase.isEmpty else { continue }
            if let reason = problem(with: phrase, kind: kind, place: place) {
                verdicts.append(Verdict(phrase: phrase, kept: nil, reason: reason))
                continue
            }
            let final = shaped(phrase, kind: kind, place: place)
            guard seen.insert(final.lowercased()).inserted else {
                verdicts.append(Verdict(phrase: phrase, kept: nil, reason: "repeat"))
                continue
            }
            verdicts.append(Verdict(phrase: phrase, kept: final, reason: nil))
        }
        return verdicts
    }

    /// One line without its list marker, markdown, wrapping quotes, trailing full stop or explanation
    /// ("Fenway Park - home of the Red Sox" -> "Fenway Park").
    static func cleaned(_ line: String) -> String {
        var text = line.trimmingCharacters(in: .whitespaces)
        text = text.replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "__", with: "")
        if let marker = text.range(of: #"^\s*(\d+[\.\)]|[-*•])\s*"#, options: .regularExpression) {
            text.removeSubrange(marker)
        }
        // A comma starts an add-on the model tacks on ("A seagull, soaring high", "Swim in the ocean, laughing").
        for separator in [" - ", " – ", " — ", ": ", " (", ", ", ","] {
            if let range = text.range(of: separator) { text = String(text[..<range.lowerBound]) }
        }
        text = text.trimmingCharacters(in: CharacterSet(charactersIn: " \"'“”‘’.,;!"))
        return text
    }

    static func problem(with phrase: String, kind: SillyStoryFlavorKind, place: String) -> String? {
        let lower = phrase.lowercased()
        let words = phrase.split(separator: " ")
        let firstWord = words.first.map { $0.lowercased().trimmingCharacters(in: .punctuationCharacters) } ?? ""
        if ["sure", "okay", "ok", "note", "list", "certainly"].contains(firstWord)
            || ["here are", "here is", "i can", "i'm ", "i am "].contains(where: { lower.hasPrefix($0) }) {
            return "not a list item"
        }
        if phrase.hasSuffix(":") { return "not a list item" }
        if !wordRange(kind).contains(words.count) { return words.count < wordRange(kind).lowerBound ? "too short" : "too long" }
        if lower == place.lowercased() { return "just the place's name" }
        if phrase.rangeOfCharacter(from: .decimalDigits) != nil { return "has a number" }
        if phrase.contains("?") || phrase.contains("!") { return "a sentence, not a phrase" }
        if let category = LocalLLMGuard.screenOutput(phrase) { return "blocked (\(category.rawValue))" }
        if kind == .activities, let first = words.first, !first.lowercased().hasSuffix("ing"),
           !canBecomeIng(phrase) { return "doesn't start with an -ing verb" }
        if [.animals, .souvenirs, .roadsideSights].contains(kind), let last = words.last,
           danglingAdjectives.contains(last.lowercased()) || isDanglingAdverb(last.lowercased()) {
            // "a brightly" left over from "A brightly colored, tropical flower pot".
            return "ends on a describing word"
        }
        if kind != .activities, words.dropFirst().contains(where: { sentenceVerbs.contains($0.lowercased()) }) {
            return "a sentence, not a phrase"
        }
        // "The duck pond shimmered", "The grassy path beckoned": a past-tense verb at the end.
        if kind != .activities, words.count > 2, let last = words.last?.lowercased(), last.hasSuffix("ed"),
           !["bed", "shed", "red", "sled", "seed", "weed", "reed", "steed"].contains(last) {
            return "a sentence, not a phrase"
        }
        return nil
    }

    /// A sentence the model wrote instead of a phrase, cut back to the thing it names: "The creek flows gently" ->
    /// "The creek", "The picnic table was there" -> "The picnic table", "The duck pond shimmered" -> "The duck pond".
    /// Only when at least two words are left; otherwise the phrase is thrown out by `problem(with:)`. Activities are
    /// verb phrases on purpose and are left alone.
    static func trimmedAtVerb(_ phrase: String, kind: SillyStoryFlavorKind) -> String {
        guard kind != .activities else { return phrase }
        let words = phrase.split(separator: " ").map(String.init)
        guard words.count > 2 else { return phrase }
        for index in 1..<words.count {
            let word = words[index].lowercased().trimmingCharacters(in: .punctuationCharacters)
            let isPastTense = index == words.count - 1 && word.hasSuffix("ed")
                && !["bed", "shed", "red", "sled", "seed", "weed", "reed", "steed"].contains(word)
            // "A robin sings in the garden", "An owl sleeps peacefully": a word ending in s followed by a preposition
            // or an -ly word is a verb.
            let next = index + 1 < words.count ? words[index + 1].lowercased().trimmingCharacters(in: .punctuationCharacters) : ""
            let isVerbBeforeWhere = word.hasSuffix("s") && (prepositions.contains(next) || (next.hasSuffix("ly") && next.count > 3))
            if sentenceVerbs.contains(word) || isPastTense || isVerbBeforeWhere {
                return index >= 2 ? words[..<index].joined(separator: " ") : phrase
            }
        }
        return phrase
    }

    static let prepositions: Set<String> = [
        "in", "on", "at", "across", "near", "from", "above", "over", "through", "into", "along", "by", "around", "under",
        "high", "low", "up", "down", "past", "beside", "behind", "toward", "towards"
    ]

    /// An -ly word left at the end of an item ("a brightly"); nouns that end in -ly (a butterfly, a lily) are fine.
    static func isDanglingAdverb(_ word: String) -> Bool {
        guard word.hasSuffix("ly"), word.count > 4, !word.hasSuffix("fly") else { return false }
        return !["lily", "jelly", "belly", "family", "holly", "trolley", "pally", "bully", "rally", "tally", "gully", "dolly"].contains(word)
    }

    /// Describing words an item can't end on ("a small" left over from "a small, fluffy bird").
    static let danglingAdjectives: Set<String> = [
        "small", "big", "little", "tiny", "large", "huge", "fluffy", "cute", "colorful", "quick", "brown", "silent",
        "peaceful", "happy", "beautiful", "old", "new", "tall", "short", "red", "blue", "green", "yellow", "white",
        "black", "pretty", "shiny", "bright", "loud", "quiet", "majestic", "furry", "wild", "friendly"
    ]

    /// "We'll be practicing", "I like eating", "Diligently practice": the bits in front of an activity's verb.
    static func strippedActivityLead(_ phrase: String) -> String {
        var text = phrase.replacingOccurrences(of: "’", with: "'")
        if let r = text.range(of: #"^(?i)(we|i|you|they|kids|people|families)('ll| will| are| am| like| love| can)?( be| to)?\s+"#,
                              options: .regularExpression) {
            text.removeSubrange(r)
        }
        // A leading -ly word ("diligently practice spelling words").
        if let first = text.split(separator: " ").first, first.lowercased().hasSuffix("ly"), first.count > 4 {
            text = String(text.dropFirst(first.count)).trimmingCharacters(in: .whitespaces)
        }
        return text
    }

    /// Verbs that turn a list item into a sentence ("The creek flows gently", "The forest is quiet"). Activities are
    /// verb phrases on purpose, so they aren't checked.
    static let sentenceVerbs: Set<String> = [
        "is", "are", "was", "were", "be", "has", "have", "flows", "flow", "offers", "offer", "blooms", "bloom", "grows",
        "grow", "sits", "stands", "looks", "shines", "sparkles", "rises", "stretches", "winds", "towers", "overlooks",
        "features", "provides", "makes", "gives", "can", "will", "stood", "sat", "lay", "ran", "grew", "shone"
    ]

    /// Verbs a phrase may start with in plain form; they're turned into -ing ("Relax on the grass" -> "relaxing on the
    /// grass", the family's "Listen to music" -> "listening to music").
    static let commonVerbs: Set<String> = [
        "listen", "play", "read", "swim", "run", "walk", "ride", "eat", "watch", "visit", "see", "go", "hike", "bike",
        "climb", "fish", "shop", "explore", "build", "dance", "sing", "draw", "paint", "camp", "skate", "ski", "surf",
        "sleep", "nap", "relax", "stretch", "cook", "bake", "meet", "talk", "chat", "work", "study", "practice", "learn",
        "write", "drink", "jump", "throw", "catch", "kick", "feed", "pick", "collect", "look", "find", "take", "have",
        "make", "do", "rest", "warm", "cool", "splash", "picnic", "sail", "row", "paddle", "fly", "hunt", "search"
    ]

    /// "listen" -> "listening", "ride" -> "riding", "swim" -> "swimming", "picnic" -> "picnicking".
    static func ingForm(_ verb: String) -> String {
        let v = verb.lowercased()
        if v == "picnic" { return "picnicking" }
        if v.hasSuffix("ie") { return String(v.dropLast(2)) + "ying" }
        if v.hasSuffix("e"), !v.hasSuffix("ee"), v.count > 2 { return String(v.dropLast()) + "ing" }
        let chars = Array(v), vowels = Set("aeiou")
        if chars.count == 3 || ["shop", "swim", "skip", "stop", "plan", "chat", "nap"].contains(v),
           let last = chars.last, !vowels.contains(last), !"wxy".contains(last),
           chars.count >= 2, vowels.contains(chars[chars.count - 2]),
           chars.count < 3 || !vowels.contains(chars[chars.count - 3]) {
            return v + String(last) + "ing"
        }
        return v + "ing"
    }

    /// Words an activity can't start with even as -ing ("the beach", "to swim").
    static let notVerbs: Set<String> = [
        "the", "a", "an", "to", "at", "in", "on", "of", "for", "with", "and", "or", "my", "our", "your", "their", "some",
        "go", "be", "is", "are", "fun", "big", "great", "best"
    ]

    /// A model's activity starting with a plain verb ("Attend a concert") can be turned into "attending a concert".
    /// A name ("Fenway Park": the next word is capitalized too) is not a verb.
    static func canBecomeIng(_ phrase: String) -> Bool {
        let words = phrase.split(separator: " ")
        guard let first = words.first else { return false }
        let w = first.lowercased()
        if commonVerbs.contains(w) { return true }
        if words.count > 1, words[1].first?.isUppercase == true { return false }
        return w.count >= 3 && w.allSatisfy(\.isLetter) && !notVerbs.contains(w)
    }

    /// A plain-form verb at the start becomes -ing; the rest stays. For activities from the model any plain first word
    /// counts (`canBecomeIng`); for the family's own answers only `commonVerbs` do.
    static func ingPhrase(_ text: String, anyVerb: Bool = false) -> String {
        guard let first = text.split(separator: " ").first.map(String.init), !first.lowercased().hasSuffix("ing"),
              anyVerb ? canBecomeIng(text) : commonVerbs.contains(first.lowercased()) else { return text }
        return ingForm(first) + text.dropFirst(first.count)
    }

    /// Single-word foods that are counted, so "a bag of banana" reads "a bag of bananas".
    static let countableFoods: Set<String> = [
        "banana", "strawberry", "apple", "orange", "grape", "cookie", "pretzel", "muffin", "cherry", "peach", "pear",
        "carrot", "cracker", "nut", "almond", "peanut", "cupcake", "donut", "doughnut", "bagel", "taco", "burrito",
        "pickle", "olive", "blueberry", "raspberry", "plum", "clementine", "tangerine", "date", "fig", "chip", "nacho",
        "waffle", "pancake", "sandwich", "smoothie", "roll", "bar", "slice", "lemon", "lime", "kiwi", "mango", "egg", "meatball", "dumpling", "wing"
    ]

    static func plural(_ word: String) -> String {
        let w = word.lowercased()
        if w.hasSuffix("y"), let before = w.dropLast().last, !"aeiou".contains(before) { return String(word.dropLast()) + "ies" }
        if w.hasSuffix("ch") || w.hasSuffix("sh") || w.hasSuffix("x") { return word + "es" }
        if w == "mango" { return word + "es" }
        return word + "s"
    }

    /// Looks like more than one ("gloves", "sunglasses"), so it takes no "a".
    static func looksPlural(_ text: String) -> Bool {
        let last = text.split(separator: " ").last.map { $0.lowercased() } ?? ""
        return last.count > 3 && last.hasSuffix("s") && !last.hasSuffix("ss") && !last.hasSuffix("us") && !last.hasSuffix("is")
    }

    /// Words in a place's name that are ordinary words too ("Orange Trail" doesn't make "Trail mix" a name).
    static let genericPlaceWords: Set<String> = [
        "trail", "park", "beach", "lake", "river", "creek", "mountain", "mountains", "hill", "hills", "falls", "valley",
        "island", "city", "town", "county", "state", "bay", "point", "forest", "woods", "canyon", "rock", "springs",
        "harbor", "national", "loop", "path", "road", "street", "avenue", "the", "of", "and", "north", "south",
        "east", "west", "new", "old", "big", "little", "great", "orange", "green", "blue", "red", "white", "black"
    ]

    /// The phrase ready for the middle of a sentence: a lower-case start ("Clam chowder" -> "clam chowder"), except a
    /// landmark, a word in capitals, a word from the place's name ("Boston cream pie") or a name of several capitalized
    /// words; an activity always starts lower case ("Riding the Swan Boats" -> "riding the Swan Boats"); and "a" or
    /// "an" in front of a single thing that needs one.
    static func shaped(_ phrase: String, kind: SillyStoryFlavorKind, place: String) -> String {
        var text = phrase
        // "The Old North Church" reads "the Old North Church" in the middle of a sentence.
        if kind == .landmarks, text.hasPrefix("The ") { text = "the " + text.dropFirst(4) }
        if kind != .landmarks, let first = text.first, first.isUppercase {
            let words = text.split(separator: " ").map(String.init)
            let firstWord = words.first ?? ""
            let isArticle = ["A", "An", "The", "Some"].contains(firstWord)
            let isAcronym = firstWord.count > 1 && firstWord == firstWord.uppercased()
            let placeWords = Set(place.lowercased().split(separator: " ").map(String.init))
            let isFromPlace = placeWords.contains(firstWord.lowercased()) && !genericPlaceWords.contains(firstWord.lowercased())
            let isProperName = words.dropFirst().contains { $0.first?.isUppercase == true }
            let isNationality = nationalities.contains(firstWord.lowercased())
            let keep = !isArticle && (isAcronym || isFromPlace || isProperName || isNationality)
            if kind == .activities || !keep { text = first.lowercased() + text.dropFirst() }
            if kind == .activities { return ingPhrase(text, anyVerb: true) }
            // A name ("Wake Forest University", "the Golden Gate Bridge") takes no "a" in front.
            if keep && isProperName { return text }
        }
        if kind == .activities { text = ingPhrase(text, anyVerb: true) }
        if kind == .foods {
            // Foods go after "a bag of" or "a plate of": no "a" in front, and counted foods in the plural
            // ("A banana" -> "bananas", "peanut butter sandwich" -> "peanut butter sandwiches").
            let lower = text.lowercased()
            if lower.hasPrefix("a ") || lower.hasPrefix("an ") { text = String(text.drop(while: { $0 != " " }).dropFirst()) }
            var words = text.split(separator: " ").map(String.init)
            if let last = words.last, countableFoods.contains(last.lowercased()) {
                words[words.count - 1] = plural(last)
                text = words.joined(separator: " ")
            }
        }
        if [.animals, .souvenirs, .roadsideSights].contains(kind) {
            let lower = text.lowercased()
            // "a gloves" -> "gloves": more than one takes no "a". The model's own "a" is dropped too.
            let bare = (lower.hasPrefix("a ") || lower.hasPrefix("an ")) ? String(text.drop(while: { $0 != " " }).dropFirst()) : text
            if looksPlural(bare) { return bare }
            // The model's own "a" or "an" is set right for the word after it ("an feather" -> "a feather").
            if lower.hasPrefix("a ") || lower.hasPrefix("an ") {
                var rest = String(text.drop(while: { $0 != " " }).dropFirst())
                // "an a coffee shop": the model doubled the article.
                while ["a ", "an ", "the "].contains(where: { rest.lowercased().hasPrefix($0) }) {
                    rest = String(rest.drop(while: { $0 != " " }).dropFirst())
                }
                text = SillyStoryRenderer.article(for: rest) + " " + rest
            } else if !(lower.hasPrefix("the ") || lower.hasPrefix("some ")) {
                let startsWithVowel = text.first.map { "aeiouAEIOU".contains($0) } ?? false
                text = (startsWithVowel ? "an " : "a ") + text
            }
        }
        return text
    }
}
