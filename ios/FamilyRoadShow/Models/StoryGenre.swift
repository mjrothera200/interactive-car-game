import Foundation

/// One of the 16 major genre categories offered in the richer Open AI story
/// setup flow (`OpenAIStorySetupFlow`/`GenrePickerView`) — Matt's own
/// taxonomy, transcribed verbatim (categories and their subgenres alike),
/// not a smaller curated list invented for this app. `Local` stories never
/// touch this type at all — they still use the plain 6-case `StoryTheme`
/// picker in `StorySetupView`, unchanged.
///
/// `rawValue` is the exact category name shown in the UI and sent to the
/// AI, so it doubles as `Codable`'s wire format — safe as a long-term
/// persistence key only so long as these exact strings don't change; if a
/// category is ever renamed, that's a `Story.richDetails` migration, the
/// same as any other `rawValue`-keyed enum in this codebase (see
/// `StoryTheme`/`StoryTone`).
enum StoryGenreCategory: String, CaseIterable, Identifiable, Codable, Equatable, Hashable {
    case fantasy = "Fantasy"
    case scienceFiction = "Science Fiction"
    case mystery = "Mystery"
    case thriller = "Thriller"
    case horror = "Horror"
    case romance = "Romance"
    case crime = "Crime"
    case historicalFiction = "Historical Fiction"
    case adventure = "Adventure"
    case literaryFiction = "Literary Fiction"
    case drama = "Drama"
    case comedy = "Comedy"
    case western = "Western"
    case warAndMilitary = "War & Military Fiction"
    case youngAdult = "Young Adult / Coming-of-Age"
    case childrens = "Children's Fiction"

    var id: String { rawValue }

    /// The curated subgenres under this category, exactly as given.
    /// Picking one is optional — `StoryGenreSelection.subgenre == nil`
    /// (just the category alone, e.g. plain "Fantasy") is a valid,
    /// deliberately broader choice, not an incomplete one.
    var subgenres: [String] {
        switch self {
        case .fantasy:
            return ["High/Epic Fantasy", "Low Fantasy", "Urban Fantasy", "Dark Fantasy", "Grimdark", "Sword & Sorcery", "Fairy Tale Fantasy", "Mythological Fantasy", "Historical Fantasy", "Portal Fantasy", "LitRPG / Game Fantasy", "Cozy Fantasy", "Romantic Fantasy", "Weird Fantasy", "Magical Realism", "Progression Fantasy"]
        case .scienceFiction:
            return ["Space Opera", "Military SF", "Cyberpunk", "Post-Cyberpunk", "Biopunk", "Steampunk", "Dieselpunk", "Solarpunk", "Climate Fiction (Cli-Fi)", "Dystopian", "Utopian", "Post-Apocalyptic", "Time Travel", "Alternate History", "First Contact", "Alien Invasion", "AI / Machine Intelligence", "Generation Ship", "Space Western", "Science Fantasy", "Techno-thriller"]
        case .mystery:
            return ["Detective", "Whodunit", "Cozy Mystery", "Hard-Boiled", "Police Procedural", "Amateur Detective", "Locked-Room Mystery", "Historical Mystery", "Legal Mystery", "Medical Mystery", "Supernatural Mystery", "Occult Mystery", "Conspiracy Mystery", "Spy Mystery", "Psychological Mystery"]
        case .thriller:
            return ["Psychological Thriller", "Crime Thriller", "Legal Thriller", "Medical Thriller", "Political Thriller", "Espionage / Spy Thriller", "Techno-Thriller", "Conspiracy Thriller", "Survival Thriller", "Action Thriller", "Domestic Thriller", "Military Thriller", "Historical Thriller", "Environmental Thriller"]
        case .horror:
            return ["Psychological Horror", "Supernatural Horror", "Cosmic Horror", "Body Horror", "Folk Horror", "Gothic Horror", "Survival Horror", "Occult Horror", "Monster Horror", "Haunted House", "Vampire", "Werewolf", "Zombie", "Lovecraftian", "Analog Horror", "Existential Horror", "Weird Horror", "Folk-Curse Horror"]
        case .romance:
            return ["Contemporary Romance", "Historical Romance", "Romantic Comedy", "Romantic Drama", "Paranormal Romance", "Fantasy Romance", "Science-Fiction Romance", "Dark Romance", "Romantic Suspense", "Second-Chance Romance", "Enemies-to-Lovers", "Friends-to-Lovers", "Forbidden Romance", "Slow-Burn Romance", "Tragic Romance"]
        case .crime:
            return ["Gangster", "Mafia", "Heist", "Caper", "Noir", "Neo-Noir", "Detective Crime", "Police Crime", "Organized Crime", "True-Crime-Inspired Fiction", "Criminal Underworld", "Prison", "Courtroom / Legal", "Con Artist", "Revenge Crime"]
        case .historicalFiction:
            return ["Ancient World", "Classical", "Medieval", "Renaissance", "Georgian", "Victorian", "Edwardian", "World War I", "World War II", "Cold War", "American Frontier / Western", "Colonial", "Regency", "Historical Romance", "Historical Mystery", "Historical Thriller", "Alternate History"]
        case .adventure:
            return ["Treasure Hunt", "Lost Civilization", "Expedition", "Survival", "Swashbuckling", "Pirate", "Western", "Jungle Adventure", "Arctic/Antarctic", "Maritime", "Archaeological", "Exploration", "Road Adventure", "Quest", "Coming-of-Age Adventure"]
        case .literaryFiction:
            return ["Character Study", "Psychological", "Domestic", "Philosophical", "Social Commentary", "Experimental", "Stream-of-Consciousness", "Existential", "Magical Realism", "Family Saga", "Campus Fiction", "Autofiction-inspired"]
        case .drama:
            return ["Family Drama", "Relationship Drama", "Psychological Drama", "Political Drama", "Legal Drama", "Medical Drama", "Historical Drama", "Social Drama", "Workplace Drama", "Domestic Drama", "Tragedy", "Melodrama"]
        case .comedy:
            return ["Romantic Comedy", "Satire", "Dark Comedy", "Black Comedy", "Farce", "Absurdist", "Parody", "Social Comedy", "Workplace Comedy", "Situational Comedy", "Screwball Comedy", "Fish-out-of-Water", "Comedy of Errors"]
        case .western:
            return ["Classic Western", "Revisionist Western", "Spaghetti Western", "Contemporary Western", "Weird Western", "Space Western", "Western Noir", "Western Romance", "Western Horror", "Frontier Survival"]
        case .warAndMilitary:
            return ["Historical War", "Military Thriller", "Military SF", "Military Fantasy", "Soldier Drama", "Anti-War", "Resistance", "Espionage", "Battlefield Survival", "Home-Front Drama", "Alternate-History War"]
        case .youngAdult:
            return ["Coming-of-Age", "Teen Romance", "School/Boarding School", "New Adult"]
        case .childrens:
            return ["Fairy Tale", "Middle Grade Adventure", "Children's Fantasy", "Children's Mystery", "Children's Comedy", "Animal Fiction", "School Stories", "Coming-of-Age"]
        }
    }

    /// A short description of what the category is about, shown as this
    /// category's section footer in `GenrePickerView` — the same
    /// characterizations given alongside the original taxonomy.
    var summary: String {
        switch self {
        case .fantasy: return "Stories involving magic, mythical beings, supernatural worlds, or impossible phenomena."
        case .scienceFiction: return "Stories centered on science, technology, space, future societies, or speculative ideas."
        case .mystery: return "The story revolves around discovering hidden information or solving a puzzle."
        case .thriller: return "Stories built around danger, suspense, escalating stakes, and uncertainty."
        case .horror: return "Designed primarily to evoke fear, dread, unease, or existential discomfort."
        case .romance: return "The central story concerns an evolving romantic relationship."
        case .crime: return "Stories centered around criminal activity, criminals, investigations, or the justice system."
        case .historicalFiction: return "Fiction set substantially in a real historical period."
        case .adventure: return "Stories emphasizing exploration, danger, discovery, and physical journeys."
        case .literaryFiction: return "More emphasis on character, language, ideas, relationships, and human experience than conventional plot mechanics."
        case .drama: return "Character and interpersonal conflict are the primary engine."
        case .comedy: return "Built to be funny — wit, absurdity, satire, or farce."
        case .western: return "Stories set in (or styled after) the American frontier and its myth."
        case .warAndMilitary: return "Stories centered on war, soldiers, and military life."
        case .youngAdult: return "Audience/category as much as genre, but a useful story parameter — coming-of-age stories for a teen readership."
        case .childrens: return "Audience/category as much as genre — stories written for young children."
        }
    }
}

/// One genre pick — a category alone, or a category narrowed to one of its
/// subgenres — used for both Primary Genre (one `StoryGenreSelection`) and
/// Secondary Genres (`[StoryGenreSelection]`) in the Open AI setup flow,
/// via the same `GenrePickerView` in either single- or multi-select mode.
struct StoryGenreSelection: Codable, Equatable, Hashable, Identifiable {
    var category: StoryGenreCategory
    var subgenre: String?

    var id: String { subgenre.map { "\(category.rawValue) — \($0)" } ?? category.rawValue }

    /// True for Romance itself and for any romantic subgenre of another
    /// category (Romantic Fantasy, Western Romance, Historical Romance,
    /// Romantic Comedy, Teen Romance, Romantic
    /// Suspense, ...). Used to reveal the "Hero's Romantic Interest" field
    /// and to add the romance instructions to the prompts.
    var isRomance: Bool {
        if category == .romance { return true }
        let name = (subgenre ?? "").lowercased()
        return name.contains("romanc") || name.contains("romantic") || name.contains("lovers")
    }

    /// The genres, and within each the subgenres, that may be blended with Children's Fiction (in either direction: as
    /// the secondary genre of a Children's story, or Children's as a secondary genre of one of these). Everything else
    /// (Horror, Romance, Crime, Thriller, War, Western, Young Adult, Historical, Literary, Drama, and the darker
    /// subgenres of the ones below) is hidden from the genre pickers when a Children's genre is chosen. nil for a
    /// category means the whole category (no subgenre) is fine; a set means only those subgenres, or none picked.
    /// Children's Fiction itself is always fine.
    private static let childrensBlendSubgenres: [StoryGenreCategory: Set<String>] = [
        .fantasy: ["Fairy Tale Fantasy", "Cozy Fantasy", "Portal Fantasy", "Mythological Fantasy", "Magical Realism"],
        .scienceFiction: ["First Contact", "Time Travel", "Generation Ship", "Solarpunk", "Utopian", "AI / Machine Intelligence", "Science Fantasy"],
        .mystery: ["Cozy Mystery", "Amateur Detective", "Whodunit", "Locked-Room Mystery", "Detective"],
        .adventure: ["Treasure Hunt", "Lost Civilization", "Expedition", "Quest", "Road Adventure", "Coming-of-Age Adventure", "Jungle Adventure", "Exploration", "Maritime"],
        .comedy: ["Farce", "Absurdist", "Parody", "Screwball Comedy", "Fish-out-of-Water", "Comedy of Errors"],
    ]

    /// True when this genre can sit next to Children's Fiction in a story (see `childrensBlendSubgenres`).
    var suitsChildrensBlend: Bool {
        if category == .childrens { return true }
        guard let allowed = Self.childrensBlendSubgenres[category] else { return false }
        guard let subgenre else { return true }
        return allowed.contains(subgenre)
    }

    /// True when this genre may be added to `others` (the primary genre and any secondary genres already chosen). The
    /// only restriction: when Children's Fiction is among them, every genre must suit it.
    func isAllowed(among others: [StoryGenreSelection]) -> Bool {
        let all = others + [self]
        guard all.contains(where: { $0.category == .childrens }) else { return true }
        return all.allSatisfy { $0.suitsChildrensBlend }
    }

    /// What to show in the UI and send to the AI — just the category name
    /// when no subgenre was picked, "Category — Subgenre" when one was.
    var displayName: String {
        subgenre.map { "\(category.rawValue) — \($0)" } ?? category.rawValue
    }

    /// The nearest of the 6 illustrated `StoryTheme` cases — used only to
    /// pick which stock cover-art illustration (and legacy `Story.theme`
    /// value) a freshly-created Open AI story starts with, since this much
    /// richer 16-category taxonomy has no illustrated art of its own (that
    /// would be 16 new illustrations to commission — out of scope here).
    /// A judgment call, not a precise mapping: several categories (Crime,
    /// Thriller, Historical Fiction, Literary Fiction, Drama, Comedy,
    /// Western, War & Military, Young Adult, Children's) don't have a
    /// clean 1:1 match, so they fall back to whichever existing theme
    /// reads closest in spirit. This never affects what the AI is actually
    /// told to write — `StoryRichSetupDetails.primaryGenre` (the real,
    /// full-fidelity selection) is what the system prompt uses.
    var nearestStoryTheme: StoryTheme {
        switch category {
        case .fantasy: return .fantasy
        case .scienceFiction: return .sciFi
        case .mystery, .crime: return .mystery
        case .thriller: return .mystery
        case .horror: return .horror
        case .romance: return .romance
        case .historicalFiction, .adventure, .western, .warAndMilitary: return .adventure
        case .literaryFiction, .drama, .comedy, .youngAdult, .childrens: return .fantasy
        }
    }
}

/// The exact `StoryGenreCategory` each `StoryTheme` case corresponds to —
/// the OTHER direction from `StoryGenreSelection.nearestStoryTheme` above,
/// and unlike that one, exact rather than an approximation: every one of
/// `StoryTheme`'s 6 cases already names a genre that's also one of
/// `StoryGenreCategory`'s 16 (Fantasy, Mystery, Romance, Horror, Adventure
/// share a case name outright; only "Sci-Fi" vs "Science Fiction" differ
/// in spelling, never in genre). `StoryTheme` itself stays untouched here
/// — same rawValues, same cover art, same persisted data — this is purely
/// an added lookup.
///
/// This is what lets a Microfiction/Local story (which only ever picks a
/// `StoryTheme` via `StorySetupView` — it never touches
/// `StoryGenreSelection`/`richDetails` at all) and a Short Story/Novelette
/// (which picks from the full 16-category taxonomy via `GenrePickerView`)
/// feed the exact same genre vocabulary into anything that varies by
/// genre, so "Fantasy" means the same thing regardless of which setup
/// flow a story came from. See `Story.narrationGenre`, the one place this
/// is actually consumed today.
extension StoryTheme {
    var matchingGenreCategory: StoryGenreCategory {
        switch self {
        case .fantasy: return .fantasy
        case .mystery: return .mystery
        case .sciFi: return .scienceFiction
        case .adventure: return .adventure
        case .romance: return .romance
        case .horror: return .horror
        }
    }
}
