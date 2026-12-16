import Foundation

/// One beat of a `StoryFlowKind` — a short label shown to the reader
/// (`AddInputSheet`'s "current phase" display) plus a one-line steer for
/// the model (`OpenAIResponsesStoryTextGenerationService
/// .suggestionsGuidance(for:)`), since several phase names mean something
/// slightly different from one flow to the next — "Crisis" isn't quite
/// the same beat in Rising Tension as it is in Hero's Journey — so each
/// flow spells its own guidance out rather than sharing one generic
/// definition per name.
struct StoryFlowPhase: Equatable, Hashable {
    var name: String
    var guidance: String
    /// What the model must accomplish in this phase. Only the Mystery flows (`MysteryFlows.swift`) and the genre flows
    /// (`GenreFlowLibrary.swift`) fill it in; empty for every other flow, which is paced by `guidance` alone.
    var instruction: String = ""
    /// Extra text added to `instruction` for a Long Story, whose phases have room for more. Mystery and genre flows only.
    var longNote: String = ""
}

/// The narrative shape a Short Story or Novelette's fragments are paced
/// against — chosen on `OpenAIStorySetupFlow`'s "Premise and Flow" step
/// (`StoryRichSetupDetails.storyFlow`, defaulting to `.risingTension`) and
/// fixed for that story's whole life, same as every other premise choice
/// there. Never offered for Microfiction: its 5-fragment cap
/// (`AppConfig.freeTierFragmentCap`) is shorter than several of these
/// flows' own phase counts (Hero's Journey alone has 7), so `StorySetupView`
/// — Microfiction's own, unrelated setup screen — never touches this type
/// at all; see `StoryRichSetupDetails.storyFlow`'s own doc comment.
///
/// Each flow spreads its `phases` across a story's fragments so every
/// fragment falls in exactly one phase — see `phase(forFragmentNumber
/// :fragmentCap:)` below for exactly how, including the one exception
/// (`episodicCyclical`, which repeats its phases rather than spreading
/// them once).
enum StoryFlowKind: String, Codable, CaseIterable, Identifiable, Equatable, Hashable {
    case risingTension
    case herosJourney
    case threeAct
    case fiveActDramaticArc
    case mysteryDiscovery
    case characterTransformation
    case escalation
    case episodicCyclical
    // The Mystery flows (see MysteryFlows.swift). Offered only for a Mystery primary genre, and only while
    // `AppConfig.mysteryFlowsEnabled` is true; a story saved with one still decodes if the switch is later turned off.
    case whodunit
    case closedCircle
    case coldCase
    case falselyAccused
    case invertedMystery
    // The genre flows (see GenreFlowLibrary.swift): three or four for each genre other than Mystery. Offered only for that genre,
    // and only while `AppConfig.genreFlowsEnabled` is true; a story saved with one still decodes if the switch is later turned off.
    case fantasyQuest, fantasyAwakening, fantasyRealmInPeril, fantasyWonderTale
    case sciFiAnomaly, sciFiCrisisAboard, sciFiInventionsPrice, sciFiFirstEncounter, sciFiOutOfTheAshes
    case thrillerChase, thrillerConspiracy, thrillerCountdown, thrillerClosingIn
    case horrorHaunting, horrorSiege, horrorDescent, horrorCursedObject
    case romanceSlowBurn, romanceEnemiesToLovers, romanceSecondChance, romanceCrossedWires
    case crimeHeist, crimeRiseAndFall, crimeDoubleCross, crimeTheCase
    case historyCaughtInHistory, historyLifeInItsTime, historySecretMission, historyMysteryOfThePast
    case adventureExpedition, adventureTreasureRace, adventureAgainstTheWild, adventureGreatEscape
    case literaryReckoning, literaryTurningPoint, literaryGathering, literaryUnexpectedFriend
    case dramaConflict, dramaSecret, dramaHardChoice, dramaComeback
    case comedyErrors, comedyFishOutOfWater, comedyGrandScheme, comedyOddCouple
    case westernStranger, westernLongRide, westernMakingAStand, westernTheBadge
    case warMission, warSoldiersWar, warBehindTheLines, warLongWayBack
    case youngAdultFindingPlace, youngAdultLineCrossed, youngAdultFirstLove, youngAdultSpeakingUp
    case childrensLittleQuest, childrensBigMixUp, childrensBraveHero, childrensGentleMystery

    var id: String { rawValue }

    /// The flows offered in the "Premise and Flow" picker: five that differ in what drives the story (rising pressure,
    /// departure and return, a question being answered, an inner change, a repeating cycle). The other three cases stay
    /// in the enum so a story saved with one of them still decodes and is paced as before; they are just not offered
    /// for new stories (Three-Act and Five-Act are close to Rising Tension, and Escalation is its cousin).
    static let pickerCases: [StoryFlowKind] = [.risingTension, .herosJourney, .mysteryDiscovery, .characterTransformation, .episodicCyclical]

    /// Shown in the "Premise and Flow" picker and in `AddInputSheet`'s
    /// current-phase display.
    var displayName: String {
        switch self {
        case .risingTension: return "Rising Tension"
        case .herosJourney: return "Hero's Journey"
        case .threeAct: return "Three-Act"
        case .fiveActDramaticArc: return "Five-Act / Dramatic Arc"
        case .mysteryDiscovery: return "Mystery / Discovery"
        case .characterTransformation: return "Character Transformation"
        case .escalation: return "Escalation"
        case .episodicCyclical: return "Episodic / Cyclical"
        default: return isMysteryFlow ? mysteryDisplayName : (GenreFlowLibrary.definition(for: self)?.name ?? rawValue)
        }
    }

    /// Matt's own one-line pitch for each flow — shown under its name in
    /// the picker, exactly as he described them.
    var summary: String {
        switch self {
        case .risingTension:
            return "The story progressively increases pressure. Probably the most universal pattern."
        case .herosJourney:
            return "Can be expanded into many smaller parts."
        case .threeAct:
            return "Extremely flexible. Each act can contain dozens of parts."
        case .fiveActDramaticArc:
            return "Provides a more granular dramatic progression."
        case .mysteryDiscovery:
            return "Particularly useful because every part can reveal or obscure information."
        case .characterTransformation:
            return "The external events serve the protagonist's internal evolution."
        case .escalation:
            return "Can theoretically continue indefinitely, making it useful for long-running stories."
        case .episodicCyclical:
            return "Especially suitable for very long-running stories, since the cycle can repeat while the larger story evolves."
        default:
            return isMysteryFlow ? mysterySummary : (GenreFlowLibrary.definition(for: self)?.summary ?? "")
        }
    }

    /// This flow's beats, in order. See `StoryFlowPhase`'s doc comment for
    /// why each carries its own `guidance` rather than sharing one
    /// dictionary keyed by name.
    var phases: [StoryFlowPhase] {
        switch self {
        case .risingTension:
            return [
                StoryFlowPhase(name: "Setup", guidance: "Establish the hero, setting, and the ordinary situation before anything disrupts it."),
                StoryFlowPhase(name: "Complication", guidance: "Introduce the problem or obstacle that starts pulling the hero off their ordinary path."),
                StoryFlowPhase(name: "Escalation", guidance: "Raise the difficulty — the problem gets harder to ignore or resolve than it first seemed."),
                StoryFlowPhase(name: "Crisis", guidance: "Bring matters to a head — the hero faces the sharpest version of the problem yet, with a real cost to getting it wrong."),
                StoryFlowPhase(name: "Climax", guidance: "Write the decisive confrontation or turning point the whole story has been building toward."),
                StoryFlowPhase(name: "Resolution", guidance: "Show the aftermath and what's actually changed for the hero and their world.")
            ]
        case .herosJourney:
            return [
                StoryFlowPhase(name: "Ordinary World", guidance: "Ground the hero in their normal life, before anything calls them away from it."),
                StoryFlowPhase(name: "Call", guidance: "Present the invitation, disruption, or discovery that sets the adventure in motion."),
                StoryFlowPhase(name: "Threshold", guidance: "Have the hero commit and cross over — there's no easy way back to the ordinary world now."),
                StoryFlowPhase(name: "Trials", guidance: "Test the hero with escalating challenges, allies, and enemies in this unfamiliar territory."),
                StoryFlowPhase(name: "Crisis", guidance: "Write the hero's greatest ordeal yet — the moment success looks least certain."),
                StoryFlowPhase(name: "Transformation", guidance: "Show the hero changing because of what they've been through — internally, not just in circumstance."),
                StoryFlowPhase(name: "Return", guidance: "Bring the hero back changed, and show what that change means for the world they left.")
            ]
        case .threeAct:
            return [
                StoryFlowPhase(name: "Setup", guidance: "Establish the hero, the world, and the situation as it stands before the story's real conflict begins."),
                StoryFlowPhase(name: "Confrontation", guidance: "Have the hero directly grapple with the central conflict, its complications, and its setbacks."),
                StoryFlowPhase(name: "Resolution", guidance: "Resolve the central conflict and show what's changed as a result.")
            ]
        case .fiveActDramaticArc:
            return [
                StoryFlowPhase(name: "Exposition", guidance: "Introduce the hero, setting, and the situation the story begins from."),
                StoryFlowPhase(name: "Rising Action", guidance: "Build complications and tension that pull the hero deeper into the conflict."),
                StoryFlowPhase(name: "Climax", guidance: "Write the turning point — the moment of highest tension where the story's direction is decided."),
                StoryFlowPhase(name: "Falling Action", guidance: "Show the direct consequences of the climax playing out."),
                StoryFlowPhase(name: "Resolution", guidance: "Settle the story's remaining threads and show its new normal.")
            ]
        case .mysteryDiscovery:
            return [
                StoryFlowPhase(name: "Question", guidance: "Pose the central mystery or unknown the hero needs to resolve."),
                StoryFlowPhase(name: "Investigation", guidance: "Have the hero actively pursue answers — asking, searching, testing theories."),
                StoryFlowPhase(name: "Clues", guidance: "Surface a concrete piece of evidence or information that reshapes what the hero (and reader) believes."),
                StoryFlowPhase(name: "Complications", guidance: "Let a clue or discovery raise new problems, false leads, or doubts rather than simply resolving things."),
                StoryFlowPhase(name: "Revelation", guidance: "Bring the truth (or a major piece of it) to light, recontextualizing what came before."),
                StoryFlowPhase(name: "Consequences", guidance: "Show what the hero, and their world, does with the truth now that it's out.")
            ]
        case .characterTransformation:
            return [
                StoryFlowPhase(name: "Starting State", guidance: "Establish who the hero is and how they see themselves before the story challenges that."),
                StoryFlowPhase(name: "Challenge", guidance: "Introduce the external event or demand that presses against the hero's starting state."),
                StoryFlowPhase(name: "Struggle", guidance: "Have the hero resist change, applying their old assumptions even as they stop working."),
                StoryFlowPhase(name: "Crisis", guidance: "Let the hero's old way of being fail decisively — they can't keep meeting this as who they've been."),
                StoryFlowPhase(name: "Realization", guidance: "Have the hero recognize what actually has to change in themselves, not just their circumstances."),
                StoryFlowPhase(name: "Change", guidance: "Show the hero acting from who they've become, not who they were at the start.")
            ]
        case .escalation:
            return [
                StoryFlowPhase(name: "Problem", guidance: "Introduce the initial problem the hero has to deal with."),
                StoryFlowPhase(name: "Bigger Problem", guidance: "Reveal the problem as worse, or more far-reaching, than the hero first assumed."),
                StoryFlowPhase(name: "Setback", guidance: "Let an attempt to address the problem fail or backfire, costing the hero ground."),
                StoryFlowPhase(name: "Bigger Stakes", guidance: "Raise what's actually at risk if this isn't resolved — the cost of failure grows."),
                StoryFlowPhase(name: "Crisis", guidance: "Bring the problem to its most dangerous or costly point yet."),
                StoryFlowPhase(name: "Consequence", guidance: "Show the direct fallout of how the hero handled the crisis.")
            ]
        case .episodicCyclical:
            return [
                StoryFlowPhase(name: "Situation", guidance: "Establish where things stand as this episode opens."),
                StoryFlowPhase(name: "Event", guidance: "Have something happen that disrupts the situation."),
                StoryFlowPhase(name: "Conflict", guidance: "Let the hero grapple directly with what that event caused."),
                StoryFlowPhase(name: "Outcome", guidance: "Resolve this episode's particular conflict, for better or worse."),
                StoryFlowPhase(name: "New Situation", guidance: "Settle into a changed status quo — one that can itself become the next episode's starting situation.")
            ]
        default:
            return isMysteryFlow ? mysteryPhases : (GenreFlowLibrary.definition(for: self)?.phases ?? [])
        }
    }

    /// Whether `phases` should repeat/cycle across a long story rather
    /// than being spread once, start to finish. Matt's own framing for
    /// Episodic/Cyclical was that "the cycle can repeat while the larger
    /// story evolves" — the one flow here built for a story that keeps
    /// going indefinitely, unlike every other flow, which runs its phases
    /// once, in order, end to end.
    var repeatsPhases: Bool { self == .episodicCyclical }

    /// Which phase applies to the fragment about to be written.
    /// `fragmentNumber` is 1-based — the 4th fragment ever written for a
    /// story is `4` (see `StoryGenerationSession.upcomingFragmentNumber`).
    /// `fragmentCap` is the story's max fragments (`StoryType.fragmentCap`)
    /// — ignored for a `repeatsPhases` flow, which cycles on `phases.count`
    /// alone regardless of how long the story can actually run.
    ///
    /// A non-repeating flow spreads `fragmentCap` fragments across
    /// `phases.count` phases as evenly as possible, with any remainder
    /// going to the EARLIEST phases (Matt's own choice) — e.g. 15
    /// fragments over Rising Tension's 6 phases sizes them 3,3,3,2,2,2,
    /// so fragment 4 (right after Setup's first 3) lands in Complication.
    func phase(forFragmentNumber fragmentNumber: Int, fragmentCap: Int) -> StoryFlowPhase {
        let allPhases = phases
        guard let firstPhase = allPhases.first else {
            return StoryFlowPhase(name: "", guidance: "")
        }
        if repeatsPhases {
            let index = max(0, fragmentNumber - 1) % allPhases.count
            return allPhases[index]
        }
        guard fragmentCap > 0 else { return firstPhase }
        let base = fragmentCap / allPhases.count
        let remainder = fragmentCap % allPhases.count
        var cursor = 0
        for (index, candidatePhase) in allPhases.enumerated() {
            cursor += base + (index < remainder ? 1 : 0)
            if fragmentNumber <= cursor {
                return candidatePhase
            }
        }
        return allPhases[allPhases.count - 1]
    }

    /// True when the fragment about to be written (1-based) starts a different phase from the one before it: the point
    /// where a new chapter fits best. For a flow that repeats (Episodic / Cyclical, which changes phase with every
    /// fragment) only the start of each new cycle counts, so the reader is not asked for a chapter every time.
    func beginsNewPhase(atFragmentNumber fragmentNumber: Int, fragmentCap: Int) -> Bool {
        guard fragmentNumber > 1 else { return false }
        let now = phase(forFragmentNumber: fragmentNumber, fragmentCap: fragmentCap)
        if repeatsPhases { return now == phases.first }
        return now != phase(forFragmentNumber: fragmentNumber - 1, fragmentCap: fragmentCap)
    }

    /// Chapter names that fit each phase of each flow. "{h}" is the hero's first name. Written by code, not by the
    /// model, so suggesting a name costs nothing and works offline.
    private static let chapterTitles: [StoryFlowKind: [String: [String]]] = [
        .risingTension: [
            "Setup": ["Where It Begins", "An Ordinary Day for {h}", "Before the Trouble"],
            "Complication": ["Trouble Begins", "{h} Is Drawn In", "The First Complication"],
            "Escalation": ["Rising Stakes", "Deeper Trouble", "No Easy Way Out"],
            "Crisis": ["The Breaking Point", "Everything at Risk", "{h} Cornered"],
            "Climax": ["The Decisive Hour", "{h} Faces the Storm", "The Moment of Truth"],
            "Resolution": ["The Aftermath", "What Remained", "A New Day for {h}"]
        ],
        .herosJourney: [
            "Ordinary World": ["The Ordinary World", "Before the Call", "Life as It Was"],
            "Call": ["The Call", "A Summons for {h}", "The Door Opens"],
            "Threshold": ["Crossing Over", "No Turning Back", "Beyond the Threshold"],
            "Trials": ["The Road of Trials", "{h} Is Tested", "Allies and Enemies"],
            "Crisis": ["The Greatest Ordeal", "The Darkest Hour", "{h}'s Ordeal"],
            "Transformation": ["The Change Within", "What {h} Became", "{h} Transformed"],
            "Return": ["The Road Home", "{h} Returns", "Home, Changed"]
        ],
        .mysteryDiscovery: [
            "Question": ["The Question", "A Mystery Begins", "What {h} Needs to Know"],
            "Investigation": ["The Search for Answers", "{h} Investigates", "Following the Trail"],
            "Clues": ["A Telling Clue", "What the Evidence Said", "The Clue That Changed Things"],
            "Complications": ["False Leads", "More Questions Than Answers", "Doubt Creeps In"],
            "Revelation": ["The Truth Comes Out", "The Revelation", "Everything Reframed"],
            "Consequences": ["What Came of the Truth", "The Reckoning", "After the Truth"]
        ],
        .characterTransformation: [
            "Starting State": ["Who {h} Was", "The Way Things Were", "Before the Change"],
            "Challenge": ["The Challenge", "A Demand Is Made", "The First Push"],
            "Struggle": ["Old Habits", "{h} Resists", "The Struggle"],
            "Crisis": ["When It All Fails", "The Old Way Breaks", "The Breaking Point"],
            "Realization": ["The Realization", "Seeing Clearly", "What {h} Finally Saw"],
            "Change": ["A Changed {h}", "The New {h}", "Acting Anew"]
        ],
        .episodicCyclical: [
            "Situation": ["A New Episode", "Where Things Stand", "A Fresh Start for {h}"],
            "Event": ["Something Happens", "The Interruption", "A Disturbance"],
            "Conflict": ["Trouble Follows", "{h} Steps In", "The Conflict"],
            "Outcome": ["How It Ended", "The Outcome", "What It Cost"],
            "New Situation": ["A New Normal", "Things Change", "The Next Chapter for {h}"]
        ]
    ]

    /// A chapter name for `phase` of this flow, for the "New Chapter" box. Picks among the phase's names, starting from
    /// a different one for each chapter and skipping any already used in this story; falls back to the phase's own
    /// name. `heroName` may be a whole "Name, who they are" entry; only the name before the comma is used.
    func suggestedChapterTitle(for phase: StoryFlowPhase, heroName: String, existingTitles: [String]) -> String {
        let first = heroName.split(separator: ",").first.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) } ?? ""
        let hero = first.split(separator: " ").first.map(String.init) ?? ""
        let used = Set(existingTitles.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() })
        let options = (Self.chapterTitles[self]?[phase.name] ?? [])
            .filter { hero.isEmpty ? !$0.contains("{h}") : true }
            .map { $0.replacingOccurrences(of: "{h}", with: hero) }
        for offset in 0..<max(options.count, 1) where !options.isEmpty {
            let candidate = options[(existingTitles.count + offset) % options.count]
            if !used.contains(candidate.lowercased()) { return candidate }
        }
        let plain = phase.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return used.contains(plain.lowercased()) ? "" : plain
    }

    /// This flow's phases together with the fragment range each spans,
    /// for a given `fragmentCap` — the same base-plus-remainder-to-the-
    /// earliest-phases split `phase(forFragmentNumber:fragmentCap:)`
    /// computes one fragment at a time above, exposed here as one full
    /// breakdown for `OpenAIResponsesStoryTextGenerationService
    /// .storyFlowOverview(for:)`'s one-time, fixed-for-the-story overview
    /// sentence — so a reader (or the model) can see at a glance which
    /// fragments fall in which phase, not just one fragment's own answer.
    ///
    /// Empty for a `repeatsPhases` flow (`.episodicCyclical`) — it cycles
    /// through its phases indefinitely rather than spreading them once
    /// across a fixed range, so there's no single range to report per
    /// phase; see `repeatsPhases`'s own doc comment.
    func phaseRanges(fragmentCap: Int) -> [(phase: StoryFlowPhase, range: ClosedRange<Int>)] {
        guard !repeatsPhases, fragmentCap > 0 else { return [] }
        let allPhases = phases
        guard !allPhases.isEmpty else { return [] }
        let base = fragmentCap / allPhases.count
        let remainder = fragmentCap % allPhases.count
        var cursor = 0
        var ranges: [(phase: StoryFlowPhase, range: ClosedRange<Int>)] = []
        for (index, candidatePhase) in allPhases.enumerated() {
            let count = base + (index < remainder ? 1 : 0)
            guard count > 0 else { continue }
            let start = cursor + 1
            cursor += count
            ranges.append((candidatePhase, start...cursor))
        }
        return ranges
    }
}
