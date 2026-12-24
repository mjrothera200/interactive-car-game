import Foundation

/// The shelves a Silly Story template sits on, picked in the last setup step. There is no Road Trip shelf: every story
/// already gets the trip layer, so every story is about this trip. The raw value is the `category` in each template
/// file, so never rename an existing raw value.
enum SillyStoryCategory: String, CaseIterable, Identifiable, Codable, Hashable {
    case animals
    case spaceAndRobots = "space-and-robots"
    case fairyTalesGoneWrong = "fairy-tales-gone-wrong"
    case mysteries
    case holidays
    // The 13+ shelves (Matt, Dec 23): teens and grown-ups, same safety screen, older humor. Shown only when every
    // player is 13 or older (or a grown-up); their templates have minAge 13.
    case groupChatChaos = "group-chat-chaos"
    case realityTV = "reality-tv"
    case bigEvents = "big-events"
    case workplaceComedy = "workplace-comedy"
    case mysteriesAndHeists = "mysteries-and-heists"

    var id: String { rawValue }

    /// The age every player must be for this shelf to show: 13 for the older shelves, none for the kids' shelves.
    static let olderShelfAge = 13

    var isOlderShelf: Bool {
        switch self {
        case .groupChatChaos, .realityTV, .bigEvents, .workplaceComedy, .mysteriesAndHeists: return true
        default: return false
        }
    }

    /// The shelves to offer these players (Matt, Dec 23): only the 13+ shelves when every player is 13 or older (no
    /// age = a grown-up), otherwise only the kids' shelves.
    /// Surprise Me's shelves: Any Age plays the kids' shelves (whoever is playing), 13+ plays the 13+ shelves.
    static func shelves(for audience: SurpriseAudience) -> [SillyStoryCategory] {
        allCases.filter { $0.isOlderShelf == (audience == .teen) }
    }

    static func shelves(for players: [Player]) -> [SillyStoryCategory] {
        let allOlder = !players.isEmpty && players.allSatisfy { ($0.age ?? olderShelfAge) >= olderShelfAge }
        return allCases.filter { $0.isOlderShelf == allOlder }
    }

    /// The shelf's name, shown in setup and said by the host ("Animals, Space or Mysteries?").
    var displayName: String {
        switch self {
        case .animals: return "Animals"
        case .spaceAndRobots: return "Space and Robots"
        case .fairyTalesGoneWrong: return "Fairy Tales Gone Wrong"
        case .mysteries: return "Mysteries"
        case .holidays: return "Holidays"
        case .groupChatChaos: return "Group Chat Chaos"
        case .realityTV: return "Reality TV"
        case .bigEvents: return "Big Events"
        case .workplaceComedy: return "Workplace Comedy"
        case .mysteriesAndHeists: return "Mysteries and Heists"
        }
    }

    /// The short name the host uses when offering three shelves out loud.
    var spokenName: String {
        switch self {
        case .animals: return "Animals"
        case .spaceAndRobots: return "Space"
        case .fairyTalesGoneWrong: return "Fairy Tales"
        case .mysteries: return "Mysteries"
        case .holidays: return "Holidays"
        case .groupChatChaos: return "Group Chat"
        case .realityTV: return "Reality TV"
        case .bigEvents: return "Big Events"
        case .workplaceComedy: return "Work"
        case .mysteriesAndHeists: return "Heists"
        }
    }

    /// One line under the name in setup.
    var blurb: String {
        switch self {
        case .animals: return "Zoo breakouts and pet show disasters."
        case .spaceAndRobots: return "Aliens, rockets and robot babysitters."
        case .fairyTalesGoneWrong: return "The classics, with a road-trip twist."
        case .mysteries: return "Missing snacks, missing shoes, and a twist."
        case .holidays: return "Reindeer with flat tires and haunted pumpkin patches."
        case .groupChatChaos: return "Bad rentals, lost phones and group chats gone wrong."
        case .realityTV: return "Reunions, cooking contests and dating show disasters."
        case .bigEvents: return "Wedding toasts, reunions and surprise parties."
        case .workplaceComedy: return "Retreats, interviews and the office potluck."
        case .mysteriesAndHeists: return "Museum heists, escape rooms and a dinner mystery."
        }
    }

    var systemImage: String {
        switch self {
        case .animals: return "pawprint.fill"
        case .spaceAndRobots: return "sparkles"
        case .fairyTalesGoneWrong: return "crown.fill"
        case .mysteries: return "magnifyingglass"
        case .holidays: return "gift.fill"
        case .groupChatChaos: return "bubble.left.and.bubble.right.fill"
        case .realityTV: return "tv.fill"
        case .bigEvents: return "party.popper.fill"
        case .workplaceComedy: return "briefcase.fill"
        case .mysteriesAndHeists: return "key.fill"
        }
    }
}
