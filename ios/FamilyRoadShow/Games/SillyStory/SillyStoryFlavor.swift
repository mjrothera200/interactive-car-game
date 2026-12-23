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
/// The questions depend on the kind of trip: a road trip asks about the destination, a commute about town, school and
/// work, a workout about the park, a hike about the trail. The road trip questions and fallbacks are built in below;
/// the other kinds come from `Resources/SillyStoryFlavorQuestions.json`, and a template can swap in its own question
/// for any list and kind of trip (`SillyStoryTemplate.flavorQuestions`). See `SillyStoryFlavorQuestions`.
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

    /// The road trip sentence start the model finishes (see `SillyStoryFlavorQuestion.lead`).
    var roadTripLead: String {
        switch self {
        case .landmarks: return "The most famous places families visit in {to} are"
        case .activities: return "When families visit {to}, their favorite things to do are"
        case .foods: return "The foods {to} is best known for are"
        case .animals: return "Animals a visitor might see in or near {to} are"
        case .souvenirs: return "Kids love to bring home souvenirs from {to}, like"
        case .roadsideSights: return "On the way from {from} to {to}, out the window you might see"
        }
    }

    /// The road trip question, the built-in default for every kind of trip (`SillyStoryFlavorQuestions` picks the one
    /// that fits the trip and template).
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

    /// Built-in road trip answers, used when the model has none or its answers fail the check (and to top up a
    /// question's own fallbacks that are too few).
    var fallbacks: [String] {
        switch self {
        case .landmarks:
            return ["the biggest ball of twine in the world", "the town's famous fountain", "the tallest water slide in the state", "the old lighthouse", "the town museum"]
        case .activities:
            return ["riding the carousel", "feeding the ducks", "watching the fireworks", "climbing to the top of the tower", "eating ice cream on a bench"]
        case .foods:
            return ["curly fries", "giant pretzels", "blueberry pancakes", "corn on the cob", "ice cream sundaes"]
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

/// One flavor question with its own fallbacks. `{from}` and `{to}` in the question are filled with the trip's places.
struct SillyStoryFlavorQuestion: Codable, Equatable {
    var question: String
    var fallbacks: [String]
    /// The start of a sentence the model finishes with its list (prefill), such as "On a run through the park I pass
    /// the duck pond,". Finishing a sentence keeps a small model writing short items that fit a story, instead of
    /// whole sentences. Any examples in it are ours and aren't kept. `{from}` and `{to}` are filled like the question.
    var lead: String?

    /// The question as the model is asked it.
    func filled(from: String, to: String) -> String {
        question.replacingOccurrences(of: "{from}", with: from).replacingOccurrences(of: "{to}", with: to)
    }
}

/// Flavor questions by kind of trip (`TripKind.rawValue`), then by list (`SillyStoryFlavorKind.rawValue`). The shape of
/// `Resources/SillyStoryFlavorQuestions.json` and of a template's `flavorQuestions`.
typealias SillyStoryFlavorQuestionSet = [String: [String: SillyStoryFlavorQuestion]]

/// Which question each list asks for a trip and template: the template's own question for this kind of trip, then the
/// shared one for this kind of trip (`Resources/SillyStoryFlavorQuestions.json`), then the built-in road trip one.
enum SillyStoryFlavorQuestions {
    static let fileName = "SillyStoryFlavorQuestions"

    /// The shared questions from the app bundle. A broken or missing file leaves every trip on the road trip questions.
    static let shared: SillyStoryFlavorQuestionSet = load(Bundle.main.url(forResource: fileName, withExtension: "json"))

    /// Reads a question file; top-level entries that aren't a kind of trip (the "about" note) are skipped.
    static func load(_ url: URL?) -> SillyStoryFlavorQuestionSet {
        guard let url, let data = try? Data(contentsOf: url) else { return [:] }
        return decode(data)
    }

    static func decode(_ data: Data) -> SillyStoryFlavorQuestionSet {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [:] }
        let kinds = object.filter { TripKind(rawValue: $0.key) != nil && $0.value is [String: Any] }
        guard let trimmed = try? JSONSerialization.data(withJSONObject: kinds),
              let set = try? JSONDecoder().decode(SillyStoryFlavorQuestionSet.self, from: trimmed) else { return [:] }
        return set
    }

    static func builtIn(_ kind: SillyStoryFlavorKind) -> SillyStoryFlavorQuestion {
        SillyStoryFlavorQuestion(question: kind.question(from: "{from}", to: "{to}"), fallbacks: kind.fallbacks,
                                 lead: kind.roadTripLead)
    }

    /// The sentence start the model finishes for this list (see `SillyStoryFlavorQuestion.lead`), filled in. Nil when
    /// there is none, or it needs a place the trip left empty; the list is then asked with a plain "1." start.
    static func lead(_ kind: SillyStoryFlavorKind, for trip: Trip, template: SillyStoryTemplate?) -> String? {
        guard let lead = entry(kind, tripKind: trip.kind, template: template).lead?.trimmedText, !lead.isEmpty else { return nil }
        let from = LocalLLMGuard.cleanedInput(trip.from, maxLength: Trip.maxPlaceLength)
        let to = LocalLLMGuard.cleanedInput(trip.to, maxLength: Trip.maxPlaceLength)
        if (lead.contains("{from}") && from.isEmpty) || (lead.contains("{to}") && to.isEmpty) { return nil }
        return lead.replacingOccurrences(of: "{from}", with: from).replacingOccurrences(of: "{to}", with: to)
    }

    static func entry(_ kind: SillyStoryFlavorKind, tripKind: TripKind, template: SillyStoryTemplate?,
                      shared: SillyStoryFlavorQuestionSet = shared) -> SillyStoryFlavorQuestion {
        template?.flavorQuestions?[tripKind.rawValue]?[kind.rawValue]
            ?? shared[tripKind.rawValue]?[kind.rawValue]
            ?? builtIn(kind)
    }

    /// Every list's question for this trip and template, filled in, as the model is asked them. A question that needs
    /// a place the trip left empty (a workout with no To) isn't asked; its list uses the fallbacks.
    static func questions(for trip: Trip, template: SillyStoryTemplate?) -> [(kind: SillyStoryFlavorKind, question: String)] {
        let from = LocalLLMGuard.cleanedInput(trip.from, maxLength: Trip.maxPlaceLength)
        let to = LocalLLMGuard.cleanedInput(trip.to, maxLength: Trip.maxPlaceLength)
        return SillyStoryFlavorKind.allCases.compactMap { kind in
            let entry = entry(kind, tripKind: trip.kind, template: template)
            if (entry.question.contains("{from}") && from.isEmpty) || (entry.question.contains("{to}") && to.isEmpty) { return nil }
            return (kind, entry.filled(from: from, to: to))
        }
    }
}

/// One trip's flavor answers, as the model gave them (`SillyStoryFlavorStore`, saved per trip). Answers are kept by
/// the question asked, so a template with its own question gets its own list, and a list shared by templates is asked
/// only once. Every list is used as the trip's own answers, then the model's, then the fallbacks, so an empty flavor
/// still reads well.
struct SillyStoryFlavor: Codable, Equatable {
    /// The phrases the model gave that passed the checks, by the exact question asked.
    var answers: [String: [String]] = [:]
    /// What the model was asked and answered for each list, and what the checks kept or threw out and why. Goes into
    /// the Markup Mode export.
    var modelLog: [String] = []
    /// The trip's kind, From and To when the questions were asked; a trip whose places or kind changed is asked again.
    var placesKey: String = ""
    var askedAt: Date?

    /// Bumped whenever the questions or `SillyStoryFlavorCheck` change, so lists saved under the old rules are asked again.
    static let checksVersion = 7

    static func placesKey(for trip: Trip) -> String {
        "v\(checksVersion)|\(trip.kind.rawValue)|" + trip.from.trimmedText.lowercased() + "|" + trip.to.trimmedText.lowercased()
    }

    /// The questions for this trip and template that haven't been asked yet.
    func unasked(for trip: Trip, template: SillyStoryTemplate?) -> [(kind: SillyStoryFlavorKind, question: String)] {
        SillyStoryFlavorQuestions.questions(for: trip, template: template).filter { answers[$0.question] == nil }
    }

    /// Where a list item came from, for Markup Mode.
    enum Source: String { case trip, model, fallback }

    /// The list for `kind`, always at least `listSize` items: the trip's answers that read well in a story, then the
    /// model's, then the trip's other answers, then fallbacks.
    func items(_ kind: SillyStoryFlavorKind, trip: Trip?, template: SillyStoryTemplate? = nil) -> [String] {
        sourcedItems(kind, trip: trip, template: template).map(\.text)
    }

    /// The same list, with where each item came from.
    func sourcedItems(_ kind: SillyStoryFlavorKind, trip: Trip?, template: SillyStoryTemplate? = nil) -> [(text: String, source: Source)] {
        var seen: Set<String> = []
        let place = trip?.to ?? ""
        let tripItems = kind.tripItems(trip).map(\.trimmedText)
        let readsWell = tripItems.filter { SillyStoryFlavorCheck.problem(with: $0, kind: kind, place: place) == nil }
        let others = tripItems.filter { !readsWell.contains($0) }
        let entry = SillyStoryFlavorQuestions.entry(kind, tripKind: trip?.kind ?? .roadTrip, template: template)
        let modelItems = trip.flatMap { trip in
            SillyStoryFlavorQuestions.questions(for: trip, template: template).first { $0.kind == kind }.flatMap { answers[$0.question] }
        } ?? []
        let all = readsWell.map { ($0, Source.trip) }
            + modelItems.map { ($0, Source.model) }
            + others.map { ($0, Source.trip) }
            + entry.fallbacks.map { ($0, Source.fallback) }
            + kind.fallbacks.map { ($0, Source.fallback) }
        return all.filter { !$0.0.isEmpty && seen.insert($0.0.lowercased()).inserted }.map { (text: $0.0, source: $0.1) }
    }
}
