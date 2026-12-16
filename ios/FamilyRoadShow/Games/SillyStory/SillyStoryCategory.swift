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

    var id: String { rawValue }

    /// The shelf's name, shown in setup and said by the host ("Animals, Space or Mysteries?").
    var displayName: String {
        switch self {
        case .animals: return "Animals"
        case .spaceAndRobots: return "Space and Robots"
        case .fairyTalesGoneWrong: return "Fairy Tales Gone Wrong"
        case .mysteries: return "Mysteries"
        case .holidays: return "Holidays"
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
        }
    }

    var systemImage: String {
        switch self {
        case .animals: return "pawprint.fill"
        case .spaceAndRobots: return "sparkles"
        case .fairyTalesGoneWrong: return "crown.fill"
        case .mysteries: return "magnifyingglass"
        case .holidays: return "gift.fill"
        }
    }
}
