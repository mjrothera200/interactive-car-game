import Foundation

enum StoryTheme: String, CaseIterable, Identifiable, Codable, Equatable, Hashable {
    case fantasy = "Fantasy"
    case mystery = "Mystery"
    case sciFi = "Sci-Fi"
    case adventure = "Adventure"
    case romance = "Romance"
    case horror = "Horror"

    var id: String { rawValue }

    /// SF Symbol standing in for the mockup's hand-drawn theme icon.
    var symbolName: String {
        switch self {
        case .fantasy: return "sparkles"
        case .mystery: return "magnifyingglass"
        case .sciFi: return "atom"
        case .adventure: return "mountain.2"
        case .romance: return "heart"
        case .horror: return "moon.stars"
        }
    }

    /// Name of the default illustrated cover art asset for this theme, in
    /// Assets.xcassets — see other/generate_cover_art.py, which is what
    /// generated them. Every new story starts out with its theme's
    /// illustration as its cover (see `AppState.newStory`); "Regenerate
    /// from Story" replaces it with the procedural gradient look instead
    /// of another themed illustration, since there's only one per theme.
    var coverArtAssetName: String {
        switch self {
        case .fantasy: return "CoverArtFantasy"
        case .mystery: return "CoverArtMystery"
        case .sciFi: return "CoverArtSciFi"
        case .adventure: return "CoverArtAdventure"
        case .romance: return "CoverArtRomance"
        case .horror: return "CoverArtHorror"
        }
    }
}

enum StoryTone: String, CaseIterable, Identifiable, Codable, Equatable, Hashable {
    case dark = "Dark"
    case humorous = "Humorous"
    case epic = "Epic"
    case heartwarming = "Heartwarming"
    case suspenseful = "Suspenseful"
    case wistful = "Wistful"
    case cozy = "Cozy"
    case dreamlike = "Dreamlike"

    var id: String { rawValue }

    /// The tones offered when starting a story, in display order. Kept to
    /// four that read as clearly different from one another (the other
    /// cases still exist so older saved stories keep decoding, but they
    /// are not offered). Epic is the default.
    static let pickerTones: [StoryTone] = [.epic, .humorous, .dark, .suspenseful]

    /// The tone a new story starts with.
    static let defaultTone: StoryTone = .epic

    /// One-line explanation shown under each tone in the picker so the
    /// reader knows what they are choosing.
    var explanation: String {
        switch self {
        case .epic: return "Grand and heroic. Brave deeds, bold allies, and high stakes, like a legend being told."
        case .humorous: return "Light and funny. Silly mishaps, witty talk, and comic surprises."
        case .dark: return "Grim and ominous. Shadows, hard choices, and a sense of dread, but nothing graphic."
        case .suspenseful: return "Tense and gripping. Secrets, ticking clocks, and cliffhangers that make you want the next piece."
        case .heartwarming: return "Warm and kind, with caring moments between characters."
        case .wistful: return "Gentle and bittersweet, with a longing for something lost."
        case .cozy: return "Comfortable and low-stakes, with small pleasures."
        case .dreamlike: return "Surreal and poetic, where odd things are simply accepted."
        }
    }

    /// A short description the on-device model gets alongside the tone's
    /// name -- a ~1B model follows concrete instructions better than the
    /// bare word. Worded as what TO write (concrete things to show), not
    /// what to avoid: telling the model "never eerie" did not stop eerie
    /// prose, and naming a thing tends to bring it up.
    var promptHint: String {
        switch self {
        case .dark: return "grim and foreboding: shadows, dread, danger, and hard choices, but never graphic"
        case .humorous: return "funny and playful: jokes, silly mishaps, witty banter, and comic surprises, in a light, cheerful voice"
        case .epic: return "grand and heroic, like a legend: bold deeds, rousing courage, loyal allies, sweeping landscapes in bright light, and high stakes"
        case .heartwarming: return "warm, kind, and emotional, with caring moments between characters"
        case .suspenseful: return "tense and gripping: a ticking clock, secrets, close calls, and cliffhangers"
        case .wistful: return "gentle, bittersweet, and nostalgic, with a longing for something lost"
        case .cozy: return "comfortable, gentle, and low-stakes, with small pleasures and a warm, safe feeling"
        case .dreamlike: return "surreal and poetic, where odd things happen and are simply accepted"
        }
    }
}

/// A single beat of the story — the smallest navigable unit. Usually 1–2
/// paragraphs, but can run longer (the mock data includes a few multi-
/// paragraph examples specifically so the Reading Pane's scrolling can be
/// exercised — how much text real AI generation produces per turn is a
/// decision for later).
struct Fragment: Identifiable, Codable, Equatable, Hashable {
    let id: UUID
    var text: String
    var authorName: String?
    /// Who wrote this part: the CloudKit id of the writer's iCloud account (see `AuthorIdentity`). Today every part is
    /// the reader's own, so it matches `Story.authorID`; once stories are shared it tells friends' parts apart. Nil
    /// means "the reader of this iPhone" until the id is known, when `AppState.fillMissingAuthors(_:)` fills it in.
    /// A rewrite or an edit keeps the original writer (who changed it is recorded in the story's history instead).
    var authorID: String?

    /// True once this fragment has used its one allowed AI-driven change
    /// (`AppState.changeFragment`) — every plan allows exactly one. Set
    /// to `true` there on a successful change and never cleared. Manual
    /// editing (`AppState.setFragmentText`) is NOT gated by this flag and
    /// never sets it — the reader can always fix text by hand, even
    /// after the one AI change has been used.
    var hasBeenChanged: Bool = false

    /// The id of the OpenAI reply this part came from (or was last synced to), so any device, and later any friend,
    /// can keep the AI conversation going from the newest part. Set centrally by `AppState` (the newest part carries
    /// `Story.lastResponseID`) and stored per part rather than on the story so that, in a shared story, each writer
    /// writes only their own part. Nil for a part written before this existed, for a Mini Story, and for any part
    /// that is no longer the newest and was never recorded.
    var responseID: String?

    init(id: UUID = UUID(), text: String, authorName: String? = nil, hasBeenChanged: Bool = false, responseID: String? = nil, authorID: String? = nil) {
        self.id = id
        self.text = text
        self.authorName = authorName
        self.authorID = authorID
        self.hasBeenChanged = hasBeenChanged
        self.responseID = responseID
    }
}

/// A chapter groups fragments; the Outline lets a reader collapse/expand
/// chapters and jump to any individual fragment.
struct Chapter: Identifiable, Codable, Equatable, Hashable {
    let id: UUID
    var title: String
    var fragments: [Fragment]

    init(id: UUID = UUID(), title: String, fragments: [Fragment]) {
        self.id = id
        self.title = title
        self.fragments = fragments
    }

    /// A varied stand-in title for the opening of a story or a new
    /// chapter, used only when the AI-generated title that call was
    /// supposed to produce came back nil (a provider/call that doesn't
    /// generate one at all, or one that tried and came back blank after
    /// trimming). Previously every first chapter was unconditionally
    /// titled "The Departure" — this exists so a fallback still varies
    /// from story to story rather than reintroducing that same staleness
    /// one level down. Deliberately genre-agnostic (no per-`StoryTheme`
    /// branching) so it reads fine against any premise, rich-flow or not.
    static func randomOpeningTitleFallback() -> String {
        [
            "The Departure", "First Light", "Beyond the Threshold",
            "Where It Begins", "The First Step", "An Opening Door",
            "Into the Unknown", "The Turning Page", "A New Horizon",
            "Where the Story Wakes"
        ].randomElement()!
    }
}

/// A lightweight stand-in for another person collaborating on a Together story.
struct Collaborator: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
    var initials: String

    init(id: UUID = UUID(), name: String) {
        self.id = id
        self.name = name
        self.initials = String(name.split(separator: " ").compactMap { $0.first }.prefix(2))
    }
}

/// Which underlying gradient/motif MockCoverArtView should render for a
/// story's generated cover illustration.
enum CoverPalette: String, Codable, CaseIterable, Equatable, Hashable {
    case duskBlue, emberOrange, mossGreen, plumViolet
}

struct Story: Identifiable, Codable, Equatable {
    /// A `var` only so iCloud Sync can make the copy it keeps when two devices continued one story at once (see
    /// `StoryParts.compose()`); nothing else ever changes a story's id.
    var id: UUID
    var title: String
    var theme: StoryTheme
    var tone: StoryTone
    var heroName: String
    var setting: String
    var chapters: [Chapter]
    var isMultiUser: Bool
    var collaborators: [Collaborator]
    var coverPalette: CoverPalette
    /// The story's theme illustration (an Assets.xcassets image name, e.g.
    /// "CoverArtFantasy") shown instead of the procedural `coverPalette`
    /// gradient. Set on creation to the chosen theme's default art; nil —
    /// falling back to `coverImageData`, or the gradient if that's nil too
    /// — once an AI-generated cover has replaced it, or for any story that
    /// predates this field.
    var coverImageName: String?
    /// Raw image bytes (PNG/JPEG) for an AI-generated cover — the result of
    /// "Regenerate from Story" or "Upload a Photo" in the Cover Art editor.
    /// Takes precedence over `coverImageName` when both are set, since
    /// generating a new cover is a deliberate replacement of whatever was
    /// there before. Saved to disk along with the rest of `Story` — see
    /// `StoryPersistence` — so a generated cover survives relaunching the
    /// app, not just the current run.
    var coverImageData: Data?
    var isComplete: Bool
    /// Three AI-suggested "what happens next" ideas, grounded in this
    /// story's own hero/setting/plot-so-far — generated as a side effect of
    /// the most recent `StoryTextGenerationService` call (opening a story,
    /// continuing it, changing a fragment, or opening a new chapter) and
    /// shown as the suggestion chips the next time `AddInputSheet` opens.
    /// Optional (rather than defaulting to `[]`) so a story saved before
    /// this field existed still decodes cleanly from disk — nil, same as an
    /// empty array, just means "no AI suggestions yet." `AddInputSheet`
    /// shows no suggestion chips at all in that case, rather than a
    /// generic, story-agnostic fallback that wouldn't actually be relevant.
    var suggestedNextIdeas: [String]?
    /// The ideas that were on offer when the LATEST part was written (what `suggestedNextIdeas` held just before that
    /// part was generated), and the idea the reader actually used for it (a tapped suggestion, or their own words).
    /// The Change dialog's "Rewrite" shows the offered ideas the reader did NOT use, so it can steer the part another
    /// way; an idea the reader typed or edited matches none of them, so all of them are shown. Replaced every time a
    /// part is added; nil for a story saved before this existed, for the opening part and for a part whose ideas
    /// were not stored.
    var lastIdeaOptions: [String]?
    var lastChosenIdea: String?
    /// The "how should it end" ideas most recently fetched for this story, kept so that, once the ending is written,
    /// they can be shown again in "Rewrite" as the other ways the ending could have gone.
    var conclusionIdeas: [String]?
    /// The (at most three) "Adjustments" ideas fetched for the latest part, and how many parts the story had when
    /// they were fetched. They are only valid while the story still has that many parts (they always apply to the
    /// last part), so the Change dialog's Adjustments tab does not ask again when it is reopened.
    var adjustmentIdeas: [String]?
    var adjustmentIdeasPartCount: Int?
    /// The `id` of this story's most recent OpenAI Responses API reply —
    /// only set/used when `AIProviderPreference.selected == .openAI`,
    /// nil otherwise (including for stories generated under a different
    /// provider, and for any story saved before this field existed). Lets
    /// `StoryGenerationSession` chain the next call to this story with
    /// `previous_response_id` instead of resending its whole history —
    /// see `AI/OpenAI/OpenAIResponsesStoryTextGenerationService.swift` for
    /// how the chain is used, extended, and — if OpenAI ever reports this
    /// id as expired or unrecognized — rebuilt from scratch.
    var lastResponseID: String?
    /// Running total of `total_tokens` across every AI call this story has
    /// ever made (opening, continuing, changing a fragment, a new chapter,
    /// ending, title suggestions, conclusion suggestions) — added to by
    /// `AppState` after each one (see `GeneratedFragment.tokensUsed`/
    /// `SuggestionsResult.tokensUsed`), never reset or recomputed from
    /// scratch. Always 0 for calls made under the on-device MLX provider,
    /// which has no real per-token cost — see `AIProviderKind.local`.
    ///
    /// Optional (rather than defaulting to 0), same reasoning as
    /// `suggestedNextIdeas` above: so a story saved before this field
    /// existed still decodes cleanly from disk. Every reader treats nil
    /// the same as 0 — there's no meaningful difference between "never
    /// tracked" and "tracked, and it's zero so far."
    ///
    /// Debug-only bookkeeping: shown on the Share/Export sheet behind
    /// `AppConfig.showAITokenUsageDebugInfo`, converted to an estimated
    /// dollar figure by `TokenCostEstimator`, and intended to come out
    /// before a real release — this is per-developer cost visibility
    /// during testing, not a feature end users see.
    var totalTokensUsed: Int?
    /// Running total of `total_tokens` across every cover-art generation
    /// call this story has ever made ("Regenerate from Story", "Upload a
    /// Photo" — both count, whether or not the reader ends up keeping the
    /// result via `commitCoverArtEdits`, since the API call itself already
    /// happened and cost whatever it cost). Kept separate from
    /// `totalTokensUsed` rather than folded into it: the image model prices
    /// its tokens at a completely different rate than the text models this
    /// app's other AI calls use, so mixing the two into one bucket would
    /// make `TokenCostEstimator`'s blended-rate conversion meaningless —
    /// see `TokenCostEstimator.imageBlendedPricePerMillionTokensUSD`. Same
    /// nil-means-0/optional-for-backward-compatibility reasoning as
    /// `totalTokensUsed` above, and the same debug-only, pre-release
    /// visibility.
    var totalImageTokensUsed: Int?
    /// Running estimated cost (US dollars, standard rates) of this story's
    /// cover-art requests: the text model plus the image model's own tokens,
    /// priced separately. Preferred over pricing `totalImageTokensUsed` at
    /// the blended rate, which cannot tell the two apart. Nil for stories
    /// saved before this existed.
    var totalImageCostUSD: Double?
    /// The title suggestions OpenAI wrote for this story, saved the first
    /// time they were requested so that opening the Cover Art & Title sheet
    /// again shows these instead of paying for another request
    /// (`AppState.suggestTitles(for:)`). Nil until then. Free on-device
    /// suggestions are never saved here.
    var generatedTitleSuggestions: [String]?
    /// A short, spoiler-free teaser of the story so far (2-3 sentences), written by OpenAI each time cover art is
    /// generated (`AppState.generateCoverArtPreview`) and replaced by the latest one. Kept for other uses, such as a
    /// caption when sharing the story. Nil until cover art has been generated, and for Local/Mock stories.
    var storySynopsis: String?
    /// The scene description the latest cover picture was painted from (see `storySynopsis`).
    var coverScenePrompt: String?
    /// Running count of cover-art generation calls this story has ever
    /// made ("Regenerate from Story" and "Upload a Photo" both count,
    /// same reasoning as `totalImageTokensUsed` above — the API call
    /// already happened and cost whatever it cost, whether or not the
    /// reader keeps the result). Capped at
    /// `AppConfig.maxCoverArtGenerationsPerStory` by
    /// `AppState.guardCoverArtCapNotReached(for:)`, called before every
    /// generation attempt. Nil means 0, same convention as every other
    /// optional counter on this type — a story saved before this field
    /// existed just hasn't generated any cover art under the cap yet.
    var coverArtGenerationCount: Int?
    /// Running total of `input_tokens` (the whole input side of OpenAI's
    /// usage accounting — cached, cache-write, and ordinary input tokens
    /// all included) across every text call this story has made, when the
    /// provider reports one — see `StoryTextGenerationService
    /// .TokenUsageBreakdown`. Nil for a story saved before this field
    /// existed, or where every contributing call came from a provider
    /// that doesn't report a breakdown (Mock, MLX). Together with
    /// `totalCachedTokens`/`totalCacheWriteTokens` below and
    /// `totalTokensUsed` above (from which output tokens are derived:
    /// `totalTokensUsed - totalInputTokens`), this is what lets
    /// `TokenCostEstimator.estimatedTextCostUSD(...)` price this story
    /// precisely instead of off one blended guess — see that function's
    /// own doc comment. Same debug-only, pre-release visibility as
    /// `totalTokensUsed`.
    var totalInputTokens: Int?
    /// Running total of `input_tokens_details.cached_tokens` — the subset
    /// of `totalInputTokens` above that was actually reused from OpenAI's
    /// prompt cache at the steep discount, rather than reprocessed at the
    /// ordinary input rate. See `totalInputTokens`'s own doc comment for
    /// how this fits into the precise cost calculation, and
    /// `TokenCostEstimator.cachedInputRatePerMillionUSD` for the rate
    /// itself.
    var totalCachedTokens: Int?
    /// Running total of `input_tokens_details.cache_write_tokens` — the
    /// subset of `totalInputTokens` above spent WRITING a rendered prefix
    /// into OpenAI's prompt cache for the first time, billed at a small
    /// premium rather than the ordinary input rate or the cached
    /// discount. See `totalInputTokens`'s own doc comment, and
    /// `TokenCostEstimator.cacheWriteRatePerMillionUSD`.
    var totalCacheWriteTokens: Int?
    /// Present only for a story created through the richer Open AI setup
    /// flow (`OpenAIStorySetupFlow`) — nil for every Local (MLX) story, and
    /// for any Open AI story saved before this flow existed. See
    /// `StoryRichSetupDetails`'s own doc comment. `theme`/`tone` above are
    /// still populated for these stories too (best-effort, via
    /// `StoryGenreSelection.nearestStoryTheme`/`StoryToneDescriptor
    /// .nearestStoryTone`) — this is the full-fidelity version everything
    /// that cares about the richer answers should read instead.
    var richDetails: StoryRichSetupDetails?
    /// The hero's romantic interest for a Romance story created through the
    /// plain (Microfiction) setup flow, as the reader typed it. Optional, so
    /// stories saved before this field existed still load. Open AI stories
    /// keep theirs in `richDetails.romanticInterest`.
    var romanticInterest: String?
    /// True when the reader chose "Myself" as the hero when starting this story (see `HeroMyselfControl`), which is what
    /// lets cover art use their selfie (`AppState.generateCoverArtPreview`). Nil (the same as false) for every story
    /// made without it and for stories saved before this existed.
    ///
    /// Kept on THIS phone only. It is not part of any iCloud Sync record (`StorySetup`, `StoryState` and `StoryWork`
    /// do not list it), it is removed from an exported `.wander` file and cleared on import, so a story that reaches
    /// another phone never makes that phone use its own reader's selfie for it.
    var heroIsSelf: Bool?
    /// The names the on-device model's prompts offer for any new character in
    /// this story (`StoryGenerationSession.namePool`), saved so a reopened story
    /// keeps offering the same ones. Optional, so stories saved before this field
    /// existed still load. Nil for Open AI stories.
    var namePool: [String]?
    /// Mode 2 ("Advanced Templating"): what code decided when the story began and
    /// which choices the reader made. Optional, so stories saved before this field
    /// existed still load. Nil for a story not written by templates.
    var templateState: TemplateStoryState?
    /// Which AI provider actually generated this story's text —
    /// `.openAI` or `.local` — captured from `AIProviderPreference
    /// .selected` at creation time (nil for a story created under
    /// `AppConfig.dataMode == .mock`, where that preference doesn't
    /// apply at all). A HISTORICAL fact about this particular story,
    /// distinct from the app's current global provider setting: the
    /// reader can switch providers in Settings after a story already
    /// exists, and this is what lets code that revisits an existing
    /// story act on how THIS story was actually built rather than on
    /// whatever the global toggle currently reads. Read today by
    /// `AppState.coverArtSource(for:)`, deciding how to ground a cover
    /// art request for this story — see `CoverArtSource`'s own doc
    /// comment. Continuing an EXISTING story's TEXT still follows the
    /// current global setting, unchanged — this field isn't (yet) wired
    /// into that decision. Optional/nil for every story saved before
    /// this field existed.
    var aiProviderKind: AIProviderKind?
    /// Which entitlement this story was created against — captured once,
    /// at creation time, same reasoning as `aiProviderKind` right above:
    /// a HISTORICAL fact about THIS story, not something that should
    /// drift if the reader's owned plans change later. Determines this
    /// story's fragment cap for its entire life (`StoryType.fragmentCap`)
    /// regardless of which plan(s) are active when it's continued —
    /// see `AppState.effectiveFragmentCap(for:)`. Nil for a Local-provider
    /// story (always effectively Microfiction — see that function) and
    /// for any story saved before this field existed, both of which fall
    /// back to `.microfiction`.
    var storyType: StoryType?
    /// The specific model string actually used for this story's text —
    /// e.g. "gpt-6.2-sol" for Open AI, the bundled on-device model's
    /// identifier for Local — read from `StoryTextGenerationService
    /// .modelName` at creation time. A plain historical record,
    /// alongside `aiProviderKind` above, kept for display/diagnostics;
    /// nothing in the app currently branches on it. Optional for the
    /// same reason as `aiProviderKind`.
    var aiModelName: String?
    /// When this story was first created — powers "Newest First"/"Oldest
    /// First" sorting in the library.
    var createdAt: Date
    /// Bumped on every mutation (continuing, changing a fragment, ending,
    /// renaming, a new cover) — powers "Recently Updated" sorting, which is
    /// deliberately a different ordering from creation date: an old story
    /// you just added to should surface above a new one nobody's touched.
    var updatedAt: Date

    // MARK: - Provenance metadata
    //
    // None of this drives any behavior yet — it's here so a story carries
    // its own history as the app evolves: which build made it, which iOS
    // version, and (once collaboration is real) who touched it last.

    /// Fixed shape-version of this Story/Chapter/Fragment data model, not a
    /// feature flag — bump it only when the model's shape itself changes in
    /// a way older saved data wouldn't already match, with a migration to
    /// go with the bump. Held at "1.0" until that day comes.
    static let currentSchemaVersion = "1.0"
    /// The longest a story's title is ever allowed to be — enforced
    /// wherever a title is produced: the live cap on the title field in
    /// the Cover Art editor, the prompt (plus a defensive trim) for
    /// AI-suggested titles, and the synthesized "<hero>'s Story" default a
    /// brand-new story gets. Titles this short always fit on two lines in
    /// the library grid without truncation — see `StoryCardView`.
    static let maxTitleLength = 40
    var schemaVersion: String
    /// The app version (`CFBundleShortVersionString`) this story was first
    /// created with, and the app version it was most recently updated with.
    var appVersionCreated: String
    var appVersionUpdated: String
    /// The iOS version running on the device when this story was first
    /// created, and when it was most recently updated.
    var iosVersionCreated: String
    var iosVersionUpdated: String
    /// Who made the most recent update. Always "Solo" for now — multi-user
    /// collaboration (naming which collaborator actually made a change)
    /// hasn't been built yet.
    var lastUpdatedBy: String

    // MARK: - Sync, history and extras
    //
    // All optional, so a story saved before these existed still loads.

    /// Things added to the story after it was written, such as a podcast transcript (text only, never audio).
    /// Nothing creates one yet; the field is here so iCloud Sync and `.wander` files already carry it. See `StoryExtra`.
    var extras: [StoryExtra]?
    /// Who started this story: the CloudKit id of that person's iCloud account (see `AuthorIdentity`). Set when the
    /// story is created or imported; nil means "the reader of this iPhone" until the id is known. Not in `.wander` files.
    var authorID: String?
    /// The audit log of who did what to this story and when (see `StoryEvent`). Written by `AppState`, synced
    /// through iCloud, and NOT part of a `.wander` file.
    var history: [StoryEvent]?
    /// The people in this story and where each stands (see `StoryPlayer`). Today just its author, created with the
    /// story; stories made before this existed have none. Synced through iCloud, one record per player; NOT part of a
    /// `.wander` file.
    var players: [StoryPlayer]?
    /// Whose turn it is and since when (see `TurnAssignment`). Today always the author at the start; stories made before
    /// this existed have none. Synced as its own record; NOT part of a `.wander` file.
    var turn: TurnAssignment?
    /// When the reader deleted this story. A story with a date here lives in Recently Deleted (see
    /// `AppState.recentlyDeleted`) until it is erased for good; nil for every story in the library.
    var deletedAt: Date?

    init(
        id: UUID = UUID(),
        title: String,
        theme: StoryTheme,
        tone: StoryTone,
        heroName: String,
        setting: String,
        chapters: [Chapter],
        isMultiUser: Bool = false,
        collaborators: [Collaborator] = [],
        coverPalette: CoverPalette = .duskBlue,
        coverImageName: String? = nil,
        coverImageData: Data? = nil,
        isComplete: Bool = false,
        suggestedNextIdeas: [String]? = nil,
        lastResponseID: String? = nil,
        totalTokensUsed: Int? = nil,
        totalImageTokensUsed: Int? = nil,
        totalImageCostUSD: Double? = nil,
        generatedTitleSuggestions: [String]? = nil,
        coverArtGenerationCount: Int? = nil,
        totalInputTokens: Int? = nil,
        totalCachedTokens: Int? = nil,
        totalCacheWriteTokens: Int? = nil,
        richDetails: StoryRichSetupDetails? = nil,
        romanticInterest: String? = nil,
        aiProviderKind: AIProviderKind? = nil,
        storyType: StoryType? = nil,
        aiModelName: String? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        schemaVersion: String = Story.currentSchemaVersion,
        appVersionCreated: String = AppEnvironmentInfo.appVersion,
        appVersionUpdated: String? = nil,
        iosVersionCreated: String = AppEnvironmentInfo.osVersion,
        iosVersionUpdated: String? = nil,
        lastUpdatedBy: String = "Solo"
    ) {
        self.id = id
        self.title = title
        self.theme = theme
        self.tone = tone
        self.heroName = heroName
        self.setting = setting
        self.chapters = chapters
        self.isMultiUser = isMultiUser
        self.collaborators = collaborators
        self.coverPalette = coverPalette
        self.coverImageName = coverImageName
        self.coverImageData = coverImageData
        self.isComplete = isComplete
        self.suggestedNextIdeas = suggestedNextIdeas
        self.lastResponseID = lastResponseID
        self.totalTokensUsed = totalTokensUsed
        self.totalImageTokensUsed = totalImageTokensUsed
        self.totalImageCostUSD = totalImageCostUSD
        self.generatedTitleSuggestions = generatedTitleSuggestions
        self.coverArtGenerationCount = coverArtGenerationCount
        self.totalInputTokens = totalInputTokens
        self.totalCachedTokens = totalCachedTokens
        self.totalCacheWriteTokens = totalCacheWriteTokens
        self.richDetails = richDetails
        self.romanticInterest = romanticInterest
        self.aiProviderKind = aiProviderKind
        self.storyType = storyType
        self.aiModelName = aiModelName
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.schemaVersion = schemaVersion
        self.appVersionCreated = appVersionCreated
        // Freshly created, "updated with" starts out the same as "created
        // with" — only a later mutation makes them diverge.
        self.appVersionUpdated = appVersionUpdated ?? appVersionCreated
        self.iosVersionCreated = iosVersionCreated
        self.iosVersionUpdated = iosVersionUpdated ?? iosVersionCreated
        self.lastUpdatedBy = lastUpdatedBy
    }

    /// The newest part carries the newest OpenAI reply id (`lastResponseID`), so the AI conversation can be continued
    /// from it on another device. Called after anything that can change `lastResponseID`.
    mutating func attachResponseIDToNewestPart() {
        guard let id = lastResponseID, !id.isEmpty,
              let chapterIndex = chapters.lastIndex(where: { !$0.fragments.isEmpty }),
              let fragmentIndex = chapters[chapterIndex].fragments.indices.last else { return }
        chapters[chapterIndex].fragments[fragmentIndex].responseID = id
    }

    /// The reply id to continue the AI conversation from: the newest part's own id when it has one, else the story's.
    var newestResponseID: String? {
        if let chapter = chapters.last(where: { !$0.fragments.isEmpty }), let id = chapter.fragments.last?.responseID, !id.isEmpty {
            return id
        }
        return lastResponseID
    }

    /// The podcasts added to this story (an empty list when there are none, which is the case until that feature ships).
    var podcasts: [StoryExtra] { (extras ?? []).filter { $0.kind == StoryExtra.kindPodcast } }

    var fragmentCount: Int { chapters.reduce(0) { $0 + $1.fragments.count } }
    var chapterCount: Int { chapters.count }

    /// The genre name to actually SHOW the reader — anywhere in the UI
    /// that labels a story by its genre (the library card, "Continue
    /// Reading," and so on) should read this, never `theme` directly. For
    /// a story built through the richer Open AI setup flow, this is the
    /// full top-level genre category the reader actually picked
    /// (`richDetails.primaryGenre.category`, e.g. "Western," "Crime,"
    /// "Comedy") — `theme` on its own is only ever the *nearest* of the 6
    /// legacy `StoryTheme` cases (see `StoryGenreSelection
    /// .nearestStoryTheme`'s own doc comment), which collapses many
    /// distinct categories into a bucket that doesn't actually name what
    /// the reader chose (a Western story's nearest legacy theme is
    /// Mystery, which is exactly the mislabeling this property exists to
    /// fix). Falls back to `theme.rawValue` for every Local story, and for
    /// an Open AI story that predates this richer flow — the same
    /// fallback `OpenAICoverArtGenerationService.genreDisplayName(for:)`
    /// already uses for illustrating the cover; this is the same idea,
    /// for the genre label reader see in text.
    var genreDisplayName: String {
        richDetails?.primaryGenre.category.rawValue ?? theme.rawValue
    }

    /// The genre to use for anything that varies narration or other
    /// behavior by genre — currently
    /// `QwenNarrationEngine.voiceInstruction(forGenre:)`, via
    /// `VoiceController.setNarrationGenre(_:)`. Unlike `genreDisplayName`
    /// above (a label, falls back to a raw string), this always resolves
    /// to a real `StoryGenreCategory`, for every story, regardless of
    /// which setup flow created it: a Short Story/Novelette uses its
    /// actual picked `richDetails.primaryGenre.category` directly; a
    /// Microfiction/Local story (no `richDetails` at all) maps its
    /// simpler `theme` up to the matching category instead, via
    /// `StoryTheme.matchingGenreCategory` — an exact correspondence, not
    /// `StoryGenreSelection.nearestStoryTheme`'s lossy approximation
    /// going the other direction. So genre-aware narration behaves the
    /// same for every story type, and never silently falls back to "no
    /// genre" just because a story happens to be Microfiction.
    var narrationGenre: StoryGenreCategory {
        richDetails?.primaryGenre.category ?? theme.matchingGenreCategory
    }

    /// The most recent chapter/fragment — where "Continue Reading" resumes.
    var lastChapterIndex: Int { max(0, chapters.count - 1) }

    /// A copy of this story under a freshly minted `id`, every other field
    /// unchanged — `id` is a `let`, so this is the only way to change it on
    /// a value that already exists, short of reconstructing it field by
    /// field at every call site. Used by `AppState.importStory(from:)`: an
    /// imported `.wander` file (see `StoryPortableFile`) is always a COPY,
    /// never a live link back to wherever it was exported from, so it
    /// needs its own identity — reusing the exported story's original `id`
    /// risks colliding with (or silently overwriting) a story already
    /// sitting in the library under that id, including the very story it
    /// was exported from, if re-imported back onto the same device as a
    /// manual backup.
    func withFreshID() -> Story {
        var copy = Story(
            id: UUID(),
            title: title,
            theme: theme,
            tone: tone,
            heroName: heroName,
            setting: setting,
            chapters: chapters,
            isMultiUser: isMultiUser,
            collaborators: collaborators,
            coverPalette: coverPalette,
            coverImageName: coverImageName,
            coverImageData: coverImageData,
            isComplete: isComplete,
            suggestedNextIdeas: suggestedNextIdeas,
            lastResponseID: lastResponseID,
            totalTokensUsed: totalTokensUsed,
            totalImageTokensUsed: totalImageTokensUsed,
            totalImageCostUSD: totalImageCostUSD,
            generatedTitleSuggestions: generatedTitleSuggestions,
            totalInputTokens: totalInputTokens,
            totalCachedTokens: totalCachedTokens,
            totalCacheWriteTokens: totalCacheWriteTokens,
            richDetails: richDetails,
            romanticInterest: romanticInterest,
            aiProviderKind: aiProviderKind,
            aiModelName: aiModelName,
            createdAt: createdAt,
            updatedAt: updatedAt,
            schemaVersion: schemaVersion,
            appVersionCreated: appVersionCreated,
            appVersionUpdated: appVersionUpdated,
            iosVersionCreated: iosVersionCreated,
            iosVersionUpdated: iosVersionUpdated,
            lastUpdatedBy: lastUpdatedBy
        )
        copy.namePool = namePool
        copy.lastIdeaOptions = lastIdeaOptions
        copy.lastChosenIdea = lastChosenIdea
        copy.conclusionIdeas = conclusionIdeas
        copy.adjustmentIdeas = adjustmentIdeas
        copy.adjustmentIdeasPartCount = adjustmentIdeasPartCount
        copy.templateState = templateState
        // Extras (a podcast transcript, say) travel with the story. The history and the deleted date do not: an
        // imported story is a new story with its own log.
        copy.extras = extras
        // Who started the story is not carried into a copy: the caller decides (see `makeMine(_:)`).
        return copy
    }

    /// True when the story, or any of its parts, has no author id yet (see `AuthorIdentity`).
    var hasMissingAuthor: Bool {
        authorID == nil
            || chapters.contains { chapter in chapter.fragments.contains { $0.authorID == nil } }
            || (players ?? []).contains { $0.isOwner && $0.userID == nil }
    }

    /// Gives the story and every part that has no author id the given one. Parts that already name a writer are left
    /// alone, and `updatedAt` is not touched: nothing about the story changed, only who is on record.
    mutating func fillMissingAuthors(_ id: String) {
        if authorID == nil { authorID = id }
        for c in chapters.indices {
            for f in chapters[c].fragments.indices where chapters[c].fragments[f].authorID == nil {
                chapters[c].fragments[f].authorID = id
            }
        }
        // The author's own entry in the list of players names them too (the story's author, which is `authorID`).
        if var list = players {
            for i in list.indices where list[i].isOwner && list[i].userID == nil { list[i].userID = id }
            players = list
        }
    }

    /// Makes the whole story this reader's own: the story, every part and every extra name `id` (or none, when it is
    /// not known yet). Used for an imported `.wander` file, which carries no ids: an imported story is a new story
    /// that belongs to whoever imported it, unlike a story shared by a friend.
    mutating func makeMine(_ id: String?) {
        authorID = id
        // "Myself" means the reader who started the story on their own phone; an imported copy is not that.
        heroIsSelf = nil
        for c in chapters.indices {
            for f in chapters[c].fragments.indices { chapters[c].fragments[f].authorID = id }
        }
        if var list = extras {
            for i in list.indices { list[i].creatorID = id }
            extras = list
        }
    }
}

extension String {
    /// Trims to at most `limit` characters (`Story.maxTitleLength` by
    /// default), cutting at the last word boundary within that limit
    /// rather than mid-word where possible — used for content that's
    /// being trimmed after the fact (an AI-suggested title, a synthesized
    /// default), where a clean word break reads far better than an abrupt
    /// mid-word cutoff. Live typing (the Cover Art editor's title field)
    /// enforces the limit differently — a hard stop at the character
    /// count, the way a normal text field with a length limit behaves.
    func truncatedTitle(to limit: Int = Story.maxTitleLength) -> String {
        guard count > limit else { return self }
        let prefix = String(self.prefix(limit))
        if let lastSpace = prefix.range(of: " ", options: .backwards) {
            let trimmed = String(prefix[..<lastSpace.lowerBound]).trimmingCharacters(in: .whitespaces)
            if !trimmed.isEmpty { return trimmed }
        }
        return prefix
    }
}
