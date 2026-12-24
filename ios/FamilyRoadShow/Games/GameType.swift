import Foundation

/// One game in the New Game catalog. Family Road Show launches with Silly Story only; each later game is a new case
/// here plus its own setup and play screens. The raw value is stored with each played game (RoadGame, from step 6), so
/// never rename an existing case's raw value.
enum GameType: String, CaseIterable, Identifiable, Codable, Hashable {
    case sillyStory

    var id: String { rawValue }

    /// The name shown on the catalog card and said by the host.
    var displayName: String {
        switch self {
        case .sillyStory: return "Silly Story"
        }
    }

    /// One line under the name on the catalog card.
    var pitch: String {
        switch self {
        case .sillyStory:
            return "Everyone calls out silly words, then the host reads the story they made."
        }
    }

    /// SF Symbol for the catalog card.
    var systemImage: String {
        switch self {
        case .sillyStory: return "text.bubble"
        }
    }

    /// Who it suits, shown on the card.
    var playersLabel: String {
        switch self {
        case .sillyStory: return "1 to 4 players, ages 4 and up"
        }
    }

    /// About how long one round takes, shown on the card.
    var lengthLabel: String {
        switch self {
        case .sillyStory: return "About 3 to 5 minutes"
        }
    }

    /// Free games always run on the on-device model; paid games come later with their own purchase rules.
    var isFree: Bool {
        switch self {
        case .sillyStory: return true
        }
    }

    /// Games shown in the catalog, in order.
    static var catalog: [GameType] { allCases }
}

/// Pushed from the catalog to open a game's setup. `surprise` (Surprise Me Any Age / 13+) skips setup with the
/// latest trip, up to four players the audience admits, and the game's own random pick for that audience.
struct GameSetupRoute: Hashable {
    let gameType: GameType
    var surprise: SurpriseAudience? = nil
}
