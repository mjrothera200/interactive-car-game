import Foundation
import UIKit

/// What the CarPlay screen shows and how it describes it. Pure data and wording, no CarPlay types, so the rules (which
/// games, in which order, how many, what each row says) can be read and tested apart from the templates.
///
/// Limits from Apple's CarPlay guide for audio apps: some cars show only 12 list items, so the list is at most 12.
@MainActor
enum CarPlayLibrary {
    /// The most rows any CarPlay list shows.
    static let maximumRows = 12

    /// The games CarPlay can play back: every saved game with a story, newest change first, at most 12.
    static func games() -> [RoadGame] {
        games(from: SharedApp.appState.soloStories)
    }

    static func games(from all: [RoadGame]) -> [RoadGame] {
        let playable = all
            .filter { !$0.chapters.isEmpty }
            .sorted { $0.updatedAt > $1.updatedAt }
        return Array(playable.prefix(maximumRows))
    }

    /// The row's second line: the game and the trip it was played on ("Silly Story · Beach Week"), or just the game.
    static func summary(of game: RoadGame) -> String {
        summary(of: game, tripName: game.tripID.flatMap { TripStore.shared.trip(id: $0) }?.name)
    }

    static func summary(of game: RoadGame, tripName: String?) -> String {
        let trip = tripName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trip.isEmpty ? game.gameType.displayName : "\(game.gameType.displayName) · \(trip)"
    }

    /// The game's cover as a small square image for a list row, or nil when it has none the app can draw cheaply.
    static func listImage(for game: RoadGame, side: CGFloat = 90) -> UIImage? {
        guard let image = NowPlayingArtwork.image(for: game, surface: "carplay-list") else { return nil }
        let size = CGSize(width: side, height: side)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 2
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            let scale = max(side / image.size.width, side / image.size.height)
            let drawn = CGSize(width: image.size.width * scale, height: image.size.height * scale)
            image.draw(in: CGRect(x: (side - drawn.width) / 2, y: (side - drawn.height) / 2, width: drawn.width, height: drawn.height))
        }
    }
}
