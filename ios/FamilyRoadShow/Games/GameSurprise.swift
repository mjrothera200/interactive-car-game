import Foundation

/// One round of a game, ready for the Audio Mode host to run hands-free. Each game that can be hosted by voice adds a
/// case here (and in `GameType.surpriseLaunch` and `NavCoordinator.presentAudioMode(launching:)`).
enum GameAudioLaunch {
    case sillyStory(SillyStoryAudioPlay)

    var gameType: GameType {
        switch self {
        case .sillyStory: return .sillyStory
        }
    }
}

/// Surprise Me: one tap (on the phone's New Game screen or the car's list) and a game starts with no setup. It picks a
/// random game the family is entitled to (today only Silly Story; paid games join once their purchases exist), the
/// latest trip, and up to four players with the owner first (one player defined plays alone, two play as two). With
/// no trip saved yet it makes a silly default one, so Surprise Me never stops to ask.
@MainActor
enum GameSurprise {
    enum Problem: Error {
        /// No players at all (the owner normally always exists).
        case noPlayers
        /// No entitled game has a round for these players.
        case noGame
    }

    static func make(savedGames: [RoadGame]) -> Result<GameAudioLaunch, Problem> {
        let players = surprisePlayers()
        guard !players.isEmpty else { return .failure(.noPlayers) }
        let trip = latestOrDefaultTrip()
        for type in GameType.allCases.filter(\.isEntitled).shuffled() {
            if let launch = type.surpriseLaunch(trip: trip, players: players, savedGames: savedGames) {
                return .success(launch)
            }
        }
        return .failure(.noGame)
    }

    /// Up to four players, owner first, then the others in the order they were added.
    static func surprisePlayers() -> [Player] {
        let all = PlayerStore.shared.players
        return Array((all.filter(\.isMe) + all.filter { !$0.isMe }).prefix(SillyStoryTemplate.castSize))
    }

    /// The latest trip, or (only for Surprise Me, only when there is none) a silly default trip, saved so later games
    /// reuse it and the family can rename or edit it in My Trips.
    static func latestOrDefaultTrip() -> Trip {
        if let trip = TripStore.shared.trips.first { return trip }
        let trip = defaultTrip()
        TripStore.shared.save(trip)
        return trip
    }

    static func defaultTrip() -> Trip {
        Trip(kind: .roadTrip, name: "The Mystery Road Trip", from: "Grandma's Garage", to: "Giggle Gulch",
             carNickname: "the Rattle Wagon",
             activities: ["hunting for buried treasure", "eating ice cream on a bench"],
             sights: ["a giant rubber duck", "a cow wearing sunglasses"])
    }
}

extension GameType {
    /// Games Surprise Me may pick: free games always; paid games once their purchase is owned (phase 3).
    var isEntitled: Bool { isFree }

    /// This game's round for Surprise Me, or nil when it has none for these players.
    @MainActor
    func surpriseLaunch(trip: Trip, players: [Player], savedGames: [RoadGame]) -> GameAudioLaunch? {
        switch self {
        case .sillyStory:
            return SillyStoryAudioPlay.surprise(trip: trip, players: players, savedGames: savedGames).map(GameAudioLaunch.sillyStory)
        }
    }
}
