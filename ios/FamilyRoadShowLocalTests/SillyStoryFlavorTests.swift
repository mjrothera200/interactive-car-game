import XCTest
@testable import FamilyRoadShow

/// The checks on the on-device model's trip flavor answers (`SillyStoryFlavorCheck`): plain string work, no model.
final class SillyStoryFlavorTests: XCTestCase {
    private func kept(_ reply: String, _ kind: SillyStoryFlavorKind, place: String = "Boston") -> [String] {
        SillyStoryFlavorCheck.check(reply: reply, kind: kind, place: place, alreadyKept: []).compactMap(\.kept)
    }

    func testANumberedReplyIsCleanedAndShaped() {
        let reply = """
        Here are five foods Boston is known for:
        1. **Clam chowder** - a creamy soup
        2. Boston cream pie
        3. Lobster rolls.
        4. Baked beans (the city's nickname)
        5. Clam chowder
        """
        XCTAssertEqual(kept(reply, .foods), ["clam chowder", "Boston cream pie", "lobster rolls", "baked beans"])
        XCTAssertEqual(kept("1.  Cuban sandwich\n2.  Key lime pie", .foods, place: "Florida"), ["Cuban sandwich", "key lime pie"])
    }

    func testThingsGetAnArticleAndActivitiesStartLowerCase() {
        XCTAssertEqual(kept("1. Seagull\n2. Harbor seal\n3. An osprey", .animals), ["a seagull", "a harbor seal", "an osprey"])
        XCTAssertEqual(kept("- Riding the Swan Boats\n- Walking the Freedom Trail\n- Fenway Park", .activities),
                       ["riding the Swan Boats", "walking the Freedom Trail"])
        XCTAssertEqual(kept("1. Fenway Park\n2. the New England Aquarium", .landmarks), ["Fenway Park", "the New England Aquarium"])
    }

    func testBadPhrasesAreThrownOutWithAReason() {
        let verdicts = SillyStoryFlavorCheck.check(reply: "1. Boston\n2. Route 66 diner\n3. What a lovely city to visit and enjoy with the kids!",
                                                   kind: .landmarks, place: "Boston", alreadyKept: [])
        XCTAssertEqual(verdicts.map(\.kept), [nil, nil, nil])
        XCTAssertEqual(verdicts.map(\.reason), ["just the place's name", "has a number", "too long"])
    }

    func testRepeatsOfWhatWasAlreadyKeptAreSkipped() {
        let verdicts = SillyStoryFlavorCheck.check(reply: "1. a snow globe\n2. a foam finger", kind: .souvenirs, place: "Boston",
                                                   alreadyKept: ["a snow globe"])
        XCTAssertEqual(verdicts.compactMap(\.kept), ["a foam finger"])
        XCTAssertEqual(verdicts.first?.reason, "repeat")
    }

    func testTheFamilysOwnAnswersAreTidied() {
        XCTAssertEqual(["Beach", "the aquarium", "Fenway Park", "swimming at the lake", "Visiting Grandma"].map(SillyStoryFlavorCheck.tidiedActivity),
                       ["going to the beach", "going to the aquarium", "visiting Fenway Park", "swimming at the lake", "visiting Grandma"])
        XCTAssertEqual(["Lighthouse", "big bridges", "Wake Forest University", "an old barn"].map { SillyStoryFlavorCheck.tidiedSight($0, place: "Florida") },
                       ["a lighthouse", "big bridges", "Wake Forest University", "an old barn"])
    }

    func testATripAnswerThatDoesntReadWellGoesAfterTheModels() {
        var flavor = SillyStoryFlavor()
        flavor.lists[.activities] = ["sailing on a boat tour"]
        let trip = Trip(name: "Florida", from: "Maryland", to: "Florida", activities: ["Beach", "fishing off the pier"])
        XCTAssertEqual(flavor.items(.activities, trip: trip).prefix(3), ["fishing off the pier", "sailing on a boat tour", "Beach"])
    }

    func testModelListsComeAfterTheTripsOwnAnswersAndBeforeFallbacks() {
        var flavor = SillyStoryFlavor()
        flavor.lists[.activities] = ["riding the Swan Boats"]
        let trip = Trip(name: "Boston", from: "Albany", to: "Boston", activities: ["visiting Grandma"])
        let items = flavor.sourcedItems(.activities, trip: trip)
        XCTAssertEqual(items.prefix(2).map(\.text), ["visiting Grandma", "riding the Swan Boats"])
        XCTAssertEqual(items.prefix(3).map(\.source), [.trip, .model, .fallback])
        XCTAssertEqual(SillyStoryFlavor.placesKey(for: trip), "v\(SillyStoryFlavor.checksVersion)|albany|boston")
    }
}
