import XCTest
@testable import FamilyRoadShow

/// The checks on the on-device model's trip flavor answers (`SillyStoryFlavorCheck`): plain string work, no model.
@MainActor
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
        let trip = Trip(name: "Florida", from: "Maryland", to: "Florida", activities: ["Beach", "fishing off the pier"])
        var flavor = SillyStoryFlavor()
        flavor.answers[question(.activities, trip)] = ["sailing on a boat tour"]
        XCTAssertEqual(flavor.items(.activities, trip: trip).prefix(3), ["fishing off the pier", "sailing on a boat tour", "Beach"])
    }

    func testModelListsComeAfterTheTripsOwnAnswersAndBeforeFallbacks() {
        let trip = Trip(name: "Boston", from: "Albany", to: "Boston", activities: ["visiting Grandma"])
        var flavor = SillyStoryFlavor()
        flavor.answers[question(.activities, trip)] = ["riding the Swan Boats"]
        let items = flavor.sourcedItems(.activities, trip: trip)
        XCTAssertEqual(items.prefix(2).map(\.text), ["visiting Grandma", "riding the Swan Boats"])
        XCTAssertEqual(items.prefix(3).map(\.source), [.trip, .model, .fallback])
        XCTAssertEqual(SillyStoryFlavor.placesKey(for: trip), "v\(SillyStoryFlavor.checksVersion)|roadTrip|albany|boston")
    }

    // MARK: - Questions by kind of trip

    private func question(_ kind: SillyStoryFlavorKind, _ trip: Trip, template: SillyStoryTemplate? = nil) -> String {
        SillyStoryFlavorQuestions.questions(for: trip, template: template).first { $0.kind == kind }?.question ?? ""
    }

    func testTheSharedQuestionFileHasEveryListForEveryOtherKindOfTrip() {
        let shared = SillyStoryFlavorQuestions.shared
        XCTAssertEqual(SillyStoryTemplateLibrary.flavorQuestionProblems(shared, label: "shared"), [])
        for tripKind in TripKind.allCases where tripKind != .roadTrip {
            for kind in SillyStoryFlavorKind.allCases {
                XCTAssertNotNil(shared[tripKind.rawValue]?[kind.rawValue], "\(tripKind.rawValue).\(kind.rawValue)")
            }
        }
    }

    func testEachKindOfTripAsksItsOwnQuestions() {
        let road = Trip(name: "Boston", from: "Albany", to: "Boston")
        let commute = Trip(kind: .commute, name: "School run", from: "Home", to: "Lincoln Elementary")
        XCTAssertTrue(question(.roadsideSights, road).contains("car window"))
        XCTAssertTrue(question(.roadsideSights, commute).contains("from Home to Lincoln Elementary"))
        XCTAssertNotEqual(question(.foods, road), question(.foods, commute))
        // Fallbacks follow the kind of trip too.
        XCTAssertEqual(SillyStoryFlavor().items(.foods, trip: commute).first, "a peanut butter sandwich")
        XCTAssertEqual(SillyStoryFlavor().items(.foods, trip: road).first, SillyStoryFlavorKind.foods.fallbacks.first)
    }

    func testAQuestionNeedingAnEmptyPlaceIsntAsked() {
        let workout = Trip(kind: .workout, name: "Morning run", from: "", to: "")
        let asked = SillyStoryFlavorQuestions.questions(for: workout, template: nil)
        XCTAssertFalse(asked.contains { $0.question.contains("{") })
        XCTAssertFalse(asked.contains { $0.kind == .roadsideSights }, "the workout sights question needs {to}")
        XCTAssertGreaterThanOrEqual(SillyStoryFlavor().items(.roadsideSights, trip: workout).count, SillyStoryFlavorKind.listSize)
    }

    func testATemplatesOwnQuestionWinsAndGetsItsOwnAnswers() throws {
        var template = try XCTUnwrap(SillyStoryTemplateLibrary.shared.templates.first)
        template.flavorQuestions = ["hike": ["animals": SillyStoryFlavorQuestion(
            question: "List five animals a detective might track at {to}.",
            fallbacks: ["a sneaky fox", "a guilty-looking raccoon", "a nosy owl"])]]
        XCTAssertEqual(SillyStoryTemplateLibrary.flavorQuestionProblems(template.flavorQuestions ?? [:], label: "t"), [])
        let hike = Trip(kind: .hike, name: "Falls trail", from: "", to: "Taughannock Falls")
        let own = question(.animals, hike, template: template)
        XCTAssertEqual(own, "List five animals a detective might track at Taughannock Falls.")
        XCTAssertNotEqual(own, question(.animals, hike), "without the template, the shared hike question")
        var flavor = SillyStoryFlavor()
        flavor.answers[question(.animals, hike)] = ["a chipmunk"]
        XCTAssertEqual(flavor.unasked(for: hike, template: template).map(\.kind).filter { $0 == .animals }, [.animals])
        XCTAssertEqual(flavor.items(.animals, trip: hike, template: template).first, "a sneaky fox")
        flavor.answers[own] = ["a muddy moose"]
        XCTAssertEqual(flavor.items(.animals, trip: hike, template: template).first, "a muddy moose")
        XCTAssertEqual(flavor.items(.animals, trip: hike).first, "a chipmunk")
    }

    func testBadTemplateQuestionsAreCaught() {
        let bad: SillyStoryFlavorQuestionSet = [
            "spaceTrip": [:],
            "hike": ["snacks": SillyStoryFlavorQuestion(question: "x", fallbacks: ["a", "b", "c"]),
                     "foods": SillyStoryFlavorQuestion(question: "Foods at {place}", fallbacks: ["trail mix"])]
        ]
        let problems = SillyStoryTemplateLibrary.flavorQuestionProblems(bad, label: "t")
        XCTAssertEqual(problems.count, 4, problems.joined(separator: "\n"))
    }
}
