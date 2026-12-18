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
            let (items, log) = await askList(kind, question: question, place: to)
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
    private static func askList(_ kind: SillyStoryFlavorKind, question: String, place: String) async -> (items: [String], log: [String]) {
        var kept: [String] = []
        var log = ["[\(kind.rawValue)] question: \(question)"]
        for (index, temperature) in temperatures.enumerated() {
            let started = Date()
            let raw: String
            do {
                raw = try await MLXModelProvider.shared.respond(
                    to: question,
                    instructions: LocalLLMGuard.templateListSystemPrompt,
                    history: [],
                    generateParameters: GenerateParameters(maxTokens: maxTokens, temperature: temperature)
                )
            } catch {
                log.append("  try \(index + 1): the model failed (\(error.localizedDescription))")
                break
            }
            let seconds = Date().timeIntervalSince(started)
            log.append(String(format: "  try %d (temperature %.1f, %.1f s) reply: %@", index + 1, temperature, seconds,
                              raw.replacingOccurrences(of: "\n", with: " | ")))
            let verdicts = SillyStoryFlavorCheck.check(reply: raw, kind: kind, place: place, alreadyKept: kept)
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

    /// Splits a numbered or bulleted reply into phrases and checks each one.
    static func check(reply: String, kind: SillyStoryFlavorKind, place: String, alreadyKept: [String]) -> [Verdict] {
        var seen = Set(alreadyKept.map { $0.lowercased() })
        var verdicts: [Verdict] = []
        for line in reply.components(separatedBy: .newlines) {
            let phrase = cleaned(line)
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
        for separator in [" - ", " – ", " — ", ": ", " ("] {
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
        if kind == .activities, let first = words.first, !first.lowercased().hasSuffix("ing") { return "doesn't start with an -ing verb" }
        return nil
    }

    /// The phrase ready for the middle of a sentence: a lower-case start ("Clam chowder" -> "clam chowder"), except a
    /// landmark, a word in capitals, a word from the place's name ("Boston cream pie") or a name of several capitalized
    /// words; an activity always starts lower case ("Riding the Swan Boats" -> "riding the Swan Boats"); and "a" or
    /// "an" in front of a single thing that needs one.
    static func shaped(_ phrase: String, kind: SillyStoryFlavorKind, place: String) -> String {
        var text = phrase
        if kind != .landmarks, let first = text.first, first.isUppercase {
            let words = text.split(separator: " ").map(String.init)
            let firstWord = words.first ?? ""
            let isArticle = ["A", "An", "The", "Some"].contains(firstWord)
            let isAcronym = firstWord.count > 1 && firstWord == firstWord.uppercased()
            let placeWords = Set(place.lowercased().split(separator: " ").map(String.init))
            let isFromPlace = placeWords.contains(firstWord.lowercased())
            let isProperName = words.dropFirst().contains { $0.first?.isUppercase == true }
            let isNationality = nationalities.contains(firstWord.lowercased())
            let keep = !isArticle && (isAcronym || isFromPlace || isProperName || isNationality)
            if kind == .activities || !keep { text = first.lowercased() + text.dropFirst() }
            // A name ("Wake Forest University", "the Golden Gate Bridge") takes no "a" in front.
            if keep && isProperName { return text }
        }
        if [.animals, .souvenirs, .roadsideSights].contains(kind) {
            let lower = text.lowercased()
            if !(lower.hasPrefix("a ") || lower.hasPrefix("an ") || lower.hasPrefix("the ") || lower.hasPrefix("some ")) {
                let startsWithVowel = text.first.map { "aeiouAEIOU".contains($0) } ?? false
                text = (startsWithVowel ? "an " : "a ") + text
            }
        }
        return text
    }
}
