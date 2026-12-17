import Foundation

/// The trip flavor: short lists about the trip's places that the on-device model answers once per trip, cached on
/// the phone, and that templates sprinkle into their story (`{flavor.foods1}`, `{flavor.landmarks2}` ...).
///
/// The model never writes story text. A 1B model can't keep a story coherent (Wander Story's lesson), but it is good
/// at a short list. So each kind below is one small question ("List five foods Boston is known for"), each answer is
/// checked phrase by phrase, and anything missing is topped up from the built-in `fallbacks`, so every list always has
/// at least `listSize` items and a template always reads well, with no model or no signal. The trip's own answers
/// ("what will you do there", "what will you see on the way") go to the front of their lists.
///
/// `SillyStoryFlavorStore` asks the questions and checks the answers; this file defines the questions and the fallbacks.
enum SillyStoryFlavorKind: String, CaseIterable, Codable, Hashable {
    case landmarks
    case activities
    case foods
    case animals
    case souvenirs
    case roadsideSights

    /// How many items each list keeps; templates may use `{flavor.<kind>1}` up to this number.
    static let listSize = 3

    /// The question the on-device model is asked, once per trip.
    func question(from: String, to: String) -> String {
        switch self {
        case .landmarks:
            return "List five famous, kid-friendly places to visit in \(to), such as a park, a museum or a famous building. Each one is the name of a real place, two to six words, with \"the\" in front if it needs one."
        case .activities:
            return "List five common things tourists do in \(to), such as riding a swan boat or watching a ball game. Each one is a short phrase of three to seven words that starts with a verb ending in -ing."
        case .foods:
            return "List five foods or treats that \(to) is known for, such as clam chowder or deep-dish pizza. Each one is a food, one to four words, with no brand names."
        case .animals:
            return "List five real animals or birds a visitor might see in or near \(to), such as a seagull or a squirrel. Each one is an animal with \"a\" or \"an\" in front, two to four words."
        case .souvenirs:
            return "List five souvenirs a kid might bring home from \(to), such as a snow globe or a foam finger. Each one is a single object with \"a\" or \"an\" in front, two to five words."
        case .roadsideSights:
            return "List five things a family might see out the car window driving from \(from) to \(to), such as a big bridge, a water tower or a cow pasture. Each one is a single thing with \"a\" or \"an\" in front, two to six words."
        }
    }

    /// Built-in answers that fit any trip, used when the model has none or its answers fail the check.
    var fallbacks: [String] {
        switch self {
        case .landmarks:
            return ["the biggest ball of twine in the world", "the town's famous fountain", "the tallest water slide in the state", "the old lighthouse", "the town museum"]
        case .activities:
            return ["riding the carousel", "feeding the ducks", "watching the fireworks", "climbing to the top of the tower", "eating ice cream on a bench"]
        case .foods:
            return ["curly fries", "a giant pretzel", "blueberry pancakes", "corn on the cob", "a triple-scoop sundae"]
        case .animals:
            return ["a nosy seagull", "a squirrel with big cheeks", "a very serious goose", "a sleepy cow", "a raccoon"]
        case .souvenirs:
            return ["a snow globe", "a foam finger", "a keychain shaped like a hot dog", "a pirate hat", "a postcard with a moose on it"]
        case .roadsideSights:
            return ["a giant water tower", "a field full of cows", "a billboard for the world's best pie", "a long bridge", "a gas station with a giant donut on the roof"]
        }
    }

    /// What a player-friendly name for the list is, for the format doc and logs.
    var label: String {
        switch self {
        case .landmarks: return "Landmarks"
        case .activities: return "Things to do there"
        case .foods: return "Local foods"
        case .animals: return "Local animals"
        case .souvenirs: return "Souvenirs"
        case .roadsideSights: return "Things out the window"
        }
    }

    /// The trip's own answers that go to the front of this list, when the family gave any.
    func tripItems(_ trip: Trip?) -> [String] {
        guard let trip else { return [] }
        switch self {
        case .activities: return trip.activities
        case .roadsideSights: return trip.sights
        default: return []
        }
    }
}

/// One trip's flavor lists, as the model answered them (`SillyStoryFlavorStore`, saved per trip). Every list is used
/// as the trip's own answers, then the model's, then the fallbacks, so an empty flavor still reads well.
struct SillyStoryFlavor: Codable, Equatable {
    var lists: [SillyStoryFlavorKind: [String]] = [:]
    /// What the model was asked and answered for each list, and what the checks kept or threw out and why. Goes into
    /// the Markup Mode export.
    var modelLog: [String] = []
    /// The trip's From and To when the questions were asked; a trip whose places changed is asked again.
    var placesKey: String = ""
    var askedAt: Date?

    /// Bumped whenever the questions or `SillyStoryFlavorCheck` change, so lists saved under the old rules are asked again.
    static let checksVersion = 2

    static func placesKey(for trip: Trip) -> String {
        "v\(checksVersion)|" + trip.from.trimmedText.lowercased() + "|" + trip.to.trimmedText.lowercased()
    }

    /// Where a list item came from, for Markup Mode.
    enum Source: String { case trip, model, fallback }

    /// The list for `kind`, always at least `listSize` items: the trip's answers that read well in a story, then the
    /// model's, then the trip's other answers, then fallbacks.
    func items(_ kind: SillyStoryFlavorKind, trip: Trip?) -> [String] {
        sourcedItems(kind, trip: trip).map(\.text)
    }

    /// The same list, with where each item came from.
    func sourcedItems(_ kind: SillyStoryFlavorKind, trip: Trip?) -> [(text: String, source: Source)] {
        var seen: Set<String> = []
        let place = trip?.to ?? ""
        let tripItems = kind.tripItems(trip).map(\.trimmedText)
        let readsWell = tripItems.filter { SillyStoryFlavorCheck.problem(with: $0, kind: kind, place: place) == nil }
        let others = tripItems.filter { !readsWell.contains($0) }
        let all = readsWell.map { ($0, Source.trip) }
            + (lists[kind] ?? []).map { ($0, Source.model) }
            + others.map { ($0, Source.trip) }
            + kind.fallbacks.map { ($0, Source.fallback) }
        return all.filter { !$0.0.isEmpty && seen.insert($0.0.lowercased()).inserted }.map { (text: $0.0, source: $0.1) }
    }
}
