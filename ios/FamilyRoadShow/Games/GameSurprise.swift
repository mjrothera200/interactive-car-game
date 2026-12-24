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

/// The two Surprise Me buttons (phone New Game screen and the CarPlay list). Any Age may pick players of any age and
/// plays a game's kids' content (Silly Story: the kids' shelves). 13+ picks only players who are 13 or older or grown-ups
/// and plays the 13+ content (Silly Story: the 13+ shelves). Each game decides what its own "any age" and "13+" content
/// is in `GameType.surpriseLaunch` / `canSurprise`.
enum SurpriseAudience: String, CaseIterable, Identifiable, Hashable {
    case anyAge
    case teen

    var id: String { rawValue }

    /// The button / CarPlay row label.
    var title: String {
        switch self {
        case .anyAge: return "Surprise Me Any Age"
        case .teen: return "Surprise Me 13+"
        }
    }

    var systemImage: String {
        switch self {
        case .anyAge: return "wand.and.stars"
        case .teen: return "sparkles"
        }
    }

    /// The youngest age a 13+ surprise accepts (grown-ups have no age).
    static let teenAge = 13

    /// Whether this player can be picked for this surprise.
    func admits(_ player: Player) -> Bool {
        switch self {
        case .anyAge: return true
        case .teen: return (player.age ?? Self.teenAge) >= Self.teenAge
        }
    }

    /// Said when no player can be picked (only possible for 13+).
    var noPlayersMessage: String {
        switch self {
        case .anyAge: return "Add yourself as a player in Family Road Show on your iPhone first."
        case .teen: return "Surprise Me 13+ needs a player who is 13 or older, or a grown-up. Add one in Family Road Show on your iPhone."
        }
    }

    static let noGameMessage = "No game fits these players yet. Check the players in Family Road Show on your iPhone."
}

/// Surprise Me: one tap (on the phone's New Game screen or the car's list) and a game starts with no setup. It picks a
/// random game the family is entitled to (every game in `GameType`, free or owned), the latest trip, and up to four
/// players with the owner first (one player defined plays alone, two play as two), filtered by the `SurpriseAudience`.
/// With no trip saved yet it makes a silly default one, so Surprise Me never stops to ask. A new game joins Surprise
/// Me by adding its cases to `GameType.canSurprise`, `GameType.surpriseLaunch`, `GameAudioLaunch` and its setup screen.
@MainActor
enum GameSurprise {
    enum Problem: Error {
        /// No player fits the audience (the owner normally always exists; 13+ may have nobody old enough).
        case noPlayers
        /// No entitled game has a round for these players.
        case noGame
    }

    /// Every game is 1 to 4 players.
    static let maxPlayers = 4

    /// Hands-free (Audio Mode / CarPlay): a random entitled game with a round for these players.
    static func make(audience: SurpriseAudience, savedGames: [RoadGame]) -> Result<GameAudioLaunch, Problem> {
        let players = surprisePlayers(for: audience)
        guard !players.isEmpty else { return .failure(.noPlayers) }
        let trip = latestOrDefaultTrip()
        for type in GameType.allCases.filter(\.isEntitled).shuffled() {
            if let launch = type.surpriseLaunch(trip: trip, players: players, audience: audience, savedGames: savedGames) {
                return .success(launch)
            }
        }
        return .failure(.noGame)
    }

    /// On the phone: which game's setup to open for this surprise (a random entitled game that has a round for these
    /// players), or why there is none.
    static func pickGame(audience: SurpriseAudience) -> Result<GameType, Problem> {
        let players = surprisePlayers(for: audience)
        guard !players.isEmpty else { return .failure(.noPlayers) }
        guard let type = GameType.allCases.filter(\.isEntitled).shuffled()
            .first(where: { $0.canSurprise(players: players, audience: audience) }) else { return .failure(.noGame) }
        return .success(type)
    }

    /// Up to four players this audience admits, owner first, then the others in the order they were added.
    static func surprisePlayers(for audience: SurpriseAudience) -> [Player] {
        let all = PlayerStore.shared.players.filter(audience.admits)
        return Array((all.filter(\.isMe) + all.filter { !$0.isMe }).prefix(maxPlayers))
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

    /// Whether this game has a Surprise Me round for these players and audience (used to pick a game on the phone).
    @MainActor
    func canSurprise(players: [Player], audience: SurpriseAudience) -> Bool {
        switch self {
        case .sillyStory:
            return !SillyStoryAudioPlay.surpriseShelves(players: players, audience: audience).isEmpty
        }
    }

    /// This game's hands-free round for Surprise Me, or nil when it has none for these players and audience.
    @MainActor
    func surpriseLaunch(trip: Trip, players: [Player], audience: SurpriseAudience, savedGames: [RoadGame]) -> GameAudioLaunch? {
        switch self {
        case .sillyStory:
            return SillyStoryAudioPlay.surprise(trip: trip, players: players, audience: audience, savedGames: savedGames)
                .map(GameAudioLaunch.sillyStory)
        }
    }
}
