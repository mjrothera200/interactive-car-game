import Foundation

/// The title-suggestion use case: given a story's premise and everything
/// written in it so far, suggest up to three distinct title options. Order
/// isn't meaningful — callers should treat every returned title as an equal
/// option, not a ranked "best pick first" list.
protocol TitleGenerationService {
    func generateTitleSuggestions(context: StoryTitleContext) async throws -> SuggestionsResult
}
