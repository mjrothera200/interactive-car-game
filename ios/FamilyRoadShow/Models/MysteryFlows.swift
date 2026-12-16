import Foundation

// The five Mystery story flows (Whodunit, Closed Circle, Cold Case, Falsely Accused, Inverted), their opening situations
// ("seeds"), their reveal kinds, and which Mystery sub-genres each one fits. See `other/mystery-flows-design-v1.md`,
// which is the home of the wording; edit the text here to tune it.
//
// A Mystery flow is a `StoryFlowKind` like any other (so the picker, the phase ranges, the per-call phase note and the
// chapter breaks all work as they do for Rising Tension), but each phase also carries `instruction`: the longer text
// the model sees, which says what the phase must accomplish. `guidance` is the one-line purpose shown to the reader.
//
// Nothing here is used unless `AppConfig.mysteryFlowsEnabled` is true and the story's primary genre is Mystery.

// MARK: - What is chosen once, when the story is created

/// The opening situation and the reveal kind chosen for a Short or Long Mystery story that uses a Mystery flow. Saved in
/// `StoryRichSetupDetails.flowPlan`, with the text it was given, so the prompts for that story never change after creation.
struct StoryFlowPlan: Codable, Equatable, Hashable {
    var seedID: String
    var seedText: String
    var revealID: String
    var revealName: String
    var revealText: String

    /// The plan for a story that uses one of the genre flows (GenreFlowLibrary.swift): it has no opening situation or reveal
    /// kind, only the marker that the story is written with the flow prompts.
    static let genreFlow = StoryFlowPlan(seedID: "", seedText: "", revealID: "", revealName: "", revealText: "")

    /// The plan for a genre-flow story that was given a central trouble (GenreSeeds.swift): the seed, and no reveal kind.
    static func genreFlow(seedID: String, seedText: String) -> StoryFlowPlan {
        StoryFlowPlan(seedID: seedID, seedText: seedText, revealID: "", revealName: "", revealText: "")
    }

    /// True for a Mystery flow's plan, which has a reveal kind as well as an opening situation.
    var hasRevealKind: Bool { !revealID.isEmpty }

    /// True for a genre-flow plan that carries a central trouble (a seed with no reveal kind).
    var hasGenreSeed: Bool { hasOpening && !hasRevealKind }

    /// True for a Mystery flow's plan, which carries an opening situation and a reveal kind.
    var hasOpening: Bool { !seedText.isEmpty }
}

/// One opening situation for a flow: a single sentence that sets how the story opens and what the central question is.
struct MysterySeed: Equatable {
    let id: String
    let text: String
}

/// One kind of answer a flow can build toward. `isGentle` kinds are the only ones used for a Children's story.
struct MysteryRevealKind: Equatable {
    let id: String
    let name: String
    let text: String
    let isGentle: Bool
}

// MARK: - The flows

extension StoryFlowKind {
    /// The Mystery flows, in the order they are listed in the picker.
    static let mysteryFlows: [StoryFlowKind] = [.whodunit, .closedCircle, .coldCase, .falselyAccused, .invertedMystery]

    var isMysteryFlow: Bool { StoryFlowKind.mysteryFlows.contains(self) }

    /// The flows offered in the setup picker for this primary genre: for a Mystery genre (with the Mystery flows on) the
    /// Mystery flows that fit its sub-genre (see `MysteryFlowLibrary.fit`); for any other genre (with the genre flows on)
    /// the flows made for it that fit its sub-genre, the recommended one first (see `GenreFlowLibrary.flows`); otherwise
    /// the general list.
    static func flowChoices(for genre: StoryGenreSelection?) -> [StoryFlowKind] {
        guard let genre else { return pickerCases }
        if genre.category == .mystery {
            return AppConfig.mysteryFlowsEnabled ? MysteryFlowLibrary.compatibleFlows(subgenre: genre.subgenre) : pickerCases
        }
        guard AppConfig.genreFlowsEnabled else { return pickerCases }
        let flows = GenreFlowLibrary.flows(for: genre)
        return flows.isEmpty ? pickerCases : flows
    }

    /// For a flow that has phases with more than one part: which part of its phase `fragmentNumber` (1-based) is, and
    /// how many parts the phase has. nil for a flow without fixed ranges (Episodic / Cyclical).
    func phasePosition(forFragmentNumber fragmentNumber: Int, fragmentCap: Int) -> (index: Int, count: Int)? {
        for entry in phaseRanges(fragmentCap: fragmentCap) where entry.range.contains(fragmentNumber) {
            return (fragmentNumber - entry.range.lowerBound + 1, entry.range.count)
        }
        return nil
    }

    var mysteryDisplayName: String {
        switch self {
        case .whodunit: return "Whodunit"
        case .closedCircle: return "Closed Circle"
        case .coldCase: return "Cold Case"
        case .falselyAccused: return "Falsely Accused"
        case .invertedMystery: return "Inverted Mystery"
        default: return ""
        }
    }

    /// Shown under the flow's name in the setup picker.
    var mysterySummary: String {
        switch self {
        case .whodunit:
            return "A crime, a small circle of people who each hide something, a first theory that falls apart, and an answer you could have seen coming."
        case .closedCircle:
            return "Everyone is stuck together in one place. Each incident narrows the circle, and suspicion turns inward."
        case .coldCase:
            return "An old crime is reopened. The past comes back in layers, and someone today does not want it known."
        case .falselyAccused:
            return "You are the suspect, the clock is running, and the proof has to come from outside the system."
        case .invertedMystery:
            return "You know who did it from the start. The tension is whether the hero sees through the cover story, and how."
        default:
            return ""
        }
    }

    /// Told to the model once, in the system prompt: what this kind of story is and what it promises the reader.
    var mysteryDescription: String {
        switch self {
        case .whodunit:
            return [
                "A crime has happened, and a small circle of people could have done it.",
                "The hero finds the answer by learning what each person is hiding.",
                "The reader is never told the answer, but it must be fair: every fact it rests on appears on the page before the reveal.",
                "The person responsible is in the story from the first chapter, looking ordinary or helpful.",
                "At least one suspect who looks guilty is cleared along the way.",
                "The ending reveals who, how and why, and what the answer costs."
            ].joined(separator: " ")
        case .closedCircle:
            return [
                "A small group of people is stuck together in one place (an estate, a ship, a storm-bound inn, a lockdown, a jury room), and something has happened that one of them did.",
                "Nobody can easily leave, so every incident narrows the circle and suspicion turns inward.",
                "The hero works out the answer by watching how the group changes under pressure.",
                "The reader is never told the answer, but it must be fair, and the person responsible is among the group from the start, looking ordinary or helpful.",
                "The ending names who, how and why, and what it costs the group."
            ].joined(separator: " ")
        case .coldCase:
            return [
                "An old crime or disappearance is reopened, and the past comes back in layers: witnesses, memories and objects that do not agree.",
                "Someone in the present does not want it known, so the search puts the hero at risk now.",
                "The reader is never told the answer, but it must be fair, and the person responsible is already in the story in the present, looking ordinary or helpful.",
                "The ending names what really happened, who did it and why, and what the truth costs the people living with it."
            ].joined(separator: " ")
        case .falselyAccused:
            return [
                "The hero is blamed for something they did not do, and a deadline is running.",
                "The hero must find who really did it and why, with few allies and no one in authority on their side.",
                "The reader is never told the answer, but it must be fair, and the person responsible is someone the hero meets in the first chapters, looking ordinary or helpful.",
                "The ending clears the hero, names who did it and why, and shows what the accusation cost."
            ].joined(separator: " ")
        case .invertedMystery:
            return [
                "The reader knows from the start who did it and how, because the story shows the act.",
                "The hero is the one who has to work it out, and the tension is whether and how the hero sees through the cover story.",
                "The hero is never foolish and the person responsible is never a cartoon: the cover story is good, and the person responsible is likable or sympathetic enough that the reader is torn.",
                "The ending shows the one detail that gives it away, and what the hero and the person responsible each lose."
            ].joined(separator: " ")
        default:
            return ""
        }
    }

    /// The flow's phases. `guidance` is the one-line purpose (also shown to the reader in the New Chapter sheet, and
    /// folded into the suggestions prompt as "whose purpose is to ..."); `instruction` is what the model must accomplish
    /// in the phase; `longNote` is added for a Long Story, whose phases have room for more.
    var mysteryPhases: [StoryFlowPhase] {
        switch self {
        case .whodunit: return Self.whodunitPhases
        case .closedCircle: return Self.closedCirclePhases
        case .coldCase: return Self.coldCasePhases
        case .falselyAccused: return Self.falselyAccusedPhases
        case .invertedMystery: return Self.invertedPhases
        default: return []
        }
    }

    private static func makePhase(_ name: String, _ guidance: String, _ instruction: [String], long: String = "") -> StoryFlowPhase {
        StoryFlowPhase(name: name, guidance: guidance, instruction: instruction.joined(separator: " "), longNote: long)
    }

    // MARK: Whodunit

    private static let whodunitPhases: [StoryFlowPhase] = [
        makePhase("The Crime and the Circle",
              "Set out what has happened and introduce the handful of people who could be behind it.",
              [
                "Tell what has happened and state the central problem as one connected line, as in your instructions.",
                "Introduce the people who could be responsible, two or three in the first part and the rest in the second, and never more than three new people in one part. For each, say plainly who they are to the hero, why they matter to the problem, and what they want or hide. One of them is responsible; show that person as helpful or unremarkable, never as a suspect. If the reveal kind makes someone else responsible, such as the apparent victim, that person is in the story from the start through what others say and what they left behind.",
                "Decide privately now who did it, how and why, in the shape of the reveal kind in the premise, and plant one odd detail that the reveal will explain, without drawing attention to it.",
                "Do not reveal it."
              ]),
        makePhase("Interviews",
              "Have the hero hear each person's story and find that every one of them is hiding something.",
              [
                "The hero hears each person's version of events and learns that each is hiding something, though not necessarily the crime.",
                "The hero forms a first theory, naming one person, and acts on it.",
                "Plant a fair clue toward the real answer without drawing attention to it.",
                "Someone, innocently or not, steers suspicion toward another person."
              ]),
        makePhase("The Red Herring",
              "Let the obvious answer fall apart and make the hero pay for chasing it.",
              [
                "The strongest theory collapses: the suspect is cleared, or turns out to be hiding something else.",
                "The hero loses ground and pays a price, and the stakes change in kind, from the thing that was lost to someone's trust, safety or standing.",
                "By the end of this phase the hero holds a new theory."
              ],
              long: "This story is long enough for a second turn: let the new theory be tested too, and let it fail or narrow before the phase ends."),
        makePhase("The Second Blow",
              "Change the picture with a new fact, incident or broken alibi that narrows the circle.",
              [
                "Something changes the picture: a new fact, a second incident or a broken alibi contradicts what the hero believed and narrows the circle.",
                "The hero takes a risk or pays a cost.",
                "By the end of this phase every fact the answer depends on is on the page, quietly, so that the reveal is fair."
              ],
              long: "This story is long enough for a second blow: give this phase two, the second more personal to the hero than the first."),
        makePhase("The Reveal",
              "Bring the truth out as a reversal and make the hero choose what to do with it.",
              [
                "The answer lands as a reversal that makes earlier scenes mean something different.",
                "The hero makes the case first: before anyone admits anything, the hero names, in order, the clues already on the page (what each was and where it appeared) and says what they add up to. Only then does the person responsible answer, and the answer fills in what the hero could not know.",
                "Name who did it, how and why, using the reveal kind in the premise, and let a reader trace each piece back to the page. Tell it as a plain sequence in the story, step by step with names (what was done first, next and last, by whom and why), explain each odd detail from earlier, and give it room: leave nothing for the reader to infer, and do not squeeze it into one paragraph.",
                "The hero then faces a choice with a real cost, such as exposing, forgiving or paying.",
                "Spend this phase on people and what they want, not on the logistics of finding or retrieving an object."
              ]),
        makePhase("The Reckoning",
              "Show what the answer cost and what has changed for each person.",
              [
                "Show the consequences for each person involved, and resolve what each of them was hiding.",
                "Tie what the hero learns to their flaw and to the story's theme.",
                "Open nothing new, bring in no new named person, and leave nothing hanging."
              ])
    ]

    // MARK: Closed Circle

    private static let closedCirclePhases: [StoryFlowPhase] = [
        makePhase("The Door Closes",
              "Trap a small group together and show why no one can easily leave.",
              [
                "Show plainly why this group is stuck together and cannot easily leave, and state the central problem as one connected line, as in your instructions.",
                "Introduce the people in the group, two or three in the first part and the rest in the second, and never more than three new people in one part. For each, say plainly who they are to the hero, why they matter to the problem, and what they want or hide. One of them is responsible; show that person as helpful or unremarkable. If the reveal kind makes someone else responsible, such as the apparent victim, that person is in the story from the start through what others say and what they left behind.",
                "Decide privately now who did it, how and why, in the shape of the reveal kind in the premise, and plant one odd detail that the reveal will explain, without drawing attention to it.",
                "Do not reveal it."
              ]),
        makePhase("The First Incident",
              "Let something go wrong inside the circle and show how each person reacts.",
              [
                "Something goes wrong inside the group: a theft, a sabotage, a hoax or a disappearance.",
                "Show how each person reacts and what that reveals.",
                "The hero forms a first theory and acts on it.",
                "Plant a fair clue toward the real answer without drawing attention to it."
              ]),
        makePhase("The Circle Tightens",
              "Turn suspicion inward as alliances form and break.",
              [
                "Suspicion turns on people inside the group, alliances form and break, and someone the hero trusted is shown to be hiding something.",
                "The first theory fails, and the hero pays a price in trust, safety or standing, not only information, so the stakes change in kind.",
                "By the end of this phase the hero holds a new theory."
              ],
              long: "This story is long enough for a second turn: let the new theory be tested too, and let it fail or narrow before the phase ends."),
        makePhase("The Second Incident",
              "Put someone in danger and narrow the circle.",
              [
                "A second incident raises the stakes for a person, not only a thing: someone the hero cares about is now in danger, or the hero is.",
                "The circle narrows, a pressure from outside the group may rise (the storm, the lockdown, the clock), and the hero must take a risk.",
                "By the end of this phase every fact the answer depends on is on the page, quietly, so that the unmasking is fair."
              ],
              long: "This story is long enough for a second incident: give this phase two, the second more personal to the hero than the first."),
        makePhase("Unmasking",
              "Bring the truth out in front of the group and make the hero act on it.",
              [
                "The answer lands as a reversal in front of the people it affects, and makes earlier scenes mean something different.",
                "The hero makes the case first: before anyone admits anything, the hero names, in order, the clues already on the page (what each was and where it appeared) and says what they add up to. Only then does the person responsible answer, and the answer fills in what the hero could not know.",
                "Name who did it, how and why, using the reveal kind in the premise, and let a reader trace each piece back to the page. Tell it as a plain sequence in the story, step by step with names (what was done first, next and last, by whom and why), explain each odd detail from earlier, and give it room: leave nothing for the reader to infer, and do not squeeze it into one paragraph.",
                "The hero faces a choice with a real cost.",
                "Spend this phase on people and what they want, not on logistics."
              ]),
        makePhase("Aftermath",
              "Open the door and show what it cost the group.",
              [
                "The group is released. Show the consequences for each person involved, and resolve what each was hiding.",
                "Tie what the hero learns to their flaw and to the story's theme.",
                "Open nothing new, bring in no new named person, and leave nothing hanging."
              ])
    ]

    // MARK: Cold Case

    private static let coldCasePhases: [StoryFlowPhase] = [
        makePhase("Why Now",
              "Reopen the old case and make clear why it matters today.",
              [
                "Make clear what happened in the past and why it is being reopened now, and state the central problem as one connected line, as in your instructions.",
                "Introduce the people connected to the old case, two or three in the first part and the rest in the second, and never more than three new people in one part. For each, say plainly who they are to the hero, why they matter to the problem, and what they want or hide. One of them is responsible; show that person in the present as helpful or unremarkable. If the reveal kind makes someone else responsible, such as the apparent victim, that person is in the story from the start through what others say and what they left behind.",
                "Decide privately now what really happened, who did it and why, in the shape of the reveal kind in the premise, and plant one odd detail that the reveal will explain, without drawing attention to it.",
                "Do not reveal it."
              ]),
        makePhase("Buried Pieces",
              "Gather what survives of the past, one witness and one object at a time.",
              [
                "The hero gathers what survives: witnesses, memories and objects that do not quite agree.",
                "Each person tells the old story in a way that protects someone.",
                "The hero forms a first theory of what happened then, and acts on it.",
                "Plant a fair clue toward the real answer without drawing attention to it."
              ]),
        makePhase("Pushback",
              "Let someone in the present push back and put the hero at risk.",
              [
                "Someone in the present does not want the old case understood and pushes back: a warning, a closed door, a theft, a threat.",
                "The first theory fails, and the hero pays a price in trust, safety or standing.",
                "The stakes change in kind, from the old crime to what the search now costs the living.",
                "By the end of this phase the hero holds a new theory."
              ],
              long: "This story is long enough for a second turn: let the new theory be tested too, and let it fail or narrow before the phase ends."),
        makePhase("The Old Account Breaks",
              "Show that the story everyone has told about the past is wrong.",
              [
                "A new fact, a changed memory or a found object shows that the account everyone has given of the past is wrong, and the circle of people who could have done it narrows.",
                "The hero takes a risk.",
                "By the end of this phase every fact the answer depends on is on the page, quietly, so that the truth is fair."
              ],
              long: "This story is long enough for a second break: give this phase two, the second more personal to the hero than the first."),
        makePhase("The Truth",
              "Bring out what really happened and make the hero choose what to do with it.",
              [
                "The answer lands as a reversal that makes earlier scenes, past and present, mean something different.",
                "The hero makes the case first: before anyone admits anything, the hero names, in order, the clues already on the page (what each was and where it appeared) and says what they add up to. Only then does the person responsible answer, and the answer fills in what the hero could not know.",
                "Name what happened, who did it and why, using the reveal kind in the premise, and let a reader trace each piece back to the page. Tell it as a plain sequence in the story, step by step with names (what was done first, next and last, by whom and why), explain each odd detail from earlier, and give it room: leave nothing for the reader to infer, and do not squeeze it into one paragraph.",
                "The hero faces a choice with a real cost.",
                "Spend this phase on people and what they want, not on logistics."
              ]),
        makePhase("What It Costs the Living",
              "Show what the truth means for the people who still carry the past.",
              [
                "Show the consequences for the people living with the truth, past and present, and resolve what each was hiding.",
                "Tie what the hero learns to their flaw and to the story's theme.",
                "Open nothing new, bring in no new named person, and leave nothing hanging."
              ])
    ]

    // MARK: Falsely Accused

    private static let falselyAccusedPhases: [StoryFlowPhase] = [
        makePhase("Accused",
              "Have the hero blamed for something they did not do and start the clock.",
              [
                "State plainly what the hero is accused of, by whom and on what grounds, and why the accusation is believable. State the central problem as one connected line, as in your instructions, with the deadline.",
                "Introduce the people near the matter, two or three in the first part and the rest in the second, and never more than three new people in one part. For each, say plainly who they are to the hero, why they matter to the problem, and what they want or hide. One of them did it; show that person as helpful or unremarkable. If the reveal kind makes someone else responsible, such as the apparent victim, that person is in the story from the start through what others say and what they left behind.",
                "Decide privately now who did it, how and why, in the shape of the reveal kind in the premise, and plant one odd detail that the reveal will explain, without drawing attention to it.",
                "Do not reveal it."
              ]),
        makePhase("Moving Fast",
              "Send the hero looking for answers and for anyone who will help.",
              [
                "The hero acts without any official help, finding people, places and facts the accusers did not look at, and learning who will help and who will not.",
                "The hero forms a first theory about who is behind it and acts on it.",
                "Plant a fair clue toward the real answer without drawing attention to it."
              ]),
        makePhase("Dead Ends",
              "Let the evidence against the hero grow and let an ally doubt.",
              [
                "The first theory fails, the evidence against the hero grows, and an ally begins to doubt.",
                "The hero pays a price in trust, freedom or safety, and the stakes change in kind: it is no longer only the accusation but the people who stand with the hero.",
                "By the end of this phase the hero holds a new theory."
              ],
              long: "This story is long enough for a second turn: let the new theory be tested too, and let it fail or narrow before the phase ends."),
        makePhase("The Real Thread",
              "Find the link that points away from the hero and toward the truth.",
              [
                "The hero finds a link that points away from themselves: a fact, a person or a lie that does not fit.",
                "It narrows who could have done it, and the hero takes a risk to follow it.",
                "By the end of this phase every fact the answer depends on is on the page, quietly, so that the proof is fair."
              ],
              long: "This story is long enough for a second thread: give this phase two, the second more personal to the hero than the first."),
        makePhase("The Proof",
              "Bring the truth out and make the hero choose how to use it.",
              [
                "The answer lands as a reversal that makes earlier scenes mean something different.",
                "The hero makes the case first: before anyone admits anything, the hero names, in order, the clues already on the page (what each was and where it appeared) and says what they add up to. Only then does the person responsible answer, and the answer fills in what the hero could not know.",
                "Name who did it, how and why, using the reveal kind in the premise, and let a reader trace each piece back to the page. Tell it as a plain sequence in the story, step by step with names (what was done first, next and last, by whom and why), explain each odd detail from earlier, and give it room: leave nothing for the reader to infer, and do not squeeze it into one paragraph.",
                "The hero must prove it before the deadline and faces a choice with a real cost.",
                "Spend this phase on people and what they want, not on logistics."
              ]),
        makePhase("Cleared",
              "Show the hero cleared and what the accusation cost.",
              [
                "Show the hero cleared and the consequences for each person involved, and resolve what each was hiding.",
                "Tie what the hero learns to their flaw and to the story's theme.",
                "Open nothing new, bring in no new named person, and leave nothing hanging."
              ])
    ]

    // MARK: Inverted Mystery

    private static let invertedPhases: [StoryFlowPhase] = [
        makePhase("The Act",
              "Show the reader who did it, how and why, before the hero knows anything.",
              [
                "Open by showing the act, so the reader knows who did it, how and why, and what that person stands to lose if found out. Make the person responsible sympathetic or likable.",
                "Then introduce the hero and state the central problem as one connected line, as in your instructions: what is wrong, why it matters to a named person, and by when. Introduce no more than three people in this part, saying plainly who each is to the hero and why they matter.",
                "Decide privately now which one small detail will give the person away. The reveal kind in the premise describes what the reader learns late."
              ]),
        makePhase("The Investigator Arrives",
              "Bring the hero into the case and let them sense that something is off.",
              [
                "The hero comes to the matter and senses that something is off, without knowing what.",
                "Show the cover story working: the person responsible helps, explains and deflects, and the reader sees the effort it takes.",
                "Give the hero a first theory that is reasonable and wrong."
              ]),
        makePhase("The Cover Holds",
              "Let the cover story survive the hero's first tests and cost them ground.",
              [
                "The hero tests the cover story and it holds, and the person responsible adapts and shifts blame onto someone else.",
                "The hero pays a price: a wrong accusation, a lost ally or lost time.",
                "The stakes change in kind, since an innocent person is now at risk.",
                "Let the reader worry for both sides."
              ],
              long: "This story is long enough for a second test: let the hero try a second way in, and let the cover story hold again at a higher cost."),
        makePhase("The Slip",
              "Let the person responsible make one small mistake.",
              [
                "The person responsible makes one small mistake, which the hero sees at the time without understanding it, and which the reader recognizes.",
                "By the end of this phase every fact the hero needs is on the page, quietly, so that the catch is fair."
              ],
              long: "This story is long enough for a second slip: let it be a different kind of mistake from the first."),
        makePhase("The Squeeze",
              "Close in on the person responsible and make the hero choose how.",
              [
                "The hero closes in, and the person responsible tries something more desperate as the net tightens.",
                "The hero faces a choice with a real cost, such as how hard to press, whom to protect or what to risk.",
                "The one detail that gives it away comes out.",
                "Spend this phase on people and what they want, not on logistics."
              ]),
        makePhase("The Catch",
              "Show how the hero catches the person responsible and what it costs both.",
              [
                "Show how the hero puts it together and how the person responsible is caught, using the reveal kind in the premise, and let the reader see earlier scenes land differently. Tell it as a plain sequence in the story, step by step with names (what was done first, next and last, by whom and why), explain each odd detail from earlier, and give it room: leave nothing for the reader to infer, and do not squeeze it into one paragraph.",
                "The hero makes the case first: before the person responsible answers, the hero names the one detail that gave it away and how they came to notice it, then says what it proves.",
                "Show the consequences for each person involved and what the hero and the person responsible each lose.",
                "Tie what the hero learns to their flaw and to the story's theme.",
                "Open nothing new, bring in no new named person, and leave nothing hanging."
              ])
    ]
}

// MARK: - Seeds, reveal kinds and sub-genre fit

enum MysteryFlowLibrary {
    /// How well a flow suits a Mystery sub-genre: a natural fit, a fit that works but needs a note, or one left out.
    enum Fit { case yes, light, no }

    private static let flowOrder: [StoryFlowKind] = StoryFlowKind.mysteryFlows

    /// Rows in the order of `StoryFlowKind.mysteryFlows`: Whodunit, Closed Circle, Cold Case, Falsely Accused, Inverted.
    private static let fitTable: [String: [Fit]] = [
        "Detective": [.yes, .yes, .yes, .yes, .yes],
        "Whodunit": [.yes, .yes, .yes, .yes, .no],
        "Cozy Mystery": [.yes, .yes, .yes, .yes, .light],
        "Hard-Boiled": [.yes, .light, .yes, .yes, .yes],
        "Police Procedural": [.yes, .light, .yes, .yes, .yes],
        "Amateur Detective": [.yes, .yes, .yes, .yes, .light],
        "Locked-Room Mystery": [.yes, .yes, .light, .yes, .yes],
        "Historical Mystery": [.yes, .yes, .yes, .yes, .yes],
        "Legal Mystery": [.yes, .light, .yes, .yes, .light],
        "Medical Mystery": [.yes, .yes, .light, .yes, .no],
        "Supernatural Mystery": [.yes, .yes, .yes, .light, .yes],
        "Occult Mystery": [.yes, .yes, .yes, .light, .yes],
        "Conspiracy Mystery": [.no, .light, .yes, .yes, .yes],
        "Spy Mystery": [.yes, .yes, .light, .yes, .yes],
        "Psychological Mystery": [.no, .light, .yes, .yes, .yes]
    ]

    /// A story with no sub-genre (or one not in the table) fits every flow.
    static func fit(_ flow: StoryFlowKind, subgenre: String?) -> Fit {
        guard let subgenre, let row = fitTable[subgenre], let index = flowOrder.firstIndex(of: flow), index < row.count else {
            return .yes
        }
        return row[index]
    }

    static func compatibleFlows(subgenre: String?) -> [StoryFlowKind] {
        let fitting = flowOrder.filter { fit($0, subgenre: subgenre) != .no }
        return fitting.isEmpty ? flowOrder : fitting
    }

    /// For a Mystery story that arrives without a Mystery flow (Surprise Me, or a story set up before the flows existed).
    static func randomFlow(subgenre: String?) -> StoryFlowKind {
        compatibleFlows(subgenre: subgenre).randomElement() ?? .whodunit
    }

    // MARK: Sub-genre notes

    /// One sentence about the world and the kind of hero, placed in the premise next to the flow.
    static func flavorNote(for subgenre: String?) -> String? {
        guard let subgenre else { return nil }
        switch subgenre {
        case "Detective": return "The hero works as a detective, from observation, questions and deduction."
        case "Whodunit": return "A closed circle of suspects, with the answer worked out from what they say and hide."
        case "Cozy Mystery": return "Keep it warm and low in violence: a small community, an amateur sleuth, and a crime that is never graphic."
        case "Hard-Boiled": return "A weary, wry hero in a world where people lie by habit, hired or pulled into someone else's trouble."
        case "Police Procedural": return "The hero has official authority and works through evidence and procedure, and the limits they place on it."
        case "Amateur Detective": return "The hero is an ordinary person with no official role who steps into the work because nobody else will."
        case "Locked-Room Mystery": return "The crime seems impossible, and how it was done matters as much as who did it."
        case "Historical Mystery": return "The period's habits and limits shape what the hero can know and do."
        case "Legal Mystery": return "The matter runs through a legal process, with its rules of evidence, hearings and deadlines."
        case "Medical Mystery": return "The matter lies in a medical setting, and the harm may be an illness or an event whose cause is a person's choice or an accident someone hid."
        case "Supernatural Mystery": return "The cause may be a presence or a power, but someone still chose to use, ignore or hide it, and that choice is what the answer turns on."
        case "Occult Mystery": return "Ritual, belief and secret groups give the people their reasons, but the answer still turns on a person's choice."
        case "Conspiracy Mystery": return "The answer reaches beyond one person to a small group acting together, which the hero meets one piece at a time."
        case "Spy Mystery": return "Loyalty, cover and secrecy shape what everyone says, and the hero cannot be sure whom to trust."
        case "Psychological Mystery": return "What the hero remembers, believes and fears is part of the puzzle; keep the people and the facts concrete."
        default: return nil
        }
    }

    /// Added to the premise when a flow is only a light fit for the sub-genre.
    static func lightFitNote(for flow: StoryFlowKind) -> String? {
        switch flow {
        case .closedCircle:
            return "This shape is unusual for this kind of story, so make it believable: give the group a clear reason they cannot leave (a storm, a lockdown, a closed road)."
        case .coldCase:
            return "Give the old case a believable reason to be reopened now, and make the past part of this world."
        case .falselyAccused:
            return "Make the accusation believable in this world, and keep how the hero fights it in keeping with their role."
        case .invertedMystery:
            return "Show the act early and plainly, so the reader's knowledge of who did it feels natural for this kind of story."
        default:
            return nil
        }
    }

    // MARK: Seeds

    static func seeds(for flow: StoryFlowKind) -> [MysterySeed] {
        let prefix = idPrefix(for: flow)
        let texts: [String]
        switch flow {
        case .whodunit:
            texts = [
                "The host collapses mid-toast, and every guest's glass was poured from a different bottle.",
                "Everyone agrees everyone is accounted for, yet one person here should not be.",
                "Something was returned to its owner, but it is not the thing that was taken.",
                "The one person who could explain what happened left the day before it happened.",
                "A prize-winning entry is ruined the night before the judging, and every rival had a reason.",
                "A will is read, and the one item it names is nowhere in the house.",
                "A collection box is emptied between two closings, and the only visitors were friends.",
                "Someone sends the hero an apology for something nobody has noticed yet."
            ]
        case .closedCircle:
            texts = [
                "A winter storm closes the only road to the inn, and one of the guests is not who the register says.",
                "The ferry will not run again until morning, and the ship's safe was opened while everyone was at dinner.",
                "Eight people are called to a remote house to hear a will read, and the lawyer does not arrive.",
                "The jury has been out for two days, and one juror has begun to say things nobody told them.",
                "A lockdown is declared at the lodge, and one of the people inside has just vanished from a room bolted from within.",
                "The train stops in the middle of the night, and the conductor swears there was one more passenger a minute ago.",
                "The island's only phone line goes dead the night before the festival, and the host is found asleep and cannot be woken.",
                "The last guest to arrive finds everyone already seated, and every place card is in the wrong name."
            ]
        case .coldCase:
            texts = [
                "A photograph turns up among a missing person's belongings, showing someone who was said to have been miles away.",
                "A letter written thirty years ago is delivered today, and it names a person who was never suspected.",
                "A well is cleared out for building, and what is found at the bottom does not match the old story.",
                "An old man asks the hero to find out what really happened that night, and will not say why.",
                "A child's drawing from decades ago turns out to show something the grown-ups all swore did not happen.",
                "A town's founding story is challenged by a document saying someone else built the thing they celebrate.",
                "Someone returns to town after twenty years, and the person who was blamed for what happened has just resurfaced after years away.",
                "A key turns up that fits a lock nobody remembers, in a building that burned long ago."
            ]
        case .falselyAccused:
            texts = [
                "The hero is found holding something that was taken an hour ago, and has no idea how it got there.",
                "A note in the hero's handwriting, which the hero did not write, is read out in front of everyone.",
                "The hero's name is on a delivery list for something that was never delivered, and the person who signed for it is a friend.",
                "The hero was the last person seen leaving before the alarm, and nobody saw them go.",
                "The hero is told to report at nine and learns on arrival that the matter has already been decided.",
                "The hero's keys are found at the scene, and the hero knows exactly when they went missing.",
                "The hero is accused by the one person who would know the truth.",
                "A prize or inheritance goes to the hero, and by noon everyone says it was arranged."
            ]
        case .invertedMystery:
            texts = [
                "A respected neighbor takes something that is not theirs, believing they are preventing a worse loss.",
                "A young person lets a rival's entry be spoiled, and the next morning is asked to help find out who did it.",
                "A caretaker covers up an accident they caused, and the next day an investigator arrives to ask about it.",
                "Two friends agree on a story to protect a third, and an investigator arrives the same afternoon.",
                "A host stages a theft from their own house to settle a debt, and invites the hero to help find the thief.",
                "A teacher hides a mistake that has already hurt someone, and the hero is asked to find out what happened.",
                "A clerk sends a warning to the wrong person on purpose, and the hero is the one who receives it.",
                "A person sets a trap for a thief and catches someone they never meant to."
            ]
        default:
            texts = []
        }
        return texts.enumerated().map { MysterySeed(id: "\(prefix)-seed-\($0.offset + 1)", text: $0.element) }
    }

    // MARK: Reveal kinds

    static func revealKinds(for flow: StoryFlowKind) -> [MysteryRevealKind] {
        let prefix = idPrefix(for: flow)
        // (name, text, isGentle)
        let rows: [(String, String, Bool)]
        switch flow {
        case .whodunit:
            rows = [
                ("The helper", "Someone who has helped the hero all along is responsible.", false),
                ("The staged crime", "The apparent victim arranged it, for a sympathetic reason.", true),
                ("Two acts, one story", "Two unrelated acts looked like one crime.", true),
                ("The hero's hand", "An innocent earlier act of the hero's made it possible.", true),
                ("No crime", "It was an accident or a misunderstanding that someone covered up.", true),
                ("The wrong crime", "Everyone is investigating a cover for a different, smaller secret.", true)
            ]
        case .closedCircle:
            rows = [
                ("The helper", "The person who has been looking after everyone is responsible.", false),
                ("The staged crime", "The apparent victim arranged it, for a sympathetic reason.", true),
                ("The hidden identity", "Someone in the group is not who they said they were.", false),
                ("Two acts, one story", "Two unrelated acts looked like one crime.", true),
                ("The hero's hand", "An innocent earlier act of the hero's made it possible.", true),
                ("No crime", "It was an accident or a misunderstanding that someone covered up.", true)
            ]
        case .coldCase:
            rows = [
                ("The helper", "Someone who is helping the hero reopen the case is responsible.", false),
                ("The willing scapegoat", "The person blamed back then took the blame for someone else, on purpose.", true),
                ("The protected one", "The truth was hidden to protect someone, and the hiding is the crime.", true),
                ("No crime", "It was an accident or a misunderstanding that someone covered up.", true),
                ("The hero's hand", "An innocent earlier act of the hero's, or their family's, made it possible.", true),
                ("The wrong crime", "Everyone investigated the wrong thing, and the real secret is smaller and nearer.", true)
            ]
        case .falselyAccused:
            rows = [
                ("The helper", "Someone who offered to help clear the hero set the hero up.", false),
                ("The staged crime", "No loss was real; someone arranged it to look like one, to bring the hero here.", true),
                ("The friend's hand", "Someone close to the hero did it, believing it would protect the hero.", true),
                ("The hero's hand", "An innocent earlier act of the hero's gave the real culprit the means or the cover.", true),
                ("Two acts, one story", "The hero is guilty of something small, which was used to hide something large.", true),
                ("No crime", "It was a misunderstanding that someone chose not to correct.", true)
            ]
        case .invertedMystery:
            rows = [
                ("The hidden reason", "The reader thinks they know why it was done, and the person responsible acted for a different, sympathetic reason.", true),
                ("The planted detail", "A small ordinary detail shown in the opening act is what gives them away.", true),
                ("The unexpected ally", "Someone the reader did not suspect has known all along and helps the hero.", true),
                ("The hero's hand", "The hero's own earlier act is part of why the person responsible did it.", true),
                ("The wrong target", "The act hurt a different person from the one the person responsible meant to hurt.", false),
                ("The second secret", "The person responsible is hiding something else, which the hero uncovers.", true)
            ]
        default:
            rows = []
        }
        return rows.enumerated().map {
            MysteryRevealKind(id: "\(prefix)-reveal-\($0.offset + 1)", name: $0.element.0, text: $0.element.1, isGentle: $0.element.2)
        }
    }

    static func idPrefix(for flow: StoryFlowKind) -> String {
        switch flow {
        case .whodunit: return "whodunit"
        case .closedCircle: return "circle"
        case .coldCase: return "cold"
        case .falselyAccused: return "accused"
        case .invertedMystery: return "inverted"
        default: return "mystery"
        }
    }
}

// MARK: - Choosing the seed and the reveal kind

/// Chooses a Mystery flow story's opening situation and reveal kind. Pure apart from reading and writing the "last seed
/// used" value for each flow.
enum MysteryFlowPlanner {
    /// The plan for a new Short or Long story that uses `flow`, or nil when the flow has no seeds or kinds.
    static func makePlan(for rich: StoryRichSetupDetails, flow: StoryFlowKind) -> StoryFlowPlan? {
        var generator = SystemRandomNumberGenerator()
        return makePlan(for: rich, flow: flow, lastSeedID: lastSeedID(for: flow), using: &generator)
    }

    /// Same, with the random source and the last seed used passed in (so a test can fix both).
    static func makePlan<G: RandomNumberGenerator>(
        for rich: StoryRichSetupDetails,
        flow: StoryFlowKind,
        lastSeedID: String?,
        using generator: inout G
    ) -> StoryFlowPlan? {
        let seeds = MysteryFlowLibrary.seeds(for: flow)
        var kinds = MysteryFlowLibrary.revealKinds(for: flow)
        guard !seeds.isEmpty, !kinds.isEmpty else { return nil }

        let seed: MysterySeed
        if let forcedID = AppConfig.mysteryTestForcedSeedID, let forced = seeds.first(where: { $0.id == forcedID }) {
            seed = forced
        } else {
            let notLast = seeds.filter { $0.id != lastSeedID }
            guard let picked = (notLast.isEmpty ? seeds : notLast).randomElement(using: &generator) else { return nil }
            seed = picked
        }

        // A Children's story only draws the gentler kinds.
        if rich.isChildrens {
            let gentle = kinds.filter { $0.isGentle }
            if !gentle.isEmpty { kinds = gentle }
        }
        let kind: MysteryRevealKind
        if let forcedID = AppConfig.mysteryTestForcedRevealID, let forced = MysteryFlowLibrary.revealKinds(for: flow).first(where: { $0.id == forcedID }) {
            kind = forced
        } else {
            guard let picked = kinds.randomElement(using: &generator) else { return nil }
            kind = picked
        }

        let plan = StoryFlowPlan(seedID: seed.id, seedText: seed.text, revealID: kind.id, revealName: kind.name, revealText: kind.text)
        if AppConfig.logPlotPrompts {
            print("[PlotPlan] new Mystery flow story: \(flow.displayName) | seed \(seed.id) \"\(seed.text)\" | reveal kind \(kind.id) \(kind.name)")
        }
        return plan
    }

    // MARK: Remembering the last seed

    private static func lastSeedKey(for flow: StoryFlowKind) -> String {
        "mysteryFlowLastSeed.\(flow.rawValue)"
    }

    static func lastSeedID(for flow: StoryFlowKind) -> String? {
        UserDefaults.standard.string(forKey: lastSeedKey(for: flow))
    }

    /// Called once the story has been created and saved, so a failed creation never uses up a seed.
    static func recordUse(of plan: StoryFlowPlan, flow: StoryFlowKind) {
        guard plan.hasOpening, plan.hasRevealKind else { return }
        UserDefaults.standard.set(plan.seedID, forKey: lastSeedKey(for: flow))
    }
}
