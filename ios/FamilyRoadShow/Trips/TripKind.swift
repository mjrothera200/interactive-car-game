import Foundation

/// What kind of outing a trip is. Family Road Show works anywhere you're on the go: a big road trip, the everyday
/// commute or school run, a workout, or a hike. The kind decides the questions the trip editor asks and how the trip
/// reads in a game; the data underneath is the same `Trip` fields for every kind.
enum TripKind: String, Codable, CaseIterable, Identifiable, Hashable {
    case roadTrip
    case commute
    case workout
    case hike

    var id: String { rawValue }

    /// The segment title in the trip editor.
    var label: String {
        switch self {
        case .roadTrip: return "Road Trip"
        case .commute: return "Commute"
        case .workout: return "Workout"
        case .hike: return "Hike"
        }
    }

    var systemImage: String {
        switch self {
        case .roadTrip: return "car.fill"
        case .commute: return "bus.fill"
        case .workout: return "figure.run"
        case .hike: return "figure.hiking"
        }
    }

    /// The explanation under the segmented control: what this kind is and what to enter.
    var intro: String {
        switch self {
        case .roadTrip:
            return "A drive to somewhere new: a vacation, a visit to family, a day out. Tell us where you're going and the host works it into every game."
        case .commute:
            return "A trip you make again and again: the school run, the drive to work, the bus or train ride. Add it once and play on it every day."
        case .workout:
            return "Your run, walk, bike ride or other workout. Usually just you, in Audio Mode with headphones, so the host keeps you company."
        case .hike:
            return "A trail, a park or a mountain. Great with headphones on your own, or as a family on a long walk."
        }
    }

    /// The name field's placeholder.
    var namePlaceholder: String {
        switch self {
        case .roadTrip: return "Trip name, e.g. Boston or Bust"
        case .commute: return "Name, e.g. School Run or Drive to Work"
        case .workout: return "Name, e.g. Morning Run"
        case .hike: return "Name, e.g. Bear Mountain Hike"
        }
    }

    var fromPlaceholder: String {
        switch self {
        case .roadTrip: return "From, e.g. New York"
        case .commute: return "From, e.g. Home"
        case .workout: return "Start, e.g. Home (optional)"
        case .hike: return "Trailhead, e.g. the north parking lot (optional)"
        }
    }

    var toPlaceholder: String {
        switch self {
        case .roadTrip: return "To, e.g. Boston"
        case .commute: return "To, e.g. Lincoln Elementary or the office"
        case .workout: return "Where, e.g. the park loop or Riverside Trail"
        case .hike: return "Trail or park, e.g. Bear Mountain"
        }
    }

    /// Whether "From" must be filled in. A workout or hike can just be a place.
    var needsFrom: Bool { self == .roadTrip || self == .commute }

    /// The choices for how you travel (commute) or what you do (workout); empty when the kind doesn't ask.
    var modes: [String] {
        switch self {
        case .commute: return ["Car", "Bus", "Train", "Bike", "Walk"]
        case .workout: return ["Run", "Walk", "Bike Ride", "Swim", "Other"]
        case .roadTrip, .hike: return []
        }
    }

    var modeTitle: String { self == .workout ? "Workout" : "How you get there" }

    /// The ride's nickname field, or nil when the kind has no ride.
    var ridePlaceholder: String? {
        switch self {
        case .roadTrip: return "Car nickname, e.g. the Blue Bus"
        case .commute: return "Nickname for your ride, e.g. the Blue Bus or the 7:15 train"
        case .workout, .hike: return nil
        }
    }

    /// The goal field, or nil when the kind doesn't ask for one.
    var goalPlaceholder: String? {
        switch self {
        case .workout: return "Goal, e.g. three miles or beat my best time"
        case .hike: return "Goal, e.g. reach the summit or find the waterfall"
        case .roadTrip, .commute: return nil
        }
    }

    var activitiesPlaceholder: String {
        switch self {
        case .roadTrip: return "Things to do there, e.g. swimming at the beach, riding a roller coaster"
        case .commute: return "What's waiting at the other end, e.g. a spelling test, recess, a big meeting"
        case .workout: return "What you'll do after, e.g. stretching, eating a big breakfast"
        case .hike: return "What you'll do on the way, e.g. having a picnic, skipping stones"
        }
    }

    var sightsPlaceholder: String {
        switch self {
        case .roadTrip: return "Things to see on the way, e.g. a lighthouse, a giant water tower"
        case .commute: return "Things you pass every day, e.g. the fire station, a red barn"
        case .workout: return "Things you pass, e.g. the duck pond, a big oak tree"
        case .hike: return "Things on the trail, e.g. a waterfall, a rope bridge"
        }
    }

    /// What `{trip.car}` becomes in a story when no nickname was given.
    func defaultRide(mode: String) -> String {
        switch self {
        case .roadTrip: return "the car"
        case .commute:
            switch mode {
            case "Bus": return "the bus"
            case "Train": return "the train"
            case "Bike": return "the bike"
            case "Walk": return "your sneakers"
            default: return "the car"
            }
        case .workout: return mode == "Bike Ride" ? "the bike" : (mode == "Swim" ? "the pool" : "your sneakers")
        case .hike: return "your hiking boots"
        }
    }

    // MARK: - Story words

    /// The words a template can use so one story reads right on every kind of trip (`{setup.went}` and friends, see
    /// `SillyStoryPlaceholder.setupKeys`). Each takes the commute's or workout's `mode` into account.

    /// "drove", "rode the bus", "ran", "hiked".
    func went(mode: String) -> String {
        switch self {
        case .roadTrip: return "drove"
        case .commute:
            switch mode {
            case "Bus": return "rode the bus"
            case "Train": return "rode the train"
            case "Bike": return "biked"
            case "Walk": return "walked"
            default: return "drove"
            }
        case .workout:
            switch mode {
            case "Walk": return "walked"
            case "Bike Ride": return "biked"
            case "Swim": return "swam"
            case "Other": return "worked out"
            default: return "ran"
            }
        case .hike: return "hiked"
        }
    }

    /// Where you are while playing, with its little word in front: "in the back seat", "on the bus", "on the trail".
    func spot(mode: String) -> String {
        switch self {
        case .roadTrip: return "in the back seat"
        case .commute:
            switch mode {
            case "Bus": return "on the bus"
            case "Train": return "on the train"
            case "Bike": return "on the bike path"
            case "Walk": return "on the sidewalk"
            default: return "in the back seat"
            }
        case .workout:
            switch mode {
            case "Bike Ride": return "on the bike path"
            case "Swim": return "in the pool"
            case "Other": return "at the gym"
            default: return "on the path"
            }
        case .hike: return "on the trail"
        }
    }

    /// Everyone along for the ride, as a group that can shout: "the whole car", "the whole bus", "everyone on the trail".
    func everyone(mode: String) -> String {
        switch self {
        case .roadTrip: return "the whole car"
        case .commute:
            switch mode {
            case "Bus": return "the whole bus"
            case "Train": return "the whole train car"
            case "Bike", "Walk": return "everyone on the sidewalk"
            default: return "the whole car"
            }
        case .workout:
            switch mode {
            case "Swim": return "the whole pool"
            case "Other": return "the whole gym"
            default: return "everyone in the park"
            }
        case .hike: return "everyone on the trail"
        }
    }

    /// The next place you'd pause: "the next rest stop", "the next bus stop", "the next trail marker".
    func stop(mode: String) -> String {
        switch self {
        case .roadTrip: return "the next rest stop"
        case .commute:
            switch mode {
            case "Bus": return "the next bus stop"
            case "Train": return "the next station"
            case "Bike", "Walk": return "the next crosswalk"
            default: return "the next red light"
            }
        case .workout: return mode == "Swim" ? "the end of the lane" : "the next water fountain"
        case .hike: return "the next trail marker"
        }
    }
}

