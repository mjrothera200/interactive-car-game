import XCTest
@testable import FamilyRoadShow

/// Text-mode play (step 9): the words players type are tidied, and a finished round is saved as a complete game with
/// its template, players and Markup Mode export.
@MainActor
final class SillyStoryGameTests: XCTestCase {
    func testTypedWordsAreTidied() {
        XCTAssertEqual(SillyStoryGame.cleanedWord("  giant   llama \n"), "giant llama")
        XCTAssertEqual(SillyStoryGame.cleanedWord("{word.animal}"), "word.animal", "braces would look like a placeholder")
        XCTAssertEqual(SillyStoryGame.cleanedWord(String(repeating: "a", count: 80)).count, SillyStoryGame.maxWordLength)
        XCTAssertEqual(SillyStoryGame.cleanedWord("   "), "")
    }

    func testArticlesTheStoryAlreadyHasAreNotDoubled() {
        XCTAssertTrue(SillyStoryRenderer.endsWithArticle("all the way to the "))
        XCTAssertFalse(SillyStoryRenderer.endsWithArticle("past "))
        XCTAssertEqual(SillyStoryRenderer.droppingArticle("the slushie machine"), "slushie machine")
        XCTAssertEqual(SillyStoryRenderer.droppingArticle("A tuxedo"), "tuxedo")
        XCTAssertEqual(SillyStoryRenderer.droppingArticle("theater seats"), "theater seats")
        XCTAssertEqual(SillyStoryRenderer.droppingArticle("the"), "the")
    }

    func testTheHeistReadsWellWithArticlesTypedIn() throws {
        let heist = try XCTUnwrap(SillyStoryTemplateLibrary(bundle: .main).template(id: "great-snack-heist"))
        let players = [Player(name: "Ava", age: 6)]
        let words = ["gasStationSpot": "the slushie machine", "clothing": "a tuxedo", "animal": "owl"]
        let text = SillyStoryRenderer(template: heist, trip: nil, players: players, casting: heist.casting(players),
                                      words: words, askedOf: [:], picks: [:], flavor: SillyStoryFlavor(), short: false)
            .render().cleanText
        XCTAssertTrue(text.contains("all the way to the slushie machine"))
        XCTAssertFalse(text.contains("the the"))
        XCTAssertTrue(text.contains("wearing a tuxedo"))
        XCTAssertTrue(text.contains("It wasn't an owl at all"))
    }

    func testAFinishedRoundIsSavedAsACompleteGame() throws {
        let heist = try XCTUnwrap(SillyStoryTemplateLibrary(bundle: .main).template(id: "great-snack-heist"))
        let ava = Player(name: "Ava", age: 6)
        let dad = Player(name: "Dad", isMe: true)
        let players = [dad, ava]
        let casting = heist.casting(players)
        let words = ["animal": "walrus"]
        let renderer = SillyStoryRenderer(template: heist, trip: nil, players: players, casting: casting, words: words,
                                          askedOf: heist.wordAssignments(players, short: false), picks: [:],
                                          flavor: SillyStoryFlavor(), short: false)
        let rendering = renderer.render()
        let game = SillyStoryGame.makeGame(template: heist, trip: nil, players: players, casting: casting,
                                           rendering: rendering, markupExport: renderer.exportText(rendering))

        XCTAssertTrue(game.isComplete)
        XCTAssertEqual(game.gameType, .sillyStory)
        XCTAssertEqual(game.templateID, heist.id)
        XCTAssertEqual(game.playerIDs, players.map(\.id))
        XCTAssertEqual(game.title, heist.title)
        XCTAssertEqual(game.chapters.count, 1)
        XCTAssertEqual(game.chapters[0].fragments.count, 1, "a Silly Story is one part")
        XCTAssertEqual(game.chapters[0].fragments[0].text, rendering.cleanText)
        XCTAssertEqual(game.cast?.count, SillyStoryTemplate.castSize)
        XCTAssertEqual(game.cast?.first?.name, "Ava")
        XCTAssertEqual(game.cast?.filter(\.isPlayer).count, 2, "two players, two stand-ins")
        XCTAssertFalse(rendering.cleanText.contains("{"), "every placeholder is filled")
        XCTAssertEqual(game.heroName, "Ava", "the youngest player is the detective")
        XCTAssertTrue(game.markupExport?.contains("<w t=\"animal\" src=\"player\">walrus</w>") == true)
    }
}
