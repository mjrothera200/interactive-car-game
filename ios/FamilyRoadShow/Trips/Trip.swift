import Foundation

/// A saved road trip. Games are played "on" a trip: its places, car nickname, plans and sights flavor every game, and
/// the same trip is reused across many games (and across days of a long drive). Kept on this phone only for now;
/// iCloud sync for trips comes in phase 2.
struct Trip: Identifiable, Codable, Equatable, Hashable {
    var id: UUID = UUID()
    /// What the family calls it, for example "Boston or Bust".
    var name: String
    /// Where the drive starts, for example "New York".
    var from: String
    /// Where it's headed, for example "Boston".
    var to: String
    /// Optional nickname for the car, for example "the Blue Bus".
    var carNickname: String = ""
    /// What the family is going to do when they get there, for example ["Fenway Park", "the aquarium"].
    var activities: [String] = []
    /// What they'll see along the way, for example ["the Mystic River bridge", "a lighthouse"].
    var sights: [String] = []
    var createdAt: Date = Date()
    /// When a game last started on this trip; the most recent trip is offered first (and by Surprise Me, later).
    var lastPlayedAt: Date?

    static let maxNameLength = 40
    static let maxPlaceLength = 60

    init(id: UUID = UUID(), name: String, from: String, to: String, carNickname: String = "",
         activities: [String] = [], sights: [String] = [], createdAt: Date = Date(), lastPlayedAt: Date? = nil) {
        self.id = id
        self.name = name
        self.from = from
        self.to = to
        self.carNickname = carNickname
        self.activities = activities
        self.sights = sights
        self.createdAt = createdAt
        self.lastPlayedAt = lastPlayedAt
    }

    /// Tolerant decoding: a field added or renamed later (as `activities` and `sights` were) is simply empty in an
    /// older saved file, instead of making the whole trip list unreadable.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        from = try c.decodeIfPresent(String.self, forKey: .from) ?? ""
        to = try c.decodeIfPresent(String.self, forKey: .to) ?? ""
        carNickname = try c.decodeIfPresent(String.self, forKey: .carNickname) ?? ""
        activities = try c.decodeIfPresent([String].self, forKey: .activities) ?? []
        sights = try c.decodeIfPresent([String].self, forKey: .sights) ?? []
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        lastPlayedAt = try c.decodeIfPresent(Date.self, forKey: .lastPlayedAt)
    }

    /// True when the trip has what a game needs: a name, a start and a destination.
    var isComplete: Bool {
        !name.trimmedText.isEmpty && !from.trimmedText.isEmpty && !to.trimmedText.isEmpty
    }

    /// One line for lists, for example "New York to Boston · the Blue Bus".
    var summary: String {
        var parts = ["\(from.trimmedText) to \(to.trimmedText)"]
        if !carNickname.trimmedText.isEmpty { parts.append(carNickname.trimmedText) }
        return parts.joined(separator: " · ")
    }
}

extension String {
    /// The string without leading or trailing spaces and newlines.
    var trimmedText: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

extension Array where Element == String {
    /// Splits "Biscuit, Mittens" into ["Biscuit", "Mittens"], dropping empty entries.
    static func fromCommaList(_ text: String) -> [String] {
        text.split(separator: ",").map { String($0).trimmedText }.filter { !$0.isEmpty }
    }

    /// Joins ["Biscuit", "Mittens"] into "Biscuit, Mittens" for an edit field.
    var commaList: String { joined(separator: ", ") }
}
