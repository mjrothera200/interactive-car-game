import XCTest
#if canImport(Darwin)
import Darwin
#endif
@testable import FamilyRoadShow

// MARK: - OpenAI recap regression test (manual only, REAL OpenAI calls)
//
// Like the other tests in this target it is never part of the app scheme's Cmd+U: switch Xcode's scheme to
// **FamilyRoadShowOpenAITests** and run `testRecapRulesEndToEnd` (or click its diamond). It makes about 12 real calls
// (a few cents) and checks the rules of the Recap With Each Part design:
//
//  1. Every new part (the opening and each continuation) comes back with a recap of 30 to 200 words and a part line of
//     up to 40 words, saved as that part's own "recap" Extra, with no "Extra added" history line.
//  2. A rewrite, an adjustments call, the adjustments suggestions and a hand edit return no new recap: the part keeps
//     the recap and part line it was first given, and the number of recap Extras does not change.
//  3. The ending (written with `endStory`) comes back with a recap of the WHOLE story, marked as the ending.
//  4. Rewriting the ending writes its recap again (same Extra id, whole story).
//
// Results land in `other/regression-results/<timestamp>_recap/`: `usage_csv.txt` (every USAGE_CSV line, to compare
// the cost and time of a part with the estimates in the design's cost section), `console_raw.log` and `summary.txt`
// holding every recap and part line it received, to read for quality (main characters, key plot points, where the
// story stands, nothing invented, no spoilers). The story is deleted again when the test ends.
@MainActor
final class OpenAIRecapTests: XCTestCase {

    func testRecapRulesEndToEnd() async throws {
        let resultsDir = try RegressionTestSupport.makeResultsDirectory(kind: "recap")
        let capture = try StdoutCapture(to: resultsDir.appendingPathComponent("console_raw.log"))
        var summary: [String] = []
        var thrownError: Error?
        var storyID: Story.ID?
        let appState = AppState()
        AIProviderPreference.selected = .openAI

        defer {
            if let storyID { appState.deleteStory(storyID) }
            capture.stop()
            RegressionTestSupport.writeUsageCSV(
                fromRawLog: resultsDir.appendingPathComponent("console_raw.log"),
                to: resultsDir.appendingPathComponent("usage_csv.txt")
            )
            summary.append(thrownError.map { "Result: FAILED -- \($0.localizedDescription)" } ?? "Result: PASSED")
            try? summary.joined(separator: "\n").write(to: resultsDir.appendingPathComponent("summary.txt"), atomically: true, encoding: .utf8)
        }

        do {
            var story = try await appState.newStory(
                richDetails: Self.defaultRichSetupDetails(genre: StoryGenreCategory.allCases.randomElement()!),
                heroName: "", setting: "", isMultiUser: false, storyType: .shortStory
            )
            storyID = story.id
            summary.append("Hero: \(story.heroName), Setting: \(story.setting)")

            // 1. The opening and two continuations each get their own recap and part line.
            assertRecap(story, partNumber: 1, isEnding: false, summary: &summary)
            for partNumber in 2...3 {
                try await appState.continueStory(story.id, withPrompt: RegressionTestSupport.pickIdea(from: story.suggestedNextIdeas))
                story = try XCTUnwrap(appState.story(with: story.id))
                assertRecap(story, partNumber: partNumber, isEnding: false, summary: &summary)
            }
            XCTAssertEqual(story.recapExtras.count, 3)
            XCTAssertEqual(Set(story.recapExtras.compactMap(\.text)).count, 3, "each part's recap is its own")
            XCTAssertTrue(story.hasRecap)
            XCTAssertTrue((story.history ?? []).filter { $0.kind == StoryEventKind.extraAdded }.isEmpty,
                          "a recap is saved with its part and writes no \"Extra added\" line")

            // 2. Nothing but a new part (or the ending) changes the recaps.
            let latestIndex = story.chapters[0].fragments.count - 1
            let latestPartID = story.chapters[0].fragments[latestIndex].id
            let recapBefore = try XCTUnwrap(story.recapExtra(forPart: latestPartID))
            _ = try await appState.suggestAdjustments(for: story.id)
            story = try XCTUnwrap(appState.story(with: story.id))
            XCTAssertEqual(story.recapExtras.count, 3, "the adjustments suggestions write no recap")

            try await appState.changeFragment(story.id, chapterIndex: 0, fragmentIndex: latestIndex,
                                              withPrompt: RegressionTestSupport.pickIdea(from: story.suggestedNextIdeas))
            story = try XCTUnwrap(appState.story(with: story.id))
            XCTAssertEqual(story.recapExtras.count, 3, "a rewrite writes no new recap")
            XCTAssertEqual(story.recapExtra(forPart: latestPartID), recapBefore, "a rewritten part keeps the recap it was first given")
            XCTAssertEqual(story.partLine(forPart: latestPartID), recapBefore.partLine)

            // A part has one change, so the hand edit is made on a fourth part, which also has its own recap first.
            try await appState.continueStory(story.id, withPrompt: RegressionTestSupport.pickIdea(from: story.suggestedNextIdeas))
            story = try XCTUnwrap(appState.story(with: story.id))
            assertRecap(story, partNumber: 4, isEnding: false, summary: &summary)
            let fourthIndex = story.chapters[0].fragments.count - 1
            let fourthID = story.chapters[0].fragments[fourthIndex].id
            let fourthRecap = try XCTUnwrap(story.recapExtra(forPart: fourthID))
            try await appState.setFragmentText(story.id, chapterIndex: 0, fragmentIndex: fourthIndex,
                                               to: story.chapters[0].fragments[fourthIndex].text + " A small hand-written change.")
            story = try XCTUnwrap(appState.story(with: story.id))
            XCTAssertEqual(story.recapExtras.count, 4, "a hand edit writes no new recap")
            XCTAssertEqual(story.recapExtra(forPart: fourthID), fourthRecap, "a hand-edited part keeps its recap")

            // 3. The ending recaps the whole story and is marked as the ending.
            try await appState.endStory(story.id, withPrompt: RegressionTestSupport.pickIdea(from: story.conclusionIdeas ?? story.suggestedNextIdeas))
            story = try XCTUnwrap(appState.story(with: story.id))
            assertRecap(story, partNumber: 5, isEnding: true, summary: &summary)
            XCTAssertEqual(story.recapExtras.count, 5)
            let endingPartID = try XCTUnwrap(story.newestPart?.id)
            let endingBefore = try XCTUnwrap(story.recapExtra(forPart: endingPartID))
            XCTAssertTrue(endingBefore.isEndingRecap)

            // 4. Rewriting the ending writes its recap again, under the same id.
            try await appState.changeFragment(story.id, chapterIndex: 0, fragmentIndex: story.chapters[0].fragments.count - 1,
                                              withPrompt: "Surprise Me!")
            story = try XCTUnwrap(appState.story(with: story.id))
            let endingAfter = try XCTUnwrap(story.recapExtra(forPart: endingPartID), "the rewritten ending has a recap")
            XCTAssertEqual(story.recapExtras.count, 5, "the ending's recap is replaced, not added")
            XCTAssertEqual(endingAfter.id, endingBefore.id)
            XCTAssertTrue(endingAfter.isEndingRecap)
            XCTAssertNotNil(StoryExtra.usableRecap(endingAfter.text))
            summary.append("Ending recap after the rewrite: \(endingAfter.text ?? "")")

            summary.append("Total tokens: \(story.totalTokensUsed ?? 0) (input \(story.totalInputTokens ?? 0), cached \(story.totalCachedTokens ?? 0))")
        } catch {
            thrownError = error
            throw error
        }
    }

    /// A new part has a recap of 30 to 200 words and a part line of up to 40 words; the ending's is saved as the ending.
    private func assertRecap(_ story: Story, partNumber: Int, isEnding: Bool, summary: inout [String]) {
        let parts = story.chapters.flatMap(\.fragments)
        guard parts.indices.contains(partNumber - 1), let extra = story.recapExtra(forPart: parts[partNumber - 1].id) else {
            XCTFail("Part \(partNumber) has no recap")
            return
        }
        let recapWords = (extra.text ?? "").split(whereSeparator: { $0.isWhitespace }).count
        XCTAssertTrue((30...200).contains(recapWords), "Part \(partNumber): recap is \(recapWords) words")
        // Every recap stands alone: it names the hero (the first word of the stored "Name, who they are").
        let heroFirstName = story.heroName.split(separator: ",").first.map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) } ?? ""
        if !heroFirstName.isEmpty {
            XCTAssertTrue((extra.text ?? "").localizedCaseInsensitiveContains(heroFirstName), "Part \(partNumber): recap does not name the hero (\(heroFirstName))")
        }
        let line = extra.partLine ?? ""
        let lineWords = line.split(whereSeparator: { $0.isWhitespace }).count
        XCTAssertTrue((1...40).contains(lineWords), "Part \(partNumber): part line is \(lineWords) words")
        XCTAssertEqual(extra.isEndingRecap, isEnding)
        XCTAssertEqual(extra.builtFromPartID, parts[partNumber - 1].id)
        summary.append("Part \(partNumber)\(isEnding ? " (ending)" : "") recap (\(recapWords) words): \(extra.text ?? "")")
        summary.append("Part \(partNumber) line (\(lineWords) words): \(line)")
    }

    /// Mirrors `OpenAIStorySetupFlow.createStory()`'s defaults, as the other tests in this target do.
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
