import Foundation

/// Tracks which one-time explainer sheets the reader has already dismissed
/// — the Audio Only Mode intro, and the "Begin Your Story" intro — so each
/// one only ever shows once for the lifetime of the app installation, not
/// once per session. Backed by `UserDefaults` rather than in-memory state
/// (unlike everything in `AppState`) specifically so it survives a
/// relaunch; it's the one piece of state in this prototype that needs to.
@MainActor
final class OnboardingState: ObservableObject {
    private enum Key: String {
        case hasSeenAudioModeIntro = "onboarding.hasSeenAudioModeIntro"
        case hasSeenNewStoryIntro = "onboarding.hasSeenNewStoryIntro"
        case hasSeenHardwareRequirementNotice = "onboarding.hasSeenHardwareRequirementNotice"
        case hasSeenProfileIntro = "onboarding.hasSeenProfileIntro"
    }

    private let defaults: UserDefaults

    @Published var hasSeenAudioModeIntro: Bool {
        didSet { defaults.set(hasSeenAudioModeIntro, forKey: Key.hasSeenAudioModeIntro.rawValue) }
    }
    @Published var hasSeenNewStoryIntro: Bool {
        didSet { defaults.set(hasSeenNewStoryIntro, forKey: Key.hasSeenNewStoryIntro.rawValue) }
    }
    /// Whether `HardwareRequirementSheet` has already been shown once at
    /// launch on a device that fails `DeviceCapability
    /// .meetsFreeTierHardwareRequirement` — a one-time heads-up, not a
    /// repeat-every-launch nag; the same sheet still shows every time the
    /// reader taps the locked Microfiction row on `NewStoryTypePickerView`
    /// regardless of this flag, since that occurrence is contextual to an
    /// action they just took, not a startup interruption.
    @Published var hasSeenHardwareRequirementNotice: Bool {
        didSet { defaults.set(hasSeenHardwareRequirementNotice, forKey: Key.hasSeenHardwareRequirementNotice.rawValue) }
    }

    /// Whether the first-launch My Profile sheet (first name and selfie, both optional) has already been shown. Shown
    /// once per install, including to readers who update from an older version; the same screen stays in Settings.
    @Published var hasSeenProfileIntro: Bool {
        didSet { defaults.set(hasSeenProfileIntro, forKey: Key.hasSeenProfileIntro.rawValue) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.hasSeenAudioModeIntro = defaults.bool(forKey: Key.hasSeenAudioModeIntro.rawValue)
        self.hasSeenNewStoryIntro = defaults.bool(forKey: Key.hasSeenNewStoryIntro.rawValue)
        self.hasSeenHardwareRequirementNotice = defaults.bool(forKey: Key.hasSeenHardwareRequirementNotice.rawValue)
        self.hasSeenProfileIntro = defaults.bool(forKey: Key.hasSeenProfileIntro.rawValue)
    }
}
