import XCTest
@testable import FamilyRoadShow

// MARK: - Surprise Me: the seeds and the picker
//
// These need no network and no device (the `FamilyRoadShowLocalTests` scheme). They cover (design: `design/surprise-me-design-v1.md`):
// 1. Every bundled seed is well formed: a real category and subgenre, no commas where the setup screens refuse them, a
//    gender-neutral hero line for Myself, and interests for every romantic seed.
// 2. The picker keeps to the scope: "Anything" leaves out Children's and Young Adult, "One genre" and "My mix" keep to theirs.
// 3. Myself is the hero when it can be and never gets a romance; a random hero in a romance gets the opposite gender's
//    interest.
// 4. A Mini Story gets only the six themes, and a romance there only in the Romance theme.
// 5. Recent seeds are avoided, Shuffle's avoid list is honoured, and an empty pool gives nil.

/// A random source that repeats for a given seed, so a test failure can be reproduced.
private struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

@MainActor
final class SurpriseSeedTests: XCTestCase {

    // MARK: Seeds

    func testEverySeedHasAUniqueID() {
        let ids = SurpriseSeed.all.map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count, "Duplicate seed IDs")
    }

    func testEveryCategoryHasSeeds() {
        for category in StoryGenreCategory.allCases {
            XCTAssertFalse(SurpriseSeed.all.filter { $0.category == category }.isEmpty, "No seed for \(category.rawValue)")
        }
    }

    func testEverySubgenreIsReal() {
        for seed in SurpriseSeed.all {
            if let subgenre = seed.subgenre {
                XCTAssertTrue(seed.category.subgenres.contains(subgenre), "\(seed.id): '\(subgenre)' is not a subgenre of \(seed.category.rawValue)")
            }
        }
    }

    func testNoCommasWhereTheSetupScreensRefuseThem() {
        for seed in SurpriseSeed.all {
            XCTAssertFalse(seed.timeframe.contains(","), "\(seed.id): comma in timeframe")
            XCTAssertFalse(seed.timeframe.isEmpty, "\(seed.id): empty timeframe")
            XCTAssertFalse(seed.place.isEmpty, "\(seed.id): empty place")
            for hero in seed.heroes {
                XCTAssertFalse(hero.about.contains(","), "\(seed.id): comma in hero line '\(hero.about)'")
                if let name = hero.name { XCTAssertFalse(name.contains(","), "\(seed.id): comma in name") }
            }
            for interest in seed.interests {
                XCTAssertFalse(interest.contains(","), "\(seed.id): comma in interest '\(interest)'")
            }
        }
    }

    func testEverySeedHasAHeroLineForMyself() {
        for seed in SurpriseSeed.all {
            XCTAssertTrue(seed.hasHeroForMyself, "\(seed.id): no hero line without a fixed name")
        }
    }

    func testRomanticSeedsHaveInterestsAndOthersDoNot() {
        for seed in SurpriseSeed.all {
            if seed.isRomance {
                XCTAssertFalse(seed.interests.isEmpty, "\(seed.id): romantic seed with no interests")
            } else {
                XCTAssertTrue(seed.interests.isEmpty, "\(seed.id): interests on a story that is not a romance")
            }
        }
    }

    func testNoGenderWordInAHeroLineUsableForMyself() {
        let genderWords: Set<String> = [
            "woman", "man", "girl", "boy", "she", "he", "her", "his", "him", "hers", "mother", "father", "wife", "husband",
            "queen", "king", "lady", "gentleman", "sister", "brother", "son", "daughter", "prince", "princess", "widow", "widower",
        ]
        for seed in SurpriseSeed.all {
            for hero in seed.heroes where hero.isUsableForMyself {
                let words = Set(hero.about.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init))
                let found = words.intersection(genderWords)
                XCTAssertTrue(found.isEmpty, "\(seed.id): '\(hero.about)' contains a gender word \(found)")
            }
        }
    }

    func testEveryNamePassesTheNameCheck() {
        for name in SurpriseNames.all {
            XCTAssertNil(NameCheck.problem(forName: name), "'\(name)' fails the name check")
        }
        for seed in SurpriseSeed.all {
            for hero in seed.heroes {
                if let name = hero.name { XCTAssertNil(NameCheck.problem(forName: name), "\(seed.id): '\(name)' fails the name check") }
            }
        }
    }

    // MARK: Scope

    func testAnythingLeavesOutChildrensAndYoungAdult() {
        var rng = SeededGenerator(seed: 1)
        for _ in 0..<300 {
            let story = SurprisePicker.pick(for: .shortStory, scope: .anything, myselfFirstName: nil, using: &rng)
            XCTAssertNotNil(story)
            XCTAssertNotEqual(story?.category, .childrens)
            XCTAssertNotEqual(story?.category, .youngAdult)
        }
    }

    func testOneGenreStaysInThatGenre() {
        var rng = SeededGenerator(seed: 2)
        for category in StoryGenreCategory.allCases {
            for _ in 0..<20 {
                let story = SurprisePicker.pick(for: .novelette, scope: .oneGenre(category), myselfFirstName: nil, using: &rng)
                XCTAssertEqual(story?.category, category)
            }
        }
    }

    func testMyMixStaysInTheTickedGenres() {
        var rng = SeededGenerator(seed: 3)
        let mix: Set<StoryGenreCategory> = [.western, .childrens, .horror]
        for _ in 0..<200 {
            let story = SurprisePicker.pick(for: .shortStory, scope: .myMix(mix), myselfFirstName: nil, using: &rng)
            XCTAssertNotNil(story)
            XCTAssertTrue(mix.contains(story!.category))
        }
    }

    func testEveryAllowedCategoryCanBeReached() {
        var rng = SeededGenerator(seed: 4)
        var seen = Set<StoryGenreCategory>()
        for _ in 0..<1500 {
            if let story = SurprisePicker.pick(for: .shortStory, scope: .anything, myselfFirstName: nil, using: &rng) {
                seen.insert(story.category)
            }
        }
        let expected = Set(StoryGenreCategory.allCases).subtracting(SurpriseScope.leftOutOfAnything)
        XCTAssertEqual(seen, expected)
    }

    // MARK: Hero

    func testMyselfIsTheHeroAndNeverGetsARomance() {
        var rng = SeededGenerator(seed: 5)
        for _ in 0..<400 {
            let story = SurprisePicker.pick(for: .shortStory, scope: .anything, myselfFirstName: "Matt", using: &rng)
            XCTAssertEqual(story?.heroName, "Matt")
            XCTAssertEqual(story?.heroIsMyself, true)
            XCTAssertEqual(story?.isRomance, false)
            XCTAssertFalse(story?.genreText.lowercased().contains("romanc") ?? true)
        }
    }

    func testRomanceOnlyScopeGivesARandomHeroWhenTheReaderIsMyself() {
        var rng = SeededGenerator(seed: 6)
        let story = SurprisePicker.pick(for: .shortStory, scope: .oneGenre(.romance), myselfFirstName: "Matt", using: &rng)
        XCTAssertNotNil(story, "A Romance-only scope still gives a story")
        XCTAssertEqual(story?.heroIsMyself, false)
        XCTAssertNotEqual(story?.heroName, "Matt")
        XCTAssertEqual(story?.isRomance, true)
    }

    func testRomanceGivesOppositeGenders() {
        var rng = SeededGenerator(seed: 7)
        var womenHeroes = 0
        var menHeroes = 0
        for _ in 0..<200 {
            guard let story = SurprisePicker.pick(for: .shortStory, scope: .oneGenre(.romance), myselfFirstName: nil, using: &rng) else {
                return XCTFail("No romance story")
            }
            let interest = story.interestAbout ?? ""
            if story.heroAbout.hasPrefix("a woman who is") {
                womenHeroes += 1
                XCTAssertTrue(interest.hasPrefix("a man who is"), "Woman hero paired with '\(interest)'")
                XCTAssertTrue(SurpriseNames.masculine.contains(story.interestName ?? ""))
            } else if story.heroAbout.hasPrefix("a man who is") {
                menHeroes += 1
                XCTAssertTrue(interest.hasPrefix("a woman who is"), "Man hero paired with '\(interest)'")
                XCTAssertTrue(SurpriseNames.feminine.contains(story.interestName ?? ""))
            } else {
                XCTFail("Hero line does not state a gender: '\(story.heroAbout)'")
            }
            XCTAssertNotEqual(story.heroName, story.interestName)
        }
        XCTAssertGreaterThan(womenHeroes, 40)
        XCTAssertGreaterThan(menHeroes, 40)
    }

    func testEveryComposedHeroPassesTheHeroBoxRules() {
        var rng = SeededGenerator(seed: 8)
        for _ in 0..<500 {
            guard let story = SurprisePicker.pick(for: .novelette, scope: .anything, myselfFirstName: nil, using: &rng) else {
                return XCTFail("No story")
            }
            XCTAssertEqual(story.composedHero.split(separator: ",", maxSplits: 1).first.map(String.init), story.heroName)
            XCTAssertNil(NameCheck.problem(forName: story.heroName))
        }
    }

    // MARK: Mini Story

    func testMiniStoryGetsOnlyTheSixThemesAndRomanceOnlyInRomance() {
        var rng = SeededGenerator(seed: 9)
        let sixCategories: Set<StoryGenreCategory> = [.fantasy, .mystery, .scienceFiction, .adventure, .romance, .horror]
        for _ in 0..<500 {
            guard let story = SurprisePicker.pick(for: .microfiction, scope: .anything, myselfFirstName: nil, using: &rng) else {
                return XCTFail("No Mini story")
            }
            XCTAssertTrue(sixCategories.contains(story.category))
            if story.isRomance { XCTAssertEqual(story.category, .romance) }
        }
    }

    func testMiniStoryHasNoChildrensStory() {
        var rng = SeededGenerator(seed: 10)
        XCTAssertNil(SurprisePicker.pick(for: .microfiction, scope: .oneGenre(.childrens), myselfFirstName: nil, using: &rng))
    }

    func testMiniStorySettingJoinsPlaceAndTimeAndLongerOnesKeepThemApart() {
        var rng = SeededGenerator(seed: 11)
        guard let mini = SurprisePicker.pick(for: .microfiction, scope: .anything, myselfFirstName: nil, using: &rng),
              let short = SurprisePicker.pick(for: .shortStory, scope: .anything, myselfFirstName: nil, using: &rng) else {
            return XCTFail("No story")
        }
        XCTAssertTrue(mini.settingForStory.hasSuffix(mini.timeframe))
        XCTAssertEqual(short.settingForStory, short.place)
        XCTAssertEqual(short.richDetails.timeframe, short.timeframe)
    }

    // MARK: Recent, Shuffle and empty pools

    func testRecentSeedsAreAvoided() {
        var rng = SeededGenerator(seed: 12)
        let all = SurpriseSeed.all.filter { $0.category == .western }
        let recent = Array(all.dropLast().map(\.id))
        let left = all.last!.id
        for _ in 0..<30 {
            let story = SurprisePicker.pick(for: .shortStory, scope: .oneGenre(.western), myselfFirstName: nil, recent: recent, using: &rng)
            XCTAssertEqual(story?.seedID, left)
        }
    }

    func testRecentSeedsAreUsedWhenNothingElseFits() {
        var rng = SeededGenerator(seed: 13)
        let all = SurpriseSeed.all.filter { $0.category == .western }
        let story = SurprisePicker.pick(for: .shortStory, scope: .oneGenre(.western), myselfFirstName: nil, recent: all.map(\.id), using: &rng)
        XCTAssertNotNil(story)
    }

    func testShuffleNeverRepeatsTheCurrentSeed() {
        var rng = SeededGenerator(seed: 14)
        for _ in 0..<200 {
            guard let first = SurprisePicker.pick(for: .shortStory, scope: .anything, myselfFirstName: nil, using: &rng),
                  let second = SurprisePicker.pick(for: .shortStory, scope: .anything, myselfFirstName: nil, avoiding: [first.seedID], using: &rng) else {
                return XCTFail("No story")
            }
            XCTAssertNotEqual(first.seedID, second.seedID)
        }
    }

    func testEmptyPoolGivesNil() {
        var rng = SeededGenerator(seed: 15)
        XCTAssertNil(SurprisePicker.pick(for: .shortStory, scope: .myMix([]), myselfFirstName: nil, using: &rng))
        XCTAssertNil(SurprisePicker.pick(for: .shortStory, scope: .anything, myselfFirstName: nil, seeds: [], using: &rng))
    }

    // MARK: History

    func testHistoryKeepsOnlyTheLatestSeedsAndMovesARepeatToTheEnd() {
        let suite = "SurpriseHistoryTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let history = SurpriseHistory(defaults: defaults)
        for index in 0..<(SurprisePicker.recentLimit + 10) { history.noteUsed("seed-\(index)") }
        XCTAssertEqual(history.recentSeedIDs.count, SurprisePicker.recentLimit)
        XCTAssertEqual(history.recentSeedIDs.first, "seed-10")
        history.noteUsed("seed-20")
        XCTAssertEqual(history.recentSeedIDs.last, "seed-20")
        XCTAssertEqual(history.recentSeedIDs.filter { $0 == "seed-20" }.count, 1)
    }

    func testDefaultScopeIsAnythingUntilAMixIsChosenAndTicked() {
        let suite = "SurpriseScopeTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let history = SurpriseHistory(defaults: defaults)
        XCTAssertEqual(history.defaultScope, .anything)
        history.usesMix = true
        XCTAssertEqual(history.defaultScope, .anything, "My mix with nothing ticked falls back to Anything")
        history.mixCategories = [.mystery, .western]
        XCTAssertEqual(history.defaultScope, .myMix([.mystery, .western]))
        XCTAssertEqual(history.defaultScope(for: .shortStory), .myMix([.mystery, .western]))
        XCTAssertEqual(history.defaultScope(for: .novelette), .myMix([.mystery, .western]))
        XCTAssertEqual(history.defaultScope(for: .microfiction), .anything, "A Mini Story ignores My mix")
        history.usesMix = false
        XCTAssertEqual(history.defaultScope, .anything)
    }
}
