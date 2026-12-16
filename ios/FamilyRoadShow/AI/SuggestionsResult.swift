import Foundation

/// The result of one `TitleGenerationService`/`ConclusionSuggestionService`
/// call: the suggestions themselves, plus how many tokens that call used
/// (0 for providers with no real per-token cost — see
/// `GeneratedFragment.tokensUsed`, which this mirrors for the same
/// reason). Both protocols share this one result type rather than each
/// defining their own, the same way they already share
/// `StoryTitleContext` as their input.
struct SuggestionsResult {
    var suggestions: [String]
    var tokensUsed: Int = 0
    /// See `GeneratedFragment.usage`'s doc comment — same idea, same
    /// `TokenUsageBreakdown` type, for a title/conclusion-suggestion call
    /// instead of a story fragment. Both Responses-API services that
    /// produce this now chain via `previous_response_id` when the story
    /// they're asking about has one (`StoryTitleContext
    /// .previousResponseID`) — see `OpenAIResponsesTitleGenerationService`
    /// /`OpenAIResponsesConclusionSuggestionService`'s own doc comments —
    /// so `cachedTokens` here reflects real cache reuse on that path, same
    /// as a story-fragment call's. Falls back to an unchained, uncached
    /// full-text call (all-zero `cachedTokens`) for a Local story or one
    /// with no response id yet. Tracked either way so
    /// `Story.totalInputTokens` sums correctly across every contributor to
    /// `Story.totalTokensUsed`, not just story-fragment calls.
    var usage: TokenUsageBreakdown? = nil
}
