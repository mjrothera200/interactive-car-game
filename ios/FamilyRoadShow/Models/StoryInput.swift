import Foundation

// MARK: - What the reader typed in the Hero and Setting boxes (all genres)
//
// The stored strings are comma-separated. Mini Story's setup screen has a box for each part and joins them with
// `composeHero` and `composeSetting`; Short Story and Long Story take the hero as one comma box (the setup screen
// insists on the comma):
//
//   Hero:    "Name, Occupation or Further Description"   e.g. "Elior, a Wandering Magician"
//   Setting: "Place, Timeframe"                          e.g. "The English Countryside, in Medieval Times"
//            The timeframe is only the text after the LAST comma, so the place may have commas of its own:
//            "Naples, Florida, the year 2000" is the place "Naples, Florida" and the timeframe "the year 2000".
//
// The stored strings (`StorySetupContext.heroName`, `.setting`, `.romanticInterest`) never change,
// so saved stories keep working; these types split a string into its parts whenever a part is
// needed. A string with no comma (a story saved before the comma was required) gives the whole
// text as the name or the place, and nothing for the rest.
//
// Nothing here is genre-specific: any genre can read `hero.name`, `hero.occupation`,
// `setting.place` and `setting.timeframe` as separate facts.

enum StoryInput {
    /// The comma-separated pieces of `text`, trimmed, with empty pieces dropped.
    static func commaParts(_ text: String) -> [String] {
        text.replacingOccurrences(of: "\u{FF0C}", with: ",")
            .split(separator: ",", omittingEmptySubsequences: true)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    /// What goes in the "who they are" box, ready to follow the name: commas inside it are kept ("a baker, a widow") but
    /// stray ones at the edges or doubled up are dropped. Empty when nothing is left.
    static func cleanedDescription(_ text: String) -> String { commaParts(text).joined(separator: ", ") }

    /// What goes in the Location box: the place may have a comma of its own ("Naples, Florida"); doubled or stray commas go.
    static func cleanedPlace(_ text: String) -> String { commaParts(text).joined(separator: ", ") }

    /// What goes in the Timeframe box. A comma here would split the timeframe (the stored setting reads the text after the
    /// LAST comma as the timeframe), so a comma turns into a space ("the 1930's, in spring" -> "the 1930's in spring").
    static func cleanedTimeframe(_ text: String) -> String { commaParts(text).joined(separator: " ") }

    /// The stored hero string, "Name, who they are", from the Name box and the description box
    /// (`StorySetupContext.heroName`). The name box takes no comma (the setup screen turns it away); one that slips
    /// through is cut at its first comma. With no description the name alone is returned.
    static func composeHero(name: String, description: String) -> String {
        guard let cleanName = commaParts(name).first else { return "" }
        let about = cleanedDescription(description)
        return about.isEmpty ? cleanName : "\(cleanName), \(about)"
    }

    /// The stored setting string, "Place, Timeframe", from the Location box and the Timeframe box
    /// (`StorySetupContext.setting`). With no timeframe the place alone is returned.
    static func composeSetting(place: String, timeframe: String) -> String {
        let cleanPlace = cleanedPlace(place)
        let time = cleanedTimeframe(timeframe)
        return time.isEmpty ? cleanPlace : "\(cleanPlace), \(time)"
    }

    /// True when `text` has something before and something after its first comma.
    static func hasCommaParts(_ text: String) -> Bool {
        commaParts(text).count >= 2
    }

    private static let leadingPrepositions: [String] = [
        "in", "during", "at", "around", "after", "before", "on", "circa", "near", "through", "throughout", "since", "until", "toward", "towards", "by", "within", "amid"
    ]

    /// `text` with a leading "in " removed ("in Medieval Times" -> "Medieval Times").
    static func withoutLeadingIn(_ text: String) -> String {
        let lowered = text.lowercased()
        if lowered.hasPrefix("in "), text.count > 3 {
            return String(text.dropFirst(3)).trimmingCharacters(in: .whitespaces)
        }
        return text
    }

    /// The text with its first word's capital removed when it is a plain article or preposition.
    static func lowercasingFirstWord(ifIn words: [String], _ text: String) -> String {
        guard let first = text.split(separator: " ").first else { return text }
        if words.contains(first.lowercased()) {
            return first.lowercased() + text.dropFirst(first.count)
        }
        return text
    }

    /// "in 1938", "in Medieval Times", "during the war": a timeframe as a phrase that reads after a place.
    static func timeframePhrase(_ timeframe: String) -> String {
        let trimmed = timeframe.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return "" }
        if let first = trimmed.split(separator: " ").first?.lowercased(), leadingPrepositions.contains(first) {
            return lowercasingFirstWord(ifIn: leadingPrepositions, trimmed)
        }
        // "early 1900's" reads "in the early 1900's".
        if let first = trimmed.split(separator: " ").first?.lowercased(), ["early", "late", "mid", "middle"].contains(first) {
            return "in the " + lowercasingFirstWord(ifIn: ["early", "late", "mid", "middle"], trimmed)
        }
        return "in " + trimmed
    }
}

// MARK: The hero

/// The Hero box: "Name, Occupation or Further Description".
struct HeroInput: Equatable {
    /// "Elior"
    var name: String
    /// The part right after the name: "a Wandering Magician". Empty when none was given.
    var occupation: String
    /// Anything after that: "who fears the dark". Empty when none.
    var detail: String

    init(_ text: String) {
        let parts = StoryInput.commaParts(text)
        name = parts.first ?? ""
        occupation = parts.count > 1 ? parts[1] : ""
        detail = parts.count > 2 ? parts[2...].joined(separator: ", ") : ""
    }

    /// Everything after the name, as one text.
    var about: String { [occupation, detail].filter { !$0.isEmpty }.joined(separator: ", ") }

    private static let femaleWords = #"\b(woman|women|girl|lady|female|she|her|hers|actress|waitress|heroine|princess|queen|duchess|schoolgirl|businesswoman|policewoman|housewife)\b"#
    private static let maleWords = #"\b(man|men|boy|gentleman|male|he|him|his|actor|waiter|prince|king|duke|schoolboy|businessman|policeman|houseman)\b"#

    /// "man" or "woman" when the description says so outright ("a woman who runs the inn"),
    /// else nil (the name decides). Nil also when it names both.
    var statedGender: String? {
        let text = about.lowercased()
        let female = text.range(of: Self.femaleWords, options: .regularExpression) != nil
        let male = text.range(of: Self.maleWords, options: .regularExpression) != nil
        if female == male { return nil }
        return female ? "woman" : "man"
    }
}

// MARK: The setting

/// The Setting box: "Place, Timeframe". The timeframe is the text after the last comma; everything before it is the
/// place, commas included ("Naples, Florida, the year 2000").
struct SettingInput: Equatable {
    /// "The English Countryside", "Naples, Florida"
    var place: String
    /// The time, without a leading "in": "Medieval Times", "1938". Empty when no comma was typed.
    var timeframe: String
    /// Always empty now: the box no longer takes a further description (the text after the last comma is the timeframe).
    /// Kept so code that reads it keeps working.
    var detail: String

    init(_ text: String) {
        let parts = StoryInput.commaParts(text)
        if parts.count >= 2, let last = parts.last {
            place = parts.dropLast().joined(separator: ", ")
            timeframe = StoryInput.withoutLeadingIn(last)
        } else {
            place = parts.first ?? ""
            timeframe = ""
        }
        detail = ""
    }

    /// The place as it reads in the middle of a sentence ("the English Countryside").
    var placePhrase: String { StoryInput.lowercasingFirstWord(ifIn: ["the", "a", "an"], place) }

    /// "in Medieval Times", or "" when there is no timeframe.
    var timeframePhrase: String { StoryInput.timeframePhrase(timeframe) }

    /// The place and time as one phrase that follows "in": "Chicago, in 1938",
    /// "the English Countryside, in Medieval Times". The story text and the prompts use this. The comma
    /// keeps "in Chicago, in the 1930's" from reading as "in Chicago in the 1930's" (two ins in a row).
    var sentenceForm: String {
        let time = timeframePhrase
        return time.isEmpty ? placePhrase : placePhrase + ", " + time
    }

    /// The time period, for checks on what could exist then.
    var era: StoryEra { StoryEra(timeframe: timeframe) }

    /// A sentence for a model prompt that says when the story is set and that everything must
    /// fit, plus the extra description. Empty when there is nothing to say.
    var promptNote: String {
        var note = ""
        if !detail.isEmpty { note += " More about the setting: \(detail)." }
        if !timeframe.isEmpty { note += " " + era.promptRule(timeframe: timeframe) }
        return note
    }
}

// MARK: The time period

/// When a story is set, as far as it can be told from the Timeframe part: a year, a century
/// or a well-known period ("Medieval Times", "the Roaring Twenties"). Used to tell the model
/// the era and to reject a sound, sight, smell, place or job that did not exist yet.
struct StoryEra: Equatable {
    /// A year in the period, negative for BC; nil when the timeframe names no known period.
    var year: Int?
    /// True for a story set in an imagined future (nothing is rejected then).
    var isFuture: Bool

    init(timeframe: String) {
        let text = timeframe.lowercased()
        var found: Int?
        var future = false
        if text.range(of: #"\b(future|futuristic|space age|spaceship|galactic|cyberpunk|distant|post-apocalyptic|dystopian)\b"#, options: .regularExpression) != nil {
            future = true
        }
        let bc = text.range(of: #"\b(bc|bce|b\.c\.)"#, options: .regularExpression) != nil
        if let century = Self.firstInt(text, pattern: #"(\d{1,2})(?:st|nd|rd|th)\s+century"#) {
            found = bc ? -(century * 100 - 50) : (century - 1) * 100 + 50
        } else if let value = Self.firstInt(text, pattern: #"(?<!\d)(\d{3,4})(?!\d)"#) {
            found = bc ? -value : value
            if value > 2060 { future = true }
        } else {
            for (pattern, value) in Self.periods where text.range(of: pattern, options: .regularExpression) != nil {
                found = value
                break
            }
        }
        year = future ? nil : found
        isFuture = future
    }

    private static func firstInt(_ text: String, pattern: String) -> Int? {
        guard let range = text.range(of: pattern, options: .regularExpression) else { return nil }
        let digits = text[range].filter(\.isNumber)
        return Int(digits.prefix(4))
    }

    /// Well-known periods, checked in order.
    private static let periods: [(String, Int)] = [
        (#"\b(stone age|bronze age|iron age|prehistoric|caveman|cave age)\b"#, -3000),
        (#"\b(ancient|antiquity|pharaoh|bible|biblical)\b"#, -500),
        (#"\b(roman|romans|gladiator)\b"#, 100),
        (#"\b(viking|vikings|dark ages|anglo-saxon|saxon)\b"#, 900),
        (#"\b(medieval|middle ages|crusades?|feudal|camelot|arthurian|knights?)\b"#, 1200),
        (#"\b(renaissance|tudor|elizabethan|shakespeare)\b"#, 1550),
        (#"\b(pirate|pirates|golden age of piracy|colonial|revolutionary war|georgian)\b"#, 1740),
        (#"\b(regency|napoleonic|jane austen)\b"#, 1815),
        (#"\b(civil war|antebellum|gold rush|wild west|old west|frontier|pioneer|pioneers)\b"#, 1860),
        (#"\b(victorian|steampunk)\b"#, 1885),
        (#"\b(edwardian|belle epoque|titanic)\b"#, 1905),
        (#"\b(world war i|world war 1|world war one|wwi|great war)\b"#, 1916),
        (#"\b(roaring twenties|jazz age|prohibition|1920s)\b"#, 1925),
        (#"\b(great depression|dust bowl)\b"#, 1933),
        (#"\b(world war ii|world war 2|world war two|wwii|second world war)\b"#, 1942),
        (#"\b(cold war|space race)\b"#, 1962),
        (#"\b(present day|present-day|modern day|modern-day|today|nowadays|contemporary|current|modern)\b"#, 2020)
    ]

    /// Words for things that did not exist yet, by year: a tier applies when the story's year
    /// is earlier than `before`.
    private static let tiers: [(before: Int, words: String)] = [
        (2000, "smartphones?|laptops?|internet|wi-?fi|e-?mails?|websites?|online|apps?|hashtags?|selfies?|cell ?phones?|text messages?|texting|gps|bluetooth|drones?|touchscreens?|livestream\\w*|podcasts?"),
        (1990, "modern|futuristic|high-tech|state-of-the-art|cyber\\w*"),
        (1980, "computers?|microwaves?|video games?|cds?|compact discs?|satellites?"),
        (1955, "televisions?|tvs?|jet planes?|jetliners?|transistors?|supermarkets?|shopping malls?|ballpoint"),
        (1930, "radios?|record players?|jukeboxes?|loudspeakers?|talking pictures|talkies|zippers?"),
        (1910, "airplanes?|aeroplanes?|aircraft|neon|airports?|hangars?|vacuum cleaners?"),
        (1895, "automobiles?|cars?|trucks?|taxis?|taxicabs?|motorcycles?|skyscrapers?|subways?|motor ?boats?|cinemas?|movies?|movie theaters?|film projectors?|cameras?|photographs?"),
        (1880, "telephones?|phones?|electric\\w*|light ?bulbs?|gramophones?|phonographs?|typewriters?|elevators?|escalators?|generators?|dynamite|machine ?guns?|revolvers?"),
        (1830, "trains?|railways?|railroads?|locomotives?|train stations?|railway stations?|steam ?engines?|steam ?boats?|steam ?ships?|engines?|motors?|boilers?|pistons?|gas ?lamps?|gaslights?|tin cans?"),
        (1780, "factories|factory|smokestacks?|chimney stacks?"),
        (1600, "newspapers?|tobacco|cigarettes?|cigars?|pocket watch\\w*"),
        (1400, "coffee|tea|potato\\w*|tomato\\w*|chocolate|maize|pineapples?|turkeys?|pistols?|rifles?|muskets?|cannons?|printing press\\w*")
    ]

    /// The first word or phrase in `text` that did not exist in this period, or nil.
    func anachronism(in text: String) -> String? {
        guard let year, !isFuture else { return nil }
        for tier in Self.tiers where year < tier.before {
            let pattern = "\\b(" + tier.words + ")\\b"
            if let range = text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) {
                return String(text[range])
            }
        }
        // The period's own things are not "vintage" or "antique" to the people living then.
        if year > 0, year < 2000,
           let range = text.range(of: #"\b(vintage|retro)\b"#, options: [.regularExpression, .caseInsensitive]) {
            return String(text[range])
        }
        return nil
    }

    /// True for a story set before about 1500 (the ancient world, Rome, the Vikings, the Middle Ages ...). False when the
    /// timeframe names no known period, and for the future.
    var isOldWorld: Bool {
        guard let year, !isFuture else { return false }
        return year < 1500
    }

    /// The first word in a MADE-UP place name that belongs to a later town ("plaza", "promenade", "park", "station"), or nil.
    /// Only for names the model invented for an ancient or medieval setting: a real place keeps whatever name it has, so
    /// this is never asked of a real list. A market, a forum, a hill, a ford or a bridge are fine.
    func laterTownWord(in name: String) -> String? {
        guard isOldWorld else { return nil }
        let words = "plazas?|promenades?|squares?|piazzas?|stations?|terminals?|depots?|airports?|piers?|parks?|avenues?|boulevards?|parkways?|arcades?|esplanades?|boardwalks?|marinas?|waterfronts?|lakefronts?|riverfronts?|malls?|museums?|theat(?:er|re)s?|stadiums?|auditoriums?|courthouses?|conservator(?:y|ies)|observator(?:y|ies)|pavilions?|skyscrapers?|downtown|uptown"
        guard let range = name.range(of: "\\b(" + words + ")\\b", options: [.regularExpression, .caseInsensitive]) else { return nil }
        return String(name[range])
    }

    /// For a model prompt: the rule that goes with the time period (the place is stated separately).
    func promptRule(timeframe: String) -> String {
        if isFuture {
            return "Everything described may be as advanced as fits \(timeframe)."
        }
        if year != nil {
            return "Everything described must fit \(timeframe): use only things, sounds, smells and places that existed then, and nothing that was invented later."
        }
        return "Everything described must fit \(timeframe)."
    }
}
