import Foundation

// MARK: - Story text generation context
//
// The conversational use case: everything a text-generation implementation
// needs to keep producing fragments that stay consistent with the story so
// far, without AppState having to re-explain the whole story on every call.

/// The fixed setup a story was created with — theme, tone, hero, and
/// setting. This is the "basis for all subsequent text generation" the
/// story's whole session is built around; it never changes after creation.
struct StorySetupContext: Equatable {
    var theme: StoryTheme
    var tone: StoryTone
    var heroName: String
    var setting: String
    /// Present only for a story created through the richer Open AI setup
    /// flow (`OpenAIStorySetupFlow`, `AIProviderKind.openAI`) — nil for
    /// every Local (MLX) story, and for any Open AI story saved before this
    /// flow existed. When set, `OpenAIResponsesStoryTextGenerationService
    /// .systemPrompt(for:)` builds its premise from THIS instead of the
    /// plain `theme`/`tone` line above — see `richDetails`'s own doc
    /// comment for why `theme`/`tone` still get populated (best-effort)
    /// even when this is present. Defaults to nil so every existing
    /// `StorySetupContext(theme:tone:heroName:setting:)` call site (every
    /// Local story) keeps compiling unchanged.
    var richDetails: StoryRichSetupDetails? = nil
    /// This story's committed length/type (Microfiction/Short Story/
    /// Novelette) — added so `OpenAIResponsesStoryTextGenerationService`
    /// can read `StoryType.fragmentCap` to place the CURRENT fragment
    /// within a `StoryFlowKind`'s phases (see `suggestionsGuidance(for:)`)
    /// without needing a second parameter threaded through every call.
    /// Set by `AppState` (`session(for:)`/`createStory(...)`) from the
    /// same `effectiveType`/`Story.storyType` every fragment-cap check
    /// already uses. Defaults to nil for the same backward-compatibility
    /// reason as `richDetails` above — nothing here reads this without
    /// also checking `richDetails?.storyFlow` first, and that's nil for
    /// exactly the same stories this would be.
    var storyType: StoryType? = nil
    /// The person the hero falls for in a Romance story, as the reader typed
    /// it (a name, optionally with a few words on who they are, which is how
    /// the reader chooses their gender). Used by the plain setup flow
    /// (Microfiction); the richer Open AI flow keeps its own copy in
    /// `richDetails.romanticInterest`. Nil when the story is not a Romance or
    /// the reader left it blank.
    var romanticInterest: String? = nil

    /// True when this story is a Romance: the Open AI flow's primary or
    /// secondary genre is Romance or a romantic subgenre; the plain flow's
    /// theme is Romance.
    var isRomance: Bool { richDetails?.isRomance ?? (theme == .romance) }

    /// True when this story is a Children's story: the Open AI flow's primary or secondary genre is Children's Fiction.
    /// The plain flow (Mini Story) has no Children's theme, so it is never true there. Drives the Children's writing
    /// rule in `OpenAIResponsesStoryTextGenerationService.systemPrompt(for:)`.
    var isChildrens: Bool { richDetails?.isChildrens ?? false }

    /// The romantic interest the reader gave, trimmed; nil when not a
    /// Romance or blank.
    var loveInterest: String? {
        guard isRomance else { return nil }
        let raw = richDetails?.romanticInterest ?? romanticInterest
        let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }

    // The three comma-separated boxes of the plain setup screen, split into their parts (the
    // stored strings above are unchanged; see StoryInput.swift). Any genre can read these.

    /// The hero box: `hero.name`, `hero.occupation`, `hero.detail`.
    var hero: HeroInput { HeroInput(heroName) }
    /// The setting box: `settingInput.place`, `.timeframe`, `.detail`.
    var settingInput: SettingInput { SettingInput(setting) }
    /// The romantic interest box, split the same way as the hero's; nil when none.
    var loveInterestInput: HeroInput? { loveInterest.map { HeroInput($0) } }
}

/// Everything the richer Open AI setup flow (`OpenAIStorySetupFlow`)
/// captures beyond the plain flow's theme/tone/hero/setting — genre (with
/// subgenres), tone as a combination of descriptors rather than one word,
/// prose style, a literary theme statement, and a few character-guiding
/// questions about the hero. Stored on `Story` itself
/// (not just `StorySetupContext`) so it survives relaunching the app and
/// can be shown back to the reader later, not just fed to the AI once at
/// creation time.
///
/// `heroName` deliberately isn't in here — it stays on `StorySetupContext`/
/// `Story` directly, the same field every provider (Open AI and Local
/// alike) already populates, so nothing else in the app that reads
/// `heroName` needs to know or care which setup flow produced a story.
struct StoryRichSetupDetails: Codable, Equatable, Hashable {
    var primaryGenre: StoryGenreSelection
    var secondaryGenres: [StoryGenreSelection]
    var toneDescriptors: [StoryToneDescriptor]
    var style: StoryStyle
    /// The literary premise/message — free text, e.g. "The cost of
    /// forbidden knowledge." Deliberately named differently from
    /// `StorySetupContext.theme` (the genre enum) — this is a completely
    /// different sense of "theme," and reusing the word as a property name
    /// here would make every call site ambiguous about which one it meant.
    var literaryTheme: String
    var heroArchetype: StoryHeroArchetype?
    var heroMotivation: String
    var heroFlaw: String
    /// When this story takes place — optional, free text (e.g. "several
    /// years after the war," "late autumn"). Added after `heroFlaw` above,
    /// so every existing call site keeps compiling; `nil` for anything
    /// built before this field existed, or when the reader left it blank.
    var timeframe: String? = nil
    /// Anything else about the world worth the AI knowing — history,
    /// politics, culture, the rules of its magic/technology, and so on.
    /// Optional, same reasoning as `timeframe`.
    var worldDetails: String? = nil
    /// How much invented world detail the story should surface — see
    /// `StoryWorldBuildingDepth`. Optional only for the same
    /// backward-compatibility reason as `timeframe`/`worldDetails` above;
    /// the setup flow itself always has a concrete value here (it defaults
    /// to `.light`, never left unset).
    var worldBuildingDepth: StoryWorldBuildingDepth? = nil
    /// The person the hero falls for, when the primary or a secondary genre
    /// is Romance or a romantic subgenre (free text: a name, optionally with
    /// who they are). Optional for backward compatibility and because the
    /// field is optional in the setup flow.
    var romanticInterest: String? = nil

    /// True when the primary or any secondary genre is Romance or a
    /// romantic subgenre.
    var isRomance: Bool { primaryGenre.isRomance || secondaryGenres.contains { $0.isRomance } }

    /// True when the primary or any secondary genre is Children's Fiction (any of its subgenres).
    var isChildrens: Bool { primaryGenre.category == .childrens || secondaryGenres.contains { $0.category == .childrens } }
}

// MARK: - Cover art generation context

/// Where a cover-art implementation should ground a generated image in this
/// particular story's actual content — chosen by `AppState
/// .coverArtSource(for:)` based on how the story ITSELF was built
/// (`Story.aiProviderKind`), never on the app's current global
/// `AIProviderPreference.selected`, since a reader can switch providers in
/// Settings without changing how an already-existing story's own cover art
/// request should be grounded.
enum CoverArtSource: Equatable {
    /// Chain onto this Open AI Responses conversation's existing
    /// server-side state instead of resending any of the story's own text
    /// — the story so far is already known server-side under this
    /// response id. Used only for a story that was itself built through
    /// the Open AI Responses API (`Story.aiProviderKind == .openAI`) AND
    /// still has a live `Story.lastResponseID` to chain from. This is what
    /// makes cover art scale to a very long story: no growing block of
    /// full story text ever has to be resent just to ask for a picture.
    case previousResponse(id: String)
    /// Send the story's full text so far as plain synopsis text — the
    /// only option for a Local story (there's no OpenAI server-side state
    /// for one of those to chain from at all), and the fallback for the
    /// rare Open AI story that doesn't have a `lastResponseID` yet.
    /// Deliberately still reachable for an Open AI-provider request too,
    /// not just a Local one: a reader who started a story on the
    /// free/Local tier and only later switched to Open AI can still
    /// generate real cover art for that existing story this way — see
    /// `OpenAICoverArtGenerationService`'s own doc comment. This is the
    /// path Matt's own "start free on Local, then upgrade" use case takes.
    case fullSynopsis(String)
}

/// The essentials of a story that a cover brief and its picture must carry: genre, hero (and who they are), place and
/// time period. Read from the story's own setup (`StoryArtContext.coverFacts`) and used in three places: the
/// prompts that write the brief (OpenAI and on-device), the check that adds anything the model left out
/// (`completing(synopsis:)`, `completing(scene:)`), and the picture prompt itself.
struct CoverFacts {
    /// "Mystery"
    var genre: String
    /// As the reader typed it: "Jack, a retired detective"
    var heroFull: String
    /// "Jack"
    var heroName: String
    /// "a retired detective"; empty when none was given
    var heroRole: String
    /// "Naples, Florida"
    var place: String
    /// "the year 2026"; empty when none was given
    var timeframe: String

    /// "in the year 2026", or "" without a timeframe.
    var timePhrase: String { StoryInput.timeframePhrase(timeframe) }
    /// "Naples, Florida, in the year 2026" (or just the place).
    var placeAndTime: String {
        let placeText = StoryInput.lowercasingFirstWord(ifIn: ["the", "a", "an"], place)
        return timeframe.isEmpty ? placeText : placeText + ", " + timePhrase
    }

    private var genreArticle: String {
        guard let first = genre.lowercased().first else { return "a" }
        return "aeiou".contains(first) ? "an" : "a"
    }

    /// "A mystery story set in Naples, Florida, in the year 2026, featuring Jack, a retired detective."
    var leadSentence: String {
        "\(genreArticle.capitalized) \(genre.lowercased()) story set in \(placeAndTime), featuring \(heroFull)."
    }

    private static func key(_ text: String) -> String {
        text.lowercased().trimmingCharacters(in: CharacterSet.letters.inverted)
    }

    /// The synopsis, with `leadSentence` put in front when it does not already name the genre, the hero, who the hero
    /// is, the place and the time period (the on-device model often leaves them out).
    func completing(synopsis: String) -> String {
        let lower = synopsis.lowercased()
        func has(_ word: String) -> Bool { word.isEmpty || lower.contains(word) }
        let genreKey = Self.key(String(genre.split(separator: " ").first ?? ""))
        let roleKey = Self.key(String(heroRole.split(separator: " ").last ?? ""))
        var placeWords = (StoryInput.commaParts(place).first ?? "").split(separator: " ").map(String.init)
        if let first = placeWords.first, ["the", "a", "an"].contains(first.lowercased()) { placeWords.removeFirst() }
        let placeKey = Self.key(placeWords.first ?? "")
        let digits = timeframe.filter { $0.isNumber }
        let timeKey = digits.count >= 3 ? digits : Self.key(StoryInput.withoutLeadingIn(timeframe))
        if has(genreKey), has(heroName.lowercased()), has(roleKey), has(placeKey), has(timeKey) { return synopsis }
        return leadSentence + " " + synopsis
    }

    /// The scene, with the hero put in front when it shows nobody (the on-device model sometimes describes only scenery).
    func completing(scene: String) -> String {
        let pattern = #"\b(he|she|his|her|him|they|man|woman|boy|girl|child|figure|person|people|couple)\b"#
        let lower = scene.lowercased()
        let hasPerson = scene.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
            || (!heroName.isEmpty && lower.contains(heroName.lowercased()))
            || (!heroRole.isEmpty && lower.contains(Self.key(String(heroRole.split(separator: " ").last ?? ""))))
        return hasPerson ? scene : "In the foreground is \(heroFull). " + scene
    }
}

extension StoryArtContext {
    var coverFacts: CoverFacts {
        let hero = HeroInput(heroName)
        let place: String
        let time: String
        if let rich = richDetails {
            // The Short/Long Story setup has a separate time period box; the setting text is the place alone.
            place = setting
            time = StoryInput.withoutLeadingIn((rich.timeframe ?? "").trimmingCharacters(in: .whitespacesAndNewlines))
        } else {
            let parsed = SettingInput(setting)
            place = parsed.place
            time = parsed.timeframe
        }
        return CoverFacts(
            genre: richDetails?.primaryGenre.category.rawValue ?? theme.rawValue,
            heroFull: heroName.trimmingCharacters(in: .whitespacesAndNewlines),
            heroName: hero.name.isEmpty ? heroName : hero.name,
            heroRole: hero.occupation,
            place: place,
            timeframe: time
        )
    }
}

/// The two texts the cover-art "brief" step produces: a short teaser synopsis of the story (saved on the story as
/// `Story.storySynopsis`) and a scene description for the picture. Written by OpenAI, or on the device for a Mini Story
/// (`MLXCoverBriefService`) and passed in as `StoryArtContext.prewrittenBrief`.
struct CoverBriefText {
    var synopsis: String?
    var scene: String
}

/// Everything a cover-art implementation needs to ground its image in this
/// particular story, rather than just its theme in the abstract.
struct StoryArtContext {
    /// The story's current title — logging label only, same reasoning as
    /// `StoryGenerationSession.storyName`. Defaulted so every existing
    /// `StoryArtContext(theme:heroName:setting:source:...)` call site
    /// keeps compiling unchanged.
    var storyName: String = "Untitled Story"
    var theme: StoryTheme
    var heroName: String
    var setting: String
    var source: CoverArtSource
    /// Present only for a story created through the richer Open AI setup
    /// flow — nil for every Local story, and for any Open AI story saved
    /// before this flow existed. `OpenAICoverArtGenerationService` reads
    /// `primaryGenre.category` from this (the full 16-way top-level
    /// category, e.g. "Crime" or "Comedy") for what it actually tells the
    /// image model to illustrate, rather than `theme` above — `theme` is
    /// only ever the *nearest* of the 6 legacy `StoryTheme` cases (see
    /// `StoryGenreSelection.nearestStoryTheme`'s own doc comment), which
    /// collapses several categories (Crime, Comedy, Drama, and others)
    /// into a bucket that doesn't actually describe them. Defaults to nil
    /// so every existing `StoryArtContext(theme:heroName:setting:source:)`
    /// call site keeps compiling unchanged.
    var richDetails: StoryRichSetupDetails? = nil
    /// This story's committed length/type — see `StorySetupContext
    /// .storyType`'s own doc comment for why it's optional and where it
    /// comes from. Used only for `OpenAICoverArtGenerationService
    /// .requestMetadata(for:)`'s `story_type` field, not for anything
    /// about the image itself.
    var storyType: StoryType? = nil
    /// The story's setup, set (with a `.previousResponse` source) for an Open AI story so the cover-art "brief" step
    /// can send the story's own instructions and reply schema and reuse its prompt cache. Nil for every other story.
    var setup: StorySetupContext? = nil
    /// The story's full text so far. Only used when the chained brief call cannot be made (the response id expired),
    /// so the brief can be written from the text instead.
    var fullText: String? = nil
    /// A brief already written elsewhere (on the device, for a Mini Story). When set, the cover-art service skips its
    /// own OpenAI brief call and goes straight to the picture.
    var prewrittenBrief: CoverBriefText? = nil
}

// MARK: - Title generation context

/// Everything a title-suggestion implementation needs: the premise plus the
/// entire story written so far.
struct StoryTitleContext {
    /// The story's current title — logging label only, same reasoning as
    /// `StoryGenerationSession.storyName`. Defaulted so every existing
    /// `StoryTitleContext(theme:heroName:setting:fullText:)` call site
    /// keeps compiling unchanged. Still meaningful even when this call is
    /// itself asking for TITLE suggestions (`suggestTitles`) — the story
    /// already has whatever title it was created with; this call would
    /// only replace it if the reader picks a suggestion.
    var storyName: String = "Untitled Story"
    var theme: StoryTheme
    var heroName: String
    var setting: String
    /// The story's real primary genre ("Thriller", "Science Fiction"), when it has one. `theme` is the old coarse theme and
    /// calls a Thriller a mystery story; the OpenAI title and ending-idea prompts use `genreWord` instead. Defaulted so every
    /// existing call site compiles.
    var genreName: String? = nil
    /// The word for this kind of story in a prompt: the real genre when known, else the old theme.
    var genreWord: String { (genreName ?? theme.rawValue).lowercased() }
    /// The full contents of the story (every chapter, every fragment).
    /// Always populated regardless of `previousResponseID` below, so a
    /// non-chaining implementation (MLX/Local, or an Open AI call that
    /// falls back after a rejected id) always has what it needs.
    var fullText: String
    /// The `id` of this story's most recent Open AI Responses reply to
    /// chain onto instead of resending `fullText` — set by
    /// `AppState.suggestTitles`/`suggestConclusions` from
    /// `Story.lastResponseID`, same eligibility as `CoverArtSource
    /// .previousResponse` (only for a story actually built on the Open AI
    /// Responses provider, and only once it has a response id at all).
    /// `OpenAIResponsesTitleGenerationService`/
    /// `OpenAIResponsesConclusionSuggestionService` use this to send just
    /// a short instruction instead of the full story text — OpenAI
    /// reconstructs the rest server-side, and the repeated system
    /// `instructions` prefix (resent every call regardless of chaining)
    /// becomes eligible for the same caching discount fragment generation
    /// gets. Deliberately never becomes the new head of the story's own
    /// chain afterward — see those services' own doc comments. Nil for
    /// every Local story and any Open AI story with no fragment generated
    /// yet. Defaulted so every existing
    /// `StoryTitleContext(theme:heroName:setting:fullText:)` call site
    /// keeps compiling unchanged.
    var previousResponseID: String? = nil
    /// This story's committed length/type — see `StorySetupContext
    /// .storyType`'s own doc comment for why it's optional and where it
    /// comes from. Used only for `OpenAIResponsesTitleGenerationService`/
    /// `OpenAIResponsesConclusionSuggestionService`'s own
    /// `requestMetadata(for:)` `story_type` field, not for anything about
    /// the actual titles/suggestions requested.
    var storyType: StoryType? = nil
    /// The hero's romantic interest for a Romance story, when the reader gave
    /// one. Used by the on-device ending-ideas prompt so both people are in
    /// every suggested ending. Defaulted so existing call sites compile.
    var romanticInterest: String? = nil
    /// The story's setup, set (with `previousResponseID`) for an Open AI story so the title and ending-idea services
    /// can send the story's own instructions and reply schema and reuse its prompt cache. Nil for every other story.
    var setup: StorySetupContext? = nil
}
