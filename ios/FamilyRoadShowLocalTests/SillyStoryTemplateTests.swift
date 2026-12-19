import XCTest
@testable import FamilyRoadShow

/// Checks every bundled Silly Story template against the format (see `SillyStoryTemplateLibrary.problems(in:)`), so
/// a bad template file fails here instead of quietly disappearing from the game.
@MainActor
final class SillyStoryTemplateTests: XCTestCase {
    func testEveryTemplateLoadsAndPassesTheCheck() {
        let loaded = SillyStoryTemplateLibrary.load(from: .main)
        XCTAssertEqual(loaded.errors, [], loaded.errors.joined(separator: "\n"))
        XCTAssertFalse(loaded.templates.isEmpty, "no templates were found in the app bundle")
    }

    func testTheGreatSnackHeistIsThere() throws {
        let library = SillyStoryTemplateLibrary(bundle: .main)
        let heist = try XCTUnwrap(library.template(id: "great-snack-heist"))
        XCTAssertEqual(heist.category, .mysteries)
        XCTAssertEqual(heist.slots(short: true).count, 6)
        XCTAssertEqual(heist.slots(short: false).count, 10)
    }

    func testTheDrawRespectsAgesAndSkipsWhatWasPlayed() throws {
        let library = SillyStoryTemplateLibrary(bundle: .main)
        let heist = try XCTUnwrap(library.template(id: "great-snack-heist"))
        let family = [Player(name: "Mom"), Player(name: "Ava", age: 6)]
        XCTAssertEqual(library.draw(in: .mysteries, players: family, playedOnTrip: [])?.id, heist.id)
        // Already played on this trip, but it's the only one: it may come back rather than leave nothing.
        XCTAssertEqual(library.draw(in: .mysteries, players: family, playedOnTrip: [heist.id])?.id, heist.id)
        // Too young for it.
        let toddler = [Player(name: "Dad"), Player(name: "Mia", age: heist.minAge - 1)]
        XCTAssertNil(library.draw(in: .mysteries, players: toddler, playedOnTrip: []))
    }

    func testPlayersFillTheCastYoungestFirstAndFallbacksFillTheRest() throws {
        let heist = try XCTUnwrap(SillyStoryTemplateLibrary(bundle: .main).template(id: "great-snack-heist"))
        XCTAssertEqual(heist.cast.count, SillyStoryTemplate.castSize)
        let dad = Player(name: "Dad"), ava = Player(name: "Ava", age: 6)
        let cast = heist.casting([dad, ava])
        XCTAssertEqual(cast["detective"]??.name, "Ava")
        XCTAssertEqual(cast["thief"]??.name, "Dad")
        XCTAssertNil(cast["sidekick"] ?? nil, "two players leave two parts to their fallbacks")
        XCTAssertNil(cast["witness"] ?? nil)
        // Never more than four players in the cast.
        let six = (1...6).map { Player(name: "P\($0)", age: 5 + $0) }
        XCTAssertEqual(heist.casting(six).values.compactMap { $0 }.count, 4)
    }

    func testFlavorKeysAndListsAlwaysHaveEnoughItems() {
        XCTAssertEqual(SillyStoryPlaceholder.flavorKey("foods2")?.kind, .foods)
        XCTAssertEqual(SillyStoryPlaceholder.flavorKey("foods2")?.index, 2)
        XCTAssertNil(SillyStoryPlaceholder.flavorKey("foods9"))
        XCTAssertNil(SillyStoryPlaceholder.flavorKey("pizza1"))
        // No model answers yet: the trip's own answers come first, then the fallbacks fill the rest.
        let trip = Trip(name: "Boston or Bust", from: "New York", to: "Boston", activities: ["Fenway Park"])
        let flavor = SillyStoryFlavor()
        for kind in SillyStoryFlavorKind.allCases {
            XCTAssertGreaterThanOrEqual(flavor.items(kind, trip: trip).count, SillyStoryFlavorKind.listSize, kind.rawValue)
        }
        XCTAssertEqual(flavor.items(.activities, trip: trip).first, "Fenway Park")
    }

    func testEveryTemplateRendersWithNothingLeftUnfilled() {
        let trip = Trip(name: "Boston or Bust", from: "New York", to: "Boston", carNickname: "the Blue Bus")
        let players = [Player(name: "Dad"), Player(name: "Ava", age: 6)]
        for template in SillyStoryTemplateLibrary(bundle: .main).templates {
            for short in [false, true] {
                let renderer = SillyStoryRenderer(template: template, trip: trip, players: players,
                                                  casting: template.casting(players), words: ["animal": "owl"],
                                                  askedOf: template.wordAssignments(players, short: short), picks: [:],
                                                  flavor: SillyStoryFlavor(), short: short)
                let rendering = renderer.render()
                XCTAssertFalse(rendering.cleanText.contains("{"), "\(template.id): \(rendering.cleanText)")
                XCTAssertFalse(rendering.cleanText.contains("<"), template.id)
                XCTAssertEqual(rendering.picks.count, template.choices.count)
                XCTAssertTrue(renderer.exportText(rendering).contains("=== INPUTS ==="))
            }
        }
    }

    func testMarkupShowsWhereEachValueCameFrom() throws {
        let heist = try XCTUnwrap(SillyStoryTemplateLibrary(bundle: .main).template(id: "great-snack-heist"))
        let ava = Player(name: "Ava", age: 6)
        let renderer = SillyStoryRenderer(template: heist, trip: nil, players: [ava], casting: heist.casting([ava]),
                                          words: ["animal": "owl"], askedOf: [:], picks: [:], flavor: SillyStoryFlavor(), short: false)
        let markup = renderer.render().markupText
        XCTAssertTrue(markup.contains("<w t=\"animal\" src=\"player\">owl</w>"))
        XCTAssertTrue(markup.contains("<c t=\"detective\" src=\"player\">Ava</c>"))
        XCTAssertTrue(markup.contains("src=\"stand-in\""))
        XCTAssertTrue(markup.contains("<w t=\"clothing\" src=\"example\">a tuxedo</w>"), "{a:…} puts the article inside the value")
        XCTAssertEqual(SillyStoryRenderer.article(for: "owl"), "an")
        XCTAssertEqual(SillyStoryRenderer.article(for: "unicorn"), "a")
    }

    func testAsksBorrowFromTheNearestAgeBand() {
        let asks = SillyStoryTemplate.Asks(young: "an animal", middle: nil, older: "an animal that hides badly")
        XCTAssertEqual(asks.text(for: SillyStoryTemplate.band(forAge: 4)), "an animal")
        XCTAssertEqual(asks.text(for: SillyStoryTemplate.band(forAge: 8)), "an animal that hides badly")
        XCTAssertEqual(asks.text(for: SillyStoryTemplate.band(forAge: nil)), "an animal that hides badly")
    }

    func testPlaceholdersAreFoundAndBadOnesReported() {
        let scan = SillyStoryPlaceholder.scan("{a:word.animal} met {cast.hero} at {flavor.landmarks1} in {setup.car} with {pick.clue}, {oops}")
        XCTAssertEqual(scan.placeholders.map(\.kind), [.word, .cast, .flavor, .setup, .pick])
        XCTAssertTrue(scan.placeholders[0].withArticle)
        XCTAssertEqual(scan.invalid, ["{oops}"])
    }

    func testStandInsUseTheirShortNameAfterTheFirstMentionAndStartSentencesWithACapital() throws {
        let heist = try XCTUnwrap(SillyStoryTemplateLibrary(bundle: .main).template(id: "great-snack-heist"))
        let matt = Player(name: "Matt")
        let text = SillyStoryRenderer(template: heist, trip: nil, players: [matt], casting: heist.casting([matt]), words: [:],
                                      askedOf: [:], picks: [:], flavor: SillyStoryFlavor(), short: false).render().cleanText
        XCTAssertEqual(text.components(separatedBy: "a raccoon in a tiny trench coat").count - 1, 1, text)
        XCTAssertTrue(text.contains("the raccoon"), text)
        XCTAssertTrue(SillyStoryRenderer.startsSentence(after: ""))
        XCTAssertTrue(SillyStoryRenderer.startsSentence(after: "It ran. "))
        XCTAssertTrue(SillyStoryRenderer.startsSentence(after: "everyone shouted, \""))
        XCTAssertFalse(SillyStoryRenderer.startsSentence(after: "said "))
        XCTAssertFalse(SillyStoryRenderer.startsSentence(after: "\"I saw it,\" said "))
    }
}
