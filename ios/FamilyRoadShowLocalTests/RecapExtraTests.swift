import XCTest
@testable import FamilyRoadShow

// MARK: - Recap Extras: saved per part, read for the newest part, invisible when missing
//
// These need no iCloud account, no network and no device (the `FamilyRoadShowLocalTests` scheme). They cover the stored form
// of the recap that OpenAI writes with each part (design: "Family Road Show: Recap With Each Part"):
// 1. A recap is one Extra per part, with the part line in its details and the ending marked.
// 2. A recap that is empty, blank or the wrong length is not usable, so the part is saved with none.
// 3. The recap shown or read is the one saved for the NEWEST part; an older part's recap is never used for it.
// 4. A story with one recap Extra per part, a podcast and the empty placeholders takes apart and puts back together
//    exactly, each Extra is its own sync record, and a reader that only knows the podcast still finds it.
// 5. Recaps write no "Extra added" line in the story's history; a podcast still does.

final class RecapExtraTests: XCTestCase {

    private let recapText = "Mara found the lantern in the harbor wall and learned it had belonged to her grandmother. "
        + "Captain Voss wants it for the smugglers, and Mara has hidden it in the lighthouse. "
        + "Tonight she must decide whether to trust the old keeper, Idris, who knows more than he says."

    private func makeStory(parts: Int = 3) -> RoadGame {
        let fragments = (0..<parts).map { Fragment(text: "Part \($0 + 1) text.") }
        var story = RoadGame(title: "The Lantern", theme: .fantasy, tone: .epic, heroName: "Mara", setting: "A harbor town",
                          chapters: [Chapter(title: "Chapter One", fragments: fragments)])
        story.updatedAt = Date(timeIntervalSince1970: 1_000)
        story.history = [StoryEvent(kind: StoryEventKind.storyStarted, date: story.updatedAt)]
        story.extras = StoryExtra.placeholders(for: story)
        return story
    }

    private func addRecap(to story: inout RoadGame, partIndex: Int, text: String? = nil, line: String? = "Mara hides the lantern.", ending: Bool = false) {
        let part = story.chapters[0].fragments[partIndex]
        let extra = StoryExtra.recap(forPart: part, partNumber: partIndex + 1, text: text ?? recapText, line: line, isEnding: ending)
        var list = story.extras ?? []
        list.append(extra)
        story.extras = list.sorted { ($0.createdAt, $0.id.uuidString) < ($1.createdAt, $1.id.uuidString) }
    }

    // MARK: 1. The stored form

    func testARecapExtraKeepsTheTextThePartLineAndTheEndingFlag() {
        let story = makeStory()
        let part = story.chapters[0].fragments[1]
        let normal = StoryExtra.recap(forPart: part, partNumber: 2, text: recapText, line: "Mara hides the lantern.", isEnding: false)
        XCTAssertEqual(normal.kind, StoryExtra.kindRecap)
        XCTAssertEqual(normal.text, recapText)
        XCTAssertEqual(normal.builtFromPartID, part.id)
        XCTAssertEqual(normal.builtFromPartCount, 2)
        XCTAssertEqual(normal.partLine, "Mara hides the lantern.")
        XCTAssertFalse(normal.isEndingRecap)
        XCTAssertFalse(normal.isEmpty)

        let ending = StoryExtra.recap(forPart: part, partNumber: 2, text: recapText, line: nil, isEnding: true)
        XCTAssertTrue(ending.isEndingRecap)
        XCTAssertNil(ending.partLine)
    }

    func testTheRecapIdComesFromThePartSoEveryDeviceMakesTheSameOne() {
        let partID = UUID()
        XCTAssertEqual(StoryExtra.recapID(forPart: partID), StoryExtra.recapID(forPart: partID))
        XCTAssertNotEqual(StoryExtra.recapID(forPart: partID), StoryExtra.recapID(forPart: UUID()))
        let story = makeStory()
        XCTAssertFalse(story.extras?.contains { $0.id == StoryExtra.recapID(forPart: partID) } ?? true)
    }

    // MARK: 2. What counts as a usable recap

    func testOnlyARecapOfBelievableLengthIsUsable() {
        XCTAssertNil(StoryExtra.usableRecap(nil))
        XCTAssertNil(StoryExtra.usableRecap(""))
        XCTAssertNil(StoryExtra.usableRecap("   \n  "))
        XCTAssertNil(StoryExtra.usableRecap("Too short."))
        XCTAssertNil(StoryExtra.usableRecap(String(repeating: "word ", count: 301)))
        XCTAssertEqual(StoryExtra.usableRecap("  " + recapText + "\n"), recapText)
        XCTAssertNotNil(StoryExtra.usableRecap(String(repeating: "word ", count: 15)))
        XCTAssertNotNil(StoryExtra.usableRecap(String(repeating: "word ", count: 300)))
    }

    func testAPartLineIsTrimmedCappedAndAbsentWhenBlank() {
        XCTAssertNil(StoryExtra.usablePartLine(nil))
        XCTAssertNil(StoryExtra.usablePartLine("  \n "))
        XCTAssertEqual(StoryExtra.usablePartLine("  Mara hides the lantern. "), "Mara hides the lantern.")
        XCTAssertEqual(StoryExtra.usablePartLine(String(repeating: "a", count: 900))?.count, 400)
    }

    // MARK: 3. The recap for the newest part, and nothing when it is missing

    func testAStoryWithNoRecapShowsNothing() {
        let story = makeStory()
        XCTAssertNil(story.latestRecap)
        XCTAssertFalse(story.hasRecap)
        XCTAssertTrue(story.recapExtras.isEmpty, "the empty placeholder is not a recap")
        XCTAssertNil(story.partLine(forPart: story.chapters[0].fragments[0].id))
    }

    func testTheRecapOfAnOlderPartIsNotUsedForTheNewestPart() {
        var story = makeStory(parts: 3)
        addRecap(to: &story, partIndex: 0)
        addRecap(to: &story, partIndex: 1)
        XCTAssertNil(story.latestRecap, "the newest part (3) has no recap, so none is offered")
        XCTAssertFalse(story.hasRecap)

        addRecap(to: &story, partIndex: 2, line: "Mara chooses to trust Idris.")
        XCTAssertEqual(story.latestRecap?.builtFromPartID, story.newestPart?.id)
        XCTAssertTrue(story.hasRecap)
        XCTAssertEqual(story.partLine(forPart: story.chapters[0].fragments[2].id), "Mara chooses to trust Idris.")
        XCTAssertEqual(story.partLine(forPart: story.chapters[0].fragments[0].id), "Mara hides the lantern.")
    }

    func testARecapWithEmptyTextIsNotARecap() {
        var story = makeStory(parts: 2)
        var blank = StoryExtra.recap(forPart: story.chapters[0].fragments[1], partNumber: 2, text: recapText, line: nil, isEnding: false)
        blank.text = ""
        story.extras = (story.extras ?? []) + [blank]
        XCTAssertNil(story.latestRecap)
    }

    func testTheNewestPartIsTheLastPartOfTheLastChapterThatHasParts() {
        var story = makeStory(parts: 2)
        story.chapters.append(Chapter(title: "Empty", fragments: []))
        XCTAssertEqual(story.newestPart?.id, story.chapters[0].fragments[1].id)
        story.chapters[1].fragments = [Fragment(text: "New chapter.")]
        XCTAssertEqual(story.newestPart?.id, story.chapters[1].fragments[0].id)
    }

    // MARK: 4. Saved, synced and read by a reader that only knows the podcast

    func testRecapsAndAPodcastTakenApartAndPutBackTogetherAreTheSameStory() {
        var story = makeStory(parts: 3)
        for index in 0..<3 { addRecap(to: &story, partIndex: index, ending: index == 2) }
        var podcast = StoryExtra(id: SyncHash.derivedUUID("extraPlaceholder", story.id.uuidString, StoryExtra.kindPodcast),
                                 kind: StoryExtra.kindPodcast, title: "Episode", text: "HOST: Welcome.", createdAt: story.createdAt)
        podcast.creatorID = "_me"
        story.extras = (story.extras ?? []).filter { $0.id != podcast.id } + [podcast]
        story.extras = story.extras?.sorted { ($0.createdAt, $0.id.uuidString) < ($1.createdAt, $1.id.uuidString) }

        let drafts = StoryParts(story: story).drafts()
        XCTAssertEqual(drafts.values.filter { $0.recordType == SyncNames.RecordType.extra }.count, 5,
                       "three recaps, one podcast and the empty recap placeholder, each its own record")
        let composed = StoryParts(story: story).compose()
        XCTAssertEqual(composed.story, story)
        XCTAssertEqual(composed.story.extras?.filter { $0.kind == StoryExtra.kindRecap && !$0.isEmpty }.count, 3)
    }

    func testARecapExtraSurvivesTheSyncCodecUnchanged() throws {
        var story = makeStory(parts: 2)
        addRecap(to: &story, partIndex: 1, ending: true)
        let extra = try XCTUnwrap(story.recapExtra(forPart: story.chapters[0].fragments[1].id))
        let body = try XCTUnwrap(SyncCodec.encode(extra))
        let decoded = try XCTUnwrap(SyncCodec.decode(StoryExtra.self, from: body))
        XCTAssertEqual(decoded, extra)
        XCTAssertTrue(decoded.isEndingRecap)
        XCTAssertEqual(decoded.partLine, "Mara hides the lantern.")
    }

    func testAReaderThatOnlyKnowsThePodcastStillFindsIt() {
        var story = makeStory(parts: 3)
        for index in 0..<3 { addRecap(to: &story, partIndex: index) }
        let podcast = StoryExtra(kind: StoryExtra.kindPodcast, title: "Episode", text: "HOST: Welcome.", creatorID: "_me")
        story.extras = (story.extras ?? []) + [podcast]
        // What `AppState.savedPodcast(for:)` does: the first non-empty podcast, whatever else is in the list.
        XCTAssertEqual(story.podcasts.first { !$0.isEmpty }?.text, "HOST: Welcome.")
        XCTAssertEqual(story.podcasts.count, 2, "the empty placeholder and the real episode; recaps are never counted")
    }

    func testAnUnknownKindIsKeptNextToTheRecaps() {
        var story = makeStory(parts: 2)
        addRecap(to: &story, partIndex: 1)
        story.extras = (story.extras ?? []) + [StoryExtra(kind: "futureKind", text: "kept")]
        let composed = StoryParts(story: story).compose().story
        XCTAssertEqual(composed.extras?.first { $0.kind == "futureKind" }?.text, "kept")
        XCTAssertTrue(composed.hasRecap)
    }

    // MARK: 5. History

    func testARecapWritesNoExtraAddedLineButAPodcastDoes() {
        let before = makeStory(parts: 2)
        var withRecap = before
        addRecap(to: &withRecap, partIndex: 1)
        XCTAssertTrue(StoryHistory.events(from: before, to: withRecap).filter { $0.kind == StoryEventKind.extraAdded }.isEmpty)

        var withPodcast = before
        withPodcast.extras = (before.extras ?? []) + [StoryExtra(kind: StoryExtra.kindPodcast, text: "HOST: Hi.")]
        let events = StoryHistory.events(from: before, to: withPodcast).filter { $0.kind == StoryEventKind.extraAdded }
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events.first?.detail, StoryExtra.kindPodcast)
    }
}
