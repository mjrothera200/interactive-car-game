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
    /// Which narrative shape (Rising Tension, Hero's Journey, ...) this
    /// story's fragments are paced against — see `StoryFlowKind`. Optional
    /// only for the same backward-compatibility reason as `timeframe`/
    /// `worldDetails`/`worldBuildingDepth` above: the "Premise and Flow"
    /// step of `OpenAIStorySetupFlow` always has a concrete value here (it
    /// defaults to `.risingTension`, never left unset, mirroring how
    /// `worldBuildingDepth` defaults to `.light`) for every story created
    /// after this field existed. Nil means "this story predates Story
    /// Flow" — treated as "no phase guidance" rather than silently
    /// backfilled to Rising Tension, since retrofitting a flow onto
    /// fragments already written under no flow at all could describe a
    /// phase that doesn't actually match what's already on the page.
    /// Never set for Microfiction (`StorySetupView`'s own plain flow never
    /// touches `StoryRichSetupDetails` at all) — see `StoryFlowKind`'s own
    /// doc comment for why Microfiction's 5-fragment cap doesn't suit any
    /// of these flows' phase counts anyway.
    var storyFlow: StoryFlowKind? = nil
    /// The person the hero falls for, when the primary or a secondary genre
    /// is Romance or a romantic subgenre (free text: a name, optionally with
    /// who they are). Optional for backward compatibility and because the
    /// field is optional in the setup flow.
    var romanticInterest: String? = nil
    /// The opening situation and reveal kind chosen once, when a Short or Long Mystery story that uses one of the
    /// Mystery flows is created (`MysteryFlowPlanner.makePlan`): see `StoryFlowPlan`. For a story in any other genre that
    /// uses one of its genre's flows it is `StoryFlowPlan.genreFlow`, a marker with no reveal kind, plus a central trouble
    /// (`GenreSeedPlanner`, opening text only) when the flow has a fitting seed. nil for a Mini
    /// Story and for a story with no flow.
    var flowPlan: StoryFlowPlan? = nil

    /// True when the primary or any secondary genre is Romance or a
    /// romantic subgenre.
    var isRomance: Bool { primaryGenre.isRomance || secondaryGenres.contains { $0.isRomance } }

    /// True when the primary or any secondary genre is Children's Fiction (any of its subgenres).
    var isChildrens: Bool { primaryGenre.category == .childrens || secondaryGenres.contains { $0.category == .childrens } }

    /// True when the story was created with a flow plan (a Mystery flow or a genre flow): it asks the model for three
    /// suggestions with three different jobs (stay the course, the turn, a new direction) and for ending ideas with three jobs.
    var usesThreeJobSuggestions: Bool { flowPlan != nil }
}

/// One turn of the ongoing conversation between the reader and the AI for a
/// single story — either an idea the reader gave, or a fragment the AI
/// generated in response.
struct StoryTurn: Equatable {
    enum Role: String {
        case user, assistant
    }
    var role: Role
    var text: String
}

/// Holds the running conversation state for one story's text generation —
/// the "context or state remembered between calls" the conversational use
/// case needs. One instance lives per story (see `AppState`), and every
/// generation call is handed the same instance so it can see everything
/// already established (the setup, plus every idea and every generated
/// fragment so far) and append to it as it goes.
///
/// A reference type on purpose: passing it by reference lets a generation
/// call record both the reader's idea and its own output into the shared
/// history in place, so the very next call — possibly a different
/// implementation entirely, if the provider is ever switched mid-story —
/// already sees it without AppState having to thread an updated list back
/// out of every call.
final class StoryGenerationSession {
    let setup: StorySetupContext
    /// The story's current title, for `AppConfig.logAIUsageCSV`'s CSV
    /// logging (`OpenAIDiagnostics.logUsageCSV(storyName:usage:)`) — a
    /// `var`, not a `let`, since a reader can rename a story after its
    /// session already exists (`AppState.commitCoverArtEdits`, which keeps
    /// this in sync — see there). Purely a logging label: nothing about
    /// generation itself reads this.
    var storyName: String
    private(set) var turns: [StoryTurn] = []
    /// The `id` of the most recent OpenAI Responses API reply for this
    /// story, or nil when there isn't one yet — a brand-new story, a story
    /// still on the Chat Completions provider (which never touches this
    /// property at all, threading state through `turns` instead), or one
    /// whose chain was just reset after OpenAI reported the previous id as
    /// expired/unrecognized. Seeded from `Story.lastResponseID` when a
    /// session is created (see `AppState.session(for:)`), updated in place
    /// by `OpenAIResponsesStoryTextGenerationService` after every
    /// successful call, and persisted back onto the `Story` by `AppState`
    /// so the chain survives relaunching the app.
    var lastResponseID: String?

    /// How many fragments this story has ALREADY had written, as of the
    /// moment this session was last handed to `AppState` (see
    /// `AppState.session(for:)`, which refreshes this from the real
    /// `Story.fragmentCount` on every call — cache hit or not — right
    /// before generating the next one). Not reconstructed from `turns`:
    /// `session(for:)`'s own backfill path collapses every already-written
    /// fragment into a SINGLE assistant turn, so `turns.count` alone would
    /// undercount for any story reopened after a relaunch.
    ///
    /// Exists so `OpenAIResponsesStoryTextGenerationService
    /// .suggestionsGuidance(for:)` can place the fragment ABOUT to be
    /// written (`upcomingFragmentNumber` below) within a `StoryFlowKind`'s
    /// phases, without `StoryTextGenerationService`'s protocol methods
    /// needing a new parameter on every conformer for one provider's use.
    var fragmentsWrittenSoFar: Int = 0

    /// The three suggestions the model wrote for the latest part, in the order it wrote them (stay the course, the turn,
    /// a new direction), kept only so `AppConfig.logPlotPrompts` can log which one the reader picked. Set for a story with a
    /// plot plan; empty otherwise. Not saved.
    var plotLastSuggestions: [String] = []

    /// The chapter title the model proposed with the latest part, for a chapter that would open with the next part (see
    /// `GeneratedFragment.nextChapterTitle`). Overwritten by every call, so it always comes from the latest reply; not
    /// saved, so after a relaunch the New Chapter box falls back to the flow's own code-written name.
    var suggestedNextChapterTitle: String? = nil

    /// True while `AppState` rewrites or adjusts a part that is the story's ending (the recap Extra of that part is
    /// marked as the ending). The OpenAI provider then asks for a fresh recap of the whole story with the rewritten
    /// ending; for any other rewrite it asks for none. Set by `AppState.changeFragment` just before the call and
    /// cleared after it, so no protocol method needs a new parameter.
    var rewritingEnding = false

    /// A random handful of character names for THIS story, which the
    /// on-device model's prompts offer for any new character (see
    /// `LocalNameVariety`). Empty when `AppConfig.localNameVariety` is off.
    /// Saved with the story (`Story.namePool`) and put back by `AppState`, so a
    /// reopened story keeps offering the same names.
    private(set) var namePool: [String]

    /// Mode 2 ("Advanced Templating"): everything code decided for this story and
    /// the reader's choices so far. Seeded from `Story.templateState` and written
    /// back to it by `AppState`. Nil for any story not written by templates.
    var templateState: TemplateStoryState?

    /// Puts back the name pool a story had when it was last saved, so a
    /// reopened story keeps offering the same names.
    func restoreNamePool(_ pool: [String]) {
        guard !pool.isEmpty else { return }
        namePool = pool
    }

    /// The 1-based fragment number about to be generated — `4` when 3
    /// fragments already exist, matching how a reader would count
    /// "the 4th fragment," and how `StoryFlowKind.phase(forFragmentNumber
    /// :fragmentCap:)` expects its argument.
    var upcomingFragmentNumber: Int { fragmentsWrittenSoFar + 1 }

    init(setup: StorySetupContext, lastResponseID: String? = nil, storyName: String = "Untitled Story") {
        self.setup = setup
        self.lastResponseID = lastResponseID
        self.storyName = storyName
        self.namePool = LocalNameVariety.randomPool(count: AppConfig.localNamePoolSize, excluding: [setup.heroName, setup.setting, setup.loveInterest ?? ""])
    }

    /// Everything already established in this story that a name could be
    /// found in: the premise text and every recorded turn (story pieces and
    /// the reader's ideas).
    var establishedText: String {
        ([setup.heroName, setup.setting, setup.loveInterest ?? ""] + turns.map(\.text)).joined(separator: "\n")
    }

    /// Appends one turn to the session's history. Implementations of
    /// `StoryTextGenerationService` are responsible for calling this — once
    /// for the reader's idea (when there is one) and once for whatever text
    /// they generated in response — so every later call in this session
    /// sees the full conversation.
    func record(_ role: StoryTurn.Role, _ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        turns.append(StoryTurn(role: role, text: trimmed))
    }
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
    /// Mode 2: the story's template state, so the ending ideas can be the code-written
    /// ones. Defaulted so existing call sites compile.
    var templateState: TemplateStoryState? = nil
    /// The story's setup, set (with `previousResponseID`) for an Open AI story so the title and ending-idea services
    /// can send the story's own instructions and reply schema and reuse its prompt cache. Nil for every other story.
    var setup: StorySetupContext? = nil
}
