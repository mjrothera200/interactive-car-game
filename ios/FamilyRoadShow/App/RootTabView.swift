import SwiftUI

struct RootTabView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var nav: NavCoordinator
    @EnvironmentObject private var onboarding: OnboardingState
    @EnvironmentObject private var userProfile: UserProfile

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
            StoryLibraryView()
                .tabItem { Label("My Games", systemImage: "square.stack") }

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
            // The welcome: you (the owner's player, whose name and picture are My Profile's), the other players, a first trip.
            WelcomeFlowView()
                .presentationDetents([.large])
                .interactiveDismissDisabled()
        }
    }
}
