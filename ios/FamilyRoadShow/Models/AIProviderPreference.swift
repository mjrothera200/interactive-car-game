import Foundation
import UIKit

/// Which live implementation generates story text, title suggestions, and
/// conclusion suggestions. Cover art does NOT follow this choice — see
/// `AIServiceFactory.make()`: both `.openAI` and `.local` use the real
/// `OpenAICoverArtGenerationService`, because there's no on-device
/// image-generation model to run cover art on regardless of which text
/// provider is selected, and because a real cover-art call is already
/// gated behind `SubscriptionManager.canGenerateCoverArt` (checked in
/// `AppState.guardCoverArtCapNotReached(for:)` before either provider's
/// `coverArt` service is ever invoked) — a Local/Microfiction reader with
/// no cover-art-granting plan (e.g. "Cover Art Only") never triggers a
/// network call here, so there's nothing silent about it for someone who
/// hasn't paid for cover art. What actually changes per-story is which of
/// TWO OpenAI APIs that shared service uses to ground the request: a story
/// built with `.local` (its own `Story.aiProviderKind`, recorded at
/// creation — a fact about THAT story, not this live setting) has no
/// OpenAI conversation state to chain from, so its cover art request sends
/// the story's full text via the plain Images API; a story built with
/// `.openAI` chains onto its own Responses API conversation instead,
/// sending no story text at all — see `OpenAICoverArtGenerationService`'s
/// own doc comment and `CoverArtSource`.
///
/// This is also, in effect, this app's free/paid split today: `.local`
/// (the on-device MLX model) is the free-tier story generation workflow,
/// unchanged from before this option existed. `.openAI` (GPT-6.2 Sol via
/// the Responses API, with the richer setup flow in
/// `Screens/StorySetup/OpenAIStorySetupFlow.swift`) is what a paid
/// subscription is meant to unlock. There's no purchase flow gating this
/// yet — both stay switchable here in Settings purely for testing until
/// that's built; see `AIProviderDetailView`'s own note about this.
///
/// Used to also have a third case, `.openAIChatCompletions` (OpenAI's
/// older `/v1/chat/completions` API) — removed once the Responses API
/// (`.openAI`) proved out, since keeping two working OpenAI providers
/// around stopped earning its complexity. See `OpenAIClient`'s own header
/// comment if that implementation is ever needed again.
enum AIProviderKind: String, CaseIterable, Identifiable, Codable, Equatable {
    case openAI
    case local

    var id: String { rawValue }

    var title: String {
        switch self {
        case .openAI: return "Open AI"
        case .local: return "Local"
        }
    }

    var subtitle: String {
        switch self {
        case .openAI:
            return "OpenAI's GPT-6.2 Sol, via a richer setup flow that asks deeper questions about genre, tone, and your hero before writing. Needs a network connection and uses your API quota. This is what a paid subscription is meant to unlock, once that's built."
        case .local:
            return "A small language model that runs entirely on this iPhone for story TEXT — no network call, no API key, no usage cost for that part. (Cover art is the one exception: it always goes through OpenAI's real image service once you're entitled to it, whichever provider is generating the story's text.) Downloads once the first time you use it, and only works on a real iPhone, not in Xcode's Simulator. This is the free-tier experience — story quality and formatting are noticeably rougher than Open AI."
        }
    }
}

/// The one persisted AI-provider choice: read by `AIServiceFactory.make()`
/// every time it builds the active `AIServices` bundle, and by
/// `StoryLibraryView`'s `NewStoryRoute` destination (to decide which setup
/// flow to show — the plain `StorySetupView` for `.local`, or
/// `OpenAIStorySetupFlow` for `.openAI`); written by `AIProviderDetailView`
/// the moment the reader taps a different option. Same shape as
/// `NarrationPreference` — a single small value, not a document, so it
/// goes straight into `UserDefaults` rather than a JSON file of its own.
/// Only consulted when `AppConfig.dataMode == .live`; `.mock` bypasses
/// both of these providers entirely (and always shows the plain setup
/// flow — see `StoryLibraryView`).
enum AIProviderPreference {
    private static let key = "aiProviderKind"

    static var selected: AIProviderKind {
        get {
            guard let raw = UserDefaults.standard.string(forKey: key),
                  let kind = AIProviderKind(rawValue: raw) else { return .openAI }
            return kind
        }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: key) }
    }
}

/// The reader's permission to send what they write to OpenAI. Short Stories, Long Stories, titles and cover art are
/// made by OpenAI's servers (Mini Stories never leave the iPhone), and App Review guideline 5.1.2(i) requires telling
/// people when personal data goes to a third-party AI and getting explicit permission first.
///
/// Asked in two places, one prompt either way: (1) when the reader picks Short or Long Story in
/// `NewStoryTypePickerView`, so they hear about it before they type anything; (2) at the single choke point every
/// OpenAI request goes through, `OpenAIClient.send(_:)`, which covers cover art, titles, continuing an older story, and
/// the case where permission was turned off later in Settings > Privacy & Data. Nothing is sent without a yes. The
/// choice is stored under `storageKey` (Settings binds a switch to the same key with `@AppStorage`).
///
/// The alert is a UIKit `UIAlertController` presented on whatever view controller is on top, because SwiftUI alerts
/// cannot appear over a sheet that is already showing and this can be needed from inside one.
enum CloudAIConsent {
    static let storageKey = "CloudAIConsent.granted.v1"

    /// True once the reader has allowed it. Always true under XCTest so the OpenAI test targets keep working.
    static var isGranted: Bool {
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil { return true }
        return UserDefaults.standard.bool(forKey: storageKey)
    }

    @MainActor private static var pending: Task<Bool, Never>?

    /// Returns true right away when permission was already given; otherwise shows the prompt (once, even if several
    /// requests ask at the same moment) and returns the reader's answer.
    @MainActor static func requestIfNeeded() async -> Bool {
        if isGranted { return true }
        if let pending { return await pending.value }
        let task = Task { @MainActor in await presentPrompt() }
        pending = task
        let result = await task.value
        pending = nil
        return result
    }

    /// Runs `proceed` only if the reader has allowed (or now allows) sending to OpenAI.
    static func ensure(then proceed: @escaping @MainActor () -> Void) {
        Task { @MainActor in
            if await requestIfNeeded() { proceed() }
        }
    }

    @MainActor private static func presentPrompt() async -> Bool {
        guard let presenter = topViewController() else { return false }
        return await withCheckedContinuation { continuation in
            let alert = UIAlertController(
                title: "Send Your Story to OpenAI?",
                message: "Short Stories, Long Stories, titles and cover art are made by OpenAI's AI on its servers. To do that, Family Road Show sends OpenAI what you write for the story, such as your hero, setting and ideas, and the story so far. OpenAI keeps its own record of it. Mini Stories stay on your iPhone and never need this. You can change your mind any time in Settings, under Privacy & Data.",
                preferredStyle: .alert
            )
            alert.addAction(UIAlertAction(title: "Allow", style: .default) { _ in
                UserDefaults.standard.set(true, forKey: storageKey)
                continuation.resume(returning: true)
            })
            alert.addAction(UIAlertAction(title: "Read Privacy Policy", style: .default) { _ in
                UIApplication.shared.open(PrivacyPolicyContent.privacyURL)
                Task { @MainActor in continuation.resume(returning: await presentPrompt()) }
            })
            alert.addAction(UIAlertAction(title: "Not Now", style: .cancel) { _ in
                continuation.resume(returning: false)
            })
            presenter.present(alert, animated: true)
        }
    }

    @MainActor private static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        var controller = scene?.windows.first(where: \.isKeyWindow)?.rootViewController ?? scene?.windows.first?.rootViewController
        while let presented = controller?.presentedViewController { controller = presented }
        return controller
    }
}
