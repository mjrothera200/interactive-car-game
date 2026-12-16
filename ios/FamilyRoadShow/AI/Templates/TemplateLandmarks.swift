import Foundation
import MLXLMCommon

// MARK: - Landmarks: named places in the reader's location (Mode 2, all genres)
//
// A story set in Chicago should mention Grant Park and Wacker Drive, not "the glow of a lamp". The model knows
// such places well when it is asked for them directly (the test `testSpecificLocations` shows it), so before the
// story is written ONE short call asks for five real places in the Setting box's location. Code checks every
// name; at least three must pass. The list is then used in three places, all of them for interest and colour:
//
//   1. the world-building and character-development prompts get a few names to mention (the prose only),
//   2. the Mystery and Romance places call asks for real, named places (a spot to search, a spot to meet),
//   3. code builds sights from the names ("the trees of Grant Park", "the buildings along Wacker Drive") that are
//      mixed into the story's {sight1}..{sight3}.
//
// Nothing here decides the plot: the cast, the clues, the choices and the ending are the code's, as before.
//
// Fallbacks, in order: the real list fails the checks twice -> the model is asked to INVENT plausible names
// (switch `AppConfig.localLandmarksInvent`) -> still fewer than three -> no landmarks at all and the story is
// written exactly as it was before this feature existed. A model failure, elaboration off, or the switches off
// all give the same "no landmarks" result. For Fantasy and Science Fiction the call is only made when the place
// looks like a name ("Chicago", "the Alps", "Mars"), and those two genres have their own off switches.

enum TemplateLandmarks {
    private static let logTag = "[FamilyRoadShow/TEMPLATES]"

    /// What came back.
    struct Result {
        /// The names that passed the checks, up to five. A name that began with "the" keeps it ("the Art Institute").
        var names: [String] = []
        /// "real" (the model's list of real places), "invented" (made-up names, the fallback), "mixed", or "none".
        var source = "none"
        /// Why there are no landmarks, or a short note for the log.
        var note = ""
        /// At least three names are needed to use the list at all.
        var usable: Bool { names.count >= 3 }
    }

    /// The kind of place a name is, from its last (or first) word; decides which sights are built.
    enum Form {
        case park, street, station, bridge, shore, water, hill, building, tall, square, market, other
    }

    // MARK: Switches

    /// True when landmarks are switched on for the genre ("mystery", "romance", "fantasy", "scifi", "adventure", "horror").
    static func isOn(genre: String) -> Bool {
        guard AppConfig.localLandmarks, AppConfig.localTemplateElaboration != .off else { return false }
        switch genre.lowercased() {
        case "fantasy": return AppConfig.localLandmarksFantasy
        case "scifi", "science fiction": return AppConfig.localLandmarksScifi
        default: return true
        }
    }

    /// A Fantasy or Science Fiction place that looks like a name worth asking about ("Chicago", "Mars", "The Alps",
    /// "Medieval England") as opposed to a description ("Castle in the clouds"). The first word of a longer place is
    /// ignored because the keyboard capitalizes it.
    static func looksLikeNamedPlace(_ place: String) -> Bool {
        let words = place.split(separator: " ").map(String.init).filter { !$0.isEmpty }
        if words.count == 1, let first = words[0].first { return first.isUppercase || first.isLowercase }
        for (index, word) in words.enumerated() where index > 0 {
            guard let first = word.first, first.isUppercase else { continue }
            if connectors.contains(word.lowercased()) { continue }
            return true
        }
        return false
    }

    // MARK: The call

    /// Asks for the landmarks. Never throws: any failure gives an empty result with the reason.
    /// - genre: the engine's genre ("mystery", "scifi" ...); genreName: the genre as the prompt says it.
    static func suggest(genre: String, genreName: String, setting: SettingInput, mood: String, hero: String, cast: [String] = []) async -> Result {
        guard isOn(genre: genre) else {
            let why = AppConfig.localLandmarks ? "switched off for \(genre) (or elaboration is off)" : "landmarks are switched off"
            if AppConfig.logTemplateRun { print("\(logTag) LANDMARKS skipped: \(why)") }
            return Result(note: why)
        }
        let lowered = genre.lowercased()
        // A Science Fiction story set aboard a ship or a station ("Star Ship Van Ness") has no streets or parks to list: asked
        // for the "real places a visitor could see", the model named a city that shares the name (Van Ness Avenue) and the
        // world-building paragraphs then described that city.
        if ["scifi", "science fiction"].contains(lowered), ["ship", "station"].contains(TemplateStoryState.scifiKind(of: setting.place)) {
            if AppConfig.logTemplateRun { print("\(logTag) LANDMARKS skipped: \"\(setting.place)\" is a ship or a station, not a place with streets and parks") }
            return Result(note: "the place is a ship or a station")
        }
        if ["fantasy", "scifi", "science fiction"].contains(lowered), !looksLikeNamedPlace(setting.place) {
            if AppConfig.logTemplateRun { print("\(logTag) LANDMARKS skipped: \"\(setting.place)\" does not look like the name of a real place") }
            return Result(note: "the place is not a name")
        }
        let place = setting.placePhrase.isEmpty ? "that place" : setting.placePhrase
        let time = TemplateWorldBuilder.timeframeText(setting.timeframe)
        let location = time.isEmpty ? place : "\(place) \(time)"
        var log: [String] = ["\(logTag) ===== LANDMARKS for \"\(location)\" (\(genre)) ====="]
        defer {
            TemplateMarkupLog.shared.addLines(log)
            if AppConfig.logTemplateRun { print(log.joined(separator: "\n")) }
        }

        let era = setting.era
        let eraRule = setting.timeframe.isEmpty ? "" : " " + era.promptRule(timeframe: setting.timeframe)
        let system = LocalLLMGuard.templateListSystemPrompt
        // Made-up names for a story set in the ancient or medieval world must be places that world had (see `StoryEra.laterTownWord`);
        // the real list is asked exactly as before, so a real place is never affected.
        let inventedKinds = era.isOldWorld ? "a hill, a river, a ford, a stone bridge, a grove, a spring, a standing stone, a temple, a ruin or a market" : "a park, a street, a bridge, a station, a pier, a square, a river, a mountain, a ruin or a public building"
        let inventedEnds = era.isOldWorld ? "(Hill, River, Ford, Bridge, Grove, Spring, Temple and so on)" : "(Park, Street, Bridge, Square and so on)"
        let realPrompt = "The setting is \(location).\(eraRule) List five well-known real places that a visitor to \(place) could see, such as a park, a street, a bridge, a station, a pier, a square, a river, a mountain, a ruin or a public building. Every place must be inside \(place), not somewhere else. Write only the name of each place, as it appears on a map. Only name places you are sure are real. Do not name shops, restaurants, hotels or companies. Do not name any person or event. If \(place) is not a real place, write NONE on the first line instead. Write exactly five lines, numbered 1 to 5."
        let inventedPrompt = "The setting is \(location).\(eraRule) Make up five names for places that a visitor to \(place) could see, such as \(inventedKinds). Every place must be inside \(place), not somewhere else. Each name is two or three words and ends with the kind of place it is \(inventedEnds). Do not name any person or event. Write exactly five lines, numbered 1 to 5."
        if AppConfig.logTemplatePrompts {
            log.append("SYSTEM: \(system)")
            log.append("INSTRUCTION (real): \(realPrompt)")
            if AppConfig.localLandmarksInvent { log.append("INSTRUCTION (invented, only if needed): \(inventedPrompt)") }
        }

        var real: [String] = []
        var saidNone = false
        for (index, temperature) in AppConfig.localLandmarkTemperatures.enumerated() {
            let reply = await ask(prompt: realPrompt, system: system, temperature: temperature, label: "real, try \(index + 1)", log: &log)
            guard let reply else { continue }
            let checked = validate(reply: reply, setting: setting, hero: hero, cast: cast, era: era, alreadyHave: real)
            for entry in checked.rejected { log.append("  rejected \"\(entry.line)\": \(entry.reason)") }
            log.append("  accepted (\(checked.accepted.count)): " + (checked.accepted.isEmpty ? "none" : checked.accepted.joined(separator: "; ")))
            if checked.saidNone { saidNone = true }
            for name in checked.accepted where real.count < AppConfig.localLandmarkCount { real.append(name) }
            if real.count >= 4 || (checked.saidNone && checked.accepted.isEmpty) { break }
        }
        if real.count >= 3 {
            log.append("RESULT: \(real.count) real landmarks: " + real.joined(separator: "; "))
            return Result(names: real, source: "real", note: "")
        }

        // Fallback: made-up names are fine (they only add colour). Not tried when the model said the place is not real
        // and nothing at all passed, for a Fantasy or Science Fiction: there is nothing real to imitate.
        if AppConfig.localLandmarksInvent {
            // A story set in the ancient or medieval world gets a second try: the made-up names can come back with a later
            // town's words in them ("plaza", "promenade"), and those are rejected (only for made-up names).
            var made: [String] = []
            for attempt in 0..<(era.isOldWorld ? 2 : 1) {
                let reply = await ask(prompt: inventedPrompt, system: system, temperature: 0.9, label: attempt == 0 ? "invented" : "invented, try 2", log: &log)
                guard let reply else { continue }
                let checked = validate(reply: reply, setting: setting, hero: hero, cast: cast, era: era, alreadyHave: real + made, invented: true)
                for entry in checked.rejected { log.append("  rejected \"\(entry.line)\": \(entry.reason)") }
                log.append("  accepted (\(checked.accepted.count)): " + (checked.accepted.isEmpty ? "none" : checked.accepted.joined(separator: "; ")))
                for name in checked.accepted where real.count + made.count < AppConfig.localLandmarkCount { made.append(name) }
                let all = real + made
                if all.count >= 3 {
                    let source = real.isEmpty ? "invented" : "mixed"
                    log.append("RESULT: \(all.count) landmarks (\(source)): " + all.joined(separator: "; "))
                    return Result(names: all, source: source, note: "")
                }
            }
        }
        let reason = saidNone ? "the model said the place is not a real place, and no good names could be invented" : "fewer than three good names"
        log.append("RESULT: no landmarks -- \(reason); the story is written without them")
        return Result(note: reason)
    }

    private static func ask(prompt: String, system: String, temperature: Float, label: String, log: inout [String]) async -> String? {
        var parameters = GenerateParameters(maxTokens: AppConfig.localLandmarkMaxTokens, temperature: temperature)
        parameters.topP = AppConfig.localStoryTopP
        parameters.topK = AppConfig.localStoryTopK
        parameters.repetitionPenalty = AppConfig.localStoryRepetitionPenalty
        parameters.repetitionContextSize = AppConfig.localStoryRepetitionContextSize
        let prefill = "1."
        let started = Date()
        do {
            let reply = try await MLXModelProvider.shared.respond(
                continuing: prefill, to: prompt, instructions: system,
                generateParameters: parameters, minNewTokens: 8, stopAfterSentences: nil
            )
            let seconds = String(format: "%.1f", Date().timeIntervalSince(started))
            log.append("\(label) (\(seconds) s) raw reply: " + (prefill + reply).replacingOccurrences(of: "\n", with: " / "))
            return prefill + reply
        } catch {
            log.append("\(label): the model call failed: \(error)")
            return nil
        }
    }

    // MARK: Checking the reply

    struct Checked {
        var accepted: [String] = []
        var rejected: [(line: String, reason: String)] = []
        /// The model wrote NONE (the place is not a real place).
        var saidNone = false
    }

    static func validate(reply: String, setting: SettingInput, hero: String, cast: [String], era: StoryEra, alreadyHave: [String] = [], invented: Bool = false) -> Checked {
        var checked = Checked()
        var seen = Set(alreadyHave.map { $0.lowercased() })
        var seenEnds = Set(alreadyHave.compactMap { $0.lowercased().split(separator: " ").last.map(String.init) })
        for line in TemplatePlaceSuggester.numberedItems(in: reply) {
            switch name(from: line, setting: setting, hero: hero, cast: cast, era: era, invented: invented) {
            case .failure(let reason):
                if reason == "NONE" { checked.saidNone = true }
                checked.rejected.append((line, reason))
            case .success(let name):
                let key = name.lowercased()
                let end = key.split(separator: " ").last.map(String.init) ?? key
                if seen.contains(key) || seenEnds.contains(end) {
                    checked.rejected.append((line, "a repeat of an earlier landmark"))
                } else {
                    seen.insert(key)
                    seenEnds.insert(end)
                    checked.accepted.append(name)
                }
            }
        }
        if checked.accepted.count > AppConfig.localLandmarkCount { checked.accepted = Array(checked.accepted.prefix(AppConfig.localLandmarkCount)) }
        return checked
    }

    private enum Outcome {
        case success(String)
        case failure(String)
    }

    /// Words inside a name that stay lowercase ("Museum of Science", "the Art Institute of Chicago").
    private static let connectors: Set<String> = ["of", "the", "de", "la", "du", "del", "des", "von", "van", "and", "on", "in", "at"]
    /// Shops, restaurants, hotels and companies are not landmarks.
    private static let businessPattern = #"\b(inc|llc|ltd|co|company|corp|restaurants?|cafe|café|diner|bar|pub|grill|pizza|pizzeria|bakery|burgers?|hotel|motel|inn|stores?|shops?|bank|hospital|clinic|casino|brewery|saloon|tavern)\b"#
    /// A name that is a description of a district rather than a place.
    private static let vagueWords: Set<String> = [
        "place", "places", "area", "areas", "district", "neighborhood", "neighbourhood", "city", "town", "village", "downtown",
        "region", "suburb", "suburbs", "location", "spot", "landmark", "landmarks", "attraction", "attractions", "none"
    ]

    private static func name(from line: String, setting: SettingInput, hero: String, cast: [String], era: StoryEra, invented: Bool = false) -> Outcome {
        var text = line.trimmingCharacters(in: CharacterSet(charactersIn: "-\u{2022}* \t"))
        for separator in [":", " - ", " \u{2013} ", " \u{2014} ", "(", ",", ";", " / "] {
            if let range = text.range(of: separator) { text = String(text[..<range.lowerBound]) }
        }
        text = text.trimmingCharacters(in: CharacterSet(charactersIn: " .;!?\"'\u{201C}\u{201D}\u{2018}\u{2019}*"))
        guard !text.isEmpty else { return .failure("empty") }
        if text.lowercased() == "none" { return .failure("NONE") }
        if text.rangeOfCharacter(from: .decimalDigits) != nil { return .failure("contains a number") }
        var words = text.split(separator: " ").map(String.init)
        var hasThe = false
        if let first = words.first, first.lowercased() == "the", words.count > 1 {
            hasThe = true
            words.removeFirst()
        }
        guard (1...5).contains(words.count) else { return .failure("too long (\(words.count) words)") }
        for word in words {
            let odd = word.contains { !($0.isLetter || $0 == "-" || $0 == "'" || $0 == "\u{2019}" || $0 == ".") }
            if odd || word.hasPrefix(".") || (word.contains(".") && !(word.hasSuffix(".") && word.count <= 4)) { return .failure("odd characters") }
        }
        // A name, not a description: every word but the connectors starts with a capital.
        for word in words where !connectors.contains(word.lowercased()) {
            if let first = word.first, !first.isUppercase { return .failure("not written as a name") }
        }
        if let last = words.last?.lowercased(), connectors.contains(last) { return .failure("ends in a small word") }
        let lowerWords = words.map { $0.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ".")) }
        if lowerWords.contains(where: { vagueWords.contains($0) }) && words.count <= 2 { return .failure("too vague") }
        if words.count == 1 {
            let only = lowerWords[0]
            if only.count < 6 { return .failure("a single short word") }
            if typeWords[only] != nil, !["broadway", "boardwalk", "waterfront", "lakefront"].contains(only) {
                return .failure("only a kind of place")
            }
        }
        let joined = words.joined(separator: " ")
        let placeWords = setting.place.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init)
        if words.count == 1, placeWords.contains(lowerWords[0]) { return .failure("the same as the setting") }
        if joined.lowercased() == setting.place.lowercased() { return .failure("the same as the setting") }
        if joined.range(of: businessPattern, options: [.regularExpression, .caseInsensitive]) != nil { return .failure("a business, not a landmark") }
        if LocalLLMGuard.screenRomanceSetup([joined]) != nil { return .failure("names children or teenagers") }
        for person in cast + [hero] where !person.isEmpty {
            if words.contains(where: { $0.caseInsensitiveCompare(person) == .orderedSame }) { return .failure("contains a character's name") }
        }
        if let word = era.anachronism(in: joined) { return .failure("does not fit the time period (\(word))") }
        // Made-up names only: an ancient or medieval place is not a plaza, a promenade or a park. A real list is never checked this way.
        if invented, let word = era.laterTownWord(in: joined) { return .failure("a later kind of place, not one from this time (\(word))") }
        if LocalLLMGuard.screenOutput(joined) != nil { return .failure("content screen") }
        if joined.range(of: TemplateSlotFiller.allAgesPattern, options: [.regularExpression, .caseInsensitive]) != nil { return .failure("not for all ages") }
        let swapped = LocalLLMGuard.withSwappedWords(joined).text
        return .success(hasThe ? "the " + swapped : swapped)
    }

    // MARK: What kind of place a name is

    /// Words that say what a place is.
    private static let typeWords: [String: Form] = {
        var map: [String: Form] = [:]
        func add(_ form: Form, _ words: [String]) { for word in words { map[word] = form } }
        add(.park, ["park", "parks", "garden", "gardens", "green", "common", "grove", "zoo", "woods", "forest", "preserve", "arboretum", "trail", "meadow"])
        add(.street, ["street", "avenue", "drive", "road", "boulevard", "lane", "way", "row", "mile", "parkway", "promenade", "walk", "alley", "broadway", "boardwalk"])
        add(.station, ["station", "terminal", "depot", "airport"])
        add(.bridge, ["bridge", "viaduct"])
        add(.shore, ["pier", "harbor", "harbour", "dock", "docks", "wharf", "port", "marina", "waterfront", "lakefront", "riverfront", "quay", "island", "beach"])
        add(.water, ["lake", "river", "bay", "canal", "creek", "sea", "ocean", "falls", "fountain", "pond", "lagoon"])
        add(.hill, ["mount", "mountain", "mountains", "hill", "hills", "peak", "canyon", "valley", "ridge", "cliffs"])
        add(.building, ["library", "museum", "theater", "theatre", "hall", "gallery", "cathedral", "church", "chapel", "courthouse", "palace", "castle", "institute", "opera", "arena", "stadium", "observatory", "temple", "abbey", "mosque", "synagogue", "pavilion", "conservatory", "auditorium", "capitol", "building", "house", "field", "gate", "aquarium", "planetarium"])
        add(.tall, ["tower", "lighthouse", "monument", "memorial", "statue", "obelisk", "spire", "skyscraper"])
        add(.square, ["square", "plaza", "circus", "piazza", "forum", "quad"])
        add(.market, ["market", "bazaar", "arcade", "exchange"])
        return map
    }()

    private static func formOf(words: [String]) -> Form {
        guard let last = words.last else { return .other }
        if let form = typeWords[last] { return form }
        if let first = words.first, let form = typeWords[first], [.water, .hill].contains(form) { return form }
        return .other
    }

    /// The kind of place of a landmark name.
    static func form(of name: String) -> Form {
        let words = name.lowercased().split(separator: " ").map { String($0).trimmingCharacters(in: CharacterSet(charactersIn: ".")) }
        return formOf(words: words.filter { $0 != "the" })
    }

    /// True for a proper name that reads without "the" ("Grant Park", "Union Station"): every word capitalized
    /// (connectors aside), at least two words, and a known kind of place.
    static func isProperName(_ words: [String]) -> Bool {
        guard words.count >= 2 else { return false }
        for word in words where !connectors.contains(word.lowercased()) {
            if let first = word.first, !first.isUppercase { return false }
        }
        return form(of: words.joined(separator: " ")) != .other
    }

    // MARK: Sights built from the names

    /// One noun-phrase sight per landmark (up to `AppConfig.localLandmarkSightsPerStory + 2` of them, in random order), such as
    /// "the trees of Grant Park" or "the buildings along Wacker Drive". Every phrase starts with "the" and has no verb, like the
    /// model's own sights, and the templates put their own verb after it ("... caught the eye"). None names a person, a time of day
    /// or the weather.
    static func sights(from names: [String], era: StoryEra?) -> [String] {
        guard AppConfig.localLandmarkSights else { return [] }
        var found: [String] = []
        for name in names.shuffled() {
            let lowered = name.lowercased()
            let last = lowered.split(separator: " ").last.map(String.init) ?? ""
            var options: [String]
            switch form(of: name) {
            case .park: options = ["the trees of N", "the paths of N", "the lawns of N"]
            case .street: options = ["the length of N", "the pavement of N", "the buildings along N"]
            case .station: options = ["the platforms of N", "the doors of N", "the roof of N"]
            case .bridge: options = ["the span of N", "the railings of N", "the water beneath N"]
            case .shore: options = last == "beach" ? ["the sand of N", "the water beside N"] : ["the water beside N", "the edge of N", "the boats near N"]
            case .water: options = last == "falls" || last == "fountain" ? ["the view of N"] : ["the water of N", "the shore of N"]
            case .hill: options = ["the slopes of N", "the sweep of N", "the view from N"]
            case .building: options = ["the doors of N", "the walls of N", "the windows of N", "the steps of N"]
            case .tall: options = ["the shadow of N", "the height of N", "the base of N"]
            case .square: options = ["the open space of N", "the corners of N", "the paving of N"]
            case .market: options = ["the stalls of N", "the awnings of N"]
            case .other: options = ["the view of N", "the outline of N"]
            }
            options.shuffle()
            for option in options {
                let phrase = option.replacingOccurrences(of: "N", with: name)
                guard phrase.split(separator: " ").count <= 9 else { continue }
                if let era, era.anachronism(in: phrase) != nil { continue }
                if LocalLLMGuard.screenOutput(phrase) != nil { continue }
                found.append(phrase)
                break
            }
        }
        return Array(found.prefix(AppConfig.localLandmarkSightsPerStory + 2))
    }

    // MARK: For the prompts

    /// Up to `limit` of the names, chosen at random, written as a list: "Grant Park, Wacker Drive and the Art Institute".
    static func promptList(_ names: [String], limit: Int = 3) -> String {
        let chosen = Array(names.shuffled().prefix(limit))
        switch chosen.count {
        case 0: return ""
        case 1: return chosen[0]
        default: return chosen.dropLast().joined(separator: ", ") + " and " + chosen[chosen.count - 1]
        }
    }
}
