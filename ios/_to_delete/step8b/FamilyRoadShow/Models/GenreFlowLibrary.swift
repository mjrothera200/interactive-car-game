import Foundation

// The story flows for every genre except Mystery (which has its own, in MysteryFlows.swift): what each flow is, the six
// phases it moves through, what each phase must accomplish, and which sub-genres it fits. The flows themselves are written
// in GenreFlowsA...D.swift; this file holds the shared types and the lookups. See `other/genre-flows-design-v1.md`, which is
// the home of the thinking; edit the text in the GenreFlows files to tune it.
//
// A genre flow is a `StoryFlowKind` like any other (so the picker, the phase ranges, the per-part phase note, the chapter
// breaks and the "stay the course" suggestion all work as they do for the Mystery flows). Each phase carries `guidance` (one
// imperative line, shown to the reader and recast as "whose purpose is to ..." in the suggestions request), `instruction`
// (what the model must accomplish, sent only for the part being written) and an optional `longNote` (added for a Long Story).
//
// Every flow has six phases, so a Short Story (12 parts) gives each phase two parts and a Long Story (24 parts) four.
// A phase's name doubles as the suggested chapter name.
//
// Used only while `AppConfig.genreFlowsEnabled` is true, and only for a Short or Long Story. A story saved with one of
// these flows still decodes if the switch is later turned off.

struct GenreFlowDefinition {
    let kind: StoryFlowKind
    let category: StoryGenreCategory
    /// Shown in the setup picker and in the New Chapter sheet.
    let name: String
    /// One or two sentences shown under the name in the setup picker.
    let summary: String
    /// Told to the model once, in the system prompt: what this kind of story is and what it promises the reader.
    let description: String
    /// When not empty, the flow is offered only to these sub-genres (and to a story with no sub-genre).
    var onlyFor: [String] = []
    /// Sub-genres the flow is not offered to.
    var notFor: [String] = []
    /// Sub-genres this flow is the recommended one for: it is listed first for them.
    var bestFor: [String] = []
    let phases: [StoryFlowPhase]

    func fits(subgenre: String?) -> Bool {
        guard let subgenre else { return true }
        if notFor.contains(subgenre) { return false }
        return onlyFor.isEmpty || onlyFor.contains(subgenre)
    }
}

enum GenreFlowLibrary {
    /// Every genre flow, grouped by genre in the order the genres are listed in the app.
    static let all: [GenreFlowDefinition] = {
        let groups: [[GenreFlowDefinition]] = [
            fantasyFlows, scienceFictionFlows, thrillerFlows, horrorFlows,
            romanceFlows, crimeFlows, historicalFlows, adventureFlows,
            literaryFlows, dramaFlows, comedyFlows, westernFlows,
            warFlows, youngAdultFlows, childrensFlows
        ]
        return groups.flatMap { $0 }
    }()

    private static let byKind: [StoryFlowKind: GenreFlowDefinition] = {
        var table: [StoryFlowKind: GenreFlowDefinition] = [:]
        for definition in all { table[definition.kind] = definition }
        return table
    }()

    static func definition(for kind: StoryFlowKind) -> GenreFlowDefinition? { byKind[kind] }

    /// The fewest flows a reader is offered for any genre and sub-genre.
    static let minimumChoices = 3

    /// The flows offered for a primary genre, with the ones made for its sub-genre first (so the first one is the
    /// recommended one). Empty for Mystery (which has its own) and for a genre with no flows.
    static func flows(for genre: StoryGenreSelection?) -> [StoryFlowKind] {
        guard let genre, genre.category != .mystery else { return [] }
        let ofGenre = all.filter { $0.category == genre.category }
        var fitting = ofGenre.filter { $0.fits(subgenre: genre.subgenre) }
        // Always offer at least `minimumChoices` flows: if the fit lists would leave fewer, add the genre's other flows back
        // in the order they are written, so a future edit to the lists can never leave a reader with two or one.
        if fitting.count < minimumChoices {
            for definition in ofGenre where !fitting.contains(where: { $0.kind == definition.kind }) {
                fitting.append(definition)
                if fitting.count >= minimumChoices { break }
            }
        }
        guard let subgenre = genre.subgenre else { return fitting.map(\.kind) }
        let specific = fitting.filter { $0.bestFor.contains(subgenre) }
        let general = fitting.filter { !$0.bestFor.contains(subgenre) }
        return (specific + general).map(\.kind)
    }

    /// The recommended flow: the first one offered.
    static func defaultFlow(for genre: StoryGenreSelection?) -> StoryFlowKind? { flows(for: genre).first }

    /// For a story that arrives without one of these flows (Surprise Me, or a story set up before the flows existed).
    static func randomFlow(for genre: StoryGenreSelection?) -> StoryFlowKind? { flows(for: genre).randomElement() }

    /// Builds one phase. Short on purpose: the flows are long lists of these.
    static func p(_ name: String, _ guidance: String, _ instruction: String, long: String = "") -> StoryFlowPhase {
        StoryFlowPhase(name: name, guidance: guidance, instruction: instruction, longNote: long)
    }
}

extension StoryFlowKind {
    /// True for the Mystery flows and for the flows of every other genre.
    var isGenreFlow: Bool { isMysteryFlow || GenreFlowLibrary.definition(for: self) != nil }
}
