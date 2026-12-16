import XCTest
@testable import FamilyRoadShow

// MARK: - OpenAI Short Story parameter-coverage test
//
// Manual-only, same as `OpenAIShortStoryRegressionTests` -- lives in this
// same `FamilyRoadShowOpenAITests` target/scheme, never the `FamilyRoadShow` app
// scheme, so it never runs from Cmd+U on the app scheme or from any
// ordinary build. Switch Xcode's active scheme to
// **FamilyRoadShowOpenAITests** and press Cmd+U, or click the Test Navigator
// diamond next to `testShortStoryFullParameterCoverage` directly. Real
// OpenAI calls, real cost -- roughly the "basic path" length (12 fragments
// + title + cover art = ~14 real network round trips; shorter than
// `OpenAIShortStoryRegressionTests` since this one does NOT loop back to
// change fragments afterward).
//
// Where the other test deliberately leaves most of `StoryRichSetupDetails`
// at its plain defaults (to exercise the "reader customizes nothing" path),
// this one is the opposite: it fills in and randomizes EVERY parameter the
// richer Open AI setup flow exposes -- both genre slots (with a subgenre
// each), every tone/style/archetype/world-building/story-flow pick list,
// and the World/Hero material Matt supplied in
// `Short-Story-Regression-Parameters.docx` (see `WorldOption`/`HeroOption`
// below, transcribed verbatim) -- so a run's whole parameter set, and the
// resulting PDF, can be read side by side for how each combination actually
// reads. `literaryTheme` is the one deliberate exception -- left blank per
// Matt's own instruction for this test, rather than randomized like
// everything else.
//
// What it does:
//  1. Picks a random `WorldOption` and a random `HeroOption` (independently
//     of each other) from the fixed lists below, and randomizes every other
//     setup parameter -- primary genre + subgenre, a distinct secondary
//     genre + subgenre, 1-2 tone descriptors, style, world-building depth,
//     hero archetype, and story flow.
//  2. Creates a Short Story from that, writes fragments 2 through 11 with
//     `continueStory`, then writes the 12th and final fragment with
//     `endStory(withPrompt:)` instead -- the story's actual ending,
//     generated through `generateEnding` rather than just another
//     continuation, and the only call that carries the climax/character-arc
//     guidance added to that instruction's text. Since this test never
//     rewrites a fragment afterward (step 5 below), its PDF is the one
//     place across both tests where `generateEnding`'s output survives to
//     the final read completely untouched. Same suggestion-or-"Surprise
//     Me!" picking rule throughout.
//  3. Generates title suggestions, picks one at random, and renames the
//     story to it.
//  4. Generates cover art once and commits it.
//  5. Exports the finished story to PDF. Deliberately stops here -- this
//     test does NOT go back and change any fragments (Matt's own
//     instruction: "Do not go back and change all 12 fragments" -- the
//     point of this test is reading the first-draft prose across a wide
//     spread of parameters, not exercising the change-a-fragment path,
//     which the other test already covers).
//
// Outputs land in
// `other/regression-results/<yyyy-MM-dd_HH-mm-ss>_full-parameters/` (see
// `RegressionTestSupport.makeResultsDirectory(kind:)`, shared with
// `OpenAIShortStoryRegressionTests`): `usage_csv.txt`, `console_raw.log`,
// `story.pdf`, and `summary.txt` -- which lists EVERY parameter this run
// used (not just genre/title, unlike the other test's summary), so it can
// be read side by side with the PDF while judging readability.
//
// Same real-story-in-the-real-library caveat as the other test -- deletes
// what it created in a `defer`, pass or fail.
@MainActor
final class OpenAIShortStoryParameterCoverageTests: XCTestCase {

    func testShortStoryFullParameterCoverage() async throws {
        let runStarted = Date()
        let resultsDir = try RegressionTestSupport.makeResultsDirectory(kind: "full-parameters")
        let capture = try StdoutCapture(to: resultsDir.appendingPathComponent("console_raw.log"))

        var summaryLines: [String] = []
        var thrownError: Error?
        var storyID: Story.ID?
        let appState = AppState()

        // Same reasoning as `OpenAIShortStoryRegressionTests`: force the
        // real OpenAI path, and never assign a subscriptionManager so no
        // plan/entitlement gate applies to this run.
        AIProviderPreference.selected = .openAI

        defer {
            if let storyID { appState.deleteStory(storyID) }
            capture.stop()
            RegressionTestSupport.writeUsageCSV(
                fromRawLog: resultsDir.appendingPathComponent("console_raw.log"),
                to: resultsDir.appendingPathComponent("usage_csv.txt")
            )
            summaryLines.append("")
            summaryLines.append("Started: \(runStarted)")
            summaryLines.append("Finished: \(Date())")
            if let thrownError {
                summaryLines.append("Result: FAILED -- \(thrownError.localizedDescription)")
            } else {
                summaryLines.append("Result: PASSED")
            }
            let text = summaryLines.joined(separator: "\n")
            try? text.write(to: resultsDir.appendingPathComponent("summary.txt"), atomically: true, encoding: .utf8)
        }

        do {
            // MARK: 1. Randomize every parameter

            let world = WorldOption.all.randomElement()!
            let hero = HeroOption.all.randomElement()!

            let primaryCategory = StoryGenreCategory.allCases.randomElement()!
            let primarySubgenre = primaryCategory.subgenres.randomElement()
            let primaryGenre = StoryGenreSelection(category: primaryCategory, subgenre: primarySubgenre)

            // Matches `GenrePickerView`'s own rule in the real setup flow
            // (`excluding: primaryGenre`) -- a secondary genre is never the
            // same category as the primary one.
            let secondaryCategory = StoryGenreCategory.allCases.filter { $0 != primaryCategory }.randomElement()!
            let secondarySubgenre = secondaryCategory.subgenres.randomElement()
            let secondaryGenre = StoryGenreSelection(category: secondaryCategory, subgenre: secondarySubgenre)

            // 1-2 distinct tones -- the real flow is multi-select and its
            // own doc comment notes real stories usually read as a
            // *combination* of tones rather than just one word, so this
            // picks more than a single tone at least some of the time
            // rather than always just one.
            let toneCount = Bool.random() ? 1 : 2
            let toneDescriptors = Array(StoryToneDescriptor.allCases.shuffled().prefix(toneCount))

            let style = StoryStyle.allCases.randomElement()!
            let worldBuildingDepth = StoryWorldBuildingDepth.allCases.randomElement()!
            let heroArchetype = StoryHeroArchetype.allCases.randomElement()!
            let storyFlow = StoryFlowKind.allCases.randomElement()!

            let details = StoryRichSetupDetails(
                primaryGenre: primaryGenre,
                secondaryGenres: [secondaryGenre],
                toneDescriptors: toneDescriptors,
                style: style,
                // Left blank -- Matt's own instruction for this test:
                // "You can leave Theme blank for now for this test."
                literaryTheme: "",
                heroArchetype: heroArchetype,
                heroMotivation: hero.motivation,
                heroFlaw: hero.flaw,
                timeframe: world.timeframe,
                worldDetails: world.whatElse,
                worldBuildingDepth: worldBuildingDepth,
                storyFlow: storyFlow
            )

            // Every parameter used this run, written up front (not just at
            // the end) so it's captured even if story creation itself
            // throws.
            summaryLines.append("=== Parameters used this run ===")
            summaryLines.append("World -- Where: \(world.whereText)")
            summaryLines.append("World -- Timeframe: \(world.timeframe)")
            summaryLines.append("World -- What else: \(world.whatElse)")
            summaryLines.append("Hero: \(hero.hero)")
            summaryLines.append("Hero -- Motivation: \(hero.motivation)")
            summaryLines.append("Hero -- Flaw: \(hero.flaw)")
            summaryLines.append("Primary Genre: \(primaryGenre.displayName)")
            summaryLines.append("Secondary Genre: \(secondaryGenre.displayName)")
            summaryLines.append("Tone(s): \(toneDescriptors.map(\.rawValue).joined(separator: ", "))")
            summaryLines.append("Style: \(style.rawValue)")
            summaryLines.append("Literary Theme: (left blank for this test)")
            summaryLines.append("Hero Archetype: \(heroArchetype.rawValue)")
            summaryLines.append("World-Building Depth: \(worldBuildingDepth.rawValue)")
            summaryLines.append("Story Flow: \(storyFlow.displayName)")
            summaryLines.append("=================================")

            // MARK: 2. Create the story + write all 12 fragments

            var story = try await appState.newStory(
                richDetails: details, heroName: hero.hero, setting: world.whereText,
                isMultiUser: false, storyType: .shortStory
            )
            storyID = story.id
            var apiCallNumber = 1
            summaryLines.append("Story ID: \(story.id)")

            XCTAssertEqual(story.storyType, .shortStory, "New story should keep the requested Short Story type")
            XCTAssertEqual(story.fragmentCount, 1, "Opening call should produce exactly 1 fragment")
            XCTAssertFalse(
                (story.chapters.first?.fragments.first?.text ?? "").isEmpty,
                "Opening fragment text should not be empty"
            )

            // Fragments 2 through (cap - 1) -- the very last fragment is
            // deliberately generated by `endStory(withPrompt:)` below
            // instead (MARK: 2b), not by this loop.
            while story.fragmentCount < StoryType.shortStory.fragmentCap - 1 {
                let idea = RegressionTestSupport.pickIdea(from: story.suggestedNextIdeas)
                try await appState.continueStory(story.id, withPrompt: idea)
                apiCallNumber += 1
                guard let refreshed = appState.story(with: story.id) else {
                    XCTFail("Story disappeared from AppState after continueStory")
                    break
                }
                story = refreshed

                XCTAssertFalse(
                    (story.chapters.last?.fragments.last?.text ?? "").isEmpty,
                    "Fragment #\(story.fragmentCount) text should not be empty"
                )

                // Same regression signal as the other test, kept here too
                // even though this run's focus is readability rather than
                // caching -- it's a cheap, still-relevant check to carry
                // forward.
                if apiCallNumber == 3 {
                    XCTAssertGreaterThan(
                        story.totalCachedTokens ?? 0, 0,
                        "Expected cached tokens to be present by the 3rd API call -- prompt caching may have regressed"
                    )
                }
            }

            XCTAssertEqual(
                story.fragmentCount, StoryType.shortStory.fragmentCap - 1,
                "Should have exactly 11 fragments before the ending is written"
            )

            // MARK: 2b. The 12th and final fragment IS the story's ending --
            // `AppState.endStory(_:withPrompt:)`, which calls
            // `generateEnding` (not `continueStory`/`generateContinuation`).
            // This is the only call site in this test that exercises the
            // climax/character-arc guidance added to `generateEnding`'s
            // instruction text, and the only one that marks the story
            // Complete. Since this test does no fragment-changing pass
            // afterward, whatever `generateEnding` writes here is exactly
            // what ends up in the exported PDF.
            let endingIdea = RegressionTestSupport.pickIdea(from: story.suggestedNextIdeas)
            try await appState.endStory(story.id, withPrompt: endingIdea)
            apiCallNumber += 1
            story = appState.story(with: story.id) ?? story

            XCTAssertEqual(
                story.fragmentCount, StoryType.shortStory.fragmentCap,
                "Should have exactly 12 fragments after the ending is written"
            )
            XCTAssertTrue(story.isComplete, "Story should be marked Complete after endStory")
            XCTAssertFalse(
                (story.chapters.last?.fragments.last?.text ?? "").isEmpty,
                "Ending fragment text should not be empty"
            )

            // MARK: 3. Title generation

            let titleSuggestions = try await appState.suggestTitles(for: story.id)
            XCTAssertFalse(titleSuggestions.isEmpty, "Title generation should return at least one suggestion")
            let pickedTitle = titleSuggestions.randomElement() ?? story.title
            appState.renameStory(story.id, to: pickedTitle)
            story = appState.story(with: story.id) ?? story
            summaryLines.append("Title: \(story.title)")
            XCTAssertEqual(story.title, pickedTitle, "Story title should match the one we picked")

            // MARK: 4. Cover art

            let coverData = try await appState.generateCoverArtPreview(for: story.id)
            XCTAssertFalse(coverData.isEmpty, "Cover art generation should return non-empty image data")
            appState.commitCoverArtEdits(story.id, title: nil, coverImageData: coverData)
            story = appState.story(with: story.id) ?? story
            XCTAssertEqual(story.coverArtGenerationCount, 1, "Should have used exactly 1 of the per-story cover art cap")
            XCTAssertNotNil(story.coverImageData, "Story should have committed cover image data")

            // MARK: 5. Final totals + PDF export -- deliberately no
            // fragment-changing pass here, per Matt's own instruction.

            XCTAssertGreaterThan(story.totalTokensUsed ?? 0, 0, "Total token usage should be tracked")
            XCTAssertGreaterThan(story.totalInputTokens ?? 0, 0, "Total input tokens should be tracked")

            summaryLines.append("Total tokens: \(story.totalTokensUsed ?? 0)")
            summaryLines.append("Total input tokens: \(story.totalInputTokens ?? 0)")
            summaryLines.append("Total cached tokens: \(story.totalCachedTokens ?? 0)")
            summaryLines.append("Total cache-write tokens: \(story.totalCacheWriteTokens ?? 0)")
            summaryLines.append("Total image tokens: \(story.totalImageTokensUsed ?? 0)")

            if let pdfData = StoryPDFExporter.makePDF(for: story) {
                try pdfData.write(to: resultsDir.appendingPathComponent("story.pdf"))
                summaryLines.append("PDF: story.pdf (\(pdfData.count) bytes)")
            } else {
                summaryLines.append("PDF: export returned nil -- skipped (not treated as a failure)")
            }
        } catch {
            thrownError = error
            throw error
        }
    }
}

// MARK: - Fixtures, transcribed verbatim from
// Short-Story-Regression-Parameters.docx (Matt's own World/Hero tables)

/// One row of the "World" table -- `whereText` maps to `newStory`'s own
/// `setting:` parameter, `timeframe`/`whatElse` map to
/// `StoryRichSetupDetails.timeframe`/`.worldDetails`.
private struct WorldOption {
    let whereText: String
    let timeframe: String
    let whatElse: String

    static let all: [WorldOption] = [
        WorldOption(
            whereText: "A village on the coast of Maine",
            timeframe: "The 1700's",
            whatElse: "Lobsters are plentiful this season"
        ),
        WorldOption(
            whereText: "A theme park",
            timeframe: "Modern Day",
            whatElse: "The rollercoasters are breaking"
        ),
        WorldOption(
            whereText: "A cottage on the Chesapeake Bay",
            timeframe: "1600's, just after the English have arrived",
            whatElse: "The Susquehanna Indians are threatening"
        ),
        WorldOption(
            whereText: "A wagon train on the trail through Oregon",
            timeframe: "Late 1800's",
            whatElse: "It is quite hot and there is not enough food to eat this season"
        ),
        WorldOption(
            whereText: "An office in central Manhattan",
            timeframe: "The 1980's",
            whatElse: "The excess of the 80's are all on full display, along with bad music"
        ),
        WorldOption(
            whereText: "A Gym, where people workout and socialize",
            timeframe: "The early 2000's",
            whatElse: "The water cooler is always broken"
        ),
        WorldOption(
            whereText: "A convenience store",
            timeframe: "The 1970's",
            whatElse: "Disco is playing constantly in this convenience store"
        )
    ]
}

/// One row of the "Hero" table -- `hero` maps to `newStory`'s own
/// `heroName:` parameter (a full descriptive sentence here, not just a
/// name -- that's how Matt wrote the table, and there's no separate field
/// for a longer hero bio elsewhere in `StoryRichSetupDetails`),
/// `motivation`/`flaw` map to
/// `StoryRichSetupDetails.heroMotivation`/`.heroFlaw`.
private struct HeroOption {
    let hero: String
    let motivation: String
    let flaw: String

    static let all: [HeroOption] = [
        HeroOption(
            hero: "Jane, a maker of fine woolen products who tends her sheep and uses the wool to make a living",
            motivation: "Loves Sheep",
            flaw: "Spends too much time with her sheep and not enough time with people"
        ),
        HeroOption(
            hero: "Max, an accountant who just loves numbers",
            motivation: "Can't get enough of numbers and wants to file everyone's taxes",
            flaw: "Eats too much ice cream"
        ),
        HeroOption(
            hero: "Sarah, an honest soul and librarian",
            motivation: "Loves books and wants to tell everyone about her books",
            flaw: "A little too honest sometimes"
        ),
        HeroOption(
            hero: "Rufus, a criminal mastermind who loves to steal anything he can get his hands on",
            motivation: "Acquiring wealth through crime",
            flaw: "Loves puppies which can get in the away when robbing from houses"
        ),
        HeroOption(
            hero: "John, excellent with computers and runs a large organization in corporate America",
            motivation: "To retire as soon as possible",
            flaw: "Eats too many sweets and baked goods"
        ),
        HeroOption(
            hero: "Maximo, a 17 year old that needs a lot of guidance",
            motivation: "Wants to make everyone happy",
            flaw: "Rarely succeeds in making people happy"
        ),
        HeroOption(
            hero: "Kim, a mountain climber and outdoor enthusiast",
            motivation: "Wants to be outside all the time and looking for adventure",
            flaw: "Takes too many risks"
        )
    ]
}
