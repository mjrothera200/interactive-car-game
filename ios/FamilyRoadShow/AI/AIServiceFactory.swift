import Foundation

/// The three AI services bundled together, since `AppState` always wants
/// all three from the same place. Each is an existential of its own
/// protocol — `AppState` (and everything else in the app) only ever talks
/// to `StoryTextGenerationService`/`CoverArtGenerationService`/
/// `TitleGenerationService`, never to `OpenAI*`/`Mock*` directly.
struct AIServices {
    let text: StoryTextGenerationService
    let coverArt: CoverArtGenerationService
    let title: TitleGenerationService
    let conclusions: ConclusionSuggestionService
}

/// Builds the `AIServices` bundle the rest of the app uses — called fresh
/// every time `AppState.services` is accessed (see there), not just once
/// at launch, specifically so flipping the provider in Settings → AI
/// Provider takes effect on the very next generation call, with no
/// relaunch needed. That's cheap to do: everything below is a stateless
/// struct wrapping a client/config, and the one genuinely expensive part
/// of the MLX path — loading the on-device model — lives in
/// `MLXModelProvider.shared`, a singleton that stays loaded across
/// however many fresh `AIServices` bundles get built around it. Trying a
/// different AI provider — a second implementation of all four protocols —
/// is a matter of adding one more case to `AIProviderKind`
/// (`Models/AIProviderPreference.swift`) and one more branch here; nothing
/// that calls into `AIServices` needs to know or care which provider it
/// got.
enum AIServiceFactory {
    /// Title suggestions from OpenAI, for a story whose text was written
    /// on-device (`.local`) but whose reader has cover art -- see
    /// `AppState.suggestTitles(for:)`. A Local story has no Open AI
    /// response chain, so this service sends the story's full text in one
    /// unchained request.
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

    /// The podcast writer (hidden test feature, `AppConfig.podcastEnabled`). Always OpenAI in live mode, whichever
    /// provider wrote the story; Mock mode returns a short canned episode.
    static func makePodcastService() -> PodcastGenerationService {
        switch AppConfig.dataMode {
        case .mock:
            return MockPodcastGenerationService()
        case .live:
            return OpenAIResponsesPodcastService(client: OpenAIClient(apiKey: OpenAIAPIKeyProvider.decode()))
        }
    }

    static func make() -> AIServices {
        switch AppConfig.dataMode {
        case .mock:
            return AIServices(
                text: MockStoryTextGenerationService(),
                coverArt: MockCoverArtGenerationService(),
                title: MockTitleGenerationService(),
                conclusions: MockConclusionSuggestionService()
            )
        case .live:
            // Shared by both branches below: cover art always goes
            // through the real OpenAI image service in `.live` mode,
            // regardless of which provider is generating this story's
            // TEXT — see `AIProviderKind`'s doc comment for why. The key
            // fact that makes this safe for `.local`, not just `.openAI`:
            // this factory is only ever asked to actually GENERATE art
            // once `AppState.guardCoverArtCapNotReached(for:)` has already
            // confirmed the reader is entitled to cover art at all
            // (`SubscriptionManager.canGenerateCoverArt`) — a Local/
            // Microfiction reader with no cover-art-granting plan never
            // reaches a real network call here.
            let client = OpenAIClient(apiKey: OpenAIAPIKeyProvider.decode())
            switch AIProviderPreference.selected {
            case .openAI:
                return AIServices(
                    text: OpenAIResponsesStoryTextGenerationService(client: client),
                    coverArt: OpenAICoverArtGenerationService(client: client),
                    title: OpenAIResponsesTitleGenerationService(client: client),
                    conclusions: OpenAIResponsesConclusionSuggestionService(client: client)
                )
            case .local:
                // Mode 1 (`.prompt`) is the prompt-driven service on its own. Mode 2
                // (`.template`, "Advanced Templating") wraps it: genres with templates
                // are written from them, everything else goes to the Mode 1 service.
                let promptText: StoryTextGenerationService = MLXStoryTextGenerationService()
                let promptConclusions: ConclusionSuggestionService = MLXConclusionSuggestionService()
                var localText: StoryTextGenerationService = promptText
                var localConclusions: ConclusionSuggestionService = promptConclusions
                if AppConfig.localLLMMode == .template {
                    localText = TemplateStoryTextGenerationService(fallback: promptText)
                    localConclusions = TemplateConclusionSuggestionService(fallback: promptConclusions)
                }
                return AIServices(
                    text: localText,
                    coverArt: OpenAICoverArtGenerationService(client: client),
                    title: MLXTitleGenerationService(),
                    conclusions: localConclusions
                )
            }
        }
    }
}
