import Foundation

/// A provider-agnostic slice of one call's token usage — just enough to
/// separate cached and cache-write input tokens (each billed at their own
/// OpenAI rate — see `TokenCostEstimator`) from ordinary input and output
/// tokens, without leaking `OpenAIClient`'s own Responses-API-shaped
/// `TokenUsageDetail` type through this protocol. Nil wherever a provider
/// doesn't report a real breakdown (Mock, MLX — same cases where
/// `tokensUsed` itself is always 0); populated by every OpenAI-backed
/// conformer here from its own call's `usage`. `cachedTokens` and
/// `cacheWriteTokens` are both a SUBSET of `inputTokens`, per OpenAI's own
/// accounting — see `OpenAIClient.TokenUsageDetail.InputTokensDetails
/// .cache_write_tokens`'s doc comment.
struct TokenUsageBreakdown {
    var inputTokens: Int
    var cachedTokens: Int
    var cacheWriteTokens: Int
}

/// A generated piece of story text, together with 3 follow-up ideas for
/// what could plausibly happen next. Every `StoryTextGenerationService` call
/// returns both — the ideas are grounded in this specific story rather than
/// a fixed list, and `AppState` stores them on the `Story` as
/// `suggestedNextIdeas`, which is what populates the "Continue the Story"
/// dialog's suggestion chips the next time it opens.
struct GeneratedFragment {
    var text: String
    var suggestions: [String]
    /// The `total_tokens` figure from this call's own usage accounting —
    /// defaulted to 0 so every existing call site that doesn't have real
    /// usage to report (Mock, MLX — see `AIProviderKind.local`'s doc
    /// comment on why on-device generation is always 0) needs no change
    /// at all. `AppState` adds this into `Story.totalTokensUsed` after
    /// every call — see `TokenCostEstimator` for turning that running
    /// total into an estimated dollar cost.
    var tokensUsed: Int = 0
    /// This call's input/cached/cache-write breakdown, when the provider
    /// supplies one — see `TokenUsageBreakdown`. `AppState` adds this into
    /// `Story.totalInputTokens`/`totalCachedTokens`/`totalCacheWriteTokens`
    /// alongside `tokensUsed` above, for `TokenCostEstimator
    /// .estimatedTextCostUSD(...)`'s precise per-bucket pricing.
    var usage: TokenUsageBreakdown? = nil
    /// A short, generated title for the chapter this fragment opens —
    /// only ever populated by `generateOpening`/`generateNewChapterOpening`
    /// (every other call is mid-chapter, where a title makes no sense),
    /// and even then only when the provider actually supplied a usable
    /// one. `nil` for every provider/call that doesn't produce one, or
    /// when a returned title turned out blank after trimming — callers
    /// fall back to `Chapter.randomOpeningTitleFallback()` rather than a
    /// single fixed default (see `AppState.createStory`/`startNewChapter`,
    /// and their own doc comments on why this replaced always titling the
    /// first chapter "The Departure").
    var chapterTitle: String? = nil
    /// The "story so far" recap OpenAI wrote with this part (Short and Long Story only), 60 to 150 words. Nil for
    /// every call that is not writing a new part (rewrites, adjustments, hand edits, side questions), for a provider
    /// that has none (Mini Story, Mock, the Chat Completions provider) and whenever the reply's recap was blank.
    /// `AppState` saves it as a per-part "recap" Extra (see `StoryExtra.recap(...)`); nothing is shown without it.
    var recap: String? = nil
    /// One sentence about just this part, written together with `recap`; nil in the same cases.
    var partLine: String? = nil
    /// A title the model proposes, in the same reply as the suggestions, for a chapter that would open with the NEXT part
    /// (asked for only when that part begins a new phase, so the New Chapter box and Audio Mode can offer it). Named for the
    /// phase, not for what the reader picks. nil when the call gave none (or for any other provider).
    var nextChapterTitle: String? = nil
}

/// The conversational story-generation use case: fragment-by-fragment text
/// generation that has to remember everything established so far — the
/// story's setup, and every idea and fragment since — rather than treating
/// each call as a one-off. `AppState` owns one `StoryGenerationSession` per
/// story and hands it to every call here; conforming types read it for
/// context and append to it (via `session.record(...)`) so later calls in
/// the same session see what happened in this one.
///
/// Everywhere `AppState` needs "AI"-generated story text goes through one of
/// these four calls. The codebase only ever talks to this protocol —
/// `AIServiceFactory` decides which concrete implementation actually
/// backs it, so trying a different AI provider means writing a new
/// conforming type, not touching `AppState`'s mutation logic (which
/// fragment gets appended/replaced, when `isComplete` resets, stamping
/// `updatedAt`, etc.).
protocol StoryTextGenerationService {
    /// A short, human-readable label for the specific model/backend this
    /// implementation actually runs — e.g. "gpt-6.2-sol" for the Open AI
    /// Responses provider, the bundled on-device model's identifier for
    /// MLX, or "Mock" for the mock provider. Purely descriptive today:
    /// `AppState` records it onto a freshly created `Story`
    /// (`Story.aiModelName`) as a plain historical fact, alongside
    /// `Story.aiProviderKind` — nothing else in the app currently branches
    /// on its value. Each conformer should read this from the SAME
    /// constant its own generation calls actually use, never a second,
    /// separately-maintained copy of the model name that could drift out
    /// of sync with it.
    var modelName: String { get }

    /// The opening fragment of a brand-new story, grounded in
    /// `session.setup`. Called once, right after the session is created —
    /// there's no prior turn to react to yet.
    func generateOpening(session: StoryGenerationSession) async throws -> GeneratedFragment

    /// Continues the story at the end of the current chapter, from
    /// whatever idea (possibly empty, meaning "your own creative choice")
    /// the reader gave.
    func generateContinuation(session: StoryGenerationSession, idea: String) async throws -> GeneratedFragment

    /// Replaces the most recently generated fragment in place, from the
    /// reader's idea for how it should read instead (possibly empty).
    func generateChangedFragment(session: StoryGenerationSession, idea: String) async throws -> GeneratedFragment

    /// The opening fragment of a brand-new chapter, from the reader's idea
    /// for how it starts (possibly empty).
    func generateNewChapterOpening(session: StoryGenerationSession, idea: String) async throws -> GeneratedFragment

    /// The final fragment of the story, from the reader's idea for how it
    /// ends (possibly empty) — appended, then the story is marked Complete.
    /// Distinct from `generateContinuation` because the instruction given
    /// to the model is different in kind, not just degree: a continuation
    /// keeps the story open-ended, an ending has to actually resolve it.
    /// The returned `suggestions` aren't meaningful here (there's no "what
    /// happens next" once a story is over) and callers should ignore them.
    func generateEnding(session: StoryGenerationSession, idea: String) async throws -> GeneratedFragment

    /// Tells the provider the reader edited the most recent part by hand (see the default in the extension below).
    func syncEditedFragment(session: StoryGenerationSession, text: String) async throws -> EditSyncResult?

    /// Up to three small changes the reader could ask for in the most recent part (the Change dialog's Adjustments
    /// tab). Nil when the provider has none to offer.
    func suggestAdjustments(session: StoryGenerationSession) async throws -> AdjustmentsResult?

    /// Rewrites the most recent part so that ONLY the listed adjustments differ (the Adjustments tab), as opposed to
    /// `generateChangedFragment`, which lets the idea reshape the part.
    func generateAdjustedFragment(session: StoryGenerationSession, adjustments: String) async throws -> GeneratedFragment
}

/// What `StoryTextGenerationService.syncEditedFragment(session:text:)` reports back: only the cost of the call (the
/// story text itself is already saved by the caller).
struct EditSyncResult {
    var tokensUsed: Int = 0
    var usage: TokenUsageBreakdown? = nil
}

extension StoryTextGenerationService {
    /// Tells the provider that the reader edited the most recent part by hand, so that everything written afterwards
    /// is built on the edited text. Only the Open AI Responses provider has a server-side chain that needs this (it
    /// moves `session.lastResponseID` forward and returns the cost); every other provider rebuilds its context from
    /// the saved story text, so the default does nothing and returns nil.
    func syncEditedFragment(session: StoryGenerationSession, text: String) async throws -> EditSyncResult? { nil }
}

/// What `StoryTextGenerationService.suggestAdjustments(session:)` returns: the ideas plus the cost of the call.
struct AdjustmentsResult {
    var options: [String]
    var tokensUsed: Int = 0
    var usage: TokenUsageBreakdown? = nil
}

extension StoryTextGenerationService {
    /// Only the Open AI Responses provider (and the mock) offer adjustments today.
    func suggestAdjustments(session: StoryGenerationSession) async throws -> AdjustmentsResult? { nil }

    /// Providers without a dedicated adjustment instruction treat the adjustments as an ordinary rewrite idea.
    func generateAdjustedFragment(session: StoryGenerationSession, adjustments: String) async throws -> GeneratedFragment {
        try await generateChangedFragment(session: session, idea: adjustments)
    }
}
