import Foundation

/// The set of genres a Surprise Me pick may come from.
enum SurpriseScope: Equatable {
    /// Every category except Children's and Young Adult (they are an audience as much as a genre; they are reached with
    /// `oneGenre` or `myMix`).
    case anything
    /// One category.
    case oneGenre(StoryGenreCategory)
    /// The categories the reader ticked in Settings.
    case myMix(Set<StoryGenreCategory>)

    static let leftOutOfAnything: Set<StoryGenreCategory> = [.youngAdult, .childrens]

    func allows(_ category: StoryGenreCategory) -> Bool {
        switch self {
        case .anything: return !Self.leftOutOfAnything.contains(category)
        case .oneGenre(let one): return category == one
        case .myMix(let ticked): return ticked.contains(category)
        }
    }

    /// What the card and Settings call it.
    var label: String {
        switch self {
        case .anything: return "Anything"
        case .oneGenre(let one): return one.rawValue
        case .myMix: return "My mix"
        }
    }
}

/// What Surprise Me picked: everything a story needs, ready to hand to `AppState.newStory`, to show on the Surprise card, or
/// to pre-fill the normal setup screen ("Edit Details").
struct SurpriseStory: Equatable, Hashable {
    let seedID: String
    let storyType: StoryType
    let category: StoryGenreCategory
    let subgenre: String?
    /// The Mini Story theme (for Short and Long Story, the nearest of the six, used only for the stock cover).
    let theme: StoryTheme
    let heroName: String
    let heroAbout: String
    let heroIsMyself: Bool
    /// Only for a romance.
    let interestName: String?
    let interestAbout: String?
    let place: String
    let timeframe: String
    let tones: [StoryToneDescriptor]
    let style: StoryStyle
    let premise: String?
    let worldDetails: String?

    var isRomance: Bool { interestName != nil }

    /// "Name, who they are", as every setup screen stores the hero.
    var composedHero: String { StoryInput.composeHero(name: heroName, description: heroAbout) }

    /// "Name, who they are" for the romantic interest, or nil when there is none.
    var composedInterest: String? {
        guard let interestName else { return nil }
        return StoryInput.composeHero(name: interestName, description: interestAbout ?? "")
    }

    /// What goes in `newStory`'s `setting`: Mini Story stores "Place, Timeframe" in one string; Short and Long Story keep the
    /// place alone there and the timeframe in the rich details.
    var settingForStory: String {
        storyType == .microfiction ? StoryInput.composeSetting(place: place, timeframe: timeframe) : place
    }

    /// The rich setup details for a Short or Long Story, the way `OpenAIStorySetupFlow` builds them.
    var richDetails: StoryRichSetupDetails {
        StoryRichSetupDetails(
            primaryGenre: StoryGenreSelection(category: category, subgenre: subgenre),
            secondaryGenres: [],
            toneDescriptors: tones,
            style: style,
            literaryTheme: premise ?? SurprisePicker.defaultPremise(for: category),
            heroArchetype: nil,
            heroMotivation: "",
            heroFlaw: "",
            timeframe: timeframe,
            worldDetails: worldDetails,
            worldBuildingDepth: .light,
            storyFlow: .risingTension,
            romanticInterest: composedInterest
        )
    }

    /// "Mystery — Cozy Mystery" (Short and Long Story) or just "Mystery" (Mini Story, which has only the six themes).
    var genreText: String {
        if storyType == .microfiction { return theme.rawValue }
        guard let subgenre else { return category.rawValue }
        return "\(category.rawValue) — \(subgenre)"
    }

    /// "A seaside village in Cornwall, England, in the 1950's".
    var settingText: String { SettingInput(StoryInput.composeSetting(place: place, timeframe: timeframe)).sentenceForm }
}

/// Chooses the seed, the hero and the romantic interest for a Surprise Me story. Pure and testable: the random source, the
/// profile (as a first name or nil) and the recent seeds are all passed in.
enum SurprisePicker {
    /// The default premise, the same line the Short and Long Story setup falls back to when the reader leaves it blank.
    static let defaultPremise = "A story that reveals something the hero didn't expect to learn about themselves."

    /// The same fallback, except a Mystery story (which has its own story flow) gets a theme about the answer, so the
    /// fallback does not add a second thread about the hero learning about themselves next to the mystery.
    static func defaultPremise(for category: StoryGenreCategory?) -> String {
        if category == .mystery, AppConfig.mysteryFlowsEnabled {
            return "Why the truth matters, and what it costs to uncover it."
        }
        return defaultPremise
    }

    /// How many recently used seed IDs are remembered (so a repeat is rare).
    static let recentLimit = 60

    /// Picks a seed for `type` inside `scope` and builds the story, or nil when no seed fits.
    ///
    /// - `myselfFirstName`: the reader's first name when they are ready to be the hero (name, selfie and the Allow switch),
    ///   else nil. The hero is then Myself, except that Myself never gets a romance (the app does not know the reader's
    ///   gender, so it cannot pair the opposite one): romantic seeds are left out, and when nothing else fits in the scope
    ///   the pick uses a random hero instead.
    /// - `recent`: seed IDs used lately; the pick avoids them unless nothing else fits.
    /// - `avoiding`: seed IDs that must not be picked now (Shuffle on the card).
    static func pick<G: RandomNumberGenerator>(
        for type: StoryType,
        scope: SurpriseScope,
        myselfFirstName: String?,
        recent: [String] = [],
        avoiding: [String] = [],
        seeds: [SurpriseSeed] = SurpriseSeed.all,
        using rng: inout G
    ) -> SurpriseStory? {
        let eligible = seeds.filter { seed in
            scope.allows(seed.category)
                && (type != .microfiction || seed.isUsableForMini)
                && !avoiding.contains(seed.id)
        }
        var pool = eligible
        var asMyself = false
        if myselfFirstName != nil {
            let mine = eligible.filter { !$0.isRomance && $0.hasHeroForMyself }
            if !mine.isEmpty {
                pool = mine
                asMyself = true
            }
        }
        guard !pool.isEmpty else { return nil }
        let fresh = pool.filter { !recent.contains($0.id) }
        let candidates = fresh.isEmpty ? pool : fresh
        // Every category with a seed to give has the same chance, however many seeds it has.
        let categories = Array(Set(candidates.map(\.category))).sorted { $0.rawValue < $1.rawValue }
        guard let category = categories.randomElement(using: &rng),
              let seed = candidates.filter({ $0.category == category }).randomElement(using: &rng) else { return nil }
        return story(from: seed, type: type, myselfFirstName: asMyself ? myselfFirstName : nil, using: &rng)
    }

    /// Builds the story for one seed: the hero (Myself, or a random one), and for a romance the romantic interest of the
    /// opposite gender.
    static func story<G: RandomNumberGenerator>(
        from seed: SurpriseSeed,
        type: StoryType,
        myselfFirstName: String?,
        using rng: inout G
    ) -> SurpriseStory {
        let heroName: String
        let heroAbout: String
        var interestName: String?
        var interestAbout: String?

        if let first = myselfFirstName {
            let line = seed.heroes.filter(\.isUsableForMyself).randomElement(using: &rng) ?? seed.heroes[0]
            heroName = first
            heroAbout = line.about
        } else if seed.isRomance {
            let gender: SurpriseGender = Bool.random(using: &rng) ? .woman : .man
            let line = seed.heroes.filter(\.isUsableForMyself).randomElement(using: &rng) ?? seed.heroes[0]
            heroName = line.name ?? SurpriseNames.names(for: gender).randomElement(using: &rng) ?? "Alex"
            heroAbout = gender.describing(line.about)
            let other = gender.opposite
            interestName = SurpriseNames.names(for: other).filter { $0 != heroName }.randomElement(using: &rng) ?? "Sam"
            interestAbout = other.describing(seed.interests.randomElement(using: &rng) ?? "someone new in town")
        } else {
            let line = seed.heroes.randomElement(using: &rng) ?? seed.heroes[0]
            heroName = line.name ?? SurpriseNames.all.randomElement(using: &rng) ?? "Alex"
            heroAbout = line.about
        }

        return SurpriseStory(
            seedID: seed.id,
            storyType: type,
            category: seed.category,
            subgenre: seed.subgenre,
            theme: seed.miniTheme ?? seed.genre.nearestStoryTheme,
            heroName: heroName,
            heroAbout: heroAbout,
            heroIsMyself: myselfFirstName != nil,
            interestName: interestName,
            interestAbout: interestAbout,
            place: seed.place,
            timeframe: seed.timeframe,
            tones: seed.tones,
            style: seed.style,
            premise: seed.premise,
            worldDetails: seed.worldDetails
        )
    }
}
