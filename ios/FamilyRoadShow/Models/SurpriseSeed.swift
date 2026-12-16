import Foundation

// MARK: - Surprise Me: the building blocks
//
// "Surprise Me" starts a story in one tap: the app picks a genre, a hero, a setting and (for Short and Long Story) a tone
// and style, then creates the story exactly as the setup screens do. The picks come from bundled SEEDS, each one a
// coherent starting point for one genre (a hero, a place and an era that fit together), so the result never reads like
// "a wandering magician in Chicago in the year 2250". See other/surprise-me-design-v1.md.

/// The gender a Surprise Me romance gives the hero and the romantic interest. It exists only so a romance can pair
/// opposite genders (Matt's rule); no other story needs it, and the reader's own gender is never asked or stored.
enum SurpriseGender: Equatable, Hashable {
    case woman, man

    var opposite: SurpriseGender { self == .woman ? .man : .woman }

    /// "a woman who is a baker": the way the story code is told a gender (see `HeroInput.statedGender`).
    func describing(_ role: String) -> String {
        switch self {
        case .woman: return "a woman who is \(role)"
        case .man: return "a man who is \(role)"
        }
    }
}

/// One way a seed's hero can be described.
struct SurpriseHero: Equatable, Hashable {
    /// A fixed first name (a Children's story's "Pip"), or nil to take a name from the pool or, for Myself, the profile.
    let name: String?
    /// Who they are, with its article: "a retired schoolteacher".
    let about: String

    /// A hero with no fixed name. These lines are neutral (no gender word), so they also work for Myself.
    static func about(_ text: String) -> SurpriseHero { SurpriseHero(name: nil, about: text) }
    /// A hero with a fixed name. Never used for Myself.
    static func named(_ name: String, _ text: String) -> SurpriseHero { SurpriseHero(name: name, about: text) }

    var isUsableForMyself: Bool { name == nil }
}

/// One coherent starting point for one genre.
struct SurpriseSeed: Identifiable, Equatable, Hashable {
    let id: String
    let category: StoryGenreCategory
    let subgenre: String?
    /// At least one line with no fixed name.
    let heroes: [SurpriseHero]
    /// The place, written the way the Location box takes it ("Chicago, Illinois" is fine).
    let place: String
    /// The time, written the way the Timeframe box takes it (never a comma).
    let timeframe: String
    let tones: [StoryToneDescriptor]
    let style: StoryStyle
    /// The literary premise (Short and Long Story), or nil to use the setup's own default.
    let premise: String?
    /// Extra world detail (Short and Long Story).
    let worldDetails: String?
    /// For a romantic seed: who the romantic interest could be, each with its article and no gender ("a ferry pilot");
    /// the picker adds the gender. Empty for every other seed.
    let interests: [String]

    var genre: StoryGenreSelection { StoryGenreSelection(category: category, subgenre: subgenre) }

    /// True for Romance and any romantic subgenre (the same test the setup flow uses).
    var isRomance: Bool { genre.isRomance }

    /// The Mini Story theme for this seed's category, or nil when Mini Story has no such genre.
    var miniTheme: StoryTheme? {
        switch category {
        case .fantasy: return .fantasy
        case .mystery: return .mystery
        case .scienceFiction: return .sciFi
        case .adventure: return .adventure
        case .romance: return .romance
        case .horror: return .horror
        default: return nil
        }
    }

    /// A Mini Story can use the seed when its category is one of the six themes, and any romance in it is a Romance theme
    /// (only that theme has a romantic interest).
    var isUsableForMini: Bool {
        guard miniTheme != nil else { return false }
        return !isRomance || category == .romance
    }

    var hasHeroForMyself: Bool { heroes.contains { $0.isUsableForMyself } }
}
