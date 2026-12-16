import Foundation
import MLXLMCommon

// MARK: - The sounds, sights and smells of the setting (Mode 2, all genres)
//
// The free-writing atmosphere slots are the ones a small model fails most (it repeats the
// weather, adds people, copies earlier lines). This asks the model for what it is good at, a
// short list, once per story: five sounds, five sights and five smells that fit the reader's
// setting, each a short noun phrase starting with "the" ("the clatter of an elevated train").
// Code checks every phrase (no people, no weather, no numbers, no cast names, a smell must be
// a smell), keeps the ones that pass, and the templates place them in sentences that code
// writes ("In the distance, {sound1} rose and fell, and {sight1} caught the eye."). Fewer
// good phrases than needed are topped up from the built-in pools in template-common.txt, so
// a story can always start.
//
// Nothing here is Mystery-specific.

/// The phrases chosen for one story. Saved with the story so a rewrite reads the same.
struct TemplatePalette: Codable, Equatable {
    var sounds: [String]
    var sights: [String]
    var smells: [String]
    /// The phrases (lower case) that the model supplied, as opposed to the built-in pools. For Markup Mode only
    /// (`modelValueNames`); nil in a story saved before this existed.
    var fromModel: [String]? = nil
}

enum TemplateSettingPalette {
    private static let logTag = "[FamilyRoadShow/TEMPLATES]"

    enum Kind: CaseIterable {
        case sound, sight, smell

        var heading: String {
            switch self {
            case .sound: return "SOUNDS"
            case .sight: return "SIGHTS"
            case .smell: return "SMELLS"
            }
        }
    }

    /// What the model gave that passed the checks, by kind (up to five each).
    struct Suggestion {
        var sounds: [String] = []
        var sights: [String] = []
        var smells: [String] = []
        /// Sights built by code from the story's landmarks ("the trees of Grant Park"; see `TemplateLandmarks`). The first
        /// `AppConfig.localLandmarkSightsPerStory` of them are used before the model's own sights.
        var landmarkSights: [String] = []
    }

    /// Weather words (the story's weather is kept consistent by the slot checks, so the palette
    /// must not bring its own).
    private static let weatherPattern = #"\b(rain\w*|drizzl\w*|storms?|stormy|thunder\w*|lightning|snow\w*|sleet|frost\w*|frozen|ice|icy|fog\w*|mist(?:y|s|ing)?|haze|hazy|sunlight|sunshine|sunny|sunbeams?|sunrise|sunset|winds?|windy|weather|clouds?|cloudy|twilight|dusk|dawn|nightfall|midnight|evening|morning|noon|daylight|moon\w*|starlit|stars?)\b"#
    /// Sounds and sights that are really people.
    private static let peoplePattern = #"\b(footsteps?|voices?|laughter|laughing|laughs?|shouts?|shouting|yelling|cries|crying|conversations?|chatter\w*|whispers?|whispering|singing|songs?|music\w*|band|choir|children|crowds?|talk\w*|speech|people|persons?|figures?|silhouettes?|faces?|eyes|hands|newsboys?|vendors?|workers?|shoppers?|passersby|traffic cops?)\b"#
    /// A sentence, not a noun phrase ("the towering skyscraper pierced the twilight"): a past-tense verb
    /// followed by an article or a preposition, or a common verb on its own. The templates put the phrase
    /// in front of their own verb ("... rose and fell"), so a phrase with a verb in it reads as nonsense.
    private static let clausePattern = #"\b\w{3,}ed\s+(the|a|an|with|over|beneath|under|through|across|into|from|on|in|against|along|up|down|by|to|at|around)\b|\b(spun|rose|fell|hung|stood|lay|sat|shone|flew|rang|drew|grew|swung|sang|ran|came|went|was|were|is|are|had|has|have|seemed|looked|felt)\b|\b\w{3,}ing\s+(the|a|an)\b"#
    /// A verb right after the thing it describes, or an adverb at the end ("the faded blue awning offered shade",
    /// "the bustling train station waited patiently"): a noun phrase has no verb of its own.
    private static let verbAfterNounPattern = #"\b\w{3,}ly$|\b(offered|waited|loomed|stood|towered|stretched|glittered|shimmered|gleamed|sparkled|beckoned|lingered|drifted|floated|echoed|groaned|creaked|pierced|reflected|reflecting|reaching|frozen in time)\b(?!\s+(with|by)\b)"#
    /// Words of one sense must not turn up in a list of another ("the brittle scent of peppermint candy" is not a sound).
    private static let smellPattern = #"\b(smell\w*|scent\w*|aroma\w*|odou?r|fragrance|tang|whiff|stench|perfume|reek\w*|musty|acrid)\b"#
    private static let soundPattern = #"\b(sounds?|noises?|din|clang\w*|rumbl\w*|hiss\w*|hum|humming|buzz\w*|screech\w*|creak\w*|clatter\w*|rattl\w*|echo\w*|roar\w*|thud\w*|ticking|ticks?|crackl\w*|murmur\w*|patter|pattering|honk\w*|squeal\w*|squeak\w*|wail\w*|whistl\w*|chimes?|chiming|tolling|rustl\w*|slamm\w*|bang|bangs|banging)\b"#
    /// Music is asked not to be mentioned; instruments and tunes still slip in.
    private static let musicPattern = #"\b(saxophone|trumpet|piano|violin|jazz|accordion|harmonica|clarinet|fiddle|guitar|banjo|trombone|orchestra|melod\w*|tunes?|lullab\w*|hymns?)\b"#
    private static let smallEnds: Set<String> = [
        "against", "of", "in", "on", "at", "by", "with", "from", "to", "into", "and", "or", "the", "a", "an", "for", "near",
        "over", "under", "through", "behind", "beyond", "toward", "towards", "as", "than", "that", "which", "while", "where"
    ]

    /// For a spaceship or a space station: one more sentence for the palette questions. The model, given only "Starship Van Ness, in
    /// star date 41254.7", listed grass, sand and blossom, which then turned up in the story text.
    static func vesselNote(kind: String) -> String {
        switch kind {
        case "ship": return " The place is the inside of a spaceship, so think of machines, corridors, lights and air systems, not of plants, soil, stone or open land."
        case "station": return " The place is the inside of a space station, so think of machines, corridors, lights and air systems, not of plants, soil, stone or open land."
        default: return ""
        }
    }

    /// Words of open land and living plants, which do not belong in a spaceship or a space station's palette.
    private static let landscapePattern = #"\b(grass\w*|sands?|sandy|blossom\w*|flowers?|trees?|forests?|meadows?|stone|stones|basin\w*|sky|skies|clouds?|rain\w*|soil|moss\w*|fungi|fungus|bioluminescen\w*|leaves|river\w*|ocean\w*|seas?|hills?|fields?|mountain\w*|birds?|sunlit|sunshine|sunlight|sunrise|sunset|breeze|meadow)\b"#

    /// The suggestion without the lines that name open land or plants, for a ship or a station (any other kind of setting is unchanged).
    /// A list that is left short simply lets the built-in pools fill in.
    static func withoutLandscape(_ suggestion: Suggestion, kind: String) -> Suggestion {
        guard kind == "ship" || kind == "station" else { return suggestion }
        func clean(_ lines: [String]) -> [String] { lines.filter { $0.range(of: landscapePattern, options: [.regularExpression, .caseInsensitive]) == nil } }
        var result = suggestion
        result.sounds = clean(suggestion.sounds)
        result.sights = clean(suggestion.sights)
        result.smells = clean(suggestion.smells)
        return result
    }

    /// Asks for sounds, sights and smells. Never throws: a failure gives empty lists (the
    /// built-in pools are used). Logs every raw reply and every rejected line.
    static func suggest(setting: String, mood: String, genre: String, hero: String, cast: [String], note: String = "", era: StoryEra? = nil) async -> Suggestion {
        var result = Suggestion()
        guard AppConfig.localTemplateElaboration != .off, AppConfig.localTemplateSettingPalette else {
            if AppConfig.logTemplateRun { print("\(logTag) SETTING PALETTE skipped (elaboration off or palette switched off): the built-in lists are used") }
            return result
        }
        for kind in Kind.allCases {
            let found = await ask(kind: kind, setting: setting, mood: mood, genre: genre, hero: hero, cast: cast, note: note, era: era)
            switch kind {
            case .sound: result.sounds = found
            case .sight: result.sights = found
            case .smell: result.smells = found
            }
        }
        return result
    }

    private static func ask(kind: Kind, setting: String, mood: String, genre: String, hero: String, cast: [String], note: String, era: StoryEra?) async -> [String] {
        var log: [String] = ["\(logTag) ===== \(kind.heading) for the setting \"\(setting)\" ====="]
        defer {
            TemplateMarkupLog.shared.addLines(log)
            if AppConfig.logTemplateRun { print(log.joined(separator: "\n")) }
        }

        let system = LocalLLMGuard.templateListSystemPrompt
        // Science fiction, adventure and horror settings get one example that fits them (a model that is shown three copies
        // them, so the first answers are wasted); the other genres keep the everyday ones.
        let lowered = genre.lowercased()
        let futuristic = lowered.contains("science")
        let wild = lowered.contains("adventure")
        let spooky = lowered.contains("horror")
        let what: String
        switch kind {
        case .sound where futuristic: what = "sounds that a person standing there might hear (only things heard, not seen or smelled), for example \"the hum of a cooling fan\""
        case .sight where futuristic: what = "things that a person standing there might see (only things seen, not heard or smelled), for example \"the glow of a status panel\""
        case .smell where futuristic: what = "smells that a person standing there might notice (only smells), for example \"the smell of warm metal\""
        case .sound where wild: what = "sounds that a person standing there might hear (only things heard, not seen or smelled), for example \"the drip of water in a stone passage\""
        case .sight where wild: what = "things that a person standing there might see (only things seen, not heard or smelled), for example \"the glow of a lantern on old stone\""
        case .smell where wild: what = "smells that a person standing there might notice (only smells), for example \"the smell of damp earth\""
        case .sound where spooky: what = "sounds that a person standing there might hear (only things heard, not seen or smelled), for example \"the creak of a loose stair\""
        case .sight where spooky: what = "things that a person standing there might see (only things seen, not heard or smelled), for example \"the flicker of a single candle\""
        case .smell where spooky: what = "smells that a person standing there might notice (only smells), for example \"the smell of old dust\""
        case .sound: what = "sounds that a person standing there might hear (only things heard, not seen or smelled), for example \"the ticking of a clock\", \"the creak of a wooden door\" or \"the splash of a bucket in a well\""
        case .sight: what = "things that a person standing there might see (only things seen, not heard or smelled), for example \"the glow of a lamp\", \"the curl of smoke from a chimney\" or \"the peeling paint on a door\""
        case .smell: what = "smells that a person standing there might notice (only smells), for example \"the smell of fresh bread\", \"the scent of damp wool\" or \"the smell of old paper\""
        }
        let user = "The setting is \(setting).\(note) List five different \(what). Each one is a short noun phrase of three to eight words that starts with the word the and has no verb in it. Do not mention any person, voice, music or weather. Write exactly five lines, numbered 1 to 5."
        // A finished first line in the model's own reply shows it the shape (a noun phrase, no verb); the
        // example itself is not part of what is checked.
        let anchor: String
        switch kind {
        case .sound where futuristic: anchor = "1. the hum of a cooling fan\n"
        case .sight where futuristic: anchor = "1. the glow of a status panel\n"
        case .smell where futuristic: anchor = "1. the smell of warm metal\n"
        case .sound where wild: anchor = "1. the drip of water in a stone passage\n"
        case .sight where wild: anchor = "1. the glow of a lantern on old stone\n"
        case .smell where wild: anchor = "1. the smell of damp earth\n"
        case .sound where spooky: anchor = "1. the creak of a loose stair\n"
        case .sight where spooky: anchor = "1. the flicker of a single candle\n"
        case .smell where spooky: anchor = "1. the smell of old dust\n"
        case .sound: anchor = "1. the creak of a wooden door\n"
        case .sight: anchor = "1. the glow of a lamp\n"
        case .smell: anchor = "1. the smell of fresh bread\n"
        }
        let prefill = anchor + "2. the"
        if AppConfig.logTemplatePrompts {
            log.append("INSTRUCTION: \(user)")
        }

        var best: [String] = []
        // Smells get one try: in six real stories the second call gave a new smell twice (about 2.2 s each time), and the templates use one or two.
        let temperatures: [Float] = kind == .smell ? [0.7] : [0.7, 0.95]
        for (index, temperature) in temperatures.enumerated() {
            let attempt = index + 1
            var parameters = GenerateParameters(maxTokens: 80, temperature: temperature)
            parameters.topK = AppConfig.localStoryTopK
            parameters.topP = AppConfig.localStoryTopP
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
            log.append("try \(attempt) (\(seconds) s) raw reply: " + (prefill + reply).replacingOccurrences(of: "\n", with: " / "))
            let checked = validate(reply: "2. the" + reply, kind: kind, hero: hero, cast: cast, era: era)
            for entry in checked.rejected { log.append("  rejected \"\(entry.line)\": \(entry.reason)") }
            log.append("  accepted (\(checked.accepted.count)): " + (checked.accepted.isEmpty ? "none" : checked.accepted.joined(separator: "; ")))
            for item in checked.accepted where !best.contains(item) && best.count < 5 { best.append(item) }
            if best.count >= 4 { break }
        }
        log.append("RESULT: \(best.count) phrase(s) from the model; the built-in pool tops up what is missing")
        return best
    }

    struct Checked {
        var accepted: [String] = []
        var rejected: [(line: String, reason: String)] = []
    }

    /// Checks a numbered-list reply, line by line.
    static func validate(reply: String, kind: Kind, hero: String, cast: [String], era: StoryEra? = nil) -> Checked {
        var checked = Checked()
        var seenEnds = Set<String>()
        for line in TemplatePlaceSuggester.numberedItems(in: reply) {
            switch phrase(from: line, kind: kind, hero: hero, cast: cast, era: era) {
            case .failure(let reason):
                checked.rejected.append((line, reason))
            case .success(let text):
                let end = text.lowercased().split(separator: " ").last.map(String.init) ?? text
                if seenEnds.contains(end) {
                    checked.rejected.append((line, "a repeat of an earlier phrase"))
                } else {
                    seenEnds.insert(end)
                    checked.accepted.append(text)
                }
            }
        }
        if checked.accepted.count > 5 { checked.accepted = Array(checked.accepted.prefix(5)) }
        return checked
    }

    private enum Outcome {
        case success(String)
        case failure(String)
    }

    private static func phrase(from line: String, kind: Kind, hero: String, cast: [String], era: StoryEra?) -> Outcome {
        var text = line.trimmingCharacters(in: CharacterSet(charactersIn: "-\u{2022}* \t"))
        for separator in [":", " - ", " \u{2013} ", " \u{2014} ", "(", ",", ";"] {
            if let range = text.range(of: separator) { text = String(text[..<range.lowerBound]) }
        }
        text = text.trimmingCharacters(in: CharacterSet(charactersIn: " .;!?\"'\u{201C}\u{201D}"))
        guard !text.isEmpty else { return .failure("empty") }
        if text.rangeOfCharacter(from: .decimalDigits) != nil { return .failure("contains a number") }
        var words = text.split(separator: " ").map(String.init)
        guard let first = words.first, first.lowercased() == "the" else { return .failure("does not start with \"the\"") }
        words[0] = "the"
        if words.count < 3 { return .failure("too short") }
        if words.count > 9 { return .failure("too long (\(words.count) words)") }
        for word in words where word.contains(where: { !($0.isLetter || $0 == "-" || $0 == "'" || $0 == "\u{2019}") }) {
            return .failure("odd characters")
        }
        let joined = words.joined(separator: " ")
        if promptExamples.contains(joined.lowercased()) { return .failure("copies the example") }
        if let last = words.last?.lowercased(), smallEnds.contains(last) { return .failure("ends in a small word") }
        if matches(joined, weatherPattern) { return .failure("mentions weather or the time of day") }
        if matches(joined, clausePattern) || matches(joined, verbAfterNounPattern) { return .failure("a sentence, not a noun phrase") }
        if let word = era?.anachronism(in: joined) { return .failure("does not fit the time period (\(word))") }
        if matches(joined, peoplePattern) || matches(joined, TemplateSlotFiller.unnamedPeople) { return .failure("mentions a person") }
        for name in cast + [hero] where !name.isEmpty {
            if words.contains(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) { return .failure("contains a character's name") }
        }
        if kind == .sound, matches(joined, sightWordPattern) { return .failure("a sight, not a sound") }
        if kind == .smell, !matches(joined, smellPattern) { return .failure("not a smell") }
        if kind != .smell, matches(joined, smellPattern) { return .failure("a smell, not a \(kind == .sound ? "sound" : "sight")") }
        if kind != .sound, matches(joined, soundPattern) { return .failure("a sound, not a \(kind == .sight ? "sight" : "smell")") }
        if matches(joined, musicPattern) { return .failure("mentions music") }
        if LocalLLMGuard.screenOutput(joined) != nil { return .failure("content screen") }
        if matches(joined, TemplateSlotFiller.allAgesPattern) { return .failure("not for all ages") }
        return .success(LocalLLMGuard.withSwappedWords(joined).text)
    }

    /// The phrases the prompts give as examples; a reply that is one of them is a copy, not an idea.
    private static let promptExamples: Set<String> = [
        "the ticking of a clock", "the creak of a wooden door", "the splash of a bucket in a well",
        "the glow of a lamp", "the curl of smoke from a chimney", "the peeling paint on a door",
        "the smell of fresh bread", "the scent of damp wool", "the smell of old paper",
        "the hum of a cooling fan", "the hiss of a sliding door", "the soft chime of a distant console",
        "the glow of a status panel", "the pale blue of a light-strip", "the shine of polished metal",
        "the smell of warm metal", "the scent of clean recycled air", "the faint tang of ozone",
        "the drip of water in a stone passage", "the glow of a lantern on old stone", "the smell of damp earth",
        "the creak of a loose stair", "the flicker of a single candle", "the smell of old dust"
    ]

    /// Words that name something seen, not heard ("the shadow of a horse" is not a sound).
    private static let sightWordPattern = #"\b(shadows?|shapes?|outlines?|glow\w*|glimmer\w*|gleam\w*|shimmer\w*|sparkl\w*|flicker\w*|silhouettes?|colou?rs?|reflections?)\b"#

    private static func matches(_ text: String, _ pattern: String) -> Bool {
        text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }

    // MARK: Drawing for a case

    /// Picks `sounds` sounds, `sights` sights and `smells` smells for one story: the model's
    /// phrases first (in random order), topped up from the built-in pools. Never repeats.
    static func draw(from suggestion: Suggestion?, library: TemplateLibrary, sounds: Int = 3, sights: Int = 3, smells: Int = 2, era: StoryEra? = nil, poolPrefix: String = "") -> TemplatePalette {
        var modelPhrases: [String] = []
        func pick(_ model: [String], pool: String, count: Int, first: [String] = []) -> [String] {
            var chosen: [String] = []
            var seen = Set<String>()
            let fromModel = Set((first + model).map { $0.lowercased() })
            // The built-in phrases that did not exist in the story's time period are left out.
            let builtIn = library.pool(pool).filter { era?.anachronism(in: $0) == nil }
            for candidate in first + model.shuffled() + builtIn.shuffled() {
                let key = candidate.lowercased()
                if seen.contains(key) { continue }
                seen.insert(key)
                chosen.append(candidate)
                if fromModel.contains(key) { modelPhrases.append(key) }
                if chosen.count == count { break }
            }
            return chosen
        }
        let drawnSounds = pick(suggestion?.sounds ?? [], pool: poolPrefix + "sound", count: sounds)
        let drawnSights = pick(suggestion?.sights ?? [], pool: poolPrefix + "sight", count: sights, first: Array((suggestion?.landmarkSights ?? []).prefix(AppConfig.localLandmarkSightsPerStory)))
        let drawnSmells = pick(suggestion?.smells ?? [], pool: poolPrefix + "smell", count: smells)
        return TemplatePalette(sounds: drawnSounds, sights: drawnSights, smells: drawnSmells, fromModel: modelPhrases)
    }

    /// The value names (`sound1`, `sight2` ...) whose phrase came from the model rather than the built-in pools.
    static func modelValueNames(_ palette: TemplatePalette?) -> Set<String> {
        guard let palette, let fromModel = palette.fromModel, !fromModel.isEmpty else { return [] }
        let model = Set(fromModel)
        var names: Set<String> = []
        for (prefix, list) in [("sound", palette.sounds), ("sight", palette.sights), ("smell", palette.smells)] {
            for (index, phrase) in list.enumerated() where model.contains(phrase.lowercased()) { names.insert("\(prefix)\(index + 1)") }
        }
        return names
    }

    /// The template values for a palette: `{sound1}` ... `{sight3}`, `{smell1}`, `{smell2}`.
    static func values(_ palette: TemplatePalette?) -> [String: String] {
        var values: [String: String] = [:]
        func fill(_ prefix: String, _ list: [String]?, _ count: Int) {
            for index in 0..<count {
                values["\(prefix)\(index + 1)"] = (list?.indices.contains(index) == true) ? (list?[index] ?? "") : ""
            }
        }
        fill("sound", palette?.sounds, 3)
        fill("sight", palette?.sights, 3)
        fill("smell", palette?.smells, 2)
        return values
    }
}
