import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var subscriptionManager: SubscriptionManager
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var cloudSync: CloudSyncManager
    @EnvironmentObject private var userProfile: UserProfile
    @ObservedObject private var trips = TripStore.shared
    @ObservedObject private var players = PlayerStore.shared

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
    private var rows: [Row] { tripRows + baseRows }

    /// "Players" and "My Trips", first in the list: manage players (you included; My Profile is your player) and saved
    /// trips outside game setup. Each value is the count.
    private var tripRows: [Row] {
        [Row(kind: .players, symbol: "person.3", title: "Players", value: players.players.isEmpty ? nil : "\(players.players.count)"),
         Row(kind: .myTrips, symbol: "car", title: "My Trips", value: trips.trips.isEmpty ? nil : "\(trips.trips.count)")]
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
                case .myTrips: MyTripsView()
                case .players: PlayersView()
                }
            }
        }
    }

    /// Custom Cover Art and Keepsakes: covers left, and the way to the packs.
    private var proCard: some View {
        let bought = !subscriptionManager.activePlanIDs.isEmpty
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles").foregroundStyle(WPColor.amberDeep)
                Text("Custom Cover Art and Keepsakes")
                    .font(.wpSans(15, weight: .bold))
                    .foregroundStyle(WPColor.ink)
            }
            Text(bought
                 ? "\(subscriptionManager.coverArtRemaining) of \(subscriptionManager.coverArtGrantedTotal) custom covers left. Each one unlocks every keepsake for its game, as often as you like."
                 : "Give your games their own covers starring your friends and family, and turn them into keepsakes like the Road Show Gazette. Games and PDFs are always free.")
                .font(.wpSans(12.5))
                .foregroundStyle(WPColor.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(subscriptionManager.activePlans.filter { !$0.isFree }) { plan in
                Text(plan.displayName + (subscriptionManager.expiryLabel(for: plan.id).map { ", \($0)" } ?? ""))
                    .font(.wpSans(12, weight: .semibold))
                    .foregroundStyle(WPColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }

            NavigationLink(value: SettingsRowKind.upgradePlans) {
                Text(bought ? "Add or Change Plans" : "See Cover Art Plans")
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
