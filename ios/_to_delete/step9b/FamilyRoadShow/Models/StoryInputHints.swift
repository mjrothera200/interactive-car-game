import Foundation

// MARK: - The grey example text in the setup boxes
//
// The Hero name, Hero description, Location and Timeframe boxes (Mini Story, `StorySetupView`) and the Hero, location
// and timeframe boxes (Short Story and Long Story, `OpenAIStorySetupFlow`) show a grey example that depends on the chosen genre, so the
// examples lead the reader toward something that works well for that genre. The six genres the two flows share
// (Fantasy, Mystery, Science Fiction, Adventure, Romance, Horror) use the SAME examples in both; the other
// ten Short/Long genres (Thriller, Crime, Historical Fiction, Literary Fiction, Drama, Comedy, Western, War & Military,
// Young Adult, Children's) have examples of their own, used only by Short Story and Long Story.
//
// The examples also show the formats the story code reads: "Name, who they are" for a hero; a real place with
// its own comma ("Chicago, Illinois"); and a timeframe that is the text after the LAST comma (see `SettingInput`).

struct StoryInputHints: Equatable {
    /// "Elior, a wandering magician": a name, a comma, who they are.
    var hero: String
    /// The place on its own; it may contain a comma ("Chicago, Illinois").
    var place: String
    /// The time on its own ("Medieval Times", "the 1930's").
    var timeframe: String
    /// For the "Anything else about the world?" box (Short and Long Story only): a detail that fits the genre.
    var worldDetails: String = ""

    /// The hero example as one comma box (Short Story and Long Story): "e.g. Elior, a wandering magician".
    var heroPlaceholder: String { "e.g. \(hero)" }
    /// Mini Story's Name box: the part of the hero example before its comma ("e.g. Elior").
    var heroNamePlaceholder: String { "e.g. \(HeroInput(hero).name)" }
    /// Mini Story's "who they are" box: the part after the comma ("e.g. a wandering magician").
    var heroAboutPlaceholder: String { "e.g. \(HeroInput(hero).about)" }
    var placePlaceholder: String { "e.g. \(place)" }
    var timeframePlaceholder: String { "e.g. \(timeframe)" }
    var worldDetailsPlaceholder: String { "e.g. \(worldDetails)" }
}

enum StoryInputHint {
    /// The examples for a genre; nil only when no genre is chosen (the callers keep their general examples).
    static func hints(for category: StoryGenreCategory?) -> StoryInputHints? {
        switch category {
        case .fantasy?:
            return StoryInputHints(hero: "Elior, a wandering magician", place: "The Misty Hills", timeframe: "Medieval Times", worldDetails: "magic was outlawed a generation ago")
        case .mystery?:
            return StoryInputHints(hero: "Johnny, a retired detective", place: "Chicago, Illinois", timeframe: "the 1930's", worldDetails: "the police are slow to help, and everyone has a rumor about the old hotel")
        case .scienceFiction?:
            return StoryInputHints(hero: "Mara, a ship's engineer", place: "A space station near Jupiter", timeframe: "the year 2250", worldDetails: "people live on orbiting stations, and the ships run on a fuel that is almost gone")
        case .adventure?:
            return StoryInputHints(hero: "Dr. Hale, an archaeologist", place: "Cairo, Egypt", timeframe: "the 1920's", worldDetails: "the old maps are unreliable, and few expeditions that went too deep came back on time")
        case .romance?:
            return StoryInputHints(hero: "Clara, a baker", place: "Paris, France", timeframe: "the 1950's", worldDetails: "a town where matchmaking is a cherished tradition and everyone knows everyone")
        case .horror?:
            return StoryInputHints(hero: "Casey, a lighthouse keeper", place: "Salem, Massachusetts", timeframe: "the 1890's", worldDetails: "the locals say the old house has never stayed empty for long")
        case .thriller?:
            return StoryInputHints(hero: "Nina, a night-shift journalist", place: "Vienna, Austria", timeframe: "the 1960's", worldDetails: "every phone is watched, and nobody trusts the newspapers")
        case .crime?:
            return StoryInputHints(hero: "Marco, a retired safecracker", place: "New Orleans, Louisiana", timeframe: "the 1940's", worldDetails: "one family runs the docks, and the whole district owes them a favor")
        case .historicalFiction?:
            return StoryInputHints(hero: "Amelia, a ship's cook", place: "Boston, Massachusetts", timeframe: "the 1770's", worldDetails: "the harbor is full of rumors that the colonies will soon rebel")
        case .literaryFiction?:
            return StoryInputHints(hero: "Maren, a widowed schoolteacher", place: "A small harbor town in Maine", timeframe: "the 1960's", worldDetails: "the cannery closed years ago, and the young people keep leaving")
        case .drama?:
            return StoryInputHints(hero: "Tom, a high-school football coach", place: "Dayton, Ohio", timeframe: "the 1980's", worldDetails: "the town's only factory is about to close, and everyone has something at stake")
        case .comedy?:
            return StoryInputHints(hero: "Bernie, a clumsy magician", place: "Brighton, England", timeframe: "the present day", worldDetails: "a town that holds a festival for absolutely everything")
        case .western?:
            return StoryInputHints(hero: "Jess, a stagecoach driver", place: "Tombstone, Arizona", timeframe: "the 1880's", worldDetails: "the railroad is coming, and the ranchers are not happy about it")
        case .warAndMilitary?:
            return StoryInputHints(hero: "Sergeant Cole, a field medic", place: "Normandy, France", timeframe: "the summer of 1944", worldDetails: "supplies are running low, and the front line shifts by the day")
        case .youngAdult?:
            return StoryInputHints(hero: "Jordan, a new kid in town", place: "Portland, Oregon", timeframe: "the present day", worldDetails: "a small school where everyone knows everyone, and a new kid stands out")
        case .childrens?:
            return StoryInputHints(hero: "Pip, a curious little fox", place: "The Whispering Woods", timeframe: "Once upon a time", worldDetails: "the animals of the wood keep a secret village under the roots of the oldest tree")
        case nil:
            return nil
        }
    }

    /// Mini Story: always one of the six.
    static func hints(for theme: StoryTheme) -> StoryInputHints {
        hints(for: theme.matchingGenreCategory) ?? general
    }

    /// Used when a genre has no examples of its own.
    static let general = StoryInputHints(hero: "Elior, a wandering magician", place: "The English Countryside", timeframe: "Medieval Times", worldDetails: "magic was outlawed a generation ago")
}
