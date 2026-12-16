import XCTest
@testable import FamilyRoadShow

// MARK: - CarPlay list rules: what the car shows for a story
//
// No device, no car and no CarPlay entitlement needed (the `FamilyRoadShowLocalTests` scheme). These cover the wording and the
// limits of the CarPlay lists (`CarPlayLibrary`), which are plain functions of a `Story`:
// 1. A story's own list has at most 12 rows in all: the first row is always "Continue" or "Play the whole story", so at most
//    11 chapter rows follow.
// 2. A story with more chapters than fit shows "Start from the beginning" and then its most recent chapters.
// 3. A chapter row reads "N. Title", in ascending order; a chapter with no title is called "Chapter N"; part counts say "1 part" / "N parts"; a finished story says so.
// The screens themselves (tab bar, Now Playing, starting narration from the car) can only be checked in the CarPlay
// Simulator or a car; see other/carplay-build-and-test-v1.md.

@MainActor
final class CarPlayLibraryTests: XCTestCase {

    private func makeStory(chapters: Int, partsPerChapter: Int = 2, complete: Bool = false, untitledFrom: Int? = nil) -> RoadGame {
        let list = (0..<chapters).map { index -> Chapter in
            let fragments = (0..<partsPerChapter).map { Fragment(text: "Chapter \(index + 1) part \($0 + 1).") }
            let title = (untitledFrom.map { index >= $0 } ?? false) ? "  " : "Title \(index + 1)"
            return Chapter(title: title, fragments: fragments)
        }
        return RoadGame(title: "The Lantern", theme: .fantasy, tone: .epic, heroName: "Mara", setting: "A harbor town",
                     chapters: list, isComplete: complete)
    }

    func test_ShortStoryShowsEveryChapter() {
        let story = makeStory(chapters: 4)
        let rows = CarPlayLibrary.chapterRows(of: story)
        XCTAssertEqual(rows.map { $0.index }, [0, 1, 2, 3])
        XCTAssertEqual(rows.map { $0.label }, ["1. Title 1", "2. Title 2", "3. Title 3", "4. Title 4"])
        XCTAssertEqual(rows.first?.detail, "2 parts")
    }

    func test_ElevenChaptersStillFit() {
        let rows = CarPlayLibrary.chapterRows(of: makeStory(chapters: 11))
        XCTAssertEqual(rows.count, 11)
        XCTAssertEqual(rows.first?.label, "1. Title 1")
    }

    func test_LongStoryShowsStartFromTheBeginningThenTheMostRecentChapters() {
        let story = makeStory(chapters: 15)
        let rows = CarPlayLibrary.chapterRows(of: story)
        XCTAssertEqual(rows.count, CarPlayLibrary.maximumRows - 1, "The first row of the list is Continue, so 11 rows are left.")
        XCTAssertEqual(rows.first?.label, "Start from the beginning")
        XCTAssertEqual(rows.first?.index, 0)
        XCTAssertEqual(rows.dropFirst().map { $0.index }, Array(5..<15))
        XCTAssertEqual(rows.last?.label, "15. Title 15")
        XCTAssertEqual(rows.first?.detail, "1. Title 1")
    }

    func test_UntitledChapterIsCalledChapterN() {
        let story = makeStory(chapters: 3, untitledFrom: 1)
        let rows = CarPlayLibrary.chapterRows(of: story)
        XCTAssertEqual(rows.map { $0.label }, ["1. Title 1", "Chapter 2", "Chapter 3"])
    }

    func test_PartCountWording() {
        XCTAssertEqual(CarPlayLibrary.summary(of: makeStory(chapters: 1, partsPerChapter: 1)), "1 part")
        XCTAssertEqual(CarPlayLibrary.summary(of: makeStory(chapters: 2, partsPerChapter: 3)), "6 parts")
        XCTAssertEqual(CarPlayLibrary.summary(of: makeStory(chapters: 2, partsPerChapter: 3, complete: true)), "Finished, 6 parts")
    }

    func test_ContinueListsEveryUnfinishedStoryNewestFirst() {
        var older = makeStory(chapters: 2)
        older.updatedAt = Date(timeIntervalSince1970: 1_000)
        var newer = makeStory(chapters: 1)
        newer.updatedAt = Date(timeIntervalSince1970: 2_000)
        let finished = makeStory(chapters: 3, complete: true)
        let empty = makeStory(chapters: 0)
        let active = CarPlayLibrary.activeStories(from: [older, finished, empty, newer])
        XCTAssertEqual(active.map(\.id), [newer.id, older.id])
    }

    func test_ContinueShowsAtMostTwelveStories() {
        let many = (0..<20).map { _ in makeStory(chapters: 1) }
        XCTAssertEqual(CarPlayLibrary.activeStories(from: many).count, CarPlayLibrary.maximumRows)
    }
}
