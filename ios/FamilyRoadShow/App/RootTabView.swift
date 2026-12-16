import SwiftUI

struct RootTabView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var nav: NavCoordinator
    @EnvironmentObject private var onboarding: OnboardingState
    @EnvironmentObject private var userProfile: UserProfile

    /// Feedback for a `.wander` file opened from OUTSIDE the app (tapped in
    /// Files, Mail, Messages, AirDrop's own "Open in Family Road Show" — see
    /// `.onOpenURL` below) — kept at this root level, not inside
    /// `StoryLibraryView`'s own near-identical alert for its in-app Import
    /// button, since the OS can hand this app a URL to open at any time,
    /// regardless of which tab happens to be showing (today that's only
    /// ever "My Stories" — "Wandering Together" is hidden — but this
    /// doesn't assume that; it works the same either way).
    @State private var openedFileAlertMessage: String?
    private var isShowingOpenedFileAlert: Binding<Bool> {
        Binding(get: { openedFileAlertMessage != nil }, set: { if !$0 { openedFileAlertMessage = nil } })
    }

    /// One-time-per-install heads-up for a reader on hardware that
    /// doesn't meet `DeviceCapability.meetsFreeTierHardwareRequirement`
    /// — see `HardwareRequirementSheet` and `OnboardingState
    /// .hasSeenHardwareRequirementNotice`'s own doc comments. Readers on
    /// qualifying hardware never see this at all.
    @State private var showHardwareRequirementNotice = false

    /// The first-launch My Profile sheet (first name and selfie, both optional), shown once per install (see
    /// `OnboardingState.hasSeenProfileIntro`) and after the hardware notice above if that one is due too, so two sheets
    /// are never asked for at once. Off entirely when `AppConfig.heroSelfEnabled` is false.
    @State private var showProfileIntro = false

    private func presentProfileIntroIfNeeded() {
        guard AppConfig.heroSelfEnabled, !onboarding.hasSeenProfileIntro, !showHardwareRequirementNotice else { return }
        showProfileIntro = true
    }

    var body: some View {
        TabView {
            StoryLibraryView(mode: .solo)
                .tabItem { Label("My Games", systemImage: "square.stack") }

            // "Wandering Together" (StoryLibraryView(mode: .together)) is
            // hidden for now rather than removed — multi-user stories
            // aren't ready for this release. The view and its underlying
            // model support are untouched, so re-enabling this later is
            // just restoring this one tab.

            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape") }
        }
        .tint(WPColor.amberDeep)
        .fullScreenCover(item: $nav.audioModeSession) { _ in
            // The voice loop is `SharedApp.audio` (started by `NavCoordinator.presentAudioMode`); this screen only shows it.
            AudioModeFlowView(controller: SharedApp.audio)
                .environmentObject(appState)
                .environmentObject(nav)
                .environmentObject(onboarding)
        }
        // Fires when the reader taps a `.wander` file wherever the OS
        // handed it to them — Files, an email attachment, a text message,
        // an AirDrop — now that project.yml declares this app as the
        // owning handler for that document type
        // (`UTExportedTypeDeclarations`/`CFBundleDocumentTypes`). Routes
        // through the exact same `AppState.importStory(from:)` the in-app
        // Import button on `StoryLibraryView` already uses, so both paths
        // get identical behavior (fresh id, de-duplicated title, and so
        // on) — this is purely a second way to REACH that one method, not
        // a second import implementation.
        .onOpenURL { url in
            do {
                let story = try appState.importStory(from: url)
                openedFileAlertMessage = "“\(story.title)” has been added to your library."
            } catch {
                openedFileAlertMessage = error.localizedDescription
            }
        }
        .alert("Import Game", isPresented: isShowingOpenedFileAlert) {
            Button("OK") { openedFileAlertMessage = nil }
        } message: {
            Text(openedFileAlertMessage ?? "")
        }
        .onAppear {
            if !DeviceCapability.meetsFreeTierHardwareRequirement && !onboarding.hasSeenHardwareRequirementNotice {
                showHardwareRequirementNotice = true
                onboarding.hasSeenHardwareRequirementNotice = true
            } else {
                presentProfileIntroIfNeeded()
            }
        }
        .sheet(isPresented: $showHardwareRequirementNotice, onDismiss: presentProfileIntroIfNeeded) {
            HardwareRequirementSheet()
                .presentationDetents([.medium])
        }
        .sheet(isPresented: $showProfileIntro, onDismiss: {
            // Marked seen on any dismissal (Done, Skip for now, or a swipe down): it never shows again by itself.
            onboarding.hasSeenProfileIntro = true
        }) {
            // The owner's player (always present; its name and picture are My Profile's), in its first-launch form.
            PlayerEditorView(existing: PlayerStore.shared.me, isFirstLaunch: true)
                .presentationDetents([.large])
        }
    }
}
