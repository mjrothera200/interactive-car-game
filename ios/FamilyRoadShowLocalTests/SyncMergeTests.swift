import XCTest
import CloudKit
@testable import FamilyRoadShow

// MARK: - iCloud Sync: taking a story apart, merging, and forks
//
// These need no iCloud account, no network and no device: they run the pure parts of the sync layer (Sync/SyncModel.swift)
// on the simulator (the `FamilyRoadShowLocalTests` scheme).
//
// 1. A story taken apart and put back together is the same story.
// 2. Two devices that each added a part to the same story give a fork: the newer line stays the story, the other is kept as
//    a copy, and the copy is the same on every device (same id).
// 3. A record from iCloud replaces a local record this device has not changed, and the newer edit wins when both changed.
// 4. A part that arrives before the part it follows is held back, then placed.

final class SyncMergeTests: XCTestCase {

    private func makeStory(parts: Int = 3, updated: Date = Date(timeIntervalSince1970: 1_000)) -> Story {
        let fragments = (0..<parts).map { Fragment(text: "Part \($0 + 1) text.") }
        var story = Story(title: "The Lantern", theme: .fantasy, tone: .epic, heroName: "Mara", setting: "A harbor town",
                          chapters: [Chapter(title: "Chapter One", fragments: fragments)])
        story.updatedAt = updated
        story.history = [StoryEvent(kind: StoryEventKind.storyStarted, date: updated)]
        return story
    }

    func testTakenApartAndPutBackTogetherIsTheSameStory() {
        let story = makeStory()
        let composed = StoryParts(story: story).compose()
        XCTAssertEqual(composed.story, story)
        XCTAssertTrue(composed.forks.isEmpty)
        XCTAssertTrue(composed.orphans.isEmpty)
    }

    func testDraftHashesAreStableAndChangeWithContent() {
        let story = makeStory()
        let first = StoryParts(story: story).drafts()
        let second = StoryParts(story: story).drafts()
        XCTAssertEqual(first.mapValues(\.hash), second.mapValues(\.hash))

        var edited = story
        edited.chapters[0].fragments[1].text = "Changed."
        let changed = StoryParts(story: edited).drafts()
        let differing = changed.filter { first[$0.key]?.hash != $0.value.hash }.keys
        XCTAssertTrue(differing.contains(SyncNames.partName(story.chapters[0].fragments[1].id)))
        XCTAssertFalse(differing.contains(SyncNames.partName(story.chapters[0].fragments[0].id)))
    }

    func testTwoDevicesAddingAPartGiveAForkThatKeepsBothLines() {
        let base = makeStory()
        var parts = StoryParts(story: base)
        let lastID = base.chapters[0].fragments.last!.id
        let chapterID = base.chapters[0].id
        let older = SyncPart(id: UUID(), chapterID: chapterID, order: 3, parentID: lastID, text: "Older line.",
                             authorName: nil, hasBeenChanged: false, responseID: nil, editedAt: Date(timeIntervalSince1970: 2_000))
        let newer = SyncPart(id: UUID(), chapterID: chapterID, order: 3, parentID: lastID, text: "Newer line.",
                             authorName: nil, hasBeenChanged: false, responseID: nil, editedAt: Date(timeIntervalSince1970: 3_000))
        parts.parts[older.id] = older
        parts.parts[newer.id] = newer

        let composed = parts.compose()
        XCTAssertEqual(composed.story.chapters[0].fragments.last?.text, "Newer line.")
        XCTAssertEqual(composed.story.fragmentCount, 4)
        XCTAssertEqual(composed.forks.count, 1)
        let fork = composed.forks[0]
        XCTAssertEqual(fork.chapters[0].fragments.last?.text, "Older line.")
        XCTAssertTrue(fork.title.hasSuffix("(other device)"))
        XCTAssertLessThanOrEqual(fork.title.count, Story.maxTitleLength)
        XCTAssertNotEqual(fork.id, base.id)

        // Every device works out the same copy.
        let again = parts.compose()
        XCTAssertEqual(again.forks.first?.id, fork.id)
        XCTAssertEqual(again.forks.first, fork)
    }

    func testPartWithoutItsParentIsHeldBackThenPlaced() {
        let base = makeStory(parts: 2)
        var parts = StoryParts(story: base)
        let chapterID = base.chapters[0].id
        let missingParent = UUID()
        let late = SyncPart(id: UUID(), chapterID: chapterID, order: 3, parentID: missingParent, text: "Late.",
                            authorName: nil, hasBeenChanged: false, responseID: nil, editedAt: Date())
        parts.parts[late.id] = late
        var composed = parts.compose()
        XCTAssertEqual(composed.orphans.map(\.id), [late.id])
        XCTAssertEqual(composed.story.fragmentCount, 2)

        // The part it follows arrives, hooked onto the end of the story.
        let bridge = SyncPart(id: missingParent, chapterID: chapterID, order: 2, parentID: base.chapters[0].fragments.last!.id,
                              text: "Bridge.", authorName: nil, hasBeenChanged: false, responseID: nil, editedAt: Date())
        parts.parts[bridge.id] = bridge
        composed = parts.compose()
        XCTAssertTrue(composed.orphans.isEmpty)
        XCTAssertEqual(composed.story.chapters[0].fragments.map(\.text), ["Part 1 text.", "Part 2 text.", "Bridge.", "Late."])
    }

    func testRemoteRecordReplacesAnUnchangedLocalPartAndNewerEditWinsOtherwise() {
        let story = makeStory()
        var parts = StoryParts(story: story)
        let target = story.chapters[0].fragments[1]
        let zone = SyncNames.storyZoneID(story.id)

        // iCloud has a changed version of the part.
        var remotePart = parts.parts[target.id]!
        remotePart.text = "Edited on another device."
        remotePart.editedAt = Date(timeIntervalSince1970: 5_000)
        let record = CKRecord(recordType: SyncNames.RecordType.part, recordID: CKRecord.ID(recordName: SyncNames.partName(target.id), zoneID: zone))
        SyncCodec.fill(record, from: StoryParts.draft(remotePart), assetURL: nil)

        // Local part has not changed since the last sync: the remote one replaces it.
        let localHash = StoryParts.draft(parts.parts[target.id]!).hash
        var unchanged = parts
        let firstOutcome = SyncMerge.merge(record, into: &unchanged, cachedHash: localHash)
        XCTAssertEqual(firstOutcome, SyncMergeOutcome.appliedRemote)
        XCTAssertEqual(unchanged.parts[target.id]?.text, "Edited on another device.")

        // Both changed: the local edit is newer, so it stays.
        parts.parts[target.id]?.text = "Edited here, later."
        parts.parts[target.id]?.editedAt = Date(timeIntervalSince1970: 9_000)
        let secondOutcome = SyncMerge.merge(record, into: &parts, cachedHash: localHash)
        XCTAssertEqual(secondOutcome, SyncMergeOutcome.keptLocal)
        XCTAssertEqual(parts.parts[target.id]?.text, "Edited here, later.")
    }

    /// The story, setup and work records of a story, as iCloud would hand them back.
    private func detailRecords(of story: Story) -> [CKRecord] {
        let zone = SyncNames.storyZoneID(story.id)
        let header = StoryParts(story: story).header
        return [StoryParts.draft(state: header), StoryParts.draft(setup: header), StoryParts.draft(work: header)].map { draft in
            let record = CKRecord(recordType: draft.recordType, recordID: CKRecord.ID(recordName: draft.recordName, zoneID: zone))
            SyncCodec.fill(record, from: draft, assetURL: nil)
            return record
        }
    }

    func testEmptyPodcastAndRecapSyncAndComeBackInTheSameOrder() {
        var story = makeStory()
        story.extras = StoryExtra.placeholders(for: story)
        XCTAssertEqual(story.extras?.map(\.kind).sorted(), ["podcast", "recap"])
        XCTAssertTrue(story.extras?.allSatisfy(\.isEmpty) ?? false)

        let drafts = StoryParts(story: story).drafts()
        XCTAssertEqual(drafts.values.filter { $0.recordType == SyncNames.RecordType.extra }.count, 2)
        // Same ids on every device, and the story composes back to exactly itself.
        XCTAssertEqual(StoryExtra.placeholders(for: story).map(\.id), story.extras?.map(\.id))
        XCTAssertEqual(StoryParts(story: story).compose().story, story)
    }

    func testTheAuthorIsTheStorysFirstPlayerAndSyncsAsItsOwnRecord() {
        var story = makeStory()
        story.authorID = nil // not known yet
        story.players = [StoryPlayer.owner(of: story)]
        XCTAssertTrue(story.hasMissingAuthor)

        let drafts = StoryParts(story: story).drafts()
        let playerDrafts = drafts.values.filter { $0.recordType == SyncNames.RecordType.player }
        XCTAssertEqual(playerDrafts.count, 1)
        XCTAssertEqual(playerDrafts.first?.fields["role"], .string("owner"))
        XCTAssertEqual(playerDrafts.first?.fields["status"], .string("accepted"))
        XCTAssertNil(playerDrafts.first?.fields["userID"], "no id until iCloud has said who the reader is")
        XCTAssertEqual(StoryParts(story: story).compose().story, story)

        // Once the reader's id is known it is filled in everywhere without counting as an edit.
        let before = story.updatedAt
        story.fillMissingAuthors("_owner")
        XCTAssertEqual(story.players?.first?.userID, "_owner")
        XCTAssertEqual(story.updatedAt, before)
        XCTAssertFalse(story.hasMissingAuthor)
        let filled = StoryParts(story: story).drafts().values.first { $0.recordType == SyncNames.RecordType.player }
        XCTAssertEqual(filled?.fields["userID"], .string("_owner"))
    }

    func testAnInvitedFriendsAnswerComesBackFromICloudWithoutTouchingTheOwner() {
        var story = makeStory()
        story.players = [StoryPlayer.owner(of: story)]
        var parts = StoryParts(story: story)

        let friendID = SyncHash.derivedUUID("player", story.id.uuidString, "_friend")
        let invited = StoryPlayer(id: friendID, userID: "_friend", displayName: "Sam", role: "editor", status: "invited",
                                  invitedByID: "_owner", invitedAt: Date(timeIntervalSince1970: 2_000),
                                  updatedAt: Date(timeIntervalSince1970: 2_000))
        func record(_ player: StoryPlayer) -> CKRecord {
            let r = CKRecord(recordType: SyncNames.RecordType.player,
                             recordID: CKRecord.ID(recordName: SyncNames.playerName(player.id), zoneID: SyncNames.storyZoneID(story.id)))
            SyncCodec.fill(r, from: StoryParts.draft(player)!, assetURL: nil)
            return r
        }
        XCTAssertEqual(SyncMerge.merge(record(invited), into: &parts, cachedHash: nil), SyncMergeOutcome.appliedRemote)
        var accepted = invited
        accepted.status = "accepted"
        accepted.respondedAt = Date(timeIntervalSince1970: 3_000)
        accepted.joinedAt = Date(timeIntervalSince1970: 3_000)
        accepted.updatedAt = Date(timeIntervalSince1970: 3_000)
        let invitedHash = StoryParts.draft(invited)!.hash
        XCTAssertEqual(SyncMerge.merge(record(accepted), into: &parts, cachedHash: invitedHash), SyncMergeOutcome.appliedRemote)

        let players = parts.compose().story.players ?? []
        XCTAssertEqual(players.count, 2)
        XCTAssertEqual(players.first { $0.id == friendID }?.status, "accepted")
        XCTAssertEqual(players.first { $0.isOwner }, story.players?.first)
    }

    func testEveryNewStoryStartsWithTheAuthorsTurn() {
        var story = makeStory()
        story.players = [StoryPlayer.owner(of: story)]
        story.turn = TurnAssignment.start(of: story)
        XCTAssertEqual(story.turn?.playerID, story.players?.first?.id)
        XCTAssertEqual(story.turn?.turnNumber, 0)
        XCTAssertNil(story.turn?.dueAt)
        XCTAssertEqual(story.players?.first?.turnOrder, 0)

        let drafts = StoryParts(story: story).drafts()
        XCTAssertEqual(drafts[SyncNames.turnRecordName]?.recordType, SyncNames.RecordType.turn)
        XCTAssertEqual(StoryParts(story: story).compose().story, story)
    }

    func testTheTurnOnlyMovesForward() {
        var story = makeStory()
        story.players = [StoryPlayer.owner(of: story)]
        story.turn = TurnAssignment.start(of: story)
        let friend = SyncHash.derivedUUID("player", story.id.uuidString, "_friend")
        var parts = StoryParts(story: story)

        func record(_ turn: TurnAssignment) -> CKRecord {
            let r = CKRecord(recordType: SyncNames.RecordType.turn,
                             recordID: CKRecord.ID(recordName: SyncNames.turnRecordName, zoneID: SyncNames.storyZoneID(story.id)))
            SyncCodec.fill(r, from: StoryParts.draft(turn)!, assetURL: nil)
            return r
        }
        let start = story.turn!
        let second = TurnAssignment(turnNumber: 1, playerID: friend, assignedAt: Date(timeIntervalSince1970: 5_000),
                               dueAt: Date(timeIntervalSince1970: 5_000 + 86_400), previousPlayerID: start.playerID,
                               reason: TurnAssignment.reasonCompleted)
        // A higher number replaces this device's turn even though this device has changed nothing and even if it had.
        XCTAssertEqual(SyncMerge.merge(record(second), into: &parts, cachedHash: "something-else"), SyncMergeOutcome.appliedRemote)
        XCTAssertEqual(parts.turn?.turnNumber, 1)
        // An older number never moves it back.
        XCTAssertEqual(SyncMerge.merge(record(start), into: &parts, cachedHash: "something-else"), SyncMergeOutcome.keptLocal)
        XCTAssertEqual(parts.turn?.playerID, friend)
    }

    func testWorkCountersTakeTheLargerNumberWhenBothChanged() {
        var local = makeStory()
        local.totalTokensUsed = 500
        local.updatedAt = Date(timeIntervalSince1970: 2_000)
        var remote = local
        remote.totalTokensUsed = 900
        remote.updatedAt = Date(timeIntervalSince1970: 3_000)
        remote.lastResponseID = "resp_remote"

        var parts = StoryParts(story: local)
        let work = detailRecords(of: remote)[2]
        _ = SyncMerge.merge(work, into: &parts, cachedHash: "something-else")
        XCTAssertEqual(parts.header.totalTokensUsed, 900)
        XCTAssertEqual(parts.header.lastResponseID, "resp_remote")

        // And the other way round: a smaller remote counter never lowers the local one.
        var lowerRemote = remote
        lowerRemote.totalTokensUsed = 100
        lowerRemote.updatedAt = Date(timeIntervalSince1970: 4_000)
        var parts2 = StoryParts(story: remote)
        let work2 = detailRecords(of: lowerRemote)[2]
        _ = SyncMerge.merge(work2, into: &parts2, cachedHash: "something-else")
        XCTAssertEqual(parts2.header.totalTokensUsed, 900)
    }

    func testStateRecordCarriesTheTitleAndAFinishedStoryStaysFinished() {
        var local = makeStory()
        local.updatedAt = Date(timeIntervalSince1970: 2_000)
        local.isComplete = true
        var remote = local
        remote.isComplete = false
        remote.title = "Renamed"
        remote.updatedAt = Date(timeIntervalSince1970: 3_000)

        var parts = StoryParts(story: local)
        _ = SyncMerge.merge(detailRecords(of: remote)[0], into: &parts, cachedHash: "something-else")
        XCTAssertEqual(parts.header.title, "Renamed")
        XCTAssertTrue(parts.header.isComplete)
        XCTAssertEqual(parts.header.updatedAt, Date(timeIntervalSince1970: 3_000))
    }

    func testAnOrdinaryTurnLeavesTheSetupRecordAlone() {
        let before = makeStory()
        var after = before
        after.updatedAt = Date(timeIntervalSince1970: 5_000)
        after.suggestedNextIdeas = ["A door opens.", "The lamp goes out."]
        after.lastChosenIdea = "A door opens."
        after.lastResponseID = "resp_123"
        after.totalTokensUsed = 4_200
        after.chapters[0].fragments.append(Fragment(text: "Part 4 text."))

        let b = StoryParts(story: before).drafts()
        let a = StoryParts(story: after).drafts()
        XCTAssertEqual(a[SyncNames.setupRecordName]?.hash, b[SyncNames.setupRecordName]?.hash, "a turn must not rewrite the setup")
        XCTAssertNotEqual(a[SyncNames.workRecordName]?.hash, b[SyncNames.workRecordName]?.hash)
        XCTAssertNotEqual(a[SyncNames.storyRecordName]?.hash, b[SyncNames.storyRecordName]?.hash)
    }

    func testANewStoryIsBuiltOnlyOnceTheStoryAndSetupRecordsHaveBothArrived() {
        var story = makeStory()
        story.authorID = "_owner"
        story.richDetails = nil
        story.lastResponseID = "resp_9"
        story.suggestedNextIdeas = ["One", "Two"]
        let records = detailRecords(of: story)

        XCTAssertNil(StoryParts.bootstrap(from: [records[0]]), "no setup yet")
        XCTAssertNil(StoryParts.bootstrap(from: [records[1]]), "no story record yet")
        let built = StoryParts.bootstrap(from: records)?.header
        XCTAssertEqual(built, StoryParts(story: story).header)
        // The work record is optional: without it the setup and state still make a story.
        let withoutWork = StoryParts.bootstrap(from: [records[0], records[1]])?.header
        XCTAssertEqual(withoutWork?.heroName, "Mara")
        XCTAssertNil(withoutWork?.lastResponseID)
    }

    func testEveryStoryFieldIsCarriedByOneOfTheThreeGroups() {
        // Fails when a field is added to Story without being given to StorySetup, StoryState or StoryWork (it would
        // silently stop syncing).
        let story = makeStory()
        let carried = Set(Mirror(reflecting: StorySetup(of: story)).children.compactMap(\.label))
            .union(Mirror(reflecting: StoryState(of: story)).children.compactMap(\.label))
            .union(Mirror(reflecting: StoryWork(of: story)).children.compactMap(\.label))
        let storyFields = Set(Mirror(reflecting: story).children.compactMap(\.label))
        let travelSeparately: Set<String> = ["id", "chapters", "coverImageData", "extras", "history", "players", "turn"]
        XCTAssertEqual(storyFields.subtracting(carried).subtracting(travelSeparately), [])
    }

    func testAStoryFromTheFirstTestBuildsStillReads() throws {
        let story = makeStory()
        let header = StoryParts(story: story).header
        let record = CKRecord(recordType: SyncNames.RecordType.story,
                              recordID: CKRecord.ID(recordName: SyncNames.storyRecordName, zoneID: SyncNames.storyZoneID(story.id)))
        record["header"] = try XCTUnwrap(SyncCodec.encode(header)) as CKRecordValue
        XCTAssertEqual(StoryParts.bootstrap(from: [record])?.header.heroName, "Mara")
    }

    func testAuthorIdsTravelThroughSyncAndAreFilledOnlyWhereMissing() {
        var story = makeStory()
        story.authorID = "_owner"
        story.chapters[0].fragments[0].authorID = "_owner"
        story.chapters[0].fragments[1].authorID = "_friend"
        let composed = StoryParts(story: story).compose().story
        XCTAssertEqual(composed.authorID, "_owner")
        XCTAssertEqual(composed.chapters[0].fragments.map(\.authorID), ["_owner", "_friend", nil])

        // Filling in the missing ids keeps a writer who is already named, and does not count as a change.
        var filled = composed
        let before = filled.updatedAt
        XCTAssertTrue(filled.hasMissingAuthor)
        filled.fillMissingAuthors("_me")
        XCTAssertEqual(filled.chapters[0].fragments.map(\.authorID), ["_owner", "_friend", "_me"])
        XCTAssertFalse(filled.hasMissingAuthor)
        XCTAssertEqual(filled.updatedAt, before)

        // The author id is part of what is compared, so a filled-in part is uploaded.
        let hashes = StoryParts(story: story).drafts().mapValues(\.hash)
        let filledHashes = StoryParts(story: filled).drafts().mapValues(\.hash)
        XCTAssertNotEqual(hashes[SyncNames.partName(story.chapters[0].fragments[2].id)],
                          filledHashes[SyncNames.partName(story.chapters[0].fragments[2].id)])
    }

    func testAnImportedStoryBelongsToTheImporter() {
        var story = makeStory()
        story.authorID = "_owner"
        story.chapters[0].fragments[1].authorID = "_friend"
        story.extras = [StoryExtra(kind: "podcast", creatorID: "_friend")]
        story.makeMine("_me")
        XCTAssertEqual(story.authorID, "_me")
        XCTAssertEqual(Set(story.chapters[0].fragments.map(\.authorID)), ["_me"])
        XCTAssertEqual(story.extras?.first?.creatorID, "_me")
        story.makeMine(nil)
        XCTAssertNil(story.authorID)
        XCTAssertTrue(story.hasMissingAuthor)
    }

    func testHistoryRecordsWhatChanged() {
        let before = makeStory(parts: 2)
        var after = before
        after.chapters[0].fragments.append(Fragment(text: "A new part."))
        after.chapters[0].fragments[0].text = "Rewritten."
        after.title = "A New Title"
        let kinds = StoryHistory.events(from: before, to: after).map(\.kind)
        XCTAssertTrue(kinds.contains(StoryEventKind.partAdded))
        XCTAssertTrue(kinds.contains(StoryEventKind.partChanged))
        XCTAssertTrue(kinds.contains(StoryEventKind.titleChanged))
        XCTAssertTrue(StoryHistory.events(from: after, to: after).isEmpty)
    }
}
