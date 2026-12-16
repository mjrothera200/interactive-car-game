import XCTest
@testable import FamilyRoadShow

// MARK: - Genre and sub-genre flow coverage
//
// No network, no OpenAI calls and no device needed (the `FamilyRoadShowLocalTests` scheme, simulator is fine): these read only the
// app's own tables (`GenreFlowLibrary`, `MysteryFlowLibrary`, `GenreCraftDefaults`, `MysteryFlowPromptText`, `SurpriseSeed`) and
// never build a story service or send a request. They check that every genre and every sub-genre is covered by the flows and
// the rules we agreed on 2026-12-04, so a later edit that breaks one fails here instead of in a story:
//
// 1. Every genre and sub-genre is offered at least three flows (the authored fit lists on their own, and what the app offers).
// 2. Every genre has at least four flows (Science Fiction five); Mystery has its five.
// 3. Each sub-genre has at most one recommended ("best for") flow, and when it has one that flow is listed first.
// 4. Fit lists name real sub-genres of their own genre, and every flow case is defined once and every definition has a case.
// 5. Every flow has six well-formed phases that split evenly over a Short Story (12 parts) and a Long Story (24 parts).
// 6. Flow text stays within the length limits that keep the prompt small, and contains none of the words the light rule bans.
// 7. The prompt rules are wired: a light-ending line for each darker genre, the fresh-clue paragraph, Romance ends together.
// 8. Every genre and sub-genre has a Tone and Style recommendation, and none uses Dark, Bleak, Gritty or Sinister.
// 9. Every Surprise Me seed lands on a genre and sub-genre that has flows.
// 10. Mystery: every sub-genre has at least three compatible flows, and every Mystery flow has seeds and reveal kinds.
//
// `ReleaseSwitchesTests` at the bottom is different: it is the pre-App-Store checklist and fails while the test logging is on.

@MainActor
final class GenreFlowCoverageTests: XCTestCase {

    // MARK: Helpers

    private let minimumFlowsPerGenre = 4
    private let phaseCount = 6

    /// Every genre category with no sub-genre chosen, then once per sub-genre.
    private var allSelections: [StoryGenreSelection] {
        StoryGenreCategory.allCases.flatMap { category in
            [StoryGenreSelection(category: category, subgenre: nil)]
                + category.subgenres.map { StoryGenreSelection(category: category, subgenre: $0) }
        }
    }

    private var nonMysteryCategories: [StoryGenreCategory] { StoryGenreCategory.allCases.filter { $0 != .mystery } }

    private func label(_ genre: StoryGenreSelection) -> String {
        "\(genre.category.rawValue) / \(genre.subgenre ?? "(no sub-genre)")"
    }

    private func definitions(in category: StoryGenreCategory) -> [GenreFlowDefinition] {
        GenreFlowLibrary.all.filter { $0.category == category }
    }

    // MARK: 1 and 2. How many flows

    func testSwitchesForTheFlowsAreOn() {
        XCTAssertTrue(AppConfig.genreFlowsEnabled, "Genre flows are switched off, so every genre falls back to the general flows")
        XCTAssertTrue(AppConfig.mysteryFlowsEnabled, "Mystery flows are switched off")
    }

    func testEveryGenreAndSubgenreIsOfferedAtLeastThreeFlows() {
        for genre in allSelections {
            let count = StoryFlowKind.flowChoices(for: genre).count
            XCTAssertGreaterThanOrEqual(count, GenreFlowLibrary.minimumChoices, "\(label(genre)) is offered only \(count) flows")
        }
    }

    func testAuthoredFitListsLeaveAtLeastThreeFlowsWithoutTheSafetyNet() {
        // `GenreFlowLibrary.flows(for:)` adds flows back if a fit list leaves fewer than three. This test looks at the fit lists
        // alone, so a mistake in them is caught instead of being hidden by the safety net.
        for genre in allSelections where genre.category != .mystery {
            let fitting = definitions(in: genre.category).filter { $0.fits(subgenre: genre.subgenre) }
            XCTAssertGreaterThanOrEqual(fitting.count, GenreFlowLibrary.minimumChoices, "\(label(genre)): the fit lists leave \(fitting.count) flows")
        }
    }

    func testEveryGenreHasAtLeastFourFlows() {
        for category in nonMysteryCategories {
            let count = definitions(in: category).count
            XCTAssertGreaterThanOrEqual(count, minimumFlowsPerGenre, "\(category.rawValue) has only \(count) flows (goal: four, three only as an exception)")
        }
    }

    func testMysteryHasItsFiveFlows() {
        XCTAssertEqual(StoryFlowKind.mysteryFlows.count, 5)
    }

    func testFlowChoicesHaveNoDuplicatesAndBelongToTheGenre() {
        for genre in allSelections {
            let choices = StoryFlowKind.flowChoices(for: genre)
            XCTAssertEqual(Set(choices).count, choices.count, "\(label(genre)) lists a flow twice")
            for kind in choices {
                if genre.category == .mystery {
                    XCTAssertTrue(kind.isMysteryFlow, "\(label(genre)) offers \(kind.rawValue), which is not a Mystery flow")
                } else {
                    XCTAssertEqual(GenreFlowLibrary.definition(for: kind)?.category, genre.category, "\(label(genre)) offers \(kind.rawValue), which belongs to another genre")
                }
            }
        }
    }

    // MARK: 3. The recommended flow

    func testEverySubgenreHasAtMostOneRecommendedFlowAndItLeads() {
        for category in nonMysteryCategories {
            for subgenre in category.subgenres {
                let genre = StoryGenreSelection(category: category, subgenre: subgenre)
                let leaders = definitions(in: category).filter { $0.bestFor.contains(subgenre) && $0.fits(subgenre: subgenre) }
                XCTAssertLessThanOrEqual(leaders.count, 1, "\(label(genre)) is recommended by more than one flow: \(leaders.map(\.name))")
                if let leader = leaders.first {
                    XCTAssertEqual(GenreFlowLibrary.flows(for: genre).first, leader.kind, "\(label(genre)): \(leader.name) should be listed first")
                }
            }
        }
    }

    func testTheFirstFlowOfEveryGenreAndSubgenreIsTheRecommendedOne() {
        // The setup screen resets the selection to `flowChoices(for:).first` whenever the genre or sub-genre changes.
        for genre in allSelections {
            let choices = StoryFlowKind.flowChoices(for: genre)
            let expected: StoryFlowKind? = genre.category == .mystery
                ? MysteryFlowLibrary.compatibleFlows(subgenre: genre.subgenre).first
                : GenreFlowLibrary.defaultFlow(for: genre)
            XCTAssertNotNil(choices.first, "\(label(genre)) has no flow to select")
            XCTAssertEqual(choices.first, expected, "\(label(genre)): the selected flow would not be the recommended one")
        }
    }

    func testRandomFlowIsAlwaysOneOfTheOfferedFlows() {
        for genre in allSelections where genre.category != .mystery {
            let offered = GenreFlowLibrary.flows(for: genre)
            for _ in 0..<5 {
                guard let random = GenreFlowLibrary.randomFlow(for: genre) else { return XCTFail("\(label(genre)) has no random flow") }
                XCTAssertTrue(offered.contains(random), "\(label(genre)): random flow \(random.rawValue) is not offered")
            }
        }
    }

    // MARK: 4. The tables agree with each other

    func testFitListsNameRealSubgenresOfTheirOwnGenre() {
        for definition in GenreFlowLibrary.all {
            let real = Set(definition.category.subgenres)
            for name in definition.bestFor + definition.onlyFor + definition.notFor {
                XCTAssertTrue(real.contains(name), "\(definition.name) names \"\(name)\", which is not a \(definition.category.rawValue) sub-genre")
            }
            for name in definition.bestFor {
                XCTAssertTrue(definition.fits(subgenre: name), "\(definition.name) is recommended for \"\(name)\" but not offered to it")
            }
        }
    }

    func testEveryFlowCaseIsDefinedOnceAndEveryDefinitionHasACase() {
        let kinds = GenreFlowLibrary.all.map(\.kind)
        XCTAssertEqual(Set(kinds).count, kinds.count, "A flow case is defined more than once")
        for definition in GenreFlowLibrary.all {
            XCTAssertTrue(definition.kind.isGenreFlow, "\(definition.name) uses a flow case that is not marked as a genre flow")
        }
        for kind in StoryFlowKind.allCases where kind.isGenreFlow && !kind.isMysteryFlow {
            XCTAssertNotNil(GenreFlowLibrary.definition(for: kind), "Flow case \(kind.rawValue) has no definition")
        }
    }

    func testFlowNamesAreUniqueWithinAGenre() {
        for category in nonMysteryCategories {
            let names = definitions(in: category).map(\.name)
            XCTAssertEqual(Set(names).count, names.count, "\(category.rawValue) has two flows with the same name")
        }
    }

    // MARK: 5. Phases

    func testEveryFlowHasSixWellFormedPhases() {
        for kind in StoryFlowKind.allCases where kind.isGenreFlow {
            let phases = kind.phases
            XCTAssertEqual(phases.count, phaseCount, "\(kind.rawValue) has \(phases.count) phases")
            let names = phases.map(\.name)
            XCTAssertEqual(Set(names).count, names.count, "\(kind.rawValue) repeats a phase name")
            for phase in phases {
                XCTAssertFalse(phase.name.trimmingCharacters(in: .whitespaces).isEmpty, "\(kind.rawValue) has an unnamed phase")
                XCTAssertFalse(phase.guidance.trimmingCharacters(in: .whitespaces).isEmpty, "\(kind.rawValue) / \(phase.name) has no guidance")
                XCTAssertFalse(phase.instruction.trimmingCharacters(in: .whitespaces).isEmpty, "\(kind.rawValue) / \(phase.name) has no instruction")
            }
        }
    }

    func testPhasesSplitEvenlyOverAShortAndALongStory() {
        let caps = [StoryType.shortStory.fragmentCap, StoryType.novelette.fragmentCap]
        for kind in StoryFlowKind.allCases where kind.isGenreFlow {
            for cap in caps {
                let ranges = kind.phaseRanges(fragmentCap: cap)
                XCTAssertEqual(ranges.count, phaseCount, "\(kind.rawValue) / \(cap) parts")
                var next = 1
                for entry in ranges {
                    XCTAssertEqual(entry.range.lowerBound, next, "\(kind.rawValue) / \(cap) parts: a gap or overlap before \(entry.phase.name)")
                    XCTAssertEqual(entry.range.count, cap / phaseCount, "\(kind.rawValue) / \(cap) parts: \(entry.phase.name) is not an even share")
                    next = entry.range.upperBound + 1
                }
                XCTAssertEqual(next, cap + 1, "\(kind.rawValue) / \(cap) parts: the phases do not cover every part")
            }
        }
    }

    // MARK: 6. Text limits and the light rule

    func testFlowTextStaysWithinTheLengthLimits() {
        // Generous ceilings (the longest today are about half of each) so the prompt cannot quietly balloon.
        for definition in GenreFlowLibrary.all {
            XCTAssertLessThanOrEqual(definition.name.count, 40, "\(definition.name): name too long")
            XCTAssertLessThanOrEqual(definition.summary.count, 200, "\(definition.name): summary too long")
            XCTAssertLessThanOrEqual(definition.description.count, 1000, "\(definition.name): description too long")
            XCTAssertFalse(definition.summary.isEmpty, "\(definition.name): no summary")
            XCTAssertFalse(definition.description.isEmpty, "\(definition.name): no description")
            for phase in definition.phases {
                XCTAssertLessThanOrEqual(phase.guidance.count, 160, "\(definition.name) / \(phase.name): guidance too long")
                XCTAssertLessThanOrEqual(phase.instruction.count, 520, "\(definition.name) / \(phase.name): instruction too long")
                XCTAssertLessThanOrEqual(phase.longNote.count, 260, "\(definition.name) / \(phase.name): long note too long")
            }
        }
    }

    func testFlowTextHasNoBannedWords() {
        // The light-ending rule: nothing graphic. Words such as "killed" and "death" are allowed only because the flows use them
        // to say they will not happen ("nobody is killed", "never a death"), so they are not in this list.
        let banned = ["corpse", "murder", "torture", "massacre", "suicide", "dead body", "bloodbath"]
        for definition in GenreFlowLibrary.all {
            var text = [definition.name, definition.summary, definition.description]
            for phase in definition.phases { text += [phase.name, phase.guidance, phase.instruction, phase.longNote] }
            let joined = text.joined(separator: " ").lowercased()
            for word in banned {
                XCTAssertFalse(joined.contains(word), "\(definition.name) contains \"\(word)\"")
            }
        }
    }

    func testRomanceFlowsAllEndWithTheTwoTogether() {
        for definition in definitions(in: .romance) {
            let last = definition.phases.last?.instruction.lowercased() ?? ""
            XCTAssertTrue(last.contains("together"), "\(definition.name): the last phase does not end with the two together")
        }
    }

    // MARK: 7. The prompt rules

    func testEveryDarkerGenreHasALightEndingLine() {
        let withLine: [StoryGenreCategory] = [
            .fantasy, .scienceFiction, .horror, .thriller, .crime, .western, .warAndMilitary,
            .historicalFiction, .adventure, .literaryFiction, .drama, .comedy, .mystery
        ]
        let withoutLine: [StoryGenreCategory] = [.romance, .youngAdult, .childrens]
        for category in withLine {
            XCTAssertNotNil(MysteryFlowPromptText.lightEndingLine(for: category), "\(category.rawValue) has no light-ending line")
        }
        for category in withoutLine {
            XCTAssertNil(MysteryFlowPromptText.lightEndingLine(for: category), "\(category.rawValue) should not have a light-ending line")
        }
        // Every category is in exactly one of the two lists, so a new genre cannot be forgotten.
        XCTAssertEqual(Set(withLine + withoutLine), Set(StoryGenreCategory.allCases), "A genre category is in neither list; decide whether it needs a light-ending line")
    }

    func testTheWarLineAllowsBulletsOverheadButNobodyShot() {
        let line = MysteryFlowPromptText.lightEndingLine(for: .warAndMilitary) ?? ""
        XCTAssertTrue(line.contains("bullets can fly overhead"))
        XCTAssertTrue(line.contains("nobody is shot or hit"))
    }

    func testTheInstructionBlockCarriesTheLightLineAndTheFreshClueRule() {
        for category in StoryGenreCategory.allCases {
            for isMystery in [true, false] {
                let block = MysteryFlowPromptText.instructionBlock(isChildrens: false, isRomance: false, isMystery: isMystery, lightEndingCategory: category)
                XCTAssertTrue(block.contains("Choose a fresh central clue"), "\(category.rawValue) (mystery: \(isMystery)): the fresh-clue rule is missing")
                if let line = MysteryFlowPromptText.lightEndingLine(for: category) {
                    XCTAssertTrue(block.contains(line), "\(category.rawValue) (mystery: \(isMystery)): the light-ending line is missing")
                }
            }
        }
    }

    func testTheInstructionBlockSettlesTheTimelineAndGivesTheHeroAFlaw() {
        // Added Dec 4, 2026 after the third Mystery run: one timeline kept throughout, and a plainly stated flaw when the reader gave none.
        for isMystery in [true, false] {
            let block = MysteryFlowPromptText.instructionBlock(isChildrens: false, isRomance: false, isMystery: isMystery, lightEndingCategory: nil)
            XCTAssertTrue(block.contains("Settle the days and times of the main events"), "mystery: \(isMystery): the timeline rule is missing")
            XCTAssertTrue(block.contains("choose one ordinary flaw"), "mystery: \(isMystery): the hero-flaw rule is missing")
        }
        let mystery = MysteryFlowPromptText.instructionBlock(isChildrens: false, isRomance: false, isMystery: true, lightEndingCategory: nil)
        XCTAssertTrue(mystery.contains("work out the full timeline now"), "The Mystery answer paragraph lost its opening-situation timeline rule")
    }

    func testTheHeroMakesTheCaseBeforeTheCulpritAnswersInEveryMysteryReveal() {
        // The reveal phase of each flow (the last phase but one; the last phase of Inverted Mystery, whose reveal is the catch).
        let reveals: [(StoryFlowKind, Int)] = [(.whodunit, 4), (.closedCircle, 4), (.coldCase, 4), (.falselyAccused, 4), (.invertedMystery, 5)]
        for (kind, index) in reveals {
            let phases = kind.phases
            XCTAssertGreaterThan(phases.count, index, "\(kind.rawValue) has fewer phases than expected")
            guard phases.count > index else { continue }
            XCTAssertTrue(phases[index].instruction.contains("The hero makes the case first"), "\(kind.rawValue) / \(phases[index].name): the hero does not make the case first")
        }
    }

    func testTheLastPhaseOfEveryMysteryFlowBringsInNoNewNamedPerson() {
        for kind in StoryFlowKind.mysteryFlows {
            let last = kind.phases.last?.instruction ?? ""
            XCTAssertTrue(last.contains("bring in no new named person"), "\(kind.rawValue): the last phase may introduce a new named person")
        }
    }

    func testARomanceStoryIsToldItEndsTogether() {
        let block = MysteryFlowPromptText.instructionBlock(isChildrens: false, isRomance: true, isMystery: false, lightEndingCategory: nil)
        XCTAssertTrue(block.contains("together as a couple"))
    }

    func testRomanceStoriesAreToldToShowTheTwoEnjoyingEachOtherAndTheBreakCostsSomething() {
        // Dec 6, 2026 (Romance pilot): the two were drawn together but the reader never saw them simply enjoy each other,
        // the break was mild and the ending never said what they were to each other.
        let block = MysteryFlowPromptText.instructionBlock(isChildrens: false, isRomance: true, isMystery: false, lightEndingCategory: nil)
        XCTAssertTrue(block.contains("genuinely enjoy each other's company"))
        XCTAssertTrue(block.contains("contradicts what they assumed"))
        XCTAssertTrue(block.contains("play at least one full scene of the two together before skipping any time"))
        XCTAssertTrue(block.contains("private joke, habit or phrase that comes back at the end"))
        XCTAssertTrue(block.contains("wonder whether they will find their way back"))
        XCTAssertTrue(block.contains("the story names them a couple"))
        for definition in definitions(in: .romance) {
            let all = definition.phases.map { $0.instruction.lowercased() }
            XCTAssertTrue(all.contains { $0.contains("joke") }, "\(definition.name): no joke or habit of their own")
            XCTAssertTrue(all.contains { $0.contains("contradict") }, "\(definition.name): no surprise about the other")
            XCTAssertTrue((definition.phases.last?.instruction ?? "").contains("names them a couple"), "\(definition.name): the ending does not name them a couple")
            XCTAssertTrue((definition.phases.last?.instruction ?? "").contains("back"), "\(definition.name): the ending has no callback")
            XCTAssertTrue((definition.phases.last?.instruction ?? "").contains("one full scene"), "\(definition.name): the ending does not ask for a full scene together")
        }
        XCTAssertTrue(PlotPromptText.romanceEndingIdeasNote.contains("together and happy"))
    }

    // MARK: 7b. Opposition, peril and the new-direction suggestion (Dec 5, 2026)

    func testEveryFlowStoryIsToldTheOppositionActsAndGivesNothingForFree() {
        for category in StoryGenreCategory.allCases {
            for isMystery in [true, false] {
                let block = MysteryFlowPromptText.instructionBlock(isChildrens: false, isRomance: false, isMystery: isMystery, lightEndingCategory: category)
                XCTAssertTrue(block.contains("The opposition."), "\(category.rawValue) (mystery: \(isMystery)): the opposition rule is missing")
                XCTAssertTrue(block.contains("It gives nothing because it is asked"), "\(category.rawValue) (mystery: \(isMystery)): the opposition no longer gives nothing for free")
            }
        }
    }

    func testPhysicalPerilGenresGetThePerilLineAndTheFeelingGenresDoNot() {
        let withPeril: [StoryGenreCategory] = [
            .fantasy, .scienceFiction, .adventure, .thriller, .horror, .warAndMilitary, .western, .crime, .historicalFiction, .mystery
        ]
        let withoutPeril: [StoryGenreCategory] = [.romance, .youngAdult, .childrens, .literaryFiction, .drama, .comedy]
        for category in withPeril {
            let line = MysteryFlowPromptText.perilLine(for: category) ?? ""
            XCTAssertTrue(line.contains("Make the danger real."), "\(category.rawValue) has no peril line")
            XCTAssertTrue(line.contains("Nobody is killed or seriously hurt."), "\(category.rawValue): the peril line does not keep the guardrail")
            let block = MysteryFlowPromptText.instructionBlock(isChildrens: false, isRomance: false, isMystery: false, lightEndingCategory: category)
            XCTAssertTrue(block.contains(line), "\(category.rawValue): the peril line is not in the instructions")
        }
        for category in withoutPeril {
            XCTAssertNil(MysteryFlowPromptText.perilLine(for: category), "\(category.rawValue) should not have a peril line")
        }
        XCTAssertEqual(Set(withPeril + withoutPeril), Set(StoryGenreCategory.allCases), "A genre category is in neither list; decide whether it needs a peril line")
    }

    func testPerilLinesHaveNoBannedWords() {
        let banned = ["corpse", "murder", "torture", "massacre", "suicide", "dead body", "bloodbath", "blood", "gore", "wound"]
        for category in StoryGenreCategory.allCases {
            guard let line = MysteryFlowPromptText.perilLine(for: category)?.lowercased() else { continue }
            for word in banned {
                XCTAssertFalse(line.contains(word), "\(category.rawValue): the peril line contains \"\(word)\"")
            }
        }
    }

    func testTheWarPerilLineStillLeavesNobodyHit() {
        // The War light line says nobody is shot or hit; the peril line must not undo that with a wound.
        let war = MysteryFlowPromptText.instructionBlock(isChildrens: false, isRomance: false, isMystery: false, lightEndingCategory: .warAndMilitary)
        XCTAssertTrue(war.contains("nobody is shot or hit"))
        XCTAssertTrue(war.contains("Nobody is killed or seriously hurt."))
    }

    func testAChildrensStoryGetsASmallScareAndNotRealPeril() {
        let block = MysteryFlowPromptText.instructionBlock(isChildrens: true, isRomance: false, isMystery: false, lightEndingCategory: nil)
        XCTAssertTrue(block.contains("one small scare"))
        XCTAssertFalse(block.contains("Make the danger real."))
        // Even a Children's story in a genre that has a peril line gets only the small scare.
        let fantasy = MysteryFlowPromptText.instructionBlock(isChildrens: true, isRomance: false, isMystery: false, lightEndingCategory: .fantasy)
        XCTAssertTrue(fantasy.contains("one small scare"))
        XCTAssertFalse(fantasy.contains("Make the danger real."))
    }

    func testFantasyAdventureAndSciFiFlowsPutTheHeroInDangerTwice() {
        let markers = ["Include a close call", "Include a small scare", "Make the danger physical and immediate", "real risk that the hero and a friend"]
        for category in [StoryGenreCategory.fantasy, .adventure, .scienceFiction] {
            for definition in definitions(in: category) {
                let count = definition.phases.filter { phase in markers.contains { phase.instruction.contains($0) } }.count
                XCTAssertGreaterThanOrEqual(count, 2, "\(definition.name) (\(category.rawValue)) has \(count) phases that put the hero in danger; expected at least 2")
            }
        }
    }

    func testTheNewDirectionSuggestionIsSomethingTheHeroDoesAndNeverAFavorAsked() {
        XCTAssertTrue(PlotPromptText.suggestionsField.contains("It is never a favor asked of someone"))
        XCTAssertTrue(PlotPromptText.suggestionsField.contains("does not begin with \"Ask\""))
        XCTAssertTrue(PlotPromptText.suggestionsField.contains("never start two with the same word (a name or a pronoun such as \"He\" or \"She\" counts as a word)"))
    }

    // MARK: 7c. The antagonist and the strange premise (Dec 5, 2026)

    func testAdventureTypeGenresAreToldTheMainOpponentIsAliveAndTheFeelingGenresAreNot() {
        let withAntagonist: [StoryGenreCategory] = [
            .fantasy, .scienceFiction, .adventure, .thriller, .horror, .crime, .western, .warAndMilitary, .historicalFiction
        ]
        let without: [StoryGenreCategory] = [.mystery, .romance, .youngAdult, .childrens, .literaryFiction, .drama, .comedy]
        for category in withAntagonist {
            let line = MysteryFlowPromptText.antagonistLine(for: category) ?? ""
            XCTAssertTrue(line.contains("The antagonist."), "\(category.rawValue) has no antagonist line")
            XCTAssertTrue(line.contains("someone or something alive"), "\(category.rawValue): the antagonist must be alive")
            XCTAssertTrue(line.contains("never the main opponent"), "\(category.rawValue): weather and landscape must not be the main opponent")
            let block = MysteryFlowPromptText.instructionBlock(isChildrens: false, isRomance: false, isMystery: false, lightEndingCategory: category)
            XCTAssertTrue(block.contains(line), "\(category.rawValue): the antagonist line is not in the instructions")
            // It sits straight after the opposition paragraph, so the two read as one idea.
            let opposition = block.range(of: "The opposition.")?.lowerBound
            let antagonist = block.range(of: "The antagonist.")?.lowerBound
            XCTAssertNotNil(opposition); XCTAssertNotNil(antagonist)
            if let opposition, let antagonist { XCTAssertLessThan(opposition, antagonist) }
            // A Children's story in the same genre keeps its gentle rules and gets no antagonist line.
            let kids = MysteryFlowPromptText.instructionBlock(isChildrens: true, isRomance: false, isMystery: false, lightEndingCategory: category)
            XCTAssertFalse(kids.contains("The antagonist."), "\(category.rawValue): a Children's story should not get the antagonist line")
        }
        for category in without {
            XCTAssertNil(MysteryFlowPromptText.antagonistLine(for: category), "\(category.rawValue) should not have an antagonist line")
        }
        XCTAssertEqual(Set(withAntagonist + without), Set(StoryGenreCategory.allCases), "A genre category is in neither list; decide whether it needs an antagonist line")
        // A Mystery flow story has its culprit and never gets the line.
        let mystery = MysteryFlowPromptText.instructionBlock(isChildrens: false, isRomance: false, isMystery: true, lightEndingCategory: .mystery)
        XCTAssertFalse(mystery.contains("The antagonist."))
    }

    func testTheAntagonistIsOvercomeAtTheEndAndFourFlowsAreExempt() {
        let line = MysteryFlowPromptText.antagonistLine(for: .fantasy) ?? ""
        XCTAssertTrue(line.contains("By the end the hero overcomes the opponent by their own choice, at a real cost"))
        let exempt: Set<StoryFlowKind> = [.adventureAgainstTheWild, .adventureExpedition, .sciFiOutOfTheAshes, .sciFiCrisisAboard]
        let antagonistCategories: [StoryGenreCategory] = [
            .fantasy, .scienceFiction, .adventure, .thriller, .horror, .crime, .western, .warAndMilitary, .historicalFiction
        ]
        for category in antagonistCategories {
            for definition in definitions(in: category) {
                let applies = MysteryFlowPromptText.antagonistApplies(flow: definition.kind, category: category, isChildrens: false, isMystery: false)
                XCTAssertEqual(applies, !exempt.contains(definition.kind), "\(definition.name): antagonist rule \(applies ? "applies" : "does not apply")")
                let block = MysteryFlowPromptText.instructionBlock(isChildrens: false, isRomance: false, isMystery: false, lightEndingCategory: category, flow: definition.kind)
                XCTAssertEqual(block.contains("The antagonist."), applies, "\(definition.name): the instruction block and the rule disagree")
            }
        }
        // Mystery, Children's and the feelings genres never apply it.
        XCTAssertFalse(MysteryFlowPromptText.antagonistApplies(flow: .fantasyQuest, category: .fantasy, isChildrens: true, isMystery: false))
        XCTAssertFalse(MysteryFlowPromptText.antagonistApplies(flow: nil, category: .mystery, isChildrens: false, isMystery: true))
        XCTAssertFalse(MysteryFlowPromptText.antagonistApplies(flow: .romanceSlowBurn, category: .romance, isChildrens: false, isMystery: false))
    }

    func testPartsOneAndTwoAndTheEndingRemindTheModelAboutTheOpponent() {
        let phase = StoryFlowPhase(name: "The Charge", guidance: "g", instruction: "Do the work.")
        func note(_ part: Int, ending: Bool = false, antagonist: Bool = true) -> String {
            MysteryFlowPromptText.partNote(phase: phase, partNumber: part, fragmentCap: 12, phasePosition: nil, isEnding: ending, isMystery: false, antagonist: antagonist)
        }
        XCTAssertTrue(note(1).contains("Bring in the opponent: say plainly who or what it is"))
        XCTAssertTrue(note(2).contains("Show the opponent acting"))
        XCTAssertFalse(note(5).contains("opponent"))
        XCTAssertTrue(note(12, ending: true).contains("Show the opponent overcome by the hero's own choice"))
        XCTAssertFalse(note(1, antagonist: false).contains("opponent"))
    }

    func testAntagonistLinesHaveNoBannedWords() {
        let banned = ["corpse", "murder", "torture", "massacre", "suicide", "dead body", "bloodbath", "blood", "gore", "wound", "kill"]
        for category in StoryGenreCategory.allCases {
            guard let line = MysteryFlowPromptText.antagonistLine(for: category)?.lowercased() else { continue }
            for word in banned {
                XCTAssertFalse(line.contains(word), "\(category.rawValue): the antagonist line contains \"\(word)\"")
            }
        }
    }

    func testEveryStoryIsToldToSayWhatAStrangeThingIsBeforeUsingItsName() {
        for category in StoryGenreCategory.allCases {
            for isMystery in [true, false] {
                let block = MysteryFlowPromptText.instructionBlock(isChildrens: false, isRomance: false, isMystery: isMystery, lightEndingCategory: category)
                XCTAssertTrue(block.contains("When the trouble is something strange, say in the first two sentences what it is"), "\(category.rawValue) (mystery: \(isMystery)): the strange-premise rule is missing")
                XCTAssertTrue(block.contains("never use a name as if the reader already knew it"))
            }
        }
    }

    // MARK: 7d. Six wording fixes after the third Fantasy run (Dec 5, 2026)

    func testEveryFlowStoryIsToldTheOppositionChangesItsMoveAndKeepsItsAimUntilTheTurn() {
        for category in StoryGenreCategory.allCases {
            for isMystery in [true, false] {
                let block = MysteryFlowPromptText.instructionBlock(isChildrens: false, isRomance: false, isMystery: isMystery, lightEndingCategory: category)
                XCTAssertTrue(block.contains("It pushes back in a different way each part, never the same move two parts running"), "\(category.rawValue) (mystery: \(isMystery))")
                XCTAssertTrue(block.contains("What it wants stays the same until the turn"), "\(category.rawValue) (mystery: \(isMystery))")
            }
        }
    }

    func testTheHeroFlawIsShownAtMostThreeTimes() {
        for isMystery in [true, false] {
            let block = MysteryFlowPromptText.instructionBlock(isChildrens: false, isRomance: false, isMystery: isMystery, lightEndingCategory: nil)
            XCTAssertTrue(block.contains("show it at most three times in the whole story"), "mystery: \(isMystery)")
            XCTAssertFalse(block.contains("let it cost the hero something in the middle"), "mystery: \(isMystery): the old flaw wording is still there")
        }
    }

    func testEachPerilLineAsksForADifferentKindOfDangerAndNoLongerLeadsWithTheLedge() {
        for category in StoryGenreCategory.allCases {
            guard let line = MysteryFlowPromptText.perilLine(for: category) else { continue }
            XCTAssertTrue(line.contains("Make each danger a different kind from the last"), "\(category.rawValue)")
            XCTAssertFalse(line.contains("hanging on by their hands"), "\(category.rawValue): the copied example is back")
        }
    }

    func testEveryDangerHasACauseAndTheOpponentIsHeldToAccount() {
        // Dec 6, 2026 (Thriller pilot): the runaway truck and the stage fire came from nowhere, and the opponent was only
        // "taken off the hearings". Dangers now need a stated cause, and the opponent's fate must be plain.
        for category in StoryGenreCategory.allCases {
            guard let line = MysteryFlowPromptText.perilLine(for: category) else { continue }
            XCTAssertTrue(line.contains("Every danger comes out of the story's problem"), "\(category.rawValue)")
            XCTAssertTrue(line.contains("make each danger their doing, or at least the first one"), "\(category.rawValue)")
            XCTAssertTrue(line.contains("Never a bare accident that no one caused"), "\(category.rawValue)")
        }
        let antagonist = MysteryFlowPromptText.antagonistLine(for: .thriller) ?? ""
        XCTAssertTrue(antagonist.contains("what becomes of the opponent and of anyone who helped it"))
        XCTAssertTrue(antagonist.contains("caught and charged, put under investigation, removed from power"))
        let phase = StoryFlowPhase(name: "The Charge", guidance: "g", instruction: "Do the work.")
        let ending = MysteryFlowPromptText.partNote(phase: phase, partNumber: 12, fragmentCap: 12, phasePosition: nil, isEnding: true, isMystery: false, antagonist: true)
        XCTAssertTrue(ending.contains("what became of it and of anyone who helped it"))
        XCTAssertTrue(PlotPromptText.endingIdeasParagraph.contains("every idea must also say what becomes of them"))
        let fallout = GenreFlowLibrary.definition(for: .thrillerConspiracy)?.phases.last?.instruction ?? ""
        XCTAssertTrue(fallout.contains("Say plainly what happens to each person responsible"))
    }

    func testTitleAndEndingPromptsNameTheRealGenre() {
        // Dec 6, 2026: the title prompt called a Thriller "this mystery story" because it used the old coarse theme.
        var context = StoryTitleContext(theme: .mystery, heroName: "Greg", setting: "Washington", fullText: "x")
        XCTAssertEqual(context.genreWord, "mystery")
        context.genreName = "Thriller"
        XCTAssertEqual(context.genreWord, "thriller")
        context.genreName = "Science Fiction"
        XCTAssertEqual(context.genreWord, "science fiction")
    }

    func testEveryPartAfterTheSecondAsksHowMuchTimeIsLeftIfThereIsADeadline() {
        for part in [3, 6, 9, 11] {
            let text = MysteryFlowPromptText.stakesReminder(partNumber: part, isEnding: false, isMystery: false)
            XCTAssertTrue(text.contains("If there is a deadline, say how much time is left only when it has changed"), "part \(part)")
        }
    }

    func testTheSuggestionsNoLongerEndInATackedOnRiskingClause() {
        let text = PlotPromptText.suggestionsField
        XCTAssertFalse(text.contains("puts at risk"))
        XCTAssertFalse(text.contains("knowing the town loses its land"))
        XCTAssertTrue(text.contains("never by ending with a tacked-on clause"))
        XCTAssertTrue(text.contains("\"even if\""))
        XCTAssertTrue(text.contains("never start one with \"Instead\" or \"Rather than\""))
        XCTAssertTrue(text.contains("Vary the shape of the three"))
        XCTAssertTrue(text.contains("never start two with the same word (a name or a pronoun such as \"He\" or \"She\" counts as a word)"))
        XCTAssertFalse(text.contains("never start one with the hero's name"))
    }

    // MARK: 7e. Examples in the prompts (Dec 5, 2026)
    // One example gets copied closely, so each example in a story's instructions comes in several shapes, and none of the
    // ones that showed up in three Fantasy stories (a sister, a village at stake, a key, a river or harbour) is left.

    func testTheExamplesInTheInstructionsAreVariedAndNoLongerSeedASisterAVillageOrWater() {
        for category in StoryGenreCategory.allCases {
            for isMystery in [true, false] {
                let block = MysteryFlowPromptText.instructionBlock(isChildrens: false, isRomance: false, isMystery: isMystery, lightEndingCategory: category)
                for gone in ["Amos's sister", "seed-vault", "village will starve", "her brother will be blamed", "harbour master", "Low Bridge", "across the river", "Pruitt"] {
                    XCTAssertFalse(block.contains(gone), "\(category.rawValue) (mystery: \(isMystery)): the example \"\(gone)\" is still in the instructions")
                }
                XCTAssertTrue(block.contains("a stranger who knew the old road"), "\(category.rawValue): the person examples are not varied")
            }
        }
        let genre = MysteryFlowPromptText.instructionBlock(isChildrens: false, isRomance: false, isMystery: false, lightEndingCategory: .fantasy)
        XCTAssertTrue(genre.contains("Kell must warn the outpost") && genre.contains("Imre must finish the bridge design") && genre.contains("Sol must reach the station"))
        let mystery = MysteryFlowPromptText.instructionBlock(isChildrens: false, isRomance: false, isMystery: true, lightEndingCategory: .mystery)
        XCTAssertTrue(mystery.contains("Mara must learn who poisoned the prize orchard") && mystery.contains("Jonas must find out who has been opening the museum"))
    }

    func testTheSuggestionAndEndingExamplesAreVaried() {
        XCTAssertTrue(PlotPromptText.suggestionsField.contains("She finds the missing foreman's cap"))
        XCTAssertTrue(PlotPromptText.suggestionsField.contains("The twins swap coats at the gate"))
        XCTAssertTrue(PlotPromptText.endingIdeasParagraph.contains("The hero hands the prize to the person who needed it most"))
    }

    func testAGenreFlowStoryHasNoOpeningSeed() {
        XCTAssertFalse(StoryFlowPlan.genreFlow.hasOpening, "The plain genre-flow marker must not carry a seed")
    }

    // MARK: 8. Tone and style defaults

    func testEveryGenreAndSubgenreHasAToneAndStyleRecommendation() {
        let tooDark: Set<StoryToneDescriptor> = [.dark, .bleak, .gritty, .sinister]
        for genre in allSelections {
            let defaults = GenreCraftDefaults.recommended(for: genre)
            XCTAssertFalse(defaults.tones.isEmpty, "\(label(genre)) has no recommended tone")
            XCTAssertLessThanOrEqual(defaults.tones.count, 3, "\(label(genre)) recommends too many tones")
            XCTAssertEqual(Set(defaults.tones).count, defaults.tones.count, "\(label(genre)) repeats a tone")
            XCTAssertTrue(Set(defaults.tones).isDisjoint(with: tooDark), "\(label(genre)) recommends a tone the light rule dropped: \(defaults.tones)")
        }
    }

    // MARK: 9. Surprise Me

    func testEverySurpriseSeedLandsOnAGenreWithFlows() {
        for seed in SurpriseSeed.all {
            let genre = StoryGenreSelection(category: seed.category, subgenre: seed.subgenre)
            let count = StoryFlowKind.flowChoices(for: genre).count
            XCTAssertGreaterThanOrEqual(count, GenreFlowLibrary.minimumChoices, "Seed \(seed.id) (\(label(genre))) has only \(count) flows")
        }
    }

    // MARK: 10. Mystery

    func testEveryMysterySubgenreHasAtLeastThreeCompatibleFlows() {
        let subgenres: [String?] = [nil] + StoryGenreCategory.mystery.subgenres.map { Optional($0) }
        for subgenre in subgenres {
            let flows = MysteryFlowLibrary.compatibleFlows(subgenre: subgenre)
            XCTAssertGreaterThanOrEqual(flows.count, GenreFlowLibrary.minimumChoices, "Mystery / \(subgenre ?? "(no sub-genre)") has only \(flows.count) compatible flows")
        }
    }

    func testEveryMysteryFlowHasSeedsAndRevealKinds() {
        for flow in StoryFlowKind.mysteryFlows {
            XCTAssertFalse(MysteryFlowLibrary.seeds(for: flow).isEmpty, "\(flow.rawValue) has no opening seeds")
            XCTAssertFalse(MysteryFlowLibrary.revealKinds(for: flow).isEmpty, "\(flow.rawValue) has no reveal kinds")
            let seedIDs = MysteryFlowLibrary.seeds(for: flow).map(\.id)
            XCTAssertEqual(Set(seedIDs).count, seedIDs.count, "\(flow.rawValue) repeats a seed ID")
            let revealIDs = MysteryFlowLibrary.revealKinds(for: flow).map(\.id)
            XCTAssertEqual(Set(revealIDs).count, revealIDs.count, "\(flow.rawValue) repeats a reveal ID")
        }
    }
}

// MARK: - Before an App Store build
//
// Not a coverage test: the pre-submission checklist. It FAILS on purpose while the test logging is on or a test override is
// set, so run it (and see it pass) before archiving a release build. Run it alone; it does not call OpenAI either.

@MainActor
final class ReleaseSwitchesTests: XCTestCase {

    func testDebugLoggingIsOffAndTestOverridesAreCleared() {
        XCTAssertFalse(AppConfig.logPlotPrompts, "logPlotPrompts is on")
        XCTAssertFalse(AppConfig.logRawAIRequests, "logRawAIRequests is on")
        XCTAssertFalse(AppConfig.logRawAIResponses, "logRawAIResponses is on")
        XCTAssertFalse(AppConfig.logAIUsageCSV, "logAIUsageCSV is on")
        XCTAssertNil(AppConfig.mysteryTestForcedSeedID, "mysteryTestForcedSeedID is set")
        XCTAssertNil(AppConfig.mysteryTestForcedRevealID, "mysteryTestForcedRevealID is set")
        XCTAssertNil(AppConfig.genreSeedTestForcedID, "genreSeedTestForcedID is set")
        XCTAssertTrue(AppConfig.genreSeedsEnabled, "The genre seeds switch is off")
        XCTAssertTrue(AppConfig.genreFlowsEnabled && AppConfig.mysteryFlowsEnabled, "A flow switch is off")
    }

    // MARK: 7f. Scheduled danger, long-phase cues, one stated rule (Dec 7, 2026, after the Horror Long Story)

    func testThePerilLineSaysWhatDangerIsAndTheAppSaysWhen() {
        for category in StoryGenreCategory.allCases {
            guard let line = MysteryFlowPromptText.perilLine(for: category) else { continue }
            XCTAssertFalse(line.contains("first half and again near the end"), "\(category.rawValue): the old timing is still in the standing line")
            XCTAssertTrue(line.contains("The app marks the parts in which the hero is in danger"), "\(category.rawValue)")
        }
    }

    func testDangerPartsAreScheduledByLengthAndGenre() {
        XCTAssertEqual(MysteryFlowPromptText.perilParts(fragmentCap: 12, category: .horror, isChildrens: false), [4, 10])
        XCTAssertEqual(MysteryFlowPromptText.perilParts(fragmentCap: 24, category: .horror, isChildrens: false), [3, 9, 15, 20])
        XCTAssertEqual(MysteryFlowPromptText.perilParts(fragmentCap: 12, category: .mystery, isChildrens: false), [6])
        XCTAssertEqual(MysteryFlowPromptText.perilParts(fragmentCap: 24, category: .mystery, isChildrens: false), [12])
        // Children's stories, and genres that run on feelings, get nothing.
        XCTAssertTrue(MysteryFlowPromptText.perilParts(fragmentCap: 12, category: .fantasy, isChildrens: true).isEmpty)
        for category in [StoryGenreCategory.romance, .drama, .literaryFiction, .comedy, .youngAdult, .childrens] {
            XCTAssertTrue(MysteryFlowPromptText.perilParts(fragmentCap: 12, category: category, isChildrens: false).isEmpty, category.rawValue)
        }
        // Never the opening, never the ending, and a Long Story never gets one in its closing phase (parts 21 to 24).
        for category in StoryGenreCategory.allCases {
            for cap in [12, 24] {
                for part in MysteryFlowPromptText.perilParts(fragmentCap: cap, category: category, isChildrens: false) {
                    XCTAssertGreaterThan(part, 2)
                    XCTAssertLessThan(part, cap - (cap > 12 ? 3 : 1))
                }
            }
        }
    }

    func testTheDangerSentenceIsOnlyOnAScheduledPartAndNeverOnTheEnding() {
        let phase = StoryFlowPhase(name: "The Charge", guidance: "g", instruction: "Do the work.")
        let on = MysteryFlowPromptText.partNote(phase: phase, partNumber: 4, fragmentCap: 12, phasePosition: nil, isEnding: false, isMystery: false, antagonist: true, perilPart: true)
        XCTAssertTrue(on.contains(MysteryFlowPromptText.perilPartSentence))
        let off = MysteryFlowPromptText.partNote(phase: phase, partNumber: 5, fragmentCap: 12, phasePosition: nil, isEnding: false, isMystery: false, antagonist: true, perilPart: false)
        XCTAssertFalse(off.contains("sudden physical danger"))
        let ending = MysteryFlowPromptText.partNote(phase: phase, partNumber: 12, fragmentCap: 12, phasePosition: nil, isEnding: true, isMystery: false, antagonist: true, perilPart: true)
        XCTAssertFalse(ending.contains("sudden physical danger"))
    }

    func testMiddlePartsOfALongPhaseGetADifferentJob() {
        let phase = StoryFlowPhase(name: "Splintering", guidance: "g", instruction: "Do the work.")
        let second = MysteryFlowPromptText.partNote(phase: phase, partNumber: 10, fragmentCap: 24, phasePosition: (index: 2, count: 4), isEnding: false, isMystery: false)
        let third = MysteryFlowPromptText.partNote(phase: phase, partNumber: 11, fragmentCap: 24, phasePosition: (index: 3, count: 4), isEnding: false, isMystery: false)
        XCTAssertTrue(second.contains("complicate or escalate it"))
        XCTAssertTrue(third.contains("change the situation with a loss, a reveal or a move to a new place"))
        // A Short Story keeps the plain wording.
        let short = MysteryFlowPromptText.partNote(phase: phase, partNumber: 10, fragmentCap: 12, phasePosition: (index: 2, count: 3), isEnding: false, isMystery: false)
        XCTAssertTrue(short.contains("carry its work forward."))
        XCTAssertFalse(short.contains("complicate or escalate"))
    }

    func testTheThreatsRuleIsStatedOnceAndKept() {
        for isMystery in [true, false] {
            let block = MysteryFlowPromptText.instructionBlock(isChildrens: false, isRomance: false, isMystery: isMystery, lightEndingCategory: nil)
            XCTAssertTrue(block.contains("state the rule plainly once, early, and keep it the same afterward"), "mystery: \(isMystery)")
        }
    }
}
