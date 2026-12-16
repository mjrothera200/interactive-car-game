import Foundation

/// The "how should this story end" use case: given a story's premise and
/// everything written in it so far, suggest up to three distinct, concrete
/// ways it could conclude. Fetched fresh only when the reader switches
/// "Continue the Story" to "End the Story" mode — unlike the "what happens
/// next" chips (which reuse whatever `StoryTextGenerationService` already
/// returned alongside the last generated fragment), nothing earlier in the
/// flow already asked for ending ideas, so there's no story-stored fallback
/// to read this from instead.
///
/// Reuses `StoryTitleContext` rather than introducing a near-identical
/// struct — the shape needed (theme/hero/setting/full text so far) is
/// exactly the same as title suggestions, just answering a different
/// question about it.
protocol ConclusionSuggestionService {
    func generateConclusionSuggestions(context: StoryTitleContext) async throws -> SuggestionsResult
}
