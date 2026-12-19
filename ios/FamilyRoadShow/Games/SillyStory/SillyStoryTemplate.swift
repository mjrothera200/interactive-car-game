import Foundation

/// One Silly Story template, read from a JSON file in the app bundle
/// (`Resources/SillyStoryTemplates/<category>/<id>.json`). The format is described in
/// `other/silly-story-template-format-v1.md`; `SillyStoryTemplateLibrary.problems(in:)` checks a template against it.
///
/// Rule 1: the template owns the story. `story` is the whole story, written by a person, so it is always coherent and
/// always lands. Nothing writes story text at play time. What changes from game to game:
///   cast      four characters; the players fill them youngest-first, a stand-in plays any part left over
///   words     the players' silly words, collected by the host before the story is read
///   flavor    short lists about this trip's places, from the on-device model once per trip (`SillyStoryFlavor`)
///   choices   alternatives the template's writer gave for some spots, one picked at random each game
///
/// Placeholders in `story`:
///   {cast.<key>}        a character's name: a player's, or the part's `fallback`
///   {word.<key>}        a player's word
///   {flavor.<kind>N}    item N (1 to 3) of a trip flavor list, such as {flavor.foods1}
///   {pick.<key>}        one of the template's `choices`
///   {setup.<key>}       the trip itself: tripName, from, to, car (or ride), and words that fit the kind of trip:
///                       went ("drove", "rode the bus", "hiked"), spot ("in the back seat", "on the trail"),
///                       everyone ("the whole car", "everyone on the trail"), stop ("the next rest stop", "the next
///                       trail marker"). {setup.…} also works in a word's asks.
/// `{a:…}` in front of any of these adds "a" or "an" to match the word (`{a:word.animal}` gives "an owl").
struct SillyStoryTemplate: Codable, Identifiable, Equatable {
    /// Bumped only when the file format changes in a way older code can't read.
    static let currentFormatVersion = 1
    /// Every template has exactly this many characters; a game has 1 to this many players.
    static let castSize = 4

    var formatVersion: Int
    /// Unique and stable; saved with each played game so the same template isn't drawn twice on one trip.
    var id: String
    var title: String
    var category: SillyStoryCategory
    /// The youngest player age this template suits (it still asks a 4-year-old in plain words).
    var minAge: Int
    var maxAge: Int?
    /// Setup the template can't do without, for example "currentStop" for Postcard Home. Empty for most.
    var needs: [String]
    /// Exactly four characters. Players are cast in order of `pick`; a part no player fills uses `fallback`.
    var cast: [CastMember]
    var wordSlots: [WordSlot]
    /// Alternatives for spots in the story, by key; one is picked at random each game (`{pick.<key>}`).
    var choices: [String: [String]]
    /// The story, one string per paragraph, with placeholders.
    var story: [String]
    /// Optional: this template's own trip flavor questions, by kind of trip, then by list, for a list it wants asked
    /// differently ("List five things a detective might find in {to}"). Anything not given uses the shared questions
    /// (`Resources/SillyStoryFlavorQuestions.json`, then the built-in road trip ones). See `SillyStoryFlavorQuestions`.
    var flavorQuestions: SillyStoryFlavorQuestionSet?

    struct CastMember: Codable, Equatable {
        var key: String
        /// What this character does in the story, for the model ("the detective who cracks the case").
        var part: String
        /// Which player gets the part first: "youngest", "oldest" or "any". Parts are filled in cast order.
        var pick: String
        /// Who plays the part when there aren't enough players ("Captain Crumbs, the car's stuffed bear").
        var fallback: String
        /// Optional: what the story calls the stand-in after it has been named once ("the raccoon"), so a long stand-in
        /// isn't repeated in full. Players are always called by name.
        var fallbackShort: String?
    }

    struct WordSlot: Codable, Equatable {
        var key: String
        /// The word type, for grammar fixes later: noun, plural noun, adjective, verb, verb-ing, adverb, place. Never a made-up word: speech recognition can't hear one.
        var type: String
        /// Asked even in a short (6-word) game. A slot that isn't core is skipped in a short game and its `example` is used.
        var core: Bool
        var example: String
        /// Optional: more examples, read out by the Audio Mode host and shown in the text field's hint
        /// ("e.g. llama, owl, penguin"). `example` stays the one the host picks for a player.
        var examples: [String]?
        var asks: Asks

        /// `example` first, then the extra ones, no repeats.
        var allExamples: [String] {
            var seen: Set<String> = []
            return ([example] + (examples ?? [])).filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
        }
    }

    /// The host's ask, by age band. Missing bands borrow from the nearest one.
    struct Asks: Codable, Equatable {
        var young: String?
        var middle: String?
        var older: String?
    }

    // MARK: - Age bands

    /// The three ask sizes: 4 to 6, 7 to 9, and 10 and up (grown-ups too).
    enum AgeBand { case young, middle, older }

    static func band(forAge age: Int?) -> AgeBand {
        guard let age else { return .older }
        switch age {
        case ..<7: return .young
        case 7...9: return .middle
        default: return .older
        }
    }

    /// The core slots (asked in a short game) or all of them (a long game), in template order.
    func slots(short: Bool) -> [WordSlot] { short ? wordSlots.filter(\.core) : wordSlots }

    /// Who plays each part: players fill the parts in cast order, each taking the youngest, oldest or any player still
    /// free; parts left over get nil (the part's `fallback` plays them). Never more players than `castSize`.
    func casting(_ players: [Player]) -> [String: Player?] {
        var free = Array(players.prefix(Self.castSize))
        var result: [String: Player?] = [:]
        // Grown-ups (no age) count as older than any kid.
        func age(_ p: Player) -> Int { p.age ?? 100 }
        for member in cast {
            guard !free.isEmpty else { result[member.key] = .some(nil); continue }
            let index: Int
            switch member.pick {
            case "youngest": index = free.indices.min { age(free[$0]) < age(free[$1]) }!
            case "oldest": index = free.indices.max { age(free[$0]) < age(free[$1]) }!
            default: index = free.indices.randomElement()!
            }
            result[member.key] = free.remove(at: index)
        }
        return result
    }
}

extension SillyStoryTemplate.Asks {
    /// The ask for a player of this band, borrowing from the nearest band when one is missing.
    func text(for band: SillyStoryTemplate.AgeBand) -> String {
        switch band {
        case .young: return young ?? middle ?? older ?? ""
        case .middle: return middle ?? older ?? young ?? ""
        case .older: return older ?? middle ?? young ?? ""
        }
    }
}

/// A placeholder found in template text, such as `{a:word.animal}`.
struct SillyStoryPlaceholder: Equatable, Hashable {
    enum Kind: String { case word, cast, flavor, pick, setup }
    var kind: Kind
    var key: String
    /// True for `{a:…}`: put "a" or "an" in front.
    var withArticle: Bool

    /// The keys `{setup.…}` may use.
    /// The trip-type words (ride, went, spot, everyone, stop) change with the kind of trip (`TripKind`), so one story
    /// reads right on a road trip, a commute, a workout or a hike.
    static let setupKeys: Set<String> = ["tripName", "from", "to", "car", "ride", "went", "spot", "everyone", "stop"]

    /// For `{flavor.foods2}`: the list and the item number (1-based); nil when the key isn't a valid flavor key.
    static func flavorKey(_ key: String) -> (kind: SillyStoryFlavorKind, index: Int)? {
        guard let last = key.last, let index = Int(String(last)),
              let kind = SillyStoryFlavorKind(rawValue: String(key.dropLast())),
              (1...SillyStoryFlavorKind.listSize).contains(index) else { return nil }
        return (kind, index)
    }

    /// Every placeholder in `text`, plus anything in braces that isn't a valid placeholder (for the template check).
    static func scan(_ text: String) -> (placeholders: [SillyStoryPlaceholder], invalid: [String]) {
        var found: [SillyStoryPlaceholder] = []
        var invalid: [String] = []
        var rest = Substring(text)
        while let open = rest.firstIndex(of: "{") {
            guard let close = rest[open...].firstIndex(of: "}") else { invalid.append(String(rest[open...])); break }
            var body = Substring(rest[rest.index(after: open)..<close])
            let article = body.hasPrefix("a:")
            if article { body = body.dropFirst(2) }
            let parts = body.split(separator: ".", maxSplits: 1).map(String.init)
            if parts.count == 2, let kind = Kind(rawValue: parts[0]), !parts[1].isEmpty {
                found.append(SillyStoryPlaceholder(kind: kind, key: parts[1], withArticle: article))
            } else {
                invalid.append("{" + String(rest[rest.index(after: open)..<close]) + "}")
            }
            rest = rest[rest.index(after: close)...]
        }
        return (found, invalid)
    }
}
