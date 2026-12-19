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
        XCTAssertEqual(kept("1.  Cuban sandwich\n2.  Key lime pie", .foods, place: "Florida"), ["Cuban sandwiches", "key lime pie"])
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

    /// From a hike's Markup export (Dec 19): sentences as landmarks, "Trail mix" kept capitalized because the trip went
    /// to "Orange Trail", and "an feather".
    func testTheHikeReplyIsFixed() {
        let landmarks = "1.  The creek flows gently.\n2.  The mountain offers a view.\n3.  The forest is quiet.\n4.  The old fire tower"
        XCTAssertEqual(kept(landmarks, .landmarks, place: "Orange Trail"),
                       ["the creek", "the mountain", "the forest", "the old fire tower"])
        XCTAssertEqual(kept("1.  Trail mix\n2.  Granola bars", .foods, place: "Orange Trail"), ["trail mix", "granola bars"])
        XCTAssertEqual(kept("1.  **A** shiny pebble\n2.  **An** feather\n3.  An acorn", .souvenirs, place: "Orange Trail"),
                       ["a shiny pebble", "a feather", "an acorn"])
    }

    /// From a workout's Markup export (Dec 19).
    func testTheWorkoutReplyIsFixed() {
        XCTAssertEqual(kept("1.  The duck pond shimmered.\n2.  The picnic table was there.\n3.  The old bandstand", .landmarks),
                       ["the duck pond", "the picnic table", "the old bandstand"])
        XCTAssertEqual(kept("1.  Banana\n2.  Strawberry\n3.  Apple slices\n4.  A peanut butter sandwich", .foods),
                       ["bananas", "strawberries", "apple slices", "peanut butter sandwiches"])
        XCTAssertEqual(kept("1.  Gloves\n2.  Towel", .souvenirs), ["gloves", "a towel"])
        XCTAssertEqual(kept("1.  **Relax** on the grass.\n2.  **Swim** a few laps", .activities),
                       ["relaxing on the grass", "swimming a few laps"])
        XCTAssertEqual(SillyStoryFlavorCheck.tidiedActivity("Listen to music"), "listening to music")
        XCTAssertEqual(SillyStoryFlavorCheck.tidiedActivity("Fenway Park"), "visiting Fenway Park")
        XCTAssertEqual(SillyStoryFlavorCheck.ingForm("ride"), "riding")
        XCTAssertEqual(SillyStoryFlavorCheck.ingForm("run"), "running")
        XCTAssertEqual(SillyStoryFlavorCheck.ingForm("eat"), "eating")
        XCTAssertEqual(SillyStoryFlavorCheck.ingForm("listen"), "listening")
    }

    /// Prefill with a sentence: the model finishes "On a run through the park I pass the duck pond," and only its own
    /// items are kept.
    func testAFinishedSentenceIsSplitIntoItems() {
        let continued = " the old bandstand, the big oak tree, and the playground. It is a lovely park!"
        XCTAssertEqual(SillyStoryFlavorCheck.sentenceItems(continued), "the old bandstand\nthe big oak tree\nthe playground")
        XCTAssertEqual(kept(SillyStoryFlavorCheck.sentenceItems(continued), .landmarks),
                       ["the old bandstand", "the big oak tree", "the playground"])
        XCTAssertEqual(kept(SillyStoryFlavorCheck.sentenceItems(" drinking a smoothie, and taking a nap."), .activities),
                       ["drinking a smoothie", "taking a nap"])
        // A numbered list anyway is used as it is.
        XCTAssertEqual(SillyStoryFlavorCheck.sentenceItems("\n1. a duck\n2. a rabbit"), "1. a duck\n2. a rabbit")
    }

    func testEveryListHasASentenceToFinishForEveryKindOfTrip() {
        for kind in TripKind.allCases {
            let trip = Trip(kind: kind, mode: kind.modes.first ?? "", name: "Test", from: "Home", to: "Riverside Park")
            for list in SillyStoryFlavorKind.allCases {
                let lead = SillyStoryFlavorQuestions.lead(list, for: trip, template: nil)
                XCTAssertNotNil(lead, "\(kind.rawValue) \(list.rawValue)")
                XCTAssertFalse(lead?.contains("{") ?? true, lead ?? "")
            }
        }
        // A workout with no place: a lead that needs {to} isn't used.
        let noPlace = Trip(kind: .workout, mode: "Run", name: "Run", from: "", to: "")
        XCTAssertNil(SillyStoryFlavorQuestions.lead(.roadsideSights, for: noPlace, template: nil))
    }

    /// From a Florida road trip's Markup export (Dec 19): add-ons after a comma, a plain verb kept, and a colon before
    /// the list.
    func testTheFloridaReplyIsFixed() {
        XCTAssertEqual(kept("1.  A seagull, soaring high.\n2.  An armadillo, digging deep.", .animals, place: "Florida"),
                       ["a seagull", "an armadillo"])
        XCTAssertEqual(kept("1.  Swim in the ocean, laughing.\n2.  Explore the Everglades, searching.\n3.  Attend a concert, singing.",
                            .activities, place: "Florida"),
                       ["swimming in the ocean", "exploring the Everglades", "attending a concert"])
        XCTAssertEqual(SillyStoryFlavorCheck.sentenceItems(":\n\n1.  Walt Disney World\n2.  Miami Beach"), "1.  Walt Disney World\n2.  Miami Beach")
        XCTAssertEqual(kept(SillyStoryFlavorCheck.sentenceItems(", a large bridge, a water tower, a cow pasture."), .roadsideSights),
                       ["a large bridge", "a water tower", "a cow pasture"])
    }

    /// From a commute's Markup export (Dec 19): items on new lines, "We'll be …" activities, sentences as animals,
    /// a dangling "a small", and "an a coffee shop".
    func testTheCommuteReplyIsFixed() {
        let landmarks = SillyStoryFlavorCheck.sentenceItems("\nThe library, the post office, the grocery store,\nThe town square, the park.")
        XCTAssertEqual(kept(landmarks, .landmarks, place: "The Calverton School"),
                       ["the library", "the post office", "the grocery store", "the town square", "the park"])
        let activities = SillyStoryFlavorCheck.sentenceItems("\nWe’ll be practicing writing words,\nWe’ll carefully organize the supplies,\nWe’ll patiently waiting for the bell.")
        XCTAssertEqual(kept(activities, .activities, place: "The Calverton School"),
                       ["practicing writing words", "organizing the supplies", "waiting for the bell"])
        let animals = SillyStoryFlavorCheck.sentenceItems("\nA robin sings in the garden, a small, fluffy bird,\nAn owl sleeps peacefully in the garden.")
        XCTAssertEqual(kept(animals, .animals, place: "The Calverton School"), ["a robin", "a fluffy bird", "an owl"])
        XCTAssertEqual(kept(SillyStoryFlavorCheck.sentenceItems(" an a coffee shop, a tree."), .roadsideSights), ["a coffee shop", "a tree"])
    }
}
