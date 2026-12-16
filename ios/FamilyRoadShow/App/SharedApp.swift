import Foundation

/// The one `AppState`, `NavCoordinator`, `OnboardingState`, `SubscriptionManager` and `AudioModeController` for the whole
/// process, shared by the phone's window and the CarPlay scene.
///
/// Why this exists: the phone UI used to create these as `@StateObject`s inside `FamilyRoadShowApp`, which the CarPlay scene
/// cannot reach. CarPlay can start the app on its own (a cold launch from the car, with no phone window yet), so the
/// stories, the plan state and the voice loop have to live somewhere both scenes can get to, and there must be exactly one
/// of each: a second `AppState` would write the story library to disk behind the first one's back, and a second voice loop
/// would talk over the first.
///
/// All are created on first use, on the main actor. `FamilyRoadShowApp` hands these same instances to SwiftUI
/// (`@StateObject private var appState = SharedApp.appState`), so nothing else about the phone UI changes.
@MainActor
enum SharedApp {
    static let appState: AppState = {
        let state = AppState()
        CoverArtLog.start()   // cover-art trace (AppConfig.logCoverArt); does nothing when the switch is off
        state.subscriptionManager = subscriptionManager
        return state
    }()
    static let nav = NavCoordinator()
    static let onboarding = OnboardingState()
    static let subscriptionManager = SubscriptionManager()
    /// The hands-free voice loop (see `AudioModeController`). `NavCoordinator.presentAudioMode` starts it.
    static let audio = AudioModeController(appState: appState, nav: nav, onboarding: onboarding, subscriptionManager: subscriptionManager)
}
