import XCTest
@testable import FamilyRoadShow

// MARK: - Genre seeds (the central trouble drawn for a genre-flow story)
//
// No network and no OpenAI calls (the `FamilyRoadShowLocalTests` scheme, simulator is fine). They read only `GenreSeedLibrary`,
// `GenreSeedPlanner` and the premise line, and check the rules agreed on 2026-12-05 (`other/genre-seeds-pack-v1.md`):
//
// 1. Every genre flow has at least six seeds that fit it.
// 2. Seed ids are unique, every seed has text of at most 40 words, and none uses the words the pack bans.
// 3. A seed only lists flows of its own genre, and never mixes a flow with a living opponent with one that has none.
// 4. Gentle seeds: a genre either has none (Romance, Thriller, Crime, Western, War & Military) or at least three per flow.
// 5. The draw avoids the last three seeds, falls back when that leaves none, honours a forced id, and gives a Children's
//    secondary genre only gentle seeds (none in a genre without them).
// 6. The recent list keeps three, newest last, with no repeats.
// 7. The premise carries the central trouble only when the plan has one, and a Mystery plan is untouched.

private struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

@MainActor
final class GenreSeedTests: XCTestCase {

    private let minimumSeedsPerFlow = 6
    private let minimumGentlePerFlow = 3
    private let genresWithoutGentleSeeds: Set<StoryGenreCategory> = [.romance, .thriller, .crime, .western, .warAndMilitary]

    private var genreFlows: [StoryFlowKind] {
        StoryFlowKind.allCases.filter { GenreFlowLibrary.definition(for: $0) != nil }
    }

    private var categoriesWithSeeds: [StoryGenreCategory] {
        StoryGenreCategory.allCases.filter { !GenreSeedLibrary.seeds(for: $0).isEmpty }
    }

    override func tearDown() {
        AppConfig.genreSeedTestForcedID = nil
        AppConfig.genreSeedsEnabled = true
        super.tearDown()
    }

    // MARK: 1. Coverage

    func testEveryGenreFlowHasAtLeastSixSeeds() {
        XCTAssertEqual(genreFlows.count, 61)
        for flow in genreFlows {
            let n = GenreSeedLibrary.seeds(for: flow).count
            XCTAssertGreaterThanOrEqual(n, minimumSeedsPerFlow, "\(flow.displayName) has only \(n) seeds")
        }
    }

    func testEveryGenreWithFlowsHasSeedsAndMysteryHasNone() {
        let genres = Set(genreFlows.compactMap { GenreFlowLibrary.definition(for: $0)?.category })
        XCTAssertEqual(genres.count, 15)
        for genre in genres {
            XCTAssertFalse(GenreSeedLibrary.seeds(for: genre).isEmpty, "\(genre.rawValue) has no seeds")
        }
        XCTAssertTrue(GenreSeedLibrary.seeds(for: .mystery).isEmpty, "Mystery uses its own seeds (MysteryFlows.swift)")
    }

    // MARK: 2. Well-formed seeds

    func testSeedIdsAreUniqueAndTextIsWellFormed() {
        var seen = Set<String>()
        let banned = ["water", "sister", "village"]
        for category in categoriesWithSeeds {
            for seed in GenreSeedLibrary.seeds(for: category) {
                XCTAssertTrue(seen.insert(seed.id).inserted, "Duplicate seed id \(seed.id)")
                let words = seed.text.split(separator: " ").count
                XCTAssertGreaterThan(words, 5, "\(seed.id) is too short")
                XCTAssertLessThanOrEqual(words, 40, "\(seed.id) is \(words) words")
                XCTAssertTrue(seed.text.hasSuffix("."), "\(seed.id) does not end with a full stop")
                for word in banned {
                    XCTAssertFalse(seed.text.lowercased().contains(word), "\(seed.id) contains \"\(word)\"")
                }
                XCTAssertFalse(seed.flows.isEmpty, "\(seed.id) lists no flows")
            }
        }
    }

    // MARK: 3. Fit

    func testSeedsListOnlyFlowsOfTheirOwnGenre() {
        for category in categoriesWithSeeds {
            for seed in GenreSeedLibrary.seeds(for: category) {
                for flow in seed.flows {
                    XCTAssertEqual(GenreFlowLibrary.definition(for: flow)?.category, category, "\(seed.id) lists \(flow.displayName)")
                }
            }
        }
    }

    func testNoSeedMixesFlowsWithAndWithoutALivingOpponent() {
        for category in categoriesWithSeeds {
            for seed in GenreSeedLibrary.seeds(for: category) {
                let living = Set(seed.flows.map { $0.hasLivingAntagonist })
                XCTAssertEqual(living.count, 1, "\(seed.id) mixes flows with and without a living antagonist")
            }
        }
    }

    // MARK: 4. Gentle seeds

    func testGentleSeedsPerGenre() {
        for category in categoriesWithSeeds {
            let all = GenreSeedLibrary.seeds(for: category)
            if genresWithoutGentleSeeds.contains(category) {
                XCTAssertTrue(all.allSatisfy { !$0.isGentle }, "\(category.rawValue) is expected to have no gentle seeds")
                continue
            }
            for flow in genreFlows where GenreFlowLibrary.definition(for: flow)?.category == category {
                let gentle = GenreSeedLibrary.seeds(for: flow).filter { $0.isGentle }.count
                XCTAssertGreaterThanOrEqual(gentle, minimumGentlePerFlow, "\(flow.displayName) has \(gentle) gentle seeds")
            }
        }
        // Children's Fiction is gentle all the way through.
        XCTAssertTrue(GenreSeedLibrary.seeds(for: .childrens).allSatisfy { $0.isGentle })
    }

    // MARK: 5. The draw

    func testDrawAvoidsTheLastThreeSeeds() {
        let flow = StoryFlowKind.fantasyQuest
        let all = GenreSeedLibrary.seeds(for: flow).map { $0.id }
        XCTAssertGreaterThan(all.count, 4)
        let recent = Array(all.prefix(3))
        var generator = SeededGenerator(state: 1)
        for _ in 0..<200 {
            let seed = GenreSeedPlanner.pick(flow: flow, category: .fantasy, childrens: false, recentIDs: recent, using: &generator)
            XCTAssertNotNil(seed)
            XCTAssertFalse(recent.contains(seed?.id ?? ""), "A recent seed was drawn again")
        }
    }

    func testDrawStillPicksWhenEverySeedIsRecent() {
        let flow = StoryFlowKind.fantasyQuest
        let all = GenreSeedLibrary.seeds(for: flow).map { $0.id }
        var generator = SeededGenerator(state: 2)
        // A recent list longer than the three remembered still leaves seeds to draw, and the newest is avoided.
        let seed = GenreSeedPlanner.pick(flow: flow, category: .fantasy, childrens: false, recentIDs: all, using: &generator)
        XCTAssertNotNil(seed)
        XCTAssertNotEqual(seed?.id, all.last, "The very last seed should still be avoided when something else is available")
    }

    func testDrawWithFewerThanThreeRecentStillWorks() {
        var generator = SeededGenerator(state: 3)
        XCTAssertNotNil(GenreSeedPlanner.pick(flow: .comedyErrors, category: .comedy, childrens: false, recentIDs: [], using: &generator))
        XCTAssertNotNil(GenreSeedPlanner.pick(flow: .comedyErrors, category: .comedy, childrens: false, recentIDs: ["comedy-seed-1"], using: &generator))
    }

    func testDrawIsVariedAcrossManyStories() {
        var generator = SeededGenerator(state: 4)
        var recent: [String] = []
        var used = Set<String>()
        for _ in 0..<300 {
            guard let seed = GenreSeedPlanner.pick(flow: .fantasyQuest, category: .fantasy, childrens: false, recentIDs: recent, using: &generator) else {
                return XCTFail("No seed drawn")
            }
            XCTAssertFalse(recent.contains(seed.id))
            recent = GenreSeedPlanner.updatedRecentIDs(recent, adding: seed.id)
            used.insert(seed.id)
        }
        XCTAssertEqual(used.count, GenreSeedLibrary.seeds(for: .fantasyQuest).count, "Over 300 stories every Quest seed should have been used")
    }

    func testForcedSeedWinsWhenItFits() {
        AppConfig.genreSeedTestForcedID = "fantasy-seed-2"
        var generator = SeededGenerator(state: 5)
        let seed = GenreSeedPlanner.pick(flow: .fantasyQuest, category: .fantasy, childrens: false, recentIDs: ["fantasy-seed-2"], using: &generator)
        XCTAssertEqual(seed?.id, "fantasy-seed-2")
        // A forced id that does not fit the flow is ignored, not forced.
        AppConfig.genreSeedTestForcedID = "romance-seed-1"
        let other = GenreSeedPlanner.pick(flow: .fantasyQuest, category: .fantasy, childrens: false, recentIDs: [], using: &generator)
        XCTAssertNotEqual(other?.id, "romance-seed-1")
    }

    func testChildrensSecondaryGenreDrawsOnlyGentleSeeds() {
        var generator = SeededGenerator(state: 6)
        for _ in 0..<100 {
            let seed = GenreSeedPlanner.pick(flow: .fantasyQuest, category: .fantasy, childrens: true, recentIDs: [], using: &generator)
            XCTAssertEqual(seed?.isGentle, true)
        }
        // A genre with no gentle seeds draws none for a Children's story, and everything for an adult one.
        XCTAssertNil(GenreSeedPlanner.pick(flow: .romanceSlowBurn, category: .romance, childrens: true, recentIDs: [], using: &generator))
        XCTAssertNotNil(GenreSeedPlanner.pick(flow: .romanceSlowBurn, category: .romance, childrens: false, recentIDs: [], using: &generator))
        // A story in Children's Fiction itself is not filtered.
        XCTAssertNotNil(GenreSeedPlanner.pick(flow: .childrensLittleQuest, category: .childrens, childrens: true, recentIDs: [], using: &generator))
    }

    func testNoSeedForAMysteryFlow() {
        var generator = SeededGenerator(state: 7)
        XCTAssertNil(GenreSeedPlanner.pick(flow: .whodunit, category: .mystery, childrens: false, recentIDs: [], using: &generator))
    }

    // MARK: 6. Remembering

    func testRecentListKeepsThreeNewestLastWithoutRepeats() {
        var recent: [String] = []
        for id in ["a", "b", "c", "d"] { recent = GenreSeedPlanner.updatedRecentIDs(recent, adding: id) }
        XCTAssertEqual(recent, ["b", "c", "d"])
        recent = GenreSeedPlanner.updatedRecentIDs(recent, adding: "b")
        XCTAssertEqual(recent, ["c", "d", "b"])
    }

    // MARK: 7. The premise

    func testPremiseCarriesTheCentralTroubleOnlyWhenThereIsOne() {
        let seeded = StoryFlowPlan.genreFlow(seedID: "fantasy-seed-2", seedText: "A test trouble.")
        XCTAssertTrue(seeded.hasOpening)
        XCTAssertTrue(seeded.hasGenreSeed)
        XCTAssertFalse(seeded.hasRevealKind)
        let lines = MysteryFlowPromptText.premiseLines(for: seeded, flow: .fantasyQuest, subgenre: nil)
        XCTAssertEqual(lines.count, 1)
        XCTAssertTrue(lines[0].hasPrefix("- Central trouble: A test trouble."), lines[0])
        XCTAssertTrue(lines[0].contains("adapt the trouble to fit"), "The precedence sentence is missing")
        XCTAssertFalse(lines[0].contains("Opening situation"))

        XCTAssertTrue(MysteryFlowPromptText.premiseLines(for: StoryFlowPlan.genreFlow, flow: .fantasyQuest, subgenre: nil).isEmpty)
        XCTAssertFalse(StoryFlowPlan.genreFlow.hasGenreSeed)
    }

    func testAMysteryPlanIsNotTakenForAGenreSeed() {
        let mystery = StoryFlowPlan(seedID: "whodunit-seed-1", seedText: "Text.", revealID: "whodunit-reveal-1", revealName: "Name", revealText: "Text.")
        XCTAssertTrue(mystery.hasOpening)
        XCTAssertTrue(mystery.hasRevealKind)
        XCTAssertFalse(mystery.hasGenreSeed)
        let lines = MysteryFlowPromptText.premiseLines(for: mystery, flow: .whodunit, subgenre: nil)
        XCTAssertTrue(lines.first?.hasPrefix("- Opening situation:") == true)
    }

    func testQuestWordingNoLongerForcesAnObject() {
        let quest = GenreFlowLibrary.definition(for: .fantasyQuest)
        XCTAssertNotNil(quest)
        XCTAssertFalse(quest?.description.contains("(to find, deliver or destroy something)") ?? true)
        XCTAssertFalse(quest?.phases.first?.instruction.contains("must find, deliver or destroy") ?? true)
    }
}
