import XCTest
@testable import FamilyRoadShow

// MARK: - CarPlay list rules: what the car shows for saved games
//
// No device, no car and no CarPlay entitlement needed (the `FamilyRoadShowLocalTests` scheme). These cover the CarPlay
// list (`CarPlayLibrary`): which games, in which order, at most 12, and what each row says. The screens themselves (the
// list, Now Playing, starting narration from the car) can only be checked in the CarPlay Simulator or a car.

@MainActor
final class CarPlayLibraryTests: XCTestCase {

    private func makeGame(updated: TimeInterval = 0, hasStory: Bool = true) -> RoadGame {
        let chapters = hasStory ? [Chapter(title: "The Great Snack Heist", fragments: [Fragment(text: "The snack bag was empty.")])] : []
        var game = RoadGame(title: "The Great Snack Heist", theme: .fantasy, tone: .epic, heroName: "Ava", setting: "",
                            chapters: chapters, isComplete: true)
        game.updatedAt = Date(timeIntervalSince1970: updated)
        return game
    }

    func test_GamesAreNewestFirstAndSkipEmptyOnes() {
        let older = makeGame(updated: 1_000)
        let newer = makeGame(updated: 2_000)
        let empty = makeGame(updated: 3_000, hasStory: false)
        XCTAssertEqual(CarPlayLibrary.games(from: [older, empty, newer]).map(\.id), [newer.id, older.id])
    }

    func test_AtMostTwelveGames() {
        let many = (0..<20).map { makeGame(updated: TimeInterval($0)) }
        XCTAssertEqual(CarPlayLibrary.games(from: many).count, CarPlayLibrary.maximumRows)
    }

    func test_RowSaysTheGameAndTheTrip() {
        let game = makeGame()
        XCTAssertEqual(CarPlayLibrary.summary(of: game, tripName: "Beach Week"), "Silly Story · Beach Week")
        XCTAssertEqual(CarPlayLibrary.summary(of: game, tripName: nil), "Silly Story")
        XCTAssertEqual(CarPlayLibrary.summary(of: game, tripName: "  "), "Silly Story")
    }
}
