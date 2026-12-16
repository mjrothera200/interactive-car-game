import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var subscriptionManager: SubscriptionManager
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var cloudSync: CloudSyncManager
    @EnvironmentObject private var userProfile: UserProfile
    @ObservedObject private var trips = TripStore.shared

    private struct Row: Identifiable {
        /// The title is unique among the rows and stays the same while the row's value changes (iCloud Sync's status),
        /// so the list does not rebuild itself each time the status changes.
        var id: String { title }
        let kind: SettingsRowKind
        let symbol: String
        let title: String
        let value: String?
    }

    // "Account" and "Notifications" are hidden for now, not removed —
    // there's no sign-in system yet (this is a single-user, on-device app)
    // and notifications have nothing to fire on until Wandering Together
    // ships. `SettingsRowKind.account`/`.notifications` and their detail
    // views are still here, ready to add back as a one-line change each.
    //
    // "AI Provider" is hidden the same way, per Matt: no longer needed as
    // a manual reader-facing toggle now that testing both providers just
    // means owning different plans and picking a story length in New
    // Story (`NewStoryTypePickerView`, which already sets
    // `AIProviderPreference.selected` per story). `SettingsRowKind
    // .aiProvider`, `AIProviderDetailView`, and `AIProviderPreference`
    // itself are all still here and untouched — `AIServiceFactory.make()`
    // still reads the preference on every call, this just removes the
    // one screen that let a reader flip it by hand.
    private var rows: [Row] { profileRows + tripRows + surpriseRows + baseRows + (AppConfig.voiceLabEnabled ? [Row(kind: .voiceLab, symbol: "waveform", title: "Voice Lab (test)", value: nil)] : []) }

    /// "My Profile" (the reader's first name and selfie for "Myself" as the hero), first in the list; hidden when
    /// `AppConfig.heroSelfEnabled` is off. The value shows the saved first name.
    private var profileRows: [Row] {
        guard AppConfig.heroSelfEnabled else { return [] }
        return [Row(kind: .myProfile, symbol: "person.crop.circle", title: "My Profile", value: userProfile.hasName ? userProfile.firstName : nil)]
    }

    /// "My Trips": add, edit and delete saved trips and everyday drives outside game setup. The value is the count.
    private var tripRows: [Row] {
        [Row(kind: .myTrips, symbol: "car", title: "My Trips", value: trips.trips.isEmpty ? nil : "\(trips.trips.count)")]
    }

    /// "Surprise Me" (which genres a one-tap story picks from), right under My Profile; hidden when
    /// `AppConfig.surpriseMeEnabled` is off.
    private var surpriseRows: [Row] {
        guard AppConfig.surpriseMeEnabled else { return [] }
        return [Row(kind: .surpriseMe, symbol: "wand.and.stars", title: "Surprise Me", value: nil)]
    }

    private var baseRows: [Row] { [
        Row(kind: .narrationVoice, symbol: "headphones", title: "Narration Voice", value: NarrationPreference.selected.title),
        Row(kind: .iCloudSync, symbol: "icloud", title: "iCloud Sync", value: AppConfig.iCloudSyncEnabled ? ICloudSyncText.shortLabel(for: cloudSync.status) : "Off"),
        Row(kind: .recentlyDeleted, symbol: "trash", title: "Recently Deleted",
            value: appState.recentlyDeleted.isEmpty ? nil : "\(appState.recentlyDeleted.count)"),
        Row(kind: .privacyData, symbol: "hand.raised", title: "Privacy & Data", value: nil),
        Row(kind: .helpSupport, symbol: "questionmark.circle", title: "Help & Support", value: nil),
        Row(kind: .advanced, symbol: "gearshape.2", title: "Advanced", value: nil),
        Row(kind: .about, symbol: "info.circle", title: "About Family Road Show", value: "v\(AppEnvironmentInfo.appVersion) (\(AppEnvironmentInfo.buildNumber))")
    ] }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    proCard

                    VStack(spacing: 0) {
                        ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                            if index > 0 {
                                Divider().overlay(WPColor.line)
                            }
                            NavigationLink(value: row.kind) {
                                HStack(spacing: 13) {
                                    Image(systemName: row.symbol)
                                        .foregroundStyle(WPColor.inkSoft)
                                        .frame(width: 22)
                                    Text(row.title)
                                        .font(.wpSans(14.5, weight: .semibold))
                                        .foregroundStyle(WPColor.ink)
                                    Spacer()
                                    if let value = row.value {
                                        Text(value)
                                            .font(.wpSans(12.5))
                                            .foregroundStyle(WPColor.inkFaint)
                                    }
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundStyle(WPColor.inkFaint)
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 13)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .background(WPColor.paper, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(WPColor.line, lineWidth: 1.5))

                    Text("Version \(AppEnvironmentInfo.appVersion) (Build \(AppEnvironmentInfo.buildNumber))")
                        .font(.wpSans(12))
                        .foregroundStyle(WPColor.inkFaint)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 4)
                        .padding(.bottom, 16)
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
            }
            .background(WPColor.cream.ignoresSafeArea())
            .navigationTitle("Settings")
            .navigationDestination(for: SettingsRowKind.self) { kind in
                switch kind {
                case .account: AccountDetailView()
                case .narrationVoice: NarrationVoiceDetailView()
                case .aiProvider: AIProviderDetailView()
                case .notifications: NotificationsDetailView()
                case .privacyData: PrivacyDataDetailView()
                case .helpSupport: HelpSupportDetailView()
                case .advanced: AdvancedDetailView()
                case .about: AboutFamilyRoadShowView()
                case .upgradePlans: UpgradePlansView()
                case .iCloudSync: ICloudSyncDetailView()
                case .recentlyDeleted: RecentlyDeletedView()
                case .voiceLab: VoiceLabView()
                case .myProfile: MyProfileView(presentation: .settings)
                case .surpriseMe: SurpriseMeSettingsView()
                case .myTrips: MyTripsView()
                }
            }
        }
    }

    /// One row of the entitlement card — a single tracked metric (one of
    /// Matt's 4: Microfiction Story, Short Story, Novelette, Cover Art).
    /// Microfiction is always unlimited; the other three show either a
    /// remaining/granted count (as soon as ANY owned plan grants that
    /// metric) or "Upgrade required" while the reader owns none. Buying a
    /// second plan that grants the same metric raises the granted total —
    /// it never resets or replaces what's already there.
    private struct EntitlementRow: View {
        let symbol: String
        let title: String
        let remaining: Int?
        let granted: Int?

        private var isUnlimited: Bool { granted == nil }
        private var isUpgradeRequired: Bool { !isUnlimited && (granted ?? 0) <= 0 }

        var body: some View {
            HStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.system(size: 13))
                    .foregroundStyle(isUpgradeRequired ? WPColor.inkFaint : WPColor.amberDeep)
                    .frame(width: 18)
                Text(title)
                    .font(.wpSans(13, weight: .semibold))
                    .foregroundStyle(WPColor.ink)
                Spacer()
                if isUnlimited {
                    Text("Unlimited")
                        .font(.wpSans(12.5, weight: .bold))
                        .foregroundStyle(WPColor.amberDeep)
                } else if isUpgradeRequired {
                    Text("Upgrade required")
                        .font(.wpSans(12, weight: .semibold))
                        .foregroundStyle(WPColor.inkFaint)
                } else {
                    Text("\(remaining ?? 0) of \(granted ?? 0)")
                        .font(.wpSans(12.5, weight: .bold))
                        .foregroundStyle(WPColor.amberDeep)
                }
            }
            .padding(.vertical, 7)
        }
    }

    private var proCard: some View {
        let ownsAnyPaidPlan = !subscriptionManager.activePlanIDs.isEmpty
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "crown.fill").foregroundStyle(WPColor.amberDeep)
                Text(ownsAnyPaidPlan ? "Your Plans" : "Free Plan")
                    .font(.wpSans(15, weight: .bold))
                    .foregroundStyle(WPColor.ink)
            }

            if ownsAnyPaidPlan {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(subscriptionManager.activePlans.filter { !$0.isFree }) { plan in
                        Text(plan.displayName + (subscriptionManager.expiryLabel(for: plan.id).map { " — \($0)" } ?? ""))
                            .font(.wpSans(12.5))
                            .foregroundStyle(WPColor.inkSoft)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            } else {
                Text("Unlimited Mini Stories — a lightweight story generator for stories of up to \(StoryType.microfiction.fragmentCap) parts. Add a plan for longer stories and real cover art — plans stack, so you can own more than one at once.")
                    .font(.wpSans(12.5))
                    .foregroundStyle(WPColor.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(spacing: 0) {
                EntitlementRow(
                    symbol: "text.alignleft",
                    title: StoryType.microfiction.displayName,
                    remaining: nil,
                    granted: nil
                )
                Divider().overlay(WPColor.amber.opacity(0.3))
                EntitlementRow(
                    symbol: "book",
                    title: StoryType.shortStory.displayName,
                    remaining: subscriptionManager.remaining(for: .shortStory),
                    granted: subscriptionManager.granted(for: .shortStory)
                )
                Divider().overlay(WPColor.amber.opacity(0.3))
                EntitlementRow(
                    symbol: "books.vertical",
                    title: StoryType.novelette.displayName,
                    remaining: subscriptionManager.remaining(for: .novelette),
                    granted: subscriptionManager.granted(for: .novelette)
                )
                Divider().overlay(WPColor.amber.opacity(0.3))
                EntitlementRow(
                    symbol: "photo",
                    title: "Cover Art",
                    remaining: subscriptionManager.coverArtRemaining,
                    granted: subscriptionManager.coverArtGrantedTotal
                )
            }
            .padding(.top, 4)

            NavigationLink(value: SettingsRowKind.upgradePlans) {
                Text(ownsAnyPaidPlan ? "Add or Change Plans" : "Upgrade")
                    .font(.wpSans(13.5, weight: .bold))
                    .foregroundStyle(WPColor.onAccent)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(WPColor.amberDeep, in: Capsule())
            }
            .buttonStyle(.plain)
            .padding(.top, 6)

            RedeemCodeButton()
                .frame(maxWidth: .infinity)
                .padding(.top, 2)
        }
        .padding(16)
        .background(WPColor.amberTint, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(WPColor.amber.opacity(0.5), lineWidth: 1.5))
    }
}
