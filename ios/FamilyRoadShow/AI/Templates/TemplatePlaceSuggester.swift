import Foundation
import MLXLMCommon

// MARK: - Places for a new story (Mode 2)
//
// Before the case is made, the model is asked for five places that fit the
// reader's setting (a space station gets an airlock, not a boathouse). Code
// checks every one; the case then uses three of the places that pass. Fewer than
// three good places, or no model, and the built-in list in the template file is
// used instead, so a story can always start. Everything is written to the test
// log so the quality of the suggestions can be judged.
//
// The same call and the same kind of checks also suggest the story's roles (the
// ally, the decoy and the culprit are "the baker", "the lamp keeper" ... in a
// village, "the engineer", "the botanist" ... on a space station).
//
// Genre-agnostic: it only needs a setting and a one-line description of what the
// places (or the people) are for.

enum TemplatePlaceSuggester {
    private static let logTag = "[FamilyRoadShow/TEMPLATES]"

    /// What is being asked for.
    enum Kind {
        case place
        case role

        var heading: String { self == .place ? "PLACES" : "ROLES" }
        var plural: String { self == .place ? "places" : "roles" }
        var singular: String { self == .place ? "place" : "role" }
    }

    /// What came back, for the case and for the log.
    struct Result {
        /// Places that passed every check, as "the ..." phrases, in the model's order.
        var places: [String]
        /// For roles: what each role does in its work, as "baking bread and selling loaves", by role
        /// ("the baker"). Only roles whose tasks passed the checks are in it.
        var tasks: [String: String] = [:]
        /// False when the built-in list will be used instead.
        var usable: Bool { places.count >= 3 }
        /// The reason the model's places were not used, when they were not.
        var fallbackReason: String?
    }

    /// A place whose last word is a kind of person ("the captain") is not a place.
    private static let personEnds: Set<String> = [
        "man", "men", "woman", "women", "boy", "boys", "girl", "girls", "child", "children", "people", "folks",
        "neighbor", "neighbors", "crowd", "guest", "guests", "captain", "king", "queen", "prince", "princess",
        "doctor", "teacher", "baker", "guard", "guards", "mayor", "sailor", "sailors", "pirate", "pirates",
        "wizard", "witch", "knight", "farmer", "cook", "butler", "maid", "servant", "merchant", "keeper", "master"
    ]

    private static let vagueEnds: Set<String> = ["place", "places", "area", "areas", "location", "locations", "spot", "spots", "setting", "story", "world", "thing", "things", "scene"]

    /// A role whose last word is a place or an object is not a person.
    private static let notPersonEnds: Set<String> = [
        "room", "house", "hall", "garden", "shop", "store", "tower", "cellar", "attic", "kitchen", "library", "market",
        "street", "road", "path", "door", "key", "map", "book", "box", "chest", "lantern", "lamp", "bell", "clock",
        "ship", "boat", "station", "office", "school", "church", "bridge", "gate", "yard", "field", "forest", "cave"
    ]


    /// Asks for five places (or roles) and returns the ones that pass. Never throws: any
    /// failure gives an empty result with the reason.
    /// - purpose: for places, what they are for, e.g. "search for something that went missing";
    ///   unused for roles.
    /// - genre: the genre's name for the prompt ("mystery").
    /// - avoidRoles: words in roles the genre does not want (a Mystery: thief, culprit ...).
    /// - roleRule: one more sentence for the role prompt that says the same in words.
    static func suggest(kind: Kind = .place, genre: String, avoidRoles: Set<String> = [], roleRule: String = "", setting: String, purpose: String, mood: String, hero: String, cast: [String] = [], note: String = "", era: StoryEra? = nil, realNames: Bool = false) async -> Result {
        var log: [String] = ["\(logTag) ===== \(kind.heading) for the setting \"\(setting)\" ====="]
        defer {
            TemplateMarkupLog.shared.addLines(log)
            if AppConfig.logTemplateRun { print(log.joined(separator: "\n")) }
        }
        guard AppConfig.localTemplateElaboration != .off else {
            log.append("skipped: elaboration is off, the built-in list will be used")
            return Result(places: [], fallbackReason: "elaboration is off")
        }

        let system = LocalLLMGuard.templateListSystemPrompt
        let user: String
        switch kind {
        case .place where realNames:
            // The setting is a real location (see `TemplateLandmarks`): ask for real, named places there.
            user = "The setting is \(setting).\(note) List five different real places in or around that location where a hero could \(purpose). Each one must be a real, named place a person could walk to, such as a park, a street, a bridge, a square or a public building, written as its name only. Only name places you are sure are real. Do not name shops, restaurants, hotels or companies. Do not name any person, object or event. Write exactly five lines, numbered 1 to 5."
        case .place:
            user = "The setting is \(setting).\(note) List five different places inside or around that setting where a hero could \(purpose). Each one must be a spot a person could walk to (a room, a corner, a building, a path, a part of the grounds), written as the word the followed by one to three words. Do not name any person, object or event. Write exactly five lines, numbered 1 to 5."
        case .role:
            user = "The setting is \(setting).\(note) List five different ordinary people who could live or work there, each named only by their job or role, written as the word the followed by one to three words, then a colon and two ordinary tasks that person does in their work, joined by \"and\" and each starting with an -ing word, for example \"the baker: baking bread and selling loaves\". Do not give anyone a personal name. Do not list police, detectives or guards. \(roleRule) Write exactly five lines, numbered 1 to 5."
        }
        // The small model answers a role question with scene sentences. A finished first line ("1. the baker")
        // in its own reply shows it the shape; the example is not part of what is checked.
        let anchor = kind == .role ? "1. the baker: baking bread and selling loaves\n" : ""
        let listStart = kind == .role ? "2. the" : (realNames ? "1." : "1. the")
        let prefill = anchor + listStart
        if AppConfig.logTemplatePrompts {
            log.append("SYSTEM: \(system)")
            log.append("INSTRUCTION: \(user)")
            log.append("PREFILL: \(prefill)")
        }

        var best: [String] = []
        var bestTasks: [String: String] = [:]
        for (index, temperature) in ([Float(0.7), Float(0.95)]).enumerated() {
            let attempt = index + 1
            var parameters = GenerateParameters(maxTokens: kind == .role ? 170 : 90, temperature: temperature)
            parameters.topP = AppConfig.localStoryTopP
            parameters.topK = AppConfig.localStoryTopK
            parameters.repetitionPenalty = AppConfig.localStoryRepetitionPenalty
            parameters.repetitionContextSize = AppConfig.localStoryRepetitionContextSize
            let startedAt = Date()
            let reply: String
            do {
                reply = try await MLXModelProvider.shared.respond(
                    continuing: prefill, to: user, instructions: system,
                    generateParameters: parameters, minNewTokens: 8, stopAfterSentences: nil
                )
            } catch {
                log.append("try \(attempt): the model call failed: \(error)")
                continue
            }
            let seconds = String(format: "%.1f", Date().timeIntervalSince(startedAt))
            let raw = (prefill + reply).replacingOccurrences(of: "\n", with: " / ")
            log.append("try \(attempt) (\(seconds) s) raw reply: \(raw)")
            let checked = validate(reply: listStart + reply, kind: kind, avoidRoles: avoidRoles, setting: setting, hero: hero, cast: cast, era: era, realNames: realNames)
            for entry in checked.rejected { log.append("  rejected \"\(entry.line)\": \(entry.reason)") }
            log.append("  accepted (\(checked.accepted.count)): " + (checked.accepted.isEmpty ? "none" : checked.accepted.joined(separator: "; ")))
            for item in checked.accepted where !best.contains(item) && best.count < 5 { best.append(item) }
            for (role, tasks) in checked.tasks where bestTasks[role] == nil { bestTasks[role] = tasks }
            if kind == .role { log.append("  tasks: " + (checked.tasks.isEmpty ? "none" : checked.tasks.map { "\($0.key): \($0.value)" }.joined(separator: "; "))) }
            if best.count >= 4 { break }   // enough to pick three from with some spare
        }

        if best.count >= 3 {
            log.append("RESULT: the model's \(kind.plural) will be used (\(best.count) passed; three are drawn from them)")
            return Result(places: best, tasks: bestTasks, fallbackReason: nil)
        }
        let reason = best.isEmpty ? "no \(kind.singular) passed the checks" : "only \(best.count) \(kind.singular)(s) passed the checks (three are needed)"
        log.append("RESULT: the built-in list will be used instead -- \(reason)")
        return Result(places: [], fallbackReason: reason)
    }

    // MARK: Checking the reply

    struct Checked {
        var accepted: [String] = []
        var rejected: [(line: String, reason: String)] = []
        /// For roles: the tasks that came with each accepted role.
        var tasks: [String: String] = [:]
    }

    /// The tasks after the colon of a role line ("the baker: baking bread and selling loaves"), or nil
    /// when they are missing or do not look like two plain tasks.
    static func tasks(in line: String) -> String? {
        guard let colon = line.firstIndex(of: ":") else { return nil }
        var text = String(line[line.index(after: colon)...]).lowercased()
        for separator in [" - ", " \u{2013} ", " \u{2014} ", "(", ";"] {
            if let range = text.range(of: separator) { text = String(text[..<range.lowerBound]) }
        }
        text = text.trimmingCharacters(in: CharacterSet(charactersIn: " .;!?\"'\u{201C}\u{201D}"))
        let words = text.split(separator: " ").map(String.init)
        guard (2...10).contains(words.count), words[0].hasSuffix("ing"), words[0].count >= 5 else { return nil }
        if text.rangeOfCharacter(from: .decimalDigits) != nil { return nil }
        for word in words where word.contains(where: { !($0.isLetter || $0 == "-" || $0 == "'" || $0 == "," || $0 == "\u{2019}") }) { return nil }
        if let last = words.last, ["and", "or", "the", "a", "an", "of", "to", "with", "for", "in", "on", "at", "by"].contains(last) { return nil }
        if text == "baking bread and selling loaves" { return nil }   // the prompt's example
        if text.hasSuffix(",") { return nil }
        if LocalLLMGuard.screenOutput(text) != nil { return nil }
        if text.range(of: TemplateSlotFiller.allAgesPattern, options: [.regularExpression, .caseInsensitive]) != nil { return nil }
        return text
    }

    /// Splits a numbered list reply into lines and checks each as a place.
    static func validate(reply: String, kind: Kind = .place, avoidRoles: Set<String> = [], setting: String, hero: String, cast: [String], era: StoryEra? = nil, realNames: Bool = false) -> Checked {
        var checked = Checked()
        var seenPhrases = Set<String>()
        var seenEnds = Set<String>()
        // Only the numbered lines of the first list count (see `numberedItems`).
        for line in numberedItems(in: reply) {
            switch place(from: line, kind: kind, avoidRoles: avoidRoles, setting: setting, hero: hero, cast: cast, era: era, realNames: realNames) {
            case .failure(let reason):
                checked.rejected.append((line, reason))
            case .success(let phrase):
                let key = phrase.lowercased()
                let end = key.split(separator: " ").last.map(String.init) ?? key
                if seenPhrases.contains(key) || seenEnds.contains(end) {
                    checked.rejected.append((line, "a repeat of an earlier \(kind.singular)"))
                } else {
                    seenPhrases.insert(key)
                    seenEnds.insert(end)
                    checked.accepted.append(phrase)
                    if kind == .role, let found = Self.tasks(in: line) { checked.tasks[phrase] = found }
                }
            }
        }
        // More than five lines are not wanted: keep the first five that passed.
        if checked.accepted.count > 5 { checked.accepted = Array(checked.accepted.prefix(5)) }
        return checked
    }

    /// The items of the FIRST numbered list in a reply. A small model often goes on after the list
    /// ("Here's a short story ... 1. the Grand Theater ... The rain hammered against"); only lines
    /// that start with a number count, the list ends at the first non-blank line that does not, when the
    /// numbering starts over, or after five items. A reply that puts the whole list on one line
    /// ("1. the cellar 2. the attic ...") is split at the numbers.
    static func numberedItems(in reply: String) -> [String] {
        let text = reply.replacingOccurrences(of: "\r", with: "")
        let numbered = try? NSRegularExpression(pattern: #"^\s*([1-9])\s*[.)]\s*(.*)$"#, options: [])
        func items(fromLines lines: [String]) -> [String] {
            var found: [String] = []
            var last = 0
            for raw in lines {
                let line = raw.trimmingCharacters(in: .whitespaces)
                if line.isEmpty { continue }   // blank lines between items are fine; the first line that is not numbered ends the list
                let ns = line as NSString
                guard let match = numbered?.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)),
                      let number = Int(ns.substring(with: match.range(at: 1))) else {
                    if found.isEmpty { continue }   // a lead-in line before the list ("Here are five ...:") is skipped
                    break
                }
                if number <= last { break }
                last = number
                found.append(ns.substring(with: match.range(at: 2)).trimmingCharacters(in: .whitespaces))
                if found.count == 5 { break }
            }
            return found
        }
        let byLine = items(fromLines: text.components(separatedBy: "\n"))
        if byLine.count >= 2 { return byLine }
        // Everything on one line: split at the numbers.
        if let splitter = try? NSRegularExpression(pattern: #"(?:^|\s)[1-9]\s*[.)]\s*"#, options: []) {
            let marked = splitter.stringByReplacingMatches(in: text, range: NSRange(location: 0, length: (text as NSString).length), withTemplate: "\n")
            var pieces = marked.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            // Text in front of the first number is a lead-in, not an item.
            if let firstNumber = text.range(of: #"[1-9]\s*[.)]"#, options: .regularExpression),
               !text[..<firstNumber.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !pieces.isEmpty {
                pieces.removeFirst()
            }
            if pieces.count >= 2 { return Array(pieces.prefix(5)) }
        }
        return byLine
    }

    /// Words a place or a role cannot end on: the model's list was cut off or ran into a sentence
    /// ("the rain hammered against").
    private static let danglingEnds: Set<String> = [
        "against", "of", "in", "on", "at", "by", "with", "from", "to", "into", "and", "or", "the", "a", "an", "for", "near",
        "over", "under", "through", "behind", "beyond", "toward", "towards", "as", "than", "that", "which", "while", "where", "but"
    ]
    /// A place is not a clause: a verb in the past tense in the middle ("the rain hammered") means a sentence.
    private static let clauseVerbs: Set<String> = [
        "hammered", "echoed", "drifted", "whispered", "howled", "swept", "crept", "seemed", "was", "were", "is", "are", "began", "started"
    ]

    private enum Outcome {
        case success(String)
        case failure(String)
    }

    private static func place(from line: String, kind: Kind, avoidRoles: Set<String>, setting: String, hero: String, cast: [String], era: StoryEra?, realNames: Bool = false) -> Outcome {
        var text = line.trimmingCharacters(in: CharacterSet(charactersIn: "-\u{2022}* \t"))
        // Cut a description after the place: "the cellar - dark and damp", "the cellar, where ...".
        for separator in [":", " - ", " \u{2013} ", " \u{2014} ", "(", ","] {
            if let range = text.range(of: separator) { text = String(text[..<range.lowerBound]) }
        }
        // Capitals are kept for a place ("the Lincoln Savings Bank"); a role is a common noun.
        text = text.trimmingCharacters(in: CharacterSet(charactersIn: " .;!?\"'\u{201C}\u{201D}"))
        if kind == .role { text = text.lowercased() }
        guard !text.isEmpty else { return .failure("empty") }
        if text.rangeOfCharacter(from: .decimalDigits) != nil { return .failure("contains a number") }
        // No place or role that names a child, a teenager or a school for them ("the Vail High School Mural"):
        // the reader's own boxes are screened for this, so the model's suggestions are too.
        if LocalLLMGuard.screenRomanceSetup([text]) != nil { return .failure("names children or teenagers") }

        var words = text.split(separator: " ").map(String.init)
        var startedWithArticle = false
        if let first = words.first, ["the", "a", "an"].contains(first.lowercased()) { words.removeFirst(); startedWithArticle = true }
        guard !words.isEmpty else { return .failure("no \(kind.singular) named") }
        if words.count > 4 { return .failure("too long (\(words.count) words)") }
        for word in words {
            // A role is never possessive ("the baker's cat"); a place may be ("the miller's yard").
            let allowed: (Character) -> Bool = { $0.isLetter || $0 == "-" || ($0 == "'" && kind == .place) }
            if word.contains(where: { !allowed($0) }) { return .failure("odd characters") }
        }
        // A real name reads without "the" ("Grant Park", "Union Station"); one the model wrote with "the" keeps it.
        let properName = kind == .place && realNames && !startedWithArticle && TemplateLandmarks.isProperName(words)
        let phrase = (properName ? "" : "the ") + words.joined(separator: " ")
        guard let endWord = words.last else { return .failure("no \(kind.singular) named") }
        let end = endWord.lowercased()
        if danglingEnds.contains(end) { return .failure("ends in a small word (a cut-off or a sentence)") }
        if words.dropFirst().contains(where: { clauseVerbs.contains($0.lowercased()) }) { return .failure("a sentence, not a \(kind.singular)") }
        if vagueEnds.contains(end) { return .failure("too vague") }
        if kind == .role {
            if notPersonEnds.contains(end) { return .failure("a place or object, not a person") }
            if avoidRoles.contains(end) || words.contains(where: { avoidRoles.contains($0.lowercased()) }) { return .failure("a role this genre does not want") }
            if words.count > 3 { return .failure("too long for a role") }
        } else if personEnds.contains(end) {
            return .failure("a kind of person, not a place")
        }
        // A single word that is the setting itself ("the inn" in an inn) is no new place.
        if kind == .place, words.count == 1, setting.lowercased().range(of: "\\b" + NSRegularExpression.escapedPattern(for: end) + "\\b", options: .regularExpression) != nil {
            return .failure("the same as the setting")
        }
        if kind == .place, setting.lowercased().contains(words.joined(separator: " ").lowercased()), words.count > 1 { return .failure("repeats the setting") }
        for name in cast + [hero] where !name.isEmpty {
            if words.contains(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) { return .failure("contains a character's name") }
        }
        if phrase.range(of: TemplateSlotFiller.unnamedPeople, options: [.regularExpression, .caseInsensitive]) != nil {
            return .failure(kind == .role ? "an unnamed stranger or authority" : "names a kind of person")
        }
        if let word = era?.anachronism(in: phrase) { return .failure("does not fit the time period (\(word))") }
        if LocalLLMGuard.screenOutput(phrase) != nil { return .failure("content screen") }
        return .success(LocalLLMGuard.withSwappedWords(phrase).text)
    }
}
