import XCTest
#if canImport(Darwin)
import Darwin
#endif
@testable import FamilyRoadShow

// MARK: - OpenAI Short Story regression test
//
// Manual-only, by design. This lives in its own `FamilyRoadShowOpenAITests`
// target and scheme (see project.yml) -- it is deliberately NOT part of the
// `FamilyRoadShow` app scheme's Test action, so it never runs from Cmd+U on the
// app scheme, never runs as part of a plain build, and is invisible to any
// `xcodebuild build`/`build-for-testing` invocation that only targets the
// `FamilyRoadShow` scheme. To run it: switch Xcode's active scheme to
// **FamilyRoadShowOpenAITests** (top toolbar scheme picker) and press Cmd+U, or
// open the Test Navigator and click the diamond next to
// `testShortStoryEndToEnd` directly (that works regardless of the active
// scheme). Either way, running it makes REAL calls to the OpenAI API -- it
// costs real money and takes several minutes (12 fragments + title + cover
// art + 12 fragment changes = ~26 real network round trips).
//
// What it does, end to end:
//  1. Builds a `StoryRichSetupDetails` with a RANDOMLY chosen genre and every
//     other field left at the same defaults `OpenAIStorySetupFlow` itself
//     uses when the reader customizes nothing (see
//     `defaultRichSetupDetails(genre:)` below -- kept in sync with that
//     view's own `createStory()` by hand, since `AppState` applies none of
//     those fallbacks itself; only the view does).
//  2. Creates a Short Story (`StoryType.shortStory`'s 12-fragment cap),
//     writes fragments 2 through 11 with `continueStory`, then writes the
//     12th and final fragment with `endStory(withPrompt:)` instead -- the
//     story's actual ending, generated through `generateEnding` rather
//     than just another continuation, and the only call that carries the
//     climax/character-arc guidance added to that instruction's text. Same
//     suggestion-or-"Surprise Me!" picking rule throughout.
//  3. Generates title suggestions, picks one at random, and renames the
//     story to it.
//  4. Generates cover art once (the app's own per-story cap) and commits it.
//  5. Goes back through all 12 fragments -- including the ending fragment
//     -- and changes each one, same suggestion-or-"Surprise Me!" picking
//     rule. This uses `generateChangedFragment`, not `generateEnding`, even
//     for the last fragment -- that's how the real app's "Change this Part
//     of the Story" always works, regardless of position -- so the PDF
//     this test exports does NOT preserve the ending exactly as
//     `generateEnding` wrote it.
//     `OpenAIShortStoryParameterCoverageTests` (which never changes
//     fragments) is the one whose PDF reflects `generateEnding`'s output
//     untouched.
//  6. Exports the finished story to PDF.
//
// It does NOT call `suggestConclusions` -- the request this test was
// written against never asked for that call.
//
// Outputs land in
// `other/regression-results/<yyyy-MM-dd_HH-mm-ss>_end-to-end/` (see
// `RegressionTestSupport.makeResultsDirectory(kind:)`, shared with every
// other test in this target):
//  - `usage_csv.txt` -- every `USAGE_CSV:`/`USAGE_CSV_RUNNING:` line
//    `OpenAIDiagnostics` printed during the run, captured verbatim by
//    redirecting stdout for the run's duration (see `StdoutCapture` below)
//    -- paste straight into the pricing workbook, same format already used
//    there all along.
//  - `console_raw.log` -- the full captured stdout, unfiltered, for
//    debugging a failed run.
//  - `summary.txt` -- a short human-readable recap (genre/title picked,
//    pass/fail, final token & cost totals, elapsed time).
//  - `story.pdf` -- the finished story exported via `StoryPDFExporter`, if
//    export succeeds (soft-checked, not a hard failure -- the request that
//    added this said "if possible").
//
// The story this test creates is a REAL entry in the app's own persisted
// story library while the test runs (there's no injectable/sandboxed
// persistence layer -- see `StoryPersistence`), so this test deletes it
// again in a `defer` regardless of pass/fail, leaving the library exactly as
// it was before the run.
@MainActor
final class OpenAIShortStoryRegressionTests: XCTestCase {

    func testShortStoryEndToEnd() async throws {
        let runStarted = Date()
        let resultsDir = try RegressionTestSupport.makeResultsDirectory(kind: "end-to-end")
        let capture = try StdoutCapture(to: resultsDir.appendingPathComponent("console_raw.log"))

        var summaryLines: [String] = []
        var thrownError: Error?
        var storyID: Story.ID?
        let appState = AppState()

        // Force the real OpenAI path regardless of whatever this machine's
        // UserDefaults happen to have last saved -- `.openAI` is already the
        // default when unset, but a prior manual test of the on-device model
        // on this same simulator/Mac could have left `.local` saved.
        AIProviderPreference.selected = .openAI
        // Leave `appState.subscriptionManager` nil (never assign one) --
        // every plan-based gate in AppState is written as
        // `if let subscriptionManager, ...`, so a nil one skips every
        // entitlement check entirely (see
        // AppState.guardCoverArtCapNotReached/createStory) rather than
        // failing this test over plan ownership this run has nothing to do
        // with.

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
            // MARK: 1. Random genre + documented defaults

            let genre = StoryGenreCategory.allCases.randomElement()!
            summaryLines.append("Genre: \(genre.rawValue)")
            let details = Self.defaultRichSetupDetails(genre: genre)

            // MARK: 2. Create the story + write all 12 fragments

            var story = try await appState.newStory(
                richDetails: details, heroName: "", setting: "", isMultiUser: false, storyType: .shortStory
            )
            storyID = story.id
            var apiCallNumber = 1
            summaryLines.append("Story ID: \(story.id)")
            summaryLines.append("Hero: \(story.heroName), Setting: \(story.setting)")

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

                // The one specifically requested assertion: prompt caching
                // must have kicked in by the 3rd real API call (opening + 2
                // continuations) -- every real run logged this session
                // showed cached tokens present well before then, so a zero
                // here means caching silently regressed, not that this
                // threshold is overly strict.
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
            // Complete.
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

            // MARK: 5. Go back and change every fragment -- including the
            // ending fragment written by `endStory` above. This still goes
            // through `generateChangedFragment`, same as every other
            // fragment (there's no separate "change the ending" call in
            // the app), which flips `story.isComplete` back to `false` --
            // matching real behavior: touching a Complete story's text
            // means it's being worked on again.

            for fragmentIndex in 0..<StoryType.shortStory.fragmentCap {
                let before = story.chapters[0].fragments[fragmentIndex].text
                let idea = RegressionTestSupport.pickIdea(from: story.suggestedNextIdeas)
                try await appState.changeFragment(
                    story.id, chapterIndex: 0, fragmentIndex: fragmentIndex, withPrompt: idea
                )
                story = appState.story(with: story.id) ?? story
                let fragment = story.chapters[0].fragments[fragmentIndex]
                XCTAssertTrue(fragment.hasBeenChanged, "Fragment \(fragmentIndex) should be flagged as changed")
                XCTAssertFalse(fragment.text.isEmpty, "Changed fragment \(fragmentIndex) text should not be empty")
                XCTAssertNotEqual(fragment.text, before, "Changed fragment \(fragmentIndex) text should actually differ")
            }

            // MARK: 6. Final totals + PDF export

            XCTAssertGreaterThan(story.totalTokensUsed ?? 0, 0, "Total token usage should be tracked")
            XCTAssertGreaterThan(story.totalInputTokens ?? 0, 0, "Total input tokens should be tracked")
            XCTAssertGreaterThan(story.totalCachedTokens ?? 0, 0, "Total cached tokens should still be > 0 at the end")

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

    // MARK: - Fixtures

    /// Mirrors `OpenAIStorySetupFlow.createStory()`'s own defaults exactly
    /// (see that file's `createStory()` method) -- `AppState` applies none
    /// of these fallbacks itself, only that view does, so a test calling
    /// `AppState.newStory(richDetails:...)` directly has to replicate them
    /// by hand to get what "the defaults" actually produce for a real user.
    /// If that view's defaults ever change, update this alongside it.
    private static func defaultRichSetupDetails(genre: StoryGenreCategory) -> StoryRichSetupDetails {
        StoryRichSetupDetails(
            primaryGenre: StoryGenreSelection(category: genre, subgenre: nil),
            secondaryGenres: [],
            toneDescriptors: [],
            style: .literary,
            literaryTheme: "A story that reveals something the hero didn't expect to learn about themselves.",
            heroArchetype: nil,
            heroMotivation: "",
            heroFlaw: "",
            timeframe: nil,
            worldDetails: nil,
            worldBuildingDepth: .light,
            storyFlow: .risingTension
        )
    }
}
