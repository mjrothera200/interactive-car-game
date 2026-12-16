import Foundation

/// Builds the `NarrationEngine` `VoiceController` uses, picked from
/// `NarrationPreference.selected` — the same "protocol + factory keyed off
/// one switch" shape `AIServiceFactory` uses for the AI providers, just
/// switched by a Settings toggle a reader can change anytime instead of a
/// build-time `AppConfig` value.
enum NarrationEngineFactory {
    @MainActor
    static func make() -> NarrationEngine {
        switch NarrationPreference.selected {
        case .apple:
            return AppleNarrationEngine()
        case .soprano:
            return SopranoNarrationEngine()
        case .qwen:
            return QwenNarrationEngine()
        case .kokoroCoreML:
            return KokoroCoreMLNarrationEngine()
        }
    }
}
