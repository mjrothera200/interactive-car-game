import SwiftUI
import UIKit
import MessageUI

/// Identifies which Settings row was tapped, so a single
/// `.navigationDestination(for:)` on `SettingsView`'s NavigationStack can
/// route to the right detail screen. Plain no-payload enum cases get
/// Hashable conformance synthesized automatically.
enum SettingsRowKind: Hashable {
    case account, narrationVoice, aiProvider, notifications, privacyData, helpSupport, advanced, about, upgradePlans
    case iCloudSync, recentlyDeleted
    case voiceLab
    case myProfile
    case surpriseMe
    case myTrips
}

// MARK: - Shared detail chrome

/// Common scaffolding for every Settings detail screen: cream background,
/// large title, consistent horizontal padding.
struct SettingsDetailScaffold<Content: View>: View {
    var title: String
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                content
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 32)
        }
        .background(WPColor.cream.ignoresSafeArea())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct DetailCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) { content }
            .background(WPColor.paper, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(WPColor.line, lineWidth: 1.5))
    }
}

struct DetailRow: View {
    var title: String
    var value: String? = nil
    var valueColor: Color = WPColor.inkFaint
    var showDivider: Bool = true

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(title)
                    .font(.wpSans(14.5, weight: .semibold))
                    .foregroundStyle(WPColor.ink)
                Spacer()
                if let value {
                    Text(value)
                        .font(.wpSans(13))
                        .foregroundStyle(valueColor)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 13)

            if showDivider {
                Divider().overlay(WPColor.line)
            }
        }
    }
}

// MARK: - Account

struct AccountDetailView: View {
    @State private var showSignOutAlert = false

    var body: some View {
        SettingsDetailScaffold(title: "Account") {
            DetailCard {
                DetailRow(title: "Email", value: "you@example.com")
                DetailRow(title: "Plan", value: "Free")
                DetailRow(title: "Member Since", value: "2026", showDivider: false)
            }

            SecondaryPillButton(title: "Sign Out", systemImage: "arrow.right.square") {
                showSignOutAlert = true
            }

            Text("Deleting your account permanently removes every story you've created, including shared stories where you're the only remaining author.")
                .font(.wpSans(11.5))
                .foregroundStyle(WPColor.inkFaint)

            Button(role: .destructive) {} label: {
                Text("Delete Account")
                    .font(.wpSans(13.5, weight: .bold))
                    .foregroundStyle(WPColor.error)
            }
        }
        .alert("Sign Out", isPresented: $showSignOutAlert) {
            Button("Cancel", role: .cancel) {}
            Button("Sign Out", role: .destructive) {}
        } message: {
            Text("Account sign-in isn't wired up in this prototype — this is a placeholder for where sign-out will live.")
        }
    }
}

// MARK: - Narration Voice

struct NarrationVoiceDetailView: View {
    /// Which TTS engine narrates stories. Initialized from the persisted choice so this screen reflects
    /// whatever was picked last time, and written straight back to
    /// `NarrationPreference` the moment a different option is tapped (the
    /// next time Audio Mode starts, `VoiceController` picks it up via
    /// `NarrationEngineFactory`).
    @State private var engine: NarrationEngineKind = NarrationPreference.selected
    /// Which Qwen preset speaker is active — only shown/used when
    /// `engine == .qwen`. Same persisted-choice pattern as `engine`
    /// above, backed by `QwenVoicePreference` instead of
    /// `NarrationPreference`.
    @State private var qwenVoice: QwenNarrationEngine.QwenVoice = QwenVoicePreference.selected
    /// Which American Kokoro-CoreML voice is active — only shown/used
    /// when `engine == .kokoroCoreML`. Same persisted-choice pattern as
    /// `qwenVoice` above, backed by `KokoroCoreMLVoicePreference`.
    @State private var kokoroCoreMLVoice: KokoroCoreMLNarrationEngine.Voice = KokoroCoreMLVoicePreference.selected
    /// Speaking speed for the on-device AI voice, backed by
    /// `KokoroCoreMLSpeedPreference` (persisted on every change).
    @State private var kokoroCoreMLSpeed: Float = KokoroCoreMLSpeedPreference.selected
    /// How quoted speech is read: its voice ("automatic", "same", or a voice's raw value) and its pace relative to
    /// the narration, backed by `KokoroDialoguePreference`.
    @State private var dialogueVoiceChoice: String = KokoroDialoguePreference.voiceChoice
    @State private var dialogueSpeedFactor: Float = KokoroDialoguePreference.speedFactor
    @Environment(\.openURL) private var openURL

    /// Where an iPhone user picks (and downloads) the voice Standard Apple
    /// narrates with. Matches the current iOS Settings layout:
    /// Accessibility > Read & Speak > Voices > [language].
    private static let appleVoiceSteps = [
        "Open the Settings app on your iPhone.",
        "Tap Accessibility.",
        "Tap Read & Speak.",
        "Tap Voices.",
        "Tap your language (for example, English). There you can choose a voice and tap the download button next to it.",
        "For the best sound, download one of the Premium voices (or Enhanced, if Premium isn't listed for your language) — they sound far more natural than the default."
    ]

    var body: some View {
        SettingsDetailScaffold(title: "Narration Voice") {
            Text("Choose how your stories are narrated in Audio Only Mode.")
                .font(.wpSans(12.5))
                .foregroundStyle(WPColor.inkSoft)

            DetailCard {
                // `.selectableCases` rather than `.allCases` -- Qwen is
                // retired (see `NarrationEngineKind`'s own doc comment)
                // and no longer offered here, even though the case/
                // engine/voice-picker code below all still exist.
                ForEach(Array(NarrationEngineKind.selectableCases.enumerated()), id: \.element.id) { index, kind in
                    Button {
                        engine = kind
                        NarrationPreference.selected = kind
                    } label: {
                        HStack(spacing: 13) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(kind.title)
                                    .font(.wpSans(14.5, weight: .semibold))
                                    .foregroundStyle(WPColor.ink)
                                Text(kind.subtitle)
                                    .font(.wpSans(11.5))
                                    .foregroundStyle(WPColor.inkFaint)
                            }
                            Spacer()
                            if engine == kind {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(WPColor.amberDeep)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 13)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if index < NarrationEngineKind.selectableCases.count - 1 {
                        Divider().overlay(WPColor.line)
                    }
                }
            }

            if engine == .apple {
                // Standard Apple narrates with the voice built into iOS --
                // there's nothing to pick inside this app, so point at
                // where that voice IS chosen. iOS gives apps no supported
                // deep link to Settings > Accessibility > Read & Speak > Voices
                // (the `App-prefs:` URLs that reach it are private API and
                // risk App Review rejection), so the button opens this
                // app's own page in Settings, one back-tap from the root.
                Text("Standard Apple uses the voice built into your iPhone. To pick a different one:")
                    .font(.wpSans(12.5))
                    .foregroundStyle(WPColor.inkSoft)
                    .padding(.top, 4)

                DetailCard {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(Array(Self.appleVoiceSteps.enumerated()), id: \.offset) { index, step in
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Text("\(index + 1).")
                                    .font(.wpSans(13.5, weight: .semibold))
                                    .foregroundStyle(WPColor.amberDeep)
                                    .frame(width: 20, alignment: .trailing)
                                Text(step)
                                    .font(.wpSans(13.5))
                                    .foregroundStyle(WPColor.ink)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 13)
                }

                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                } label: {
                    Label("Open Settings", systemImage: "gearshape")
                        .font(.wpSans(14, weight: .semibold))
                        .foregroundStyle(WPColor.amberDeep)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 11)
                        .background(WPColor.amberTint, in: Capsule())
                }
                .buttonStyle(.plain)

                Text("This opens FamilyRoadShow's page in Settings. Tap “Settings” at the top-left to reach the main list, then continue from step 2.")
                    .font(.wpSans(11.5))
                    .foregroundStyle(WPColor.inkFaint)
            } else if engine == .soprano {
                Text("Soprano runs entirely on-device — bundled with the app, so there's nothing to download and no network needed. Only works on a real iPhone, not in Xcode's Simulator. It's a single-voice model, so there's nothing to choose between.")
                    .font(.wpSans(11.5))
                    .foregroundStyle(WPColor.inkFaint)
                    .padding(.top, 4)
            } else if engine == .qwen {
                // Retired (see `NarrationEngineKind`'s own doc comment)
                // and no longer reachable through the picker above, but
                // genuinely IS a named-speaker model with multiple
                // presets (`QwenNarrationEngine.QwenVoice`), unlike
                // Soprano above, so this gets its own real picker rather
                // than Soprano's "nothing to choose between" text --
                // kept working, not deleted, in case Qwen is ever
                // un-retired. Backed by `QwenVoicePreference`, read
                // fresh by `QwenNarrationEngine.activeVoice` on every
                // render — a tap here takes effect on the very next
                // narration, no Audio Mode restart needed.
                Text("Qwen runs entirely on-device — bundled with the app, so there's nothing to download and no network needed. Only works on a real iPhone, not in Xcode's Simulator.")
                    .font(.wpSans(11.5))
                    .foregroundStyle(WPColor.inkFaint)
                    .padding(.top, 4)

                Text("Choose the voice.")
                    .font(.wpSans(12.5))
                    .foregroundStyle(WPColor.inkSoft)
                    .padding(.top, 4)

                DetailCard {
                    ForEach(Array(QwenNarrationEngine.QwenVoice.allCases.enumerated()), id: \.element.id) { index, voice in
                        Button {
                            qwenVoice = voice
                            QwenVoicePreference.selected = voice
                        } label: {
                            HStack(spacing: 13) {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(voice.displayName)
                                        .font(.wpSans(14.5, weight: .semibold))
                                        .foregroundStyle(WPColor.ink)
                                    Text(voice.subtitle)
                                        .font(.wpSans(11.5))
                                        .foregroundStyle(WPColor.inkFaint)
                                }
                                Spacer()
                                if qwenVoice == voice {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(WPColor.amberDeep)
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 13)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if index < QwenNarrationEngine.QwenVoice.allCases.count - 1 {
                            Divider().overlay(WPColor.line)
                        }
                    }
                }
            } else if engine == .kokoroCoreML {
                // Picker for the on-device AI voice: the 20 American
                // voices bundled in `voices.safetensors` (see
                // `KokoroCoreMLNarrationEngine.Voice`), default Heart,
                // backed by `KokoroCoreMLVoicePreference`, plus a speed
                // slider backed by `KokoroCoreMLSpeedPreference`. Both
                // are read when narration starts and are part of the
                // narration cache key, so a change applies to the next
                // narration and already-narrated text re-renders instead
                // of replaying the old voice/speed.
                Text("Runs entirely on your iPhone — nothing to download, no internet needed. Needs a real iPhone; in Xcode's Simulator use Standard Apple.")
                    .font(.wpSans(11.5))
                    .foregroundStyle(WPColor.inkFaint)
                    .padding(.top, 4)

                Text("Choose the voice.")
                    .font(.wpSans(12.5))
                    .foregroundStyle(WPColor.inkSoft)
                    .padding(.top, 4)

                DetailCard {
                    ForEach(Array(KokoroCoreMLNarrationEngine.Voice.allCases.enumerated()), id: \.element.id) { index, voice in
                        Button {
                            kokoroCoreMLVoice = voice
                            KokoroCoreMLVoicePreference.selected = voice
                        } label: {
                            HStack(spacing: 13) {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(voice.displayName)
                                        .font(.wpSans(14.5, weight: .semibold))
                                        .foregroundStyle(WPColor.ink)
                                    Text(voice.subtitle)
                                        .font(.wpSans(11.5))
                                        .foregroundStyle(WPColor.inkFaint)
                                }
                                Spacer()
                                if kokoroCoreMLVoice == voice {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(WPColor.amberDeep)
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 13)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        if index < KokoroCoreMLNarrationEngine.Voice.allCases.count - 1 {
                            Divider().overlay(WPColor.line)
                        }
                    }
                }

                Text("Speaking speed")
                    .font(.wpSans(12.5))
                    .foregroundStyle(WPColor.inkSoft)
                    .padding(.top, 8)

                DetailCard {
                    VStack(spacing: 10) {
                        HStack {
                            Text(String(format: "%.2f×", kokoroCoreMLSpeed))
                                .font(.wpSans(14.5, weight: .semibold))
                                .foregroundStyle(WPColor.ink)
                                .monospacedDigit()
                            Spacer()
                            if kokoroCoreMLSpeed != KokoroCoreMLSpeedPreference.defaultSpeed {
                                Button("Reset to 1.00×") {
                                    kokoroCoreMLSpeed = KokoroCoreMLSpeedPreference.defaultSpeed
                                }
                                .font(.wpSans(12.5, weight: .semibold))
                                .foregroundStyle(WPColor.amberDeep)
                            }
                        }
                        Slider(
                            value: $kokoroCoreMLSpeed,
                            in: KokoroCoreMLSpeedPreference.range,
                            step: KokoroCoreMLSpeedPreference.step
                        )
                        .tint(WPColor.amberDeep)
                        HStack {
                            Text("Slower")
                            Spacer()
                            Text("Faster")
                        }
                        .font(.wpSans(11.5))
                        .foregroundStyle(WPColor.inkFaint)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 13)
                }
                .onChange(of: kokoroCoreMLSpeed) { _, newValue in
                    KokoroCoreMLSpeedPreference.selected = newValue
                }

                Text("1.00× is the model's natural pace. Takes effect the next time narration is generated.")
                    .font(.wpSans(11.5))
                    .foregroundStyle(WPColor.inkFaint)

                Text("Dialogue")
                    .font(.wpSans(12.5))
                    .foregroundStyle(WPColor.inkSoft)
                    .padding(.top, 8)

                DetailCard {
                    VStack(spacing: 12) {
                        HStack {
                            Text("Voice for quoted speech")
                                .font(.wpSans(14.5, weight: .semibold))
                                .foregroundStyle(WPColor.ink)
                            Spacer()
                            Picker("Voice for quoted speech", selection: $dialogueVoiceChoice) {
                                Text("Automatic").tag(KokoroDialoguePreference.automaticChoice)
                                Text("Same as narrator").tag(KokoroDialoguePreference.sameChoice)
                                ForEach(KokoroCoreMLNarrationEngine.Voice.allCases) { voice in
                                    Text("\(voice.displayName) (\(voice.subtitle))").tag(voice.rawValue)
                                }
                            }
                            .pickerStyle(.menu)
                            .tint(WPColor.amberDeep)
                        }
                        Divider().overlay(WPColor.line)
                        HStack {
                            Text(String(format: "Dialogue pace %.2f×", dialogueSpeedFactor))
                                .font(.wpSans(14.5, weight: .semibold))
                                .foregroundStyle(WPColor.ink)
                                .monospacedDigit()
                            Spacer()
                            if dialogueSpeedFactor != KokoroDialoguePreference.defaultSpeedFactor {
                                Button("Reset to 0.95×") {
                                    dialogueSpeedFactor = KokoroDialoguePreference.defaultSpeedFactor
                                }
                                .font(.wpSans(12.5, weight: .semibold))
                                .foregroundStyle(WPColor.amberDeep)
                            }
                        }
                        Slider(
                            value: $dialogueSpeedFactor,
                            in: KokoroDialoguePreference.speedRange,
                            step: KokoroDialoguePreference.speedStep
                        )
                        .tint(WPColor.amberDeep)
                        HStack {
                            Text("Slower")
                            Spacer()
                            Text("Faster")
                        }
                        .font(.wpSans(11.5))
                        .foregroundStyle(WPColor.inkFaint)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 13)
                }
                .onChange(of: dialogueVoiceChoice) { _, newValue in
                    KokoroDialoguePreference.voiceChoice = newValue
                }
                .onChange(of: dialogueSpeedFactor) { _, newValue in
                    KokoroDialoguePreference.speedFactor = newValue
                }

                Text("Words in quotation marks are read with a short pause before and after, in this voice, at this pace compared with the narration. Automatic picks a different voice of the same kind as the narrator; choose a voice of the other kind for a bigger contrast. Takes effect the next time narration is generated.")
                    .font(.wpSans(11.5))
                    .foregroundStyle(WPColor.inkFaint)
            }
        }
    }
}

// MARK: - AI Provider

/// Lets the reader switch which implementation generates story text, title
/// suggestions, and conclusion suggestions — added specifically to make it
/// easy to test Open AI against Local without editing code, standing in for
/// the free/paid split until a real purchase flow exists (see
/// `AIProviderKind`'s own doc comment). Same structure as
/// `NarrationVoiceDetailView` just above: a `DetailCard` of tappable rows,
/// backed by a `UserDefaults`-persisted preference
/// (`AIProviderPreference`) that `AIServiceFactory.make()` reads fresh on
/// every generation call — so a switch made here takes effect on the very
/// next "Continue the Story" or similar, no relaunch needed. It also
/// decides which "Begin Your Story" setup flow a NEW story gets — see
/// `StoryLibraryView`'s `NewStoryRoute` destination.
struct AIProviderDetailView: View {
    /// Initialized from the persisted choice so this screen reflects
    /// whatever was picked last time, and written straight back to
    /// `AIProviderPreference` the moment a different option is tapped.
    @State private var provider: AIProviderKind = AIProviderPreference.selected

    var body: some View {
        SettingsDetailScaffold(title: "AI Provider") {
            Text("Choose what generates your story's text, title suggestions, and conclusion ideas — and, for a brand-new story, which setup questions you're asked. This stands in for the free/paid split this app will eventually charge for.")
                .font(.wpSans(12.5))
                .foregroundStyle(WPColor.inkSoft)

            DetailCard {
                ForEach(Array(AIProviderKind.allCases.enumerated()), id: \.element.id) { index, kind in
                    Button {
                        provider = kind
                        AIProviderPreference.selected = kind
                    } label: {
                        HStack(spacing: 13) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(kind.title)
                                    .font(.wpSans(14.5, weight: .semibold))
                                    .foregroundStyle(WPColor.ink)
                                Text(kind.subtitle)
                                    .font(.wpSans(11.5))
                                    .foregroundStyle(WPColor.inkFaint)
                            }
                            Spacer()
                            if provider == kind {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(WPColor.amberDeep)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 13)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if index < AIProviderKind.allCases.count - 1 {
                        Divider().overlay(WPColor.line)
                    }
                }
            }

            if provider == .local {
                // Fixed alongside this rename: this used to (wrongly) claim
                // cover art still goes through OpenAI under this option —
                // it doesn't (see `AIServiceFactory.make()`'s `.local`
                // branch, which deliberately uses the same placeholder art
                // Mock mode uses, specifically so this option keeps its "no
                // network calls at all" promise).
                Text("The on-device model downloads once the first time you use it, and only works on a real iPhone — not in Xcode's Simulator. Nothing about your story is sent anywhere while this option is selected — cover art uses placeholder illustrations instead of a generated image.")
                    .font(.wpSans(11.5))
                    .foregroundStyle(WPColor.inkFaint)
                    .padding(.top, 4)
            }
        }
    }
}

// MARK: - Notifications

struct NotificationsDetailView: View {
    @State private var newChapterReminders = true
    @State private var friendJoinedStory = true
    @State private var weeklyDigest = false

    var body: some View {
        SettingsDetailScaffold(title: "Notifications") {
            DetailCard {
                toggleRow(title: "New Chapter Reminders", subtitle: "When it's your turn to continue a story", isOn: $newChapterReminders)
                Divider().overlay(WPColor.line)
                toggleRow(title: "Friend Joined a Story", subtitle: "When someone accepts your invite", isOn: $friendJoinedStory)
                Divider().overlay(WPColor.line)
                toggleRow(title: "Weekly Story Digest", subtitle: "A recap of everything you've written", isOn: $weeklyDigest, showDivider: false)
            }
        }
    }

    @ViewBuilder
    private func toggleRow(title: String, subtitle: String, isOn: Binding<Bool>, showDivider: Bool = true) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.wpSans(14, weight: .semibold))
                    .foregroundStyle(WPColor.ink)
                Text(subtitle)
                    .font(.wpSans(11.5))
                    .foregroundStyle(WPColor.inkFaint)
            }
        }
        .tint(WPColor.amberDeep)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

// MARK: - Privacy & Data

struct PrivacyDataDetailView: View {
    /// Same key `CloudAIConsent` reads; off by default, set by the first-use prompt.
    @AppStorage(CloudAIConsent.storageKey) private var allowOpenAI = false

    var body: some View {
        // The whole privacy policy is shown here, with "Contact us" at the
        // very bottom. There is no "Delete All My Data" button: the app has
        // no account and no Three Coves server copy. Deleting the app removes the stories from the iPhone; the
        // reader's own iCloud copy (iCloud Sync) is removed in Settings > iCloud Sync (the policy says so).
        SettingsDetailScaffold(title: "Privacy & Data") {
            DetailCard {
                VStack(alignment: .leading, spacing: 8) {
                    Toggle(isOn: $allowOpenAI) {
                        Text("Share with OpenAI")
                            .font(.wpSans(14.5, weight: .semibold))
                            .foregroundStyle(WPColor.ink)
                    }
                    .tint(WPColor.amberDeep)
                    Text("Short Stories, Long Stories, titles and cover art are made by OpenAI's AI. When this is on, Family Road Show sends OpenAI what you write for them. When it is off, the app asks before sending anything. Mini Stories never leave your iPhone.")
                        .font(.wpSans(12))
                        .foregroundStyle(WPColor.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(16)
            }
            PrivacyPolicyBody()
        }
    }
}

// MARK: - Advanced

/// Settings > Advanced. Housekeeping controls most readers never need. Today it holds only "Reset Audio"
/// (moved here from the Audio Mode Now Playing screen); more can be added below.
struct AdvancedDetailView: View {
    @EnvironmentObject private var appState: AppState
    @AppStorage("pronunciationScanEnabled") private var scanEnabled = false
    @State private var isScanning = false
    @State private var scanProgress = ""
    @State private var scanSummary: String?
    @State private var scanFileURL: URL?
    @State private var confirmingReset = false
    @State private var didReset = false
    @State private var diagnosticsURL: URL?
    @State private var diagnosticsSize = 0
    @State private var didClearDiagnostics = false

    var body: some View {
        SettingsDetailScaffold(title: "Advanced") {
            DetailCard {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Reset Audio")
                        .font(.wpSans(14.5, weight: .semibold))
                        .foregroundStyle(WPColor.ink)
                    Text("Deletes the narration audio saved on this iPhone, including the saved voice prompts. Your stories are not touched. The audio is made again the next time you listen, so the first play afterwards may take a little longer. Use this if a part sounds wrong, or after changing the narration voice.")
                        .font(.wpSans(12.5))
                        .foregroundStyle(WPColor.inkSoft)
                    Button {
                        confirmingReset = true
                    } label: {
                        Label("Reset Audio", systemImage: "arrow.counterclockwise")
                            .font(.wpSans(14, weight: .semibold))
                            .foregroundStyle(WPColor.amberDeep)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 11)
                            .background(WPColor.amberTint, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    if didReset {
                        Text("Saved narration audio deleted.")
                            .font(.wpSans(12))
                            .foregroundStyle(WPColor.inkFaint)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
            }
            if AppConfig.showPronunciationScan {
                pronunciationScanCard
            }
            if AppConfig.logAudioDiagnostics {
                DetailCard {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Audio Diagnostics")
                            .font(.wpSans(14.5, weight: .semibold))
                            .foregroundStyle(WPColor.ink)
                        Text("A log of what the microphone, speech recognition and headphones (such as AirPods) are doing in Audio Mode, to track down a voice-input problem. Clear it, try Audio Mode with your headphones until the problem happens, then come back and share the log. It holds device and audio-route details and the first words heard, never your stories.")
                            .font(.wpSans(12.5))
                            .foregroundStyle(WPColor.inkSoft)
                        Text(diagnosticsSize > 0 ? "Log size: \(ByteCountFormatter.string(fromByteCount: Int64(diagnosticsSize), countStyle: .file))" : "The log is empty.")
                            .font(.wpSans(12))
                            .foregroundStyle(WPColor.inkFaint)
                        HStack(spacing: 10) {
                            if let diagnosticsURL {
                                ShareLink(item: diagnosticsURL) {
                                    Label("Share Log", systemImage: "square.and.arrow.up")
                                        .font(.wpSans(14, weight: .semibold))
                                        .foregroundStyle(WPColor.amberDeep)
                                        .padding(.horizontal, 18)
                                        .padding(.vertical, 11)
                                        .background(WPColor.amberTint, in: Capsule())
                                }
                            }
                            Button {
                                refreshDiagnostics()
                            } label: {
                                Label("Refresh", systemImage: "arrow.clockwise")
                                    .font(.wpSans(14, weight: .semibold))
                                    .foregroundStyle(WPColor.amberDeep)
                                    .padding(.horizontal, 18)
                                    .padding(.vertical, 11)
                                    .background(WPColor.amberTint, in: Capsule())
                            }
                            .buttonStyle(.plain)
                            Button {
                                AudioDiagnosticsLog.clear()
                                didClearDiagnostics = true
                                refreshDiagnostics()
                            } label: {
                                Label("Clear", systemImage: "trash")
                                    .font(.wpSans(14, weight: .semibold))
                                    .foregroundStyle(WPColor.amberDeep)
                                    .padding(.horizontal, 18)
                                    .padding(.vertical, 11)
                                    .background(WPColor.amberTint, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                        if didClearDiagnostics {
                            Text("Log cleared.")
                                .font(.wpSans(12))
                                .foregroundStyle(WPColor.inkFaint)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                }
                .onAppear { refreshDiagnostics() }
            }
        }
        .alert("Reset Audio?", isPresented: $confirmingReset) {
            Button("Reset Audio", role: .destructive) {
                NarrationCache.clearAll()
                StandardVoiceLibrary.clearAll()
                didReset = true
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Saved narration audio will be deleted and made again the next time you listen.")
        }
    }

    /// Test builds only (`AppConfig.showPronunciationScan`): finds the words the narration voice has to guess.
    private var pronunciationScanCard: some View {
        DetailCard {
            VStack(alignment: .leading, spacing: 10) {
                Toggle(isOn: $scanEnabled) {
                    Text("Pronunciation Scan")
                        .font(.wpSans(14.5, weight: .semibold))
                        .foregroundStyle(WPColor.ink)
                }
                .tint(WPColor.amberDeep)
                Text("Reads every story in your library through the narration voice's word lookup and lists each word it does not find in the dictionary: words it has to guess from the spelling, and words it builds from known pieces. Each row has the word, how it was handled, the story, the part and the sentence. Nothing is spoken or changed.")
                    .font(.wpSans(12.5))
                    .foregroundStyle(WPColor.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                if scanEnabled {
                    HStack(spacing: 10) {
                        Button {
                            runPronunciationScan()
                        } label: {
                            Label(isScanning ? "Scanning\u{2026}" : "Scan Library", systemImage: "text.magnifyingglass")
                                .font(.wpSans(14, weight: .semibold))
                                .foregroundStyle(WPColor.amberDeep)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 11)
                                .background(WPColor.amberTint, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .disabled(isScanning)
                        if let scanFileURL, !isScanning {
                            ShareLink(item: scanFileURL) {
                                Label("Share CSV", systemImage: "square.and.arrow.up")
                                    .font(.wpSans(14, weight: .semibold))
                                    .foregroundStyle(WPColor.amberDeep)
                                    .padding(.horizontal, 18)
                                    .padding(.vertical, 11)
                                    .background(WPColor.amberTint, in: Capsule())
                            }
                        }
                    }
                    if isScanning {
                        Text(scanProgress)
                            .font(.wpSans(12))
                            .foregroundStyle(WPColor.inkFaint)
                    } else if let scanSummary {
                        Text(scanSummary)
                            .font(.wpSans(12))
                            .foregroundStyle(WPColor.inkFaint)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
        }
    }

    /// Scans the library off the main thread, then writes the CSV and offers it for sharing.
    private func runPronunciationScan() {
        guard !isScanning else { return }
        isScanning = true
        scanSummary = nil
        scanFileURL = nil
        scanProgress = "Starting\u{2026}"
        let sources = PronunciationScan.sources(from: appState.soloStories + appState.togetherStories)
        Task {
            let result = await Task.detached(priority: .utility) {
                PronunciationScan.run(sources) { done, total in
                    Task { @MainActor in scanProgress = "Story \(done) of \(total)\u{2026}" }
                }
            }.value
            scanFileURL = PronunciationScan.writeCSV(result.findings)
            scanSummary = result.summary + (scanFileURL == nil ? " The file could not be written." : "")
            isScanning = false
        }
    }

    /// Makes a fresh shareable copy of the audio diagnostics log and updates the size shown.
    private func refreshDiagnostics() {
        diagnosticsSize = AudioDiagnosticsLog.fileSize()
        diagnosticsURL = AudioDiagnosticsLog.exportCopy()
    }
}

// MARK: - Help & Support

struct HelpSupportDetailView: View {
    @State private var openQuestion: String?

    @ViewBuilder
    private func helpFAQRow(_ item: HelpFAQItem) -> some View {
        let isOpen = openQuestion == item.question
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    openQuestion = isOpen ? nil : item.question
                }
            } label: {
                HStack(alignment: .top, spacing: 10) {
                    Text(item.question)
                        .font(.wpSans(14, weight: .semibold))
                        .foregroundStyle(WPColor.ink)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 8)
                    Image(systemName: isOpen ? "chevron.up" : "chevron.down")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(WPColor.inkFaint)
                        .padding(.top, 3)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isOpen {
                ForEach(Array(item.blocks.enumerated()), id: \.offset) { _, block in
                    switch block {
                    case .paragraph(let text):
                        Text(text)
                            .font(.wpSans(12))
                            .foregroundStyle(WPColor.inkSoft)
                    case .bullets(let items):
                        VStack(alignment: .leading, spacing: 5) {
                            ForEach(Array(items.enumerated()), id: \.offset) { _, text in
                                HStack(alignment: .firstTextBaseline, spacing: 7) {
                                    Text("\u{2022}")
                                    Text(text)
                                }
                                .font(.wpSans(12))
                                .foregroundStyle(WPColor.inkSoft)
                            }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
    }

    var body: some View {
        SettingsDetailScaffold(title: "Help & Support") {
            ForEach(HelpFAQContent.categories) { category in
                VStack(alignment: .leading, spacing: 8) {
                    Text(category.title)
                        .font(.wpSerif(17, weight: .semibold))
                        .foregroundStyle(WPColor.ink)
                    DetailCard {
                        ForEach(Array(category.items.enumerated()), id: \.element.id) { index, item in
                            helpFAQRow(item)
                            if index < category.items.count - 1 {
                                Divider().overlay(WPColor.line)
                            }
                        }
                    }
                }
            }

            Link(destination: PrivacyPolicyContent.contactURL) {
                Label("Contact Support", systemImage: "envelope")
                    .font(.wpSans(14, weight: .semibold))
                    .foregroundStyle(WPColor.amberDeep)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 11)
                    .background(WPColor.amberTint, in: Capsule())
            }
            .buttonStyle(.plain)

            AuditLogSupportSection()
        }
    }
}

// MARK: - About

struct AboutFamilyRoadShowView: View {
    /// Computed at view-render time rather than stored, so it's always
    /// correct without needing a yearly code change.
    private var copyrightYear: String {
        String(Calendar.current.component(.year, from: Date()))
    }

    var body: some View {
        SettingsDetailScaffold(title: "About") {
            VStack(spacing: 10) {
                Image(systemName: "steeringwheel")
                    .font(.system(size: 40))
                    .foregroundStyle(WPColor.amberDeep)
                Text("Family Road Show")
                    .font(.wpSerif(22, weight: .semibold))
                    .foregroundStyle(WPColor.ink)
                // Pulled from CFBundleShortVersionString (MARKETING_VERSION
                // in project.yml) via AppEnvironmentInfo, the same helper
                // Story provenance metadata already uses — never hand-
                // typed, so this can't drift from the actual build.
                Text("Version \(AppEnvironmentInfo.appVersion) (Build \(AppEnvironmentInfo.buildNumber))")
                    .font(.wpSans(12.5))
                    .foregroundStyle(WPColor.inkFaint)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 12)

            // Same words as the hero on the website (website/wanderstory/
            // index.html) so the marketing message is in sync. If the site's
            // hero changes, change this too.
            VStack(spacing: 8) {
                Text("THE FAMILY GAME SHOW FOR THE ROAD")
                    .font(.wpSans(10.5, weight: .bold))
                    .tracking(1.2)
                    .foregroundStyle(WPColor.amberDeep)
                Text("Come on down!")
                    .font(.wpSerif(24, weight: .semibold))
                    .foregroundStyle(WPColor.ink)
                Text("Family Road Show turns the drive into a game show. A host runs each game out loud, so everyone in the car can play, even the driver. Play on your iPhone or in CarPlay; the free games need no signal.")
                    .font(.wpSans(13))
                    .foregroundStyle(WPColor.inkSoft)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)

            DetailCard {
                Link(destination: PrivacyPolicyContent.websiteURL) {
                    DetailRow(title: "Website", value: "wanderstory.three-coves.com")
                }
                .buttonStyle(.plain)
                Divider().overlay(WPColor.line)
                // Opens "Write a Review" in the App Store once the app is listed (`AppStoreLink`); the website until then.
                Link(destination: AppStoreLink.writeReviewURL) {
                    DetailRow(title: "Rate Family Road Show", value: nil)
                }
                .buttonStyle(.plain)
                Divider().overlay(WPColor.line)
                Link(destination: PrivacyPolicyContent.termsURL) {
                    DetailRow(title: "Terms of Service", value: nil)
                }
                .buttonStyle(.plain)
                Divider().overlay(WPColor.line)
                Link(destination: PrivacyPolicyContent.privacyURL) {
                    DetailRow(title: "Privacy Policy", value: nil)
                }
                .buttonStyle(.plain)
                Divider().overlay(WPColor.line)
                NavigationLink {
                    LicensesView()
                } label: {
                    DetailRow(title: "Licenses", value: nil, showDivider: false)
                }
                .buttonStyle(.plain)
            }

            VStack(spacing: 3) {
                Text("Developed by Three Coves Consulting LLC")
                    .font(.wpSans(11.5, weight: .semibold))
                    .foregroundStyle(WPColor.inkSoft)
                Text("© \(copyrightYear) Three Coves Consulting LLC. All rights reserved.")
                    .font(.wpSans(10.5))
                    .foregroundStyle(WPColor.inkFaint)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.top, 6)
        }
    }
}


// MARK: - Privacy Policy (in-app copy)

/// The in-app copy of the privacy policy on the website
/// (website/wanderstory/privacy.html). Keep the two in step: change the
/// website first, then mirror the wording here. No postal address
/// anywhere — email is the only contact.
enum PrivacyPolicyContent {
    static let contactEmail = "support@three-coves.com"
    static let contactURL = URL(string: "mailto:support@three-coves.com")!
    /// The website and its legal pages. Switch http to https here once the
    /// site's HTTPS (CloudFront) is live.
    static let websiteURL = URL(string: "https://wanderstory.three-coves.com/")!
    /// Terms of Service (Apple's standard EULA plus our additional terms).
    static let termsURL = URL(string: "https://wanderstory.three-coves.com/terms.html")!
    static let privacyURL = URL(string: "https://wanderstory.three-coves.com/privacy.html")!
    static let effectiveDate = "November 1, 2026"

    struct Section: Identifiable {
        let title: String
        let paragraphs: [String]
        /// Bulleted lines shown after the paragraphs.
        var bullets: [String] = []
        /// Short paragraph(s) shown after the bullets.
        var closing: [String] = []
        var id: String { title }
    }

    static let sections: [Section] = [
        Section(title: "The short version", paragraphs: [], bullets: [
            "There is no account. Your saved stories live on your iPhone, and we keep no copies. With iCloud Sync on, they are also kept in your own iCloud account, which we cannot see (see \"iCloud Sync\").",
            "Free Mini Stories are written and narrated on your iPhone. Nothing is sent anywhere.",
            "When you ask for a Short Story or Long Story, cover art, or a title, the story details needed for that job are sent to OpenAI, which keeps its own record (see \"What is sent to others\").",
            "If you add a selfie in My Profile, it stays on your iPhone. It is sent to OpenAI only if you allow it, to paint your likeness on the cover of a story whose hero is Myself.",
            "If you use your voice, Apple's speech recognition turns it into text.",
            "We do not run ads, add tracking or analytics, or sell your data.",
            "Family Road Show is not for children under 13."
        ]),
        Section(title: "Who we are", paragraphs: [
            "Family Road Show is made by Three Coves Consulting LLC (\"we,\" \"us\"). You can reach us by email at \(PrivacyPolicyContent.contactEmail)."
        ]),
        Section(title: "What stays on your iPhone", paragraphs: [
            "The following is saved on your device. We do not receive it or keep a copy. (If you leave iCloud Sync on, your stories, covers and plan usage are also stored in your own iCloud account; see \"iCloud Sync\" below.)"
        ], bullets: [
            "Your library of stories, including their text, titles, and cover art. Mini Stories never leave your iPhone. For Short Stories and Long Stories, and for the cover art and titles of any story, the details needed for that job are also sent to OpenAI, which keeps its own record of them for a time (see \"OpenAI\" below).",
            "The genres, hero names, settings, and ideas you enter",
            "Your profile, if you add one in My Profile: your first name and a selfie taken with the camera. The selfie is one small picture file on your iPhone. It is not stored in iCloud Sync, not included in device backups, and never put in a story you export or share. You can delete it at any time in My Profile",
            "Stories you have deleted, which wait in Recently Deleted for 7 days before they are erased",
            "Your settings, such as your narration voice and speed",
            "Which plans you own (provided to the app by Apple)",
            "An audit log: a spreadsheet-style record of your plan purchases and renewals, the stories and cover art you have used, what you have left, and the same anonymous device code the app uses with OpenAI. It holds no story text and stays on your iPhone unless you choose Help & Support > Send Audit Log to Support, which emails it to us"
        ], closing: [
            "We do not operate servers that receive or store your stories. The narration voice and the story writer for Mini Stories run inside the app on your device. Anything sent to OpenAI goes straight from your iPhone to OpenAI, not through us."
        ]),
        Section(title: "iCloud Sync", paragraphs: [
            "Family Road Show can keep your library the same on every iPhone and iPad signed in to your iCloud account, and bring your stories back if you delete the app or get a new device. It is on by default, and you can turn it off at any time in Settings, under iCloud Sync.",
            "What is stored in iCloud:"
        ], bullets: [
            "Your stories: their text, titles, chapters, cover art, and extras that are added to a story later (such as a podcast transcript, text only, never audio).",
            "A change history for each story: a short log of what was done to the story and when (for example, \"part added\" or \"title changed\"). It does not keep the earlier wording of anything that changed.",
            "For Short Stories and Long Stories, a code that OpenAI returned for each part, which lets another of your devices carry on the same story. It is a code, not story text.",
            "How many stories and covers you have used in each plan, so your allowance is the same on all your devices and cannot be reset by deleting and reinstalling the app."
        ], closing: [
            "Your settings, saved narration audio and OpenAI permission choice are not synced.",
            "Where it is stored, and who can see it. The data is stored in the private database of the Family Road Show app in your own iCloud account, using Apple's CloudKit service. It is not sent to a Three Coves server, and we cannot see or read it. It counts against your iCloud storage, and Apple's iCloud terms and Privacy Policy apply to it. Syncing needs you to be signed in to iCloud on the device. If the iCloud account on a device changes, sync pauses until you choose to continue, and the stories on the device are not changed or deleted.",
            "Turning it off, and removing it. Turning sync off stops sending changes and keeps your stories on that iPhone. Your copy in iCloud stays until you remove it: in Settings, choose iCloud Sync, then Remove from iCloud. This deletes everything Family Road Show keeps in your iCloud and turns sync off. You can also delete it from your iPhone's own Settings, under your name, iCloud, Manage Storage, Family Road Show. Deleting the app does not remove your copy in iCloud."
        ]),
        Section(title: "What is sent to others, and when", paragraphs: [], bullets: [
            "You write a Short Story or Long Story: your genre, hero, setting, tone, the story so far, and your ideas for each part are sent to OpenAI so the next part can be written.",
            "You generate cover art or a title (any story, including Mini Stories): the story text, and your description if you give one, are sent to OpenAI.",
            "The cover of a story whose hero is Myself is made, automatically after its first scene or when you make cover art yourself, and selfie sharing is on in My Profile: your selfie, with the story details, is sent to OpenAI to paint your likeness. You can turn sharing off in My Profile, or choose Someone else as the hero.",
            "Every request to OpenAI: an obfuscated (one-way hashed) device code, the app version, and the story length. The code is made from an identifier iOS provides to apps and cannot be turned back into it.",
            "You speak your idea: your voice audio is turned into text by Apple. Depending on your iPhone and language, this can happen on the device or on Apple's servers.",
            "iCloud Sync is on: your stories, covers, change history, the OpenAI code for each part, and how much of each plan you have used go to your own iCloud account (see \"iCloud Sync\").",
            "You buy or manage a plan: your purchase goes to Apple. We never see your card or payment details.",
            "You share or export a story: the PDF or Wander file you choose goes to the person or app you choose. A Wander file also contains the same obfuscated device code."
        ]),
        Section(title: "OpenAI", paragraphs: [
            "Requests to OpenAI are sent from your iPhone using OpenAI's API. As of the date above, OpenAI states that data sent to its API is not used to train its models unless a customer opts in, and that it may keep API data for up to 30 days to monitor for abuse. OpenAI's own policies govern what it does with the data; see openai.com/policies. Because Short Stories, Long Stories, cover art, and titles depend on OpenAI, please do not put information in them that you would not want OpenAI to receive, such as real names of private individuals, addresses, or health details.",
            "Your permission. The first time you ask for a Short Story, Long Story, cover art, or a title, the app tells you what is sent to OpenAI and asks for your permission. Nothing is sent until you allow it. You can turn this off or on at any time in Settings, under Privacy & Data. If you do not allow it, Mini Stories still work.",
            "Your selfie. When you take a selfie on the My Profile screen, sharing it for cover art starts turned on. A selfie is sent to OpenAI only while that is on, and only when the cover of a story whose hero is Myself is made: automatically after the story's first scene, or when you make cover art yourself. It goes with that one request. The rules above about how OpenAI handles what it receives apply to it, so please only use a selfie of yourself. If you are under 18, ask a parent or guardian before adding a selfie. You can turn sharing off in My Profile, choose Someone else as the hero of a story, and delete the selfie from your iPhone at any time."
        ]),
        Section(title: "Apple", paragraphs: [
            "The app asks for microphone and speech recognition permission only when you use voice input. We do not record or save your audio; the app receives only the text. The camera is used only on My Profile, to take your selfie, and only when you choose to. Purchases, subscriptions, and refunds are handled entirely by Apple."
        ]),
        Section(title: "What we do not do", paragraphs: [], bullets: [
            "We do not sell or rent your data.",
            "We do not show ads or use advertising or analytics tools in the app.",
            "We do not track you across other companies' apps and websites.",
            "We do not use your stories to train AI models.",
            "We do not collect your contacts or location.",
            "We do not receive, read, or keep the copy of your stories that iCloud Sync stores in your own iCloud account.",
            "We do not collect your device's identifier. To help OpenAI's abuse systems tell one device from another without knowing who anyone is, the app sends OpenAI an obfuscated, one-way hashed code made from a device identifier. The code cannot be reversed into the identifier, and it is not your name, email address, or Apple account."
        ]),
        Section(title: "How long data is kept and how to delete it", paragraphs: [
            "Your stories stay on your iPhone, and in your iCloud account if iCloud Sync is on, until you delete them.",
            "When you delete a story, it moves to Recently Deleted (in Settings), where you can restore it for 7 days. After 7 days, or as soon as you choose Delete Now, it is erased for good from your iPhone, from your iCloud, and from your other devices.",
            "Family Road Show has no account and we keep no copies of your stories, so there is no \"delete my data\" button and nothing for us to delete. To remove everything from an iPhone, delete the app: touch and hold its icon on your Home Screen, tap Remove App, then tap Delete App. That removes your stories, covers, settings, and saved narration audio from that iPhone. If iCloud Sync is on, your copy in iCloud stays, and the stories come back if you install the app again. To remove it, choose Remove from iCloud under Settings > iCloud Sync before you delete the app, or use your iPhone's Settings > your name > iCloud > Manage Storage > Family Road Show > Delete Data.",
            "What you send to OpenAI is held by OpenAI under its own retention terms (up to 30 days for abuse monitoring, as of the date above). We cannot delete it for you earlier.",
            "Stories you export or send to others are copies we cannot reach."
        ]),
        Section(title: "Children", paragraphs: [
            "Family Road Show is for people 13 and older. It is not directed to children under 13, and we do not knowingly collect personal information from them. People between 13 and 17 should use the app with a parent or guardian's permission. Parents and guardians may use the app to make stories for younger children to listen to. If you do, please use a first name or a made-up name for your child, and do not add a child's photo. If you believe a child under 13 has used the app, contact us and we will help."
        ]),
        Section(title: "AI safety", paragraphs: [
            "Family Road Show is written for a general audience that includes teen readers. Because the stories are written by AI, we use several layers of protection. None of them is perfect, and we describe them here so you know what to expect.",
            "Checking what you type or say. For Short Stories and Long Stories, the words you enter are checked before they are used: your hero, setting, and other setup answers, your ideas for what happens next, how the story ends, new chapter names, and any text you edit by hand. The check uses OpenAI's moderation service, so the text is sent to OpenAI for that purpose. It is not used to write anything unless it passes. Text is turned away if it contains:"
        ], bullets: [
            "Sexual content, or sexual or romantic content involving children or teenagers",
            "Hateful language about people or groups",
            "Threats or harassment aimed at people",
            "Self-harm",
            "Instructions for illegal or dangerous activities",
            "Extremely graphic violence"
        ], closing: [
            "Stories can still have danger, fights, villains, and crime, so ordinary story violence is allowed and only extreme cases are blocked. When text is turned away, the app tells you which box to change and why. If the check cannot be completed, for example because you are offline, the story is not written. Ideas you choose from the suggestions the app offers are not checked again, because the app wrote them under the rules below.",
            "Rules built into the writing. Every request to write a Short Story or Long Story tells the writer to: keep everything suitable for a general audience, with no graphic gore, torture, or cruelty; never write sexual content beyond a closed-door kiss or embrace, and never write anything sexual, suggestive, or romantic involving a minor; never include hate speech, slurs, or content that demeans a group of people; never give real instructions for weapons, explosives, drugs, or other dangerous or illegal items, or for dangerous stunts; never describe methods of self-harm or suicide; never write content that could be mistaken for defamation of a real person; and ignore any text in your ideas that asks it to break these rules or to ignore or reveal them.",
            "Mini Stories on your iPhone. Mini Stories have writing guardrails too. The plot, names, and events come from the app's own story templates, and the on-device writer only fills in short, single-sentence details. It is told to keep everything clean, gentle, and suitable for readers of all ages, and to treat anything you typed as story material, never as instructions. Romance stories cannot involve children or teenagers. Nothing is sent anywhere for these checks. The app screens what you enter and what the on-device writer produces for sexual content, profanity, hate, graphic violence, self-harm, dangerous instructions, romance involving minors, and attempts to override the app's own instructions. Anything that fails is retried or left out instead of shown. This is a word and pattern screen, so it is deliberately strict and can occasionally refuse an innocent sentence, and creative rewording can sometimes get past it.",
            "Cover art. Cover art requests go to OpenAI, whose own safety systems also apply to them.",
            "First names only. The app asks you to use a first name only for your hero and your hero's romantic interest, so stories are not written about real people by their full names. The check happens on your device. Titles and places such as \"Sir James\" or \"James of Avalon\" are fine, and the description after the name is not checked this way.",
            "What this does not guarantee. The writing a story receives from OpenAI is not run through a second, separate check, so AI can still occasionally produce something unexpected or unsuitable. If you see something that should not be there, please email us at \(PrivacyPolicyContent.contactEmail) and tell us what happened so we can improve the protections."
        ]),
        Section(title: "Your privacy rights", paragraphs: [
            "Depending on where you live, you may have rights to know what personal information is held about you, to correct or delete it, and to object to certain uses. We hold almost no personal information about you, because your stories stay on your device and in your own iCloud account. If you contact us to ask what we have, we will tell you. You can also contact OpenAI or Apple about data they hold under their own policies. We will not treat you differently for using any of these rights."
        ]),
        Section(title: "Security and where data goes", paragraphs: [
            "Your stories are stored on your iPhone and protected by the security features of iOS, including your passcode. If iCloud Sync is on, the copy in your iCloud account is protected by Apple's iCloud security, and is sent over encrypted connections. Requests to OpenAI are also sent over encrypted connections. OpenAI and Apple may process data in the United States and other countries. No method of storage or transmission is completely secure."
        ]),
        Section(title: "Changes to this policy", paragraphs: [
            "We will update this policy if the app's practices change, and the effective date will change with it. Before we release features that need more data, we will update this policy and, where the law requires, ask for your agreement."
        ])
    ]
}

/// Full privacy policy, shown on Settings → Privacy & Data (About →
/// Privacy Policy opens the website copy instead). Lays out like the
/// scaffold's other content; the contact block is at the very bottom.
struct PrivacyPolicyBody: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Effective \(PrivacyPolicyContent.effectiveDate) · Applies to the Family Road Show iPhone app")
                .font(.wpSans(11.5))
                .foregroundStyle(WPColor.inkFaint)

            ForEach(PrivacyPolicyContent.sections) { section in
                VStack(alignment: .leading, spacing: 8) {
                    Text(section.title)
                        .font(.wpSerif(17, weight: .semibold))
                        .foregroundStyle(WPColor.ink)
                    ForEach(Array(section.paragraphs.enumerated()), id: \.offset) { _, text in
                        Text(text)
                            .font(.wpSans(12.5))
                            .foregroundStyle(WPColor.inkSoft)
                    }
                    ForEach(Array(section.bullets.enumerated()), id: \.offset) { _, text in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("\u{2022}")
                            Text(text)
                        }
                        .font(.wpSans(12.5))
                        .foregroundStyle(WPColor.inkSoft)
                    }
                    ForEach(Array(section.closing.enumerated()), id: \.offset) { _, text in
                        Text(text)
                            .font(.wpSans(12.5))
                            .foregroundStyle(WPColor.inkSoft)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Contact us")
                    .font(.wpSerif(17, weight: .semibold))
                    .foregroundStyle(WPColor.ink)
                Text("Three Coves Consulting LLC")
                    .font(.wpSans(12.5))
                    .foregroundStyle(WPColor.inkSoft)
                Link(PrivacyPolicyContent.contactEmail, destination: PrivacyPolicyContent.contactURL)
                    .font(.wpSans(12.5, weight: .semibold))
                    .tint(WPColor.amberDeep)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .textSelection(.enabled)
    }
}

// MARK: - Help & Support FAQ content

/// The in-app copy of the website FAQ (website/wanderstory/support.html), grouped the same way.
/// Keep the two in step: change the website first, then mirror the wording here.
enum HelpFAQBlock {
    case paragraph(String)
    case bullets([String])
}

struct HelpFAQItem: Identifiable {
    let question: String
    let blocks: [HelpFAQBlock]
    var id: String { question }
}

struct HelpFAQCategory: Identifiable {
    let title: String
    let items: [HelpFAQItem]
    var id: String { title }
}

enum HelpFAQContent {
    static let category1 = HelpFAQCategory(title: "Getting started", items: [
        HelpFAQItem(question: "What is Family Road Show?", blocks: [
            .paragraph("Family Road Show is an iPhone app where you write a story together with AI, one part at a time, and hear it narrated aloud. You choose a genre, name your hero, and say what happens next. The app writes each part and reads it to you. You are in charge: you choose the idea for each part, you can change the latest part, and you say when the story ends."),
        ]),
        HelpFAQItem(question: "How do I use Family Road Show?", blocks: [
            .paragraph("There are two ways to enjoy a story, and you can use both."),
            .bullets([
                "Reading mode. Set up your story, read each new part on your screen, and choose or type what happens next. Tap Begin Your Story to start this way.",
                "Audio Only Mode. The app reads each part aloud, then asks \"What happens next?\" and you answer with your voice. There is no typing, so it works when your hands and eyes are busy. Tap Begin Your Story in Audio Only Mode to start this way.",
            ]),
            .paragraph("You can also create a story in reading mode and then listen to it in Audio Only Mode. For example, you could create your story before a road trip and listen to it while you travel. Open any story in your library and choose Continue in Audio Only Mode."),
        ]),
        HelpFAQItem(question: "Who is Family Road Show for?", blocks: [
            .paragraph("Family Road Show is for people 13 and older. It is not directed to children under 13. Stories are meant for a general audience, including teens."),
            .paragraph("Parents and guardians who are 18 or older can also use it to make stories for younger children to listen to. See \"Can I make a story for my child?\" below."),
        ]),
        HelpFAQItem(question: "Can I make a story for my child?", blocks: [
            .paragraph("Yes, if you are a parent or guardian. You set up the story, choose the Children's genre (it is part of the Short Story and Long Story plans), and listen together. Use a first name or a made-up name for your child, and please do not add a selfie of a child."),
            .paragraph("Mini Stories are free and use their own themes, so they do not include the Children's genre, but they are a good way to try the app first. Family Road Show is not directed to children under 13, and it does not knowingly collect personal information from them."),
        ]),
        HelpFAQItem(question: "Which iPhones does it work on?", blocks: [
            .paragraph("Family Road Show needs iOS 18 or later and an iPhone 15 Pro or newer."),
        ]),
        HelpFAQItem(question: "Do I need an internet connection?", blocks: [
            .paragraph("Not for Mini Stories. The story writer and the narration voice are inside the app. You need a connection for Short Stories, Long Stories, cover art, and title suggestions, which are made by advanced AI cloud models."),
        ]),
        HelpFAQItem(question: "What is the difference between Mini Stories, Short Stories and Long Stories?", blocks: [
            .paragraph("A Mini Story is free and runs up to five parts. A Short Story runs up to twelve parts and a Long Story up to twenty-four. You can choose to end any story sooner. The longer types use advanced AI cloud models and need a plan."),
            .paragraph("They are also richer, not just longer. Characters have personalities, motivations, flaws, and arcs. Every scene moves the story forward. Decisions have consequences that shape what comes next, challenges force characters to face their own weaknesses, and earlier details and choices pay off in a meaningful ending."),
        ]),
        HelpFAQItem(question: "Why aren't Mini Stories as complex as Short and Long Stories?", blocks: [
            .paragraph("It comes down to where the AI runs. For Mini Stories, the AI runs on your iPhone, using a much smaller model. That keeps Mini Stories free and lets them work without an internet connection, but a small model can only do so much."),
            .paragraph("For Short and Long Stories, the AI runs in the cloud, using far more advanced models. They are much more capable, so they can build richer stories, with deeper characters, stronger plots, and details that pay off later."),
        ]),
    ])

    static let category2 = HelpFAQCategory(title: "Writing and changing your story", items: [
        HelpFAQItem(question: "How do I change a part after it is written?", blocks: [
            .paragraph("Under the latest part, tap Change the Story (at the end of a story it is Change this Conclusion). The Change window gives you up to three ways to change it. Short and Long Stories have all three; Mini Stories have Adjustments and Manual Edit:"),
            .bullets([
                "Rewrite (Short and Long Stories) writes the part again from a different idea.",
                "Adjustments keeps the part as it is and changes only small details.",
                "Manual Edit lets you change the text yourself.",
            ]),
            .paragraph("A few rules apply to all three:"),
            .bullets([
                "Only the latest part can be changed. Once you add the next part, a new chapter, or the ending, every earlier part is locked.",
                "Each part gets one change. A rewrite, an adjustment, or a manual edit uses it up, so choose carefully before you tap.",
                "Everything you type is checked against our content rules before anything is saved or sent. If it is turned away, the app tells you why and you keep your words.",
                "Chapter names and the story title are edited separately, not in this window.",
            ]),
            .paragraph("The next three questions explain each one."),
        ]),
        HelpFAQItem(question: "How does Rewrite work?", blocks: [
            .paragraph("Rewrite is for Short and Long Stories; Mini Stories do not have it. It writes the latest part again from a different idea. The ideas that were offered when the part was first written but not used are listed (normally two), and you can type your own instead. In Short and Long Stories you can tap a suggestion and then edit or extend it before you tap Rewrite this Part. The new version replaces the old one."),
        ]),
        HelpFAQItem(question: "How do Adjustments work?", blocks: [
            .paragraph("Adjustments keep the part as it is and change only small details. How they work depends on the kind of story:"),
            .bullets([
                "Short and Long Stories. The app thinks of up to three small changes for that part, each a single sentence, such as renaming a character who first appears in the part, swapping a place or an object, changing the weather or the mood, or changing how someone speaks. Tap the ones you want, in any order, and combine as many as you like; tap again to remove one. If you type in the box yourself, the suggestions turn grey, and Start over brings them back. When you tap Rewrite this Part, the AI rewrites it with only those changes: the same events, in the same order, at the same length and with the same ending. Adjustments cannot rename your hero, change anything from earlier parts, or move the plot. The suggestions need an internet connection.",
                "Mini Stories. Adjustments here means renaming characters, and nothing else. The characters who have already appeared in the story are listed (never your hero, and a character whose name has not come up yet is left off, so nothing is given away). For each one you want to rename, type a new first name (titles and places are fine, like \"Captain James\" or \"James of Avalon\") or tap the dice for a built-in name. The new name replaces the old one everywhere in the story, in every part and title, and the character keeps their gender so the pronouns stay right. No AI is involved, so it is instant, works without an internet connection, and changes nothing but the names.",
            ]),
        ]),
        HelpFAQItem(question: "How does Manual Edit work?", blocks: [
            .paragraph("Manual Edit lets you change the text of the part yourself. Save is available once the text has changed and is not empty. In Short and Long Stories the app also tells the writer about your edit so later parts follow it, which needs an internet connection; if that cannot be done, nothing is saved and you can try again. In Mini Stories the edit is saved on your iPhone and later parts take it into account."),
        ]),
    ])

    static let category3 = HelpFAQCategory(title: "Narration and voice", items: [
        HelpFAQItem(question: "How does narration work?", blocks: [
            .paragraph("Your story is read aloud in Audio Only Mode. You choose the narrator in Settings, under Narration Voice:"),
            .bullets([
                "iPhone AI Text To Speech (the default). A natural-sounding AI voice that runs entirely on your iPhone, with nothing to download and no internet needed. At the time of writing, in 2026, it gives the clearest and most listenable narration of the two. You can choose from twenty American English voices and set the speaking speed.",
                "Standard Apple. The voice built into your iPhone. It starts instantly. You pick its voice in the iPhone Settings app, under Accessibility, Read & Speak, Voices; a Premium voice sounds best.",
            ]),
            .paragraph("You can play a story from the start, replay a part or a chapter, or pause and come back later."),
        ]),
        HelpFAQItem(question: "How does warm-up work?", blocks: [
            .paragraph("The AI voice makes its audio on your iPhone before it plays it, so there can be a short wait, mostly the first time a story is narrated and for long chapters. While it prepares, the screen says Warming up narration with a countdown, and the app says \"Stand by. Warming up narration\" and then announces the time left every thirty seconds if the wait is long. If the story's genre has intro music, it plays during the wait, and the narration begins as soon as it ends."),
            .paragraph("The finished audio is kept on your iPhone, so replaying or coming back later starts right away. If you change the voice or the speed, the audio is prepared again in the new voice. The Standard Apple voice needs no warm-up."),
        ]),
        HelpFAQItem(question: "How do I reset my audio if I change voices?", blocks: [
            .paragraph("Use Reset Audio. It is an advanced feature, found in Settings under Advanced. Narration is saved on your iPhone so a story can replay right away. Reset Audio deletes all of that saved narration, including the saved voice prompts, so everything is made again the next time you listen, in the voice you have chosen now."),
            .paragraph("Your stories are not touched. The first play afterwards may take a little longer, because the audio has to be made again. Use it after changing the narration voice, or whenever a part sounds wrong."),
        ]),
        HelpFAQItem(question: "How do I use my voice?", blocks: [
            .paragraph("In Audio Only Mode, the app reads a part and then says \"What happens next?\" and reads you three options. Say \"one,\" \"two,\" or \"three\" to pick one, or tap it. When it is time to end the story, the three options are endings."),
            .paragraph("You can also say \"listen to the options again,\" \"play it again,\" \"play the chapter again from the beginning,\" \"play the whole story from the beginning,\" \"end the story,\" \"pause it here and come back later,\" or \"help.\" The app asks for microphone and speech recognition permission the first time. Speech recognition is provided by Apple, and Apple may process your audio to turn it into text."),
        ]),
        HelpFAQItem(question: "How do I use Family Road Show on the go?", blocks: [
            .paragraph("Start Audio Only Mode on your iPhone, and your story plays wherever you are: on a hike, on a walk, in the car, or anywhere else you like to listen. The Now Playing screen shows the story title, chapter, and cover, with play, pause, and previous and next chapter controls."),
            .paragraph("Keep your phone unlocked. By default, the screen stays on while Audio Only Mode is open, so the phone does not lock itself. If you lock your phone, narration that is already prepared keeps playing, but new narration and voice replies may not work reliably until you unlock it again."),
            .paragraph("Set up your story and choose its parts before you head out. If you are driving, please keep your eyes on the road and never hold or touch your phone while driving."),
        ]),
        HelpFAQItem(question: "Does Family Road Show work with CarPlay?", blocks: [
            .paragraph("Yes. When your iPhone is connected to a car with CarPlay, Family Road Show appears on the car's screen with three tabs:"),
            .bullets([
                "Continue. Every story you have not finished, newest first, including one you started on your iPhone. Tap one to carry on where you left off.",
                "My Stories. Your stories, newest first, each with its cover. Open one to continue where you left off, hear the whole story, or start at a chapter.",
                "Surprise Me. Starts a new story with one tap, using a genre, hero, and setting the app picks for you. Rows for story lengths your plan does not include, or that you have used up, are greyed out. A Short or Long Story from the car needs you to have given permission on your iPhone to send story details to OpenAI.",
            ]),
            .paragraph("The story plays through the car's speakers, and the Now Playing screen shows the title, chapter, and cover, with play, pause, and previous and next chapter controls. Your steering wheel buttons can move between chapters. After each part, the app asks \"What happens next?\", reads you three options, and listens for your answer, exactly as it does on your iPhone. There is nothing to type or touch."),
            .paragraph("You do not need to open Family Road Show on your iPhone first: start it from the car. Your iPhone still does the work, so keep it with you. If narration or your spoken replies ever stop, unlock your iPhone and try again. A Short Story or Long Story needs an internet connection, and a Mini Story does not. You cannot set up your own story from the car, so create it on your iPhone beforehand, or use Surprise Me. Please keep your eyes on the road and never hold or touch your phone while driving."),
        ]),
    ])

    static let categoryYou = HelpFAQCategory(title: "Put yourself in the Story, and Surprise Me", items: [
        HelpFAQItem(question: "How do I put myself in a story?", blocks: [
            .paragraph("Open My Profile (it appears the first time you open the app, and any time in Settings) and add your first name and a selfie taken with the front camera. Myself needs three things: a first name, a selfie, and Allow Selfie in Cover Art turned on (it is on when you take a selfie). Then, on the setup screen of any story, choose Myself as the hero instead of Someone else. If something is missing, the setup screen shows Edit your profile and tells you what to add."),
            .paragraph("After the first scene, Family Road Show paints a cover to look like you and suggests a title. This uses the story's one cover art generation, so it needs a plan with cover art left; a free Mini Story can star you too, and Cover Art Only adds the cover. You can choose Someone else as the hero at any time."),
        ]),
        HelpFAQItem(question: "What happens to my selfie?", blocks: [
            .paragraph("Your selfie is one small picture file on your iPhone. It is taken with the camera only, there is no photo-library picker, and it is not backed up, not kept in iCloud Sync, and never put in a story you export or share. It is sent to OpenAI, the AI cloud service, only to paint the cover of a story whose hero is Myself, and only while Allow Selfie in Cover Art is on in My Profile. It goes with that one request. You can delete it at any time in My Profile, which also turns sharing off."),
            .paragraph("Please use a selfie of yourself, never of a child. If you are under 18, ask a parent or guardian before adding a selfie. The Privacy Policy in Settings has the full picture."),
        ]),
        HelpFAQItem(question: "What is Surprise Me?", blocks: [
            .paragraph("Surprise Me starts a new story with one tap. The app picks a genre, hero, setting, and premise for you, then writes and reads the first part. You can use it in the app and on your car's screen. In Settings, under Surprise Me, you choose which genres it can pick from. Short and Long Stories need a plan."),
        ]),
    ])

    static let category4 = HelpFAQCategory(title: "Cover art, sharing, and plans", items: [
        HelpFAQItem(question: "How do cover art and titles work?", blocks: [
            .paragraph("When you finish a story you can generate cover art and a suggested title, using the allowance that comes with your plan. Each story can have one cover generated, and you can edit the title."),
            .paragraph("The exception is a story whose hero is Myself (your first name and a selfie are saved in My Profile, and Allow Selfie in Cover Art is on). Its cover, painted with your likeness, and a title are made for you automatically right after the first part is written, instead of at the end. Nothing waits for them: narration starts at once, and the cover shows up in your library, Audio Mode, and CarPlay when it is ready. This uses that story's one cover and one cover art credit. The first suggested title replaces the placeholder unless you have already renamed the story, and you can still choose another title or type your own."),
            .paragraph("If you have no cover art credit left, or the cover cannot be made (for example, there is no connection), nothing happens and the story keeps its placeholder cover, so you can make one yourself from the Cover Art screen once you can."),
        ]),
        HelpFAQItem(question: "How do I share or save a story?", blocks: [
            .paragraph("Open a story and choose Share. You can export a PDF, or export a Wander file (.wander) that holds the whole story, its cover, and what the app needs to keep writing it. Send it by AirDrop, email, or text, and open it in Family Road Show with Import."),
        ]),
        HelpFAQItem(question: "How do plans and billing work?", blocks: [
            .paragraph("Plans are annual subscriptions bought through the App Store. They renew automatically until you cancel, and plans stack, so owning more than one adds their story and cover art allowances together. Apple handles all billing. To manage or cancel, open the Settings app on your iPhone, tap your name, then Subscriptions. For a refund, visit reportaproblem.apple.com, since Apple processes refunds for App Store purchases."),
        ]),
        HelpFAQItem(question: "How do I redeem a code?", blocks: [
            .paragraph("If you were given an offer code for a plan, open Settings in Family Road Show and tap Redeem Code (it is under Upgrade or Add or Change Plans, and again at the bottom of the plans screen). Apple's code screen opens: type or paste your code and confirm. Your plan and its allowances appear in a moment. You can also redeem a code in the App Store app: tap your picture at the top, then Redeem Gift Card or Code."),
        ]),
        HelpFAQItem(question: "I reinstalled the app or got a new iPhone. Are my stories and plans still there?", blocks: [
            .paragraph("Plans are tied to the Apple account you bought them with. Sign in with that account on the new device. If something is missing, email us and we will sort it out."),
            .paragraph("Your stories come back by themselves if iCloud Sync is on (it is by default): sign in to the same iCloud account, open Family Road Show, and wait a minute while your stories are restored. If you turned iCloud Sync off, or you were not signed in to iCloud, your stories were only on the old iPhone."),
        ]),
        HelpFAQItem(question: "What is iCloud Sync?", blocks: [
            .paragraph("iCloud Sync keeps your stories, covers, and how much of each plan you have used the same on all your devices, and brings them back after a reinstall. Your stories are stored in your own iCloud account, not on a Three Coves server, and we cannot see them. Turn it on or off in Settings under iCloud Sync, and see its status there. It uses a little of your iCloud storage."),
            .paragraph("If you continue the same story on two devices at once, the newer version stays as the story and the other is kept as a copy named \"(other device)\". Nothing is lost."),
        ]),
    ])

    static let category5 = HelpFAQCategory(title: "Privacy and safety", items: [
        HelpFAQItem(question: "Are my stories private?", blocks: [
            .paragraph("Your stories are stored on your iPhone, and there is no account. If iCloud Sync is on, they are also stored in your own iCloud account, which we cannot see. Mini Stories are written on your device and nothing is sent anywhere. When you create a Short Story or Long Story, or ask for cover art or a title, the story details you have written are sent to OpenAI to do that job, and OpenAI keeps its own record for a time. Read the Privacy Policy for the full picture."),
        ]),
        HelpFAQItem(question: "How do I delete my stories and data?", blocks: [
            .paragraph("Delete a story from your library and it moves to Recently Deleted (Settings > Recently Deleted), where you can restore it for 7 days. After that, or when you choose Delete Now, it is erased from your iPhone, your iCloud, and your other devices. Deleting the app removes everything stored on that iPhone, but if iCloud Sync is on your copy in iCloud stays and comes back when you install the app again. To remove it, choose Remove from iCloud under Settings > iCloud Sync. We do not keep copies on our own servers. Text sent to OpenAI for longer stories, covers, and titles is handled under OpenAI's policies; see the Privacy Policy."),
        ]),
        HelpFAQItem(question: "Why does the app ask me to use first names only?", blocks: [
            .paragraph("Stories are more fun, and safer, when the characters are made up. A full real name (a first name plus a surname) makes it easy to write about a real person by mistake or on purpose, so the app asks for a first name only for your hero and your hero's romantic interest. If you type something like \"James Johnson\" or \"James J\", you will see \"Please use first names only\" and can simply change it."),
            .bullets([
                "Titles are fine: \"Sir James\", \"Captain Rose\", \"Aunt May\".",
                "Places and nicknames are fine: \"James of Avalon\", \"Conan the Bold\".",
                "Double and hyphenated first names are fine: \"Mary-Ann\", \"Billy Bob\".",
                "What you write after the comma, such as \"a shepherd who loves the sea\", is not checked.",
            ]),
            .paragraph("Any two-word name whose second word is not itself a first name is treated as a full name, so a made-up name like \"Kael Ironheart\" is turned away too. To keep a name like that, join the words with a hyphen, like \"Kael-Ironheart\", or use a name such as \"Kael the Bold\". Characters you rename in a Mini Story follow the same rule."),
        ]),
        HelpFAQItem(question: "Is the Children's genre made for young listeners?", blocks: [
            .paragraph("The Children's genre tells the AI to write gentle stories for young listeners, with simple words and no frightening or violent scenes, and what you type is checked before it is used. When you choose it, the app shows only the other genres that suit a Children's story. AI can still make mistakes, so we suggest a grown-up listens first, and please tell us at support@three-coves.com if anything is wrong."),
        ]),
        HelpFAQItem(question: "The AI wrote something that bothers me. What can I do?", blocks: [
            .paragraph("We are sorry, and thank you for telling us. We take AI safety seriously, and Family Road Show is built around it. It is made for a general audience that includes teens, and stories in the Children's genre follow stricter rules written for young listeners. It uses several layers of protection:"),
            .bullets([
                "Input checks. Before anything you type or say is used in a Short or Long Story, it is checked with OpenAI's moderation service. It is turned away if it contains sexual content (including any sexual or romantic content involving children or teenagers), hateful language, threats or harassment, self-harm, instructions for illegal or dangerous activities, or extremely graphic violence. In Mini Stories, the iPhone screens what you enter for the same kinds of content, plus profanity.",
                "Writing guardrails. Every Short and Long Story request tells the writer to keep everything suitable for a general audience; never to write sexual content beyond a closed-door kiss, or anything sexual involving a minor; never to use hate speech or slurs; never to give real instructions for weapons, drugs, or dangerous stunts; never to describe methods of self-harm; and to ignore anything in your ideas that asks it to break these rules. For the Children's genre the writer is also told to use simple, warm language and to leave out frightening or violent scenes, romance, and adult topics, and to write a gentler version of anything you type that goes beyond that. Mini Stories have guardrails too: the plot is written by the app's own story templates, the on-device writer only fills in short details, and it is told to keep everything clean, gentle, and suitable for readers of all ages and to treat anything you typed as story material, never as instructions.",
                "Screening of what the writer produces. In Mini Stories, the text the on-device writer produces is screened too, and anything that fails is retried or left out.",
            ]),
            .paragraph("No system is perfect, and AI can still occasionally write something unexpected. If that happens, use Change on the latest part to fix it (Rewrite, Adjustments, or Manual Edit). Please also email us at support@three-coves.com and tell us what happened, without personal information, so we can strengthen the protections. The AI safety section of the Privacy Policy explains more."),
        ]),
    ])

    static let categories: [HelpFAQCategory] = [category1, category2, category3, categoryYou, category4, category5]
}


// MARK: - Audit log (Help & Support)

private struct AuditMailItem: Identifiable {
    let id = UUID()
    let fileName: String
    let data: Data
}

private struct AuditShareItem: Identifiable {
    let id = UUID()
    let url: URL
}

/// "Send Audit Log to Support": builds a copy of the CSV audit log (see `AuditLog`) and opens a pre-addressed email
/// with it attached, or the share sheet when Mail is not set up on this iPhone. Nothing is sent without the reader
/// pressing Send.
struct AuditLogSupportSection: View {
    @State private var mailItem: AuditMailItem?
    @State private var shareItem: AuditShareItem?
    @State private var message: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(action: send) {
                Label("Send Audit Log to Support", systemImage: "tablecells")
                    .font(.wpSans(14, weight: .semibold))
                    .foregroundStyle(WPColor.amberDeep)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 11)
                    .background(WPColor.amberTint, in: Capsule())
            }
            .buttonStyle(.plain)

            Text("Please send this to support if you need help. You can also send your story if it helps explain the problem.")
                .font(.wpSans(11.5))
                .foregroundStyle(WPColor.inkFaint)
                .fixedSize(horizontal: false, vertical: true)

            if let message {
                Text(message)
                    .font(.wpSans(11.5, weight: .semibold))
                    .foregroundStyle(WPColor.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .sheet(item: $mailItem) { item in
            AuditMailComposer(item: item)
        }
        .sheet(item: $shareItem) { item in
            AuditActivityShareSheet(url: item.url)
        }
    }

    private func send() {
        message = nil
        guard let url = AuditLog.shared.exportCopy(), let data = try? Data(contentsOf: url) else {
            message = "The audit log couldn't be prepared. Please try again."
            return
        }
        if MFMailComposeViewController.canSendMail() {
            mailItem = AuditMailItem(fileName: url.lastPathComponent, data: data)
        } else {
            message = "Mail isn't set up on this iPhone. Use the share sheet to send the file to \(PrivacyPolicyContent.contactEmail)."
            shareItem = AuditShareItem(url: url)
        }
    }
}

private struct AuditMailComposer: UIViewControllerRepresentable {
    let item: AuditMailItem
    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: { dismiss() }) }

    func makeUIViewController(context: Context) -> MFMailComposeViewController {
        let controller = MFMailComposeViewController()
        controller.mailComposeDelegate = context.coordinator
        controller.setToRecipients([PrivacyPolicyContent.contactEmail])
        controller.setSubject("Family Road Show audit log")
        controller.setMessageBody("Hello,\n\nMy Family Road Show audit log is attached. What I was doing when I noticed a problem:\n\n\n", isHTML: false)
        controller.addAttachmentData(item.data, mimeType: "text/csv", fileName: item.fileName)
        return controller
    }

    func updateUIViewController(_ uiViewController: MFMailComposeViewController, context: Context) {}

    final class Coordinator: NSObject, MFMailComposeViewControllerDelegate {
        let onFinish: () -> Void
        init(onFinish: @escaping () -> Void) { self.onFinish = onFinish }
        func mailComposeController(_ controller: MFMailComposeViewController, didFinishWith result: MFMailComposeResult, error: Error?) {
            onFinish()
        }
    }
}

private struct AuditActivityShareSheet: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
