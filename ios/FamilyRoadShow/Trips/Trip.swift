import Foundation

/// A saved trip: a road trip, a commute, a workout or a hike (`kind`). Games are played "on" a trip: its places, ride,
/// plans and sights flavor every game, and the same trip is reused across many games (and across days of a long
/// drive). Kept on this phone only for now; iCloud sync for trips comes in phase 2.
struct Trip: Identifiable, Codable, Equatable, Hashable {
    var id: UUID = UUID()
    /// Road trip, commute, workout or hike: decides the editor's questions and how the trip reads in a game.
    var kind: TripKind = .roadTrip
    /// How you travel (commute: Car, Bus, Train, Bike, Walk) or what you do (workout: Run, Walk, Bike Ride, Swim,
    /// Other); empty for the other kinds. One of `kind.modes`.
    var mode: String = ""
    /// A workout's or hike's goal, for example "three miles" or "reach the summit"; empty when none.
    var goal: String = ""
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

    init(id: UUID = UUID(), kind: TripKind = .roadTrip, mode: String = "", goal: String = "", name: String, from: String,
         to: String, carNickname: String = "", activities: [String] = [], sights: [String] = [], createdAt: Date = Date(),
         lastPlayedAt: Date? = nil) {
        self.id = id
        self.kind = kind
        self.mode = mode
        self.goal = goal
        self.name = name
        self.from = from
        self.to = to
        self.carNickname = carNickname
        self.activities = activities
        self.sights = sights
        self.createdAt = createdAt
        self.lastPlayedAt = lastPlayedAt
    }

    /// True when the trip has what a game needs: a name and a destination, plus a start for a road trip or commute.
    var isComplete: Bool {
        !name.trimmedText.isEmpty && !to.trimmedText.isEmpty && (!kind.needsFrom || !from.trimmedText.isEmpty)
    }

    /// What `{trip.car}` becomes in a story: the nickname, else a ride that fits the kind ("the bus", "your hiking boots").
    var rideName: String {
        let nickname = carNickname.trimmedText
        return nickname.isEmpty ? kind.defaultRide(mode: mode) : nickname
    }

    /// A trip word for a template's `{setup.<key>}`: went, spot, everyone, stop (see `TripKind`); nil for other keys.
    func storyWord(_ key: String) -> String? {
        switch key {
        case "went": return kind.went(mode: mode)
        case "spot": return kind.spot(mode: mode)
        case "everyone": return kind.everyone(mode: mode)
        case "stop": return kind.stop(mode: mode)
        default: return nil
        }
    }

    /// One line for lists, for example "Road Trip · New York to Boston · the Blue Bus" or "Workout · Run · the park loop".
    var summary: String {
        var parts = [kind.label]
        if !mode.trimmedText.isEmpty { parts.append(mode.trimmedText) }
        let start = from.trimmedText, end = to.trimmedText
        parts.append(start.isEmpty ? end : "\(start) to \(end)")
        if !carNickname.trimmedText.isEmpty { parts.append(carNickname.trimmedText) }
        if !goal.trimmedText.isEmpty { parts.append(goal.trimmedText) }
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
