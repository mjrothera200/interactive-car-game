import XCTest
import UIKit
@testable import FamilyRoadShow

// MARK: - "Use yourself as the hero": the profile, the selfie rules and the story flag
//
// These need no iCloud account, no network, no camera and no device (the `FamilyRoadShowLocalTests` scheme). They cover
// (design: `design/hero-myself-selfie-v1.md`):
// 1. The first name follows the Hero box's rules (a first name only, no comma, short) and an empty name clears it.
// 2. A selfie is scaled down, saved as a PNG on the phone, and deleted for good, taking the permission with it.
// 3. The selfie is offered for cover art only when the story's hero is Myself AND a selfie is saved AND sharing is allowed.
// 4. `Story.heroIsSelf` is nil for ordinary stories, reads fine from an older save, never reaches an exported file,
//    is cleared on import, and is not one of the fields iCloud Sync sends.

@MainActor
final class UserProfileTests: XCTestCase {

    private var folder: URL!
    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("UserProfileTests-\(UUID().uuidString)", isDirectory: true)
        suiteName = "UserProfileTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: folder)
        defaults.removePersistentDomain(forName: suiteName)
    }

    private func makeProfile() -> UserProfile { UserProfile(defaults: defaults, directory: folder) }

    private func image(width: CGFloat, height: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
    }

    private func makeStory(heroIsSelf: Bool? = nil) -> Story {
        var story = Story(title: "Alex's Story", theme: .fantasy, tone: .epic, heroName: "Alex, a baker", setting: "A harbor town",
                          chapters: [Chapter(title: "Chapter One", fragments: [Fragment(text: "Part one.")])])
        story.heroIsSelf = heroIsSelf
        return story
    }

    // MARK: 1. The first name

    func testNameRulesMatchTheHeroBox() {
        XCTAssertNil(UserProfile.problem(forName: "Alex"))
        XCTAssertNil(UserProfile.problem(forName: "  Alex  "))
        XCTAssertNil(UserProfile.problem(forName: ""), "An empty name just means no name is saved")
        XCTAssertNotNil(UserProfile.problem(forName: "Alex, a baker"), "A comma would make two things")
        XCTAssertNotNil(UserProfile.problem(forName: "James Johnson"), "A full name is turned away like in the Hero box")
        XCTAssertNotNil(UserProfile.problem(forName: String(repeating: "a", count: UserProfile.maxNameLength + 1)))
    }

    func testSavingAndClearingTheName() {
        let profile = makeProfile()
        XCTAssertFalse(profile.hasName)
        XCTAssertNil(profile.saveFirstName("  Alex "))
        XCTAssertEqual(profile.firstName, "Alex")
        XCTAssertTrue(profile.hasName)
        XCTAssertEqual(makeProfile().firstName, "Alex", "A new instance (a relaunch) still has it")

        XCTAssertNotNil(profile.saveFirstName("Alex, a baker"))
        XCTAssertEqual(profile.firstName, "Alex", "A name that is refused changes nothing")

        XCTAssertNil(profile.saveFirstName("   "))
        XCTAssertFalse(profile.hasName)
        XCTAssertEqual(makeProfile().firstName, "")
    }

    // MARK: 2. The selfie

    func testSelfieIsScaledDownSavedAndDeleted() throws {
        let profile = makeProfile()
        XCTAssertFalse(profile.hasSelfie)
        XCTAssertTrue(profile.saveSelfie(image(width: 3000, height: 2000)))
        let data = try XCTUnwrap(profile.selfieData)
        let saved = try XCTUnwrap(UIImage(data: data))
        XCTAssertLessThanOrEqual(max(saved.size.width, saved.size.height), UserProfile.selfieMaxDimension)
        XCTAssertGreaterThan(saved.size.width, saved.size.height, "The shape is kept")
        XCTAssertEqual(data.prefix(4), Data([0x89, 0x50, 0x4E, 0x47]), "Saved as PNG")
        XCTAssertNotNil(makeProfile().selfieData, "A new instance (a relaunch) still has it")

        profile.deleteSelfie()
        XCTAssertFalse(profile.hasSelfie)
        XCTAssertNil(makeProfile().selfieData, "The file is gone, not just hidden")
    }

    func testSmallPicturesAreNotEnlarged() throws {
        let png = try XCTUnwrap(UserProfile.normalizedPNG(from: image(width: 200, height: 100), maxDimension: 1024))
        let result = try XCTUnwrap(UIImage(data: png))
        XCTAssertEqual(result.size.width, 200)
        XCTAssertEqual(result.size.height, 100)
    }

    // MARK: 2b. Myself needs both a name and a selfie

    func testMyselfNeedsBothANameAndASelfie() {
        let profile = makeProfile()
        XCTAssertFalse(profile.isReadyToBeHero)
        profile.saveFirstName("Matt")
        XCTAssertFalse(profile.isReadyToBeHero, "A name alone is not enough")
        profile.saveSelfie(image(width: 400, height: 400))
        XCTAssertTrue(profile.isReadyToBeHero)
        profile.saveFirstName("")
        XCTAssertFalse(profile.isReadyToBeHero, "A selfie alone is not enough")
        profile.saveFirstName("Matt")
        profile.setSelfieSharingAllowed(false)
        XCTAssertFalse(profile.isReadyToBeHero, "Without the Allow permission Myself is not ready")
        profile.setSelfieSharingAllowed(true)
        XCTAssertTrue(profile.isReadyToBeHero)
        profile.deleteSelfie()
        XCTAssertFalse(profile.isReadyToBeHero)
    }

    // MARK: 3. When the selfie may go to cover art

    func testSelfieIsOnlyOfferedWithPermission() {
        let profile = makeProfile()
        XCTAssertTrue(profile.saveSelfie(image(width: 400, height: 400)))
        XCTAssertNil(profile.selfieForCoverArt, "Saved is not the same as allowed")

        profile.setSelfieSharingAllowed(true)
        XCTAssertNotNil(profile.selfieForCoverArt)
        XCTAssertEqual(makeProfile().selfieSharingAllowed, true)

        profile.setSelfieSharingAllowed(false)
        XCTAssertNil(profile.selfieForCoverArt, "Turning it off takes it back")
    }

    func testDeletingTheSelfieTakesBackThePermission() {
        let profile = makeProfile()
        profile.saveSelfie(image(width: 400, height: 400))
        profile.setSelfieSharingAllowed(true)
        profile.deleteSelfie()
        XCTAssertFalse(profile.selfieSharingAllowed)
        profile.saveSelfie(image(width: 400, height: 400))
        XCTAssertNil(profile.selfieForCoverArt, "A new selfie has to be allowed again")
    }

    func testCoverArtUsesTheSelfieOnlyForAMyselfStory() {
        let profile = makeProfile()
        profile.saveSelfie(image(width: 400, height: 400))
        profile.setSelfieSharingAllowed(true)
        XCTAssertNotNil(profile.selfie(forCoverOf: makeStory(heroIsSelf: true)))
        XCTAssertNil(profile.selfie(forCoverOf: makeStory(heroIsSelf: false)))
        XCTAssertNil(profile.selfie(forCoverOf: makeStory(heroIsSelf: nil)), "No flag means someone else")

        profile.setSelfieSharingAllowed(false)
        XCTAssertNil(profile.selfie(forCoverOf: makeStory(heroIsSelf: true)))
    }

    func testNoSelfieMeansNoImageEvenForAMyselfStory() {
        let profile = makeProfile()
        profile.setSelfieSharingAllowed(true)
        XCTAssertNil(profile.selfie(forCoverOf: makeStory(heroIsSelf: true)))
    }

    // MARK: 4. The story flag

    func testTheFlagIsNilByDefaultAndReadsFromAnOlderSave() throws {
        XCTAssertNil(makeStory().heroIsSelf)

        let encoder = JSONEncoder()
        let data = try encoder.encode(makeStory())
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertNil(object["heroIsSelf"], "Not written when it was never set")
        object["heroIsSelf"] = nil
        let older = try JSONSerialization.data(withJSONObject: object)
        XCTAssertNil(try JSONDecoder().decode(Story.self, from: older).heroIsSelf)

        let withFlag = try encoder.encode(makeStory(heroIsSelf: true))
        XCTAssertEqual(try JSONDecoder().decode(Story.self, from: withFlag).heroIsSelf, true)
    }

    func testAnExportedFileNeverCarriesTheFlag() throws {
        let file = StoryPortableFile(story: makeStory(heroIsSelf: true))
        let data = try file.encoded()
        let text = String(decoding: data, as: UTF8.self)
        XCTAssertFalse(text.contains("heroIsSelf"))
        XCTAssertNil(try StoryPortableFile.decode(from: data).story.heroIsSelf)
    }

    func testAnImportedStoryIsNotMyself() {
        var story = makeStory(heroIsSelf: true)
        story.makeMine(nil)
        XCTAssertNil(story.heroIsSelf)
    }

    func testICloudSyncRecordsDoNotCarryTheFlag() throws {
        let story = makeStory(heroIsSelf: true)
        let encoder = SyncCodec.encoder
        let pieces: [Data] = [
            try encoder.encode(StorySetup(of: story)),
            try encoder.encode(StoryState(of: story)),
            try encoder.encode(StoryWork(of: story))
        ]
        for piece in pieces {
            XCTAssertFalse(String(decoding: piece, as: UTF8.self).contains("heroIsSelf"))
        }
    }

    func test_ReloadSelfieIfMissingFindsAFileThatCouldNotBeReadAtStart() {
        // `early` stands for a profile created while the phone was locked: it saw no file. The file then appears.
        let early = makeProfile()
        XCTAssertFalse(early.hasSelfie)
        let image = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40)).image { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 40, height: 40))
        }
        XCTAssertTrue(makeProfile().saveSelfie(image))
        XCTAssertFalse(early.hasSelfie)
        early.reloadSelfieIfMissing()
        XCTAssertTrue(early.hasSelfie)
    }

    func test_ReloadSelfieIfMissingDoesNothingWithoutAFile() {
        let profile = makeProfile()
        profile.reloadSelfieIfMissing()
        XCTAssertFalse(profile.hasSelfie)
    }
}
