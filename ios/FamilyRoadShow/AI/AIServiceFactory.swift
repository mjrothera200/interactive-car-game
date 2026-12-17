import Foundation

/// The cloud AI services that remain after the story writers were removed (step 8b): cover art and title
/// suggestions, both OpenAI in live mode and canned in mock mode. Kept for a possible upgrade on finished games.
/// The on-device model is used directly for the Silly Story trip flavor (`SillyStoryFlavorStore`), not through here.
struct AIServices {
    let coverArt: CoverArtGenerationService
    let title: TitleGenerationService
}

/// Builds the `AIServices` bundle, fresh on every access (`AppState.services`); everything here is a stateless struct
/// wrapping a client.
enum AIServiceFactory {
    /// Title suggestions from OpenAI for a finished game (`AppState.suggestTitles(for:)`). The story's full text goes
    /// in one unchained request.
    static func makeCloudTitleService() -> TitleGenerationService {
        switch AppConfig.dataMode {
        case .mock:
            return MockTitleGenerationService()
        case .live:
            return OpenAIResponsesTitleGenerationService(client: OpenAIClient(apiKey: OpenAIAPIKeyProvider.decode()))
        }
    }

    /// The input moderation check (see `AI/Moderation/InputModeration.swift`). Mock mode uses a stand-in
    /// that passes everything except text containing "moderation-test".
    static func makeModerationService() -> InputModerationService {
        switch AppConfig.dataMode {
        case .mock:
            return MockInputModerationService()
        case .live:
            return OpenAIInputModerationService(client: OpenAIClient(apiKey: OpenAIAPIKeyProvider.decode()))
        }
    }

    static func make() -> AIServices {
        switch AppConfig.dataMode {
        case .mock:
            return AIServices(coverArt: MockCoverArtGenerationService(), title: MockTitleGenerationService())
        case .live:
            // Cover art is only generated once `AppState.guardCoverArtCapNotReached(for:)` has confirmed the reader
            // is entitled to it, so no network call happens without a plan.
            let client = OpenAIClient(apiKey: OpenAIAPIKeyProvider.decode())
            return AIServices(coverArt: OpenAICoverArtGenerationService(client: client),
                              title: OpenAIResponsesTitleGenerationService(client: client))
        }
    }
}
