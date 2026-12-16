import SwiftUI

// MARK: - Settings > iCloud Sync

/// Settings > iCloud Sync: the on/off switch, what sync is doing right now, and the one way to remove stories from
/// iCloud. The wording matches the privacy policy: with sync on, stories are stored in the reader's own iCloud
/// account (Apple's iCloud, not a Three Coves server), and Three Coves cannot see them.
struct ICloudSyncDetailView: View {
    @EnvironmentObject private var sync: CloudSyncManager
    @State private var working = false
    @State private var confirmingRemove = false
    @State private var removeResult: String?

    private var toggleBinding: Binding<Bool> {
        Binding(
            get: { sync.syncOn },
            set: { newValue in
                guard !working else { return }
                working = true
                Task {
                    if newValue { await sync.turnOn() } else { await sync.turnOff() }
                    working = false
                }
            })
    }

    var body: some View {
        SettingsDetailScaffold(title: "iCloud Sync") {
            DetailCard {
                VStack(alignment: .leading, spacing: 10) {
                    Toggle(isOn: toggleBinding) {
                        Text("Sync with iCloud")
                            .font(.wpSans(14.5, weight: .semibold))
                            .foregroundStyle(WPColor.ink)
                    }
                    .tint(WPColor.amberDeep)
                    .disabled(working)

                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: statusSymbol)
                            .foregroundStyle(statusColor)
                            .frame(width: 18)
                        Text(ICloudSyncText.statusLine(for: sync.status, lastSync: sync.lastSync))
                            .font(.wpSans(13, weight: .semibold))
                            .foregroundStyle(WPColor.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Text("Keeps your stories, covers and plan usage the same on every iPhone and iPad signed in to your iCloud. Your stories are stored in your own iCloud account, not on a Three Coves server, and Three Coves cannot see them. They use a little of your iCloud storage.")
                        .font(.wpSans(12))
                        .foregroundStyle(WPColor.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(16)
            }

            if sync.status == .pausedAccountChanged {
                DetailCard {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("The iCloud account changed")
                            .font(.wpSans(14.5, weight: .semibold))
                            .foregroundStyle(WPColor.ink)
                        Text("Sync stopped because a different iCloud account is signed in on this iPhone. Your stories here are untouched. Choose Sync with this account to merge them with the stories in the new account.")
                            .font(.wpSans(12.5))
                            .foregroundStyle(WPColor.inkSoft)
                            .fixedSize(horizontal: false, vertical: true)
                        Button {
                            Task { await sync.resumeWithCurrentAccount() }
                        } label: {
                            Text("Sync with this account")
                                .font(.wpSans(14, weight: .semibold))
                                .foregroundStyle(WPColor.amberDeep)
                                .padding(.horizontal, 18)
                                .padding(.vertical, 11)
                                .background(WPColor.amberTint, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(16)
                }
            }

            DetailCard {
                VStack(alignment: .leading, spacing: 10) {
                    Text("How it works")
                        .font(.wpSans(14.5, weight: .semibold))
                        .foregroundStyle(WPColor.ink)
                    Text("Changes sync in the background. If you continue the same story on two devices at once, the newer version stays as the story and the other is kept as a copy named “(other device)”. A deleted story goes to Recently Deleted for 7 days, on every device, before it is erased. Turning sync off keeps your stories on this iPhone and leaves the copy in iCloud until you remove it below.")
                        .font(.wpSans(12.5))
                        .foregroundStyle(WPColor.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(16)
            }

            DetailCard {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Remove my stories from iCloud")
                        .font(.wpSans(14.5, weight: .semibold))
                        .foregroundStyle(WPColor.ink)
                    Text("Deletes every story, cover and usage number that Family Road Show keeps in your iCloud, and turns sync off. The stories on this iPhone are not touched. Stories on your other devices stay there too, until you remove them from those devices.")
                        .font(.wpSans(12.5))
                        .foregroundStyle(WPColor.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                    Button {
                        confirmingRemove = true
                    } label: {
                        Label("Remove from iCloud", systemImage: "icloud.slash")
                            .font(.wpSans(14, weight: .semibold))
                            .foregroundStyle(WPColor.error)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 11)
                            .background(WPColor.error.opacity(0.1), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(working)
                    if let removeResult {
                        Text(removeResult)
                            .font(.wpSans(12.5, weight: .semibold))
                            .foregroundStyle(WPColor.inkSoft)
                    }
                }
                .padding(16)
            }
        }
        .alert("Remove from iCloud?", isPresented: $confirmingRemove) {
            Button("Cancel", role: .cancel) {}
            Button("Remove", role: .destructive) {
                working = true
                Task {
                    let done = await sync.removeEverythingFromICloud()
                    removeResult = done
                        ? "Removed. Sync is off and your stories stay on this iPhone."
                        : (sync.lastProblem ?? "Couldn't remove your stories from iCloud. Try again.")
                    working = false
                }
            }
        } message: {
            Text("This deletes your Family Road Show data from iCloud and turns sync off. The stories on this iPhone stay.")
        }
    }

    private var statusSymbol: String {
        switch sync.status {
        case .upToDate: return "checkmark.icloud"
        case .syncing, .starting, .restoring: return "arrow.triangle.2.circlepath.icloud"
        case .off, .needsDecision: return "icloud.slash"
        default: return "exclamationmark.icloud"
        }
    }

    private var statusColor: Color {
        switch sync.status {
        case .upToDate: return WPColor.amberDeep
        case .syncing, .starting, .restoring: return WPColor.inkSoft
        case .off, .needsDecision: return WPColor.inkFaint
        default: return WPColor.error
        }
    }
}

/// The sentences iCloud Sync uses to describe itself, shared by Settings and the My Stories card.
enum ICloudSyncText {
    /// The few words shown beside the iCloud Sync row in Settings.
    static func shortLabel(for status: CloudSyncStatus) -> String {
        switch status {
        case .off, .needsDecision: return "Off"
        case .starting, .syncing, .restoring: return "Syncing"
        case .upToDate: return "On"
        case .noAccount, .restricted, .unavailable, .quotaFull, .pausedAccountChanged, .error: return "Needs attention"
        }
    }

    static func statusLine(for status: CloudSyncStatus, lastSync: Date?) -> String {
        switch status {
        case .off:
            return "Off. Your stories stay on this iPhone only."
        case .needsDecision:
            return "Waiting for your answer. Nothing has been sent to iCloud."
        case .starting:
            return "Starting…"
        case .restoring:
            return "Restoring your stories from iCloud…"
        case .syncing:
            return "Syncing…"
        case .upToDate:
            guard let lastSync else { return "Up to date." }
            let when = RelativeDateTimeFormatter().localizedString(for: lastSync, relativeTo: Date())
            return "Up to date. Last synced \(when)."
        case .noAccount:
            return "Not signed in to iCloud. Sign in from the Settings app (your name at the top) and sync starts by itself."
        case .restricted:
            return "iCloud is restricted on this iPhone, for example by Screen Time or a device profile."
        case .unavailable:
            return "iCloud isn't available right now. Sync will try again."
        case .quotaFull:
            return "Your iCloud storage is full, so changes can't sync. Free up space in Settings > your name > iCloud."
        case .pausedAccountChanged:
            return "Paused. The iCloud account on this iPhone changed."
        case .error(let message):
            return "Couldn't sync: \(message) The app will try again."
        }
    }
}

// MARK: - Settings > Recently Deleted

/// Settings > Recently Deleted. A deleted story waits here for 7 days; it can be restored, or erased now. After 7
/// days it is erased for good, on this iPhone and (with iCloud Sync on) in iCloud and on every other device.
struct RecentlyDeletedView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var sync: CloudSyncManager
    @State private var pendingErase: Story?

    private var stories: [Story] {
        appState.recentlyDeleted.sorted { ($0.deletedAt ?? .distantPast) > ($1.deletedAt ?? .distantPast) }
    }

    var body: some View {
        SettingsDetailScaffold(title: "Recently Deleted") {
            Text("Deleted stories stay here for \(AppState.recentlyDeletedRetentionDays) days. After that they are erased for good\(sync.syncOn ? ", from every device and from iCloud" : "").")
                .font(.wpSans(12.5))
                .foregroundStyle(WPColor.inkSoft)
                .fixedSize(horizontal: false, vertical: true)

            if stories.isEmpty {
                DetailCard {
                    Text("No deleted stories.")
                        .font(.wpSans(14))
                        .foregroundStyle(WPColor.inkFaint)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                }
            } else {
                ForEach(stories) { story in
                    DetailCard {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(story.title)
                                .font(.wpSans(14.5, weight: .semibold))
                                .foregroundStyle(WPColor.ink)
                            Text(daysLeftText(for: story))
                                .font(.wpSans(12.5))
                                .foregroundStyle(WPColor.inkSoft)
                            HStack(spacing: 10) {
                                Button {
                                    appState.restoreStory(story.id)
                                } label: {
                                    Label("Restore", systemImage: "arrow.uturn.backward")
                                        .font(.wpSans(14, weight: .semibold))
                                        .foregroundStyle(WPColor.amberDeep)
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 10)
                                        .background(WPColor.amberTint, in: Capsule())
                                }
                                .buttonStyle(.plain)
                                Button {
                                    pendingErase = story
                                } label: {
                                    Label("Delete Now", systemImage: "trash")
                                        .font(.wpSans(14, weight: .semibold))
                                        .foregroundStyle(WPColor.error)
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 10)
                                        .background(WPColor.error.opacity(0.1), in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
        .alert("Delete Now?", isPresented: Binding(get: { pendingErase != nil }, set: { if !$0 { pendingErase = nil } }), presenting: pendingErase) { story in
            Button("Cancel", role: .cancel) {}
            Button("Delete Now", role: .destructive) {
                appState.eraseDeletedStory(story.id)
            }
        } message: { story in
            Text("This permanently deletes “\(story.title)” and everything written in it\(sync.syncOn ? ", from this iPhone and from iCloud" : ""). This can't be undone.")
        }
    }

    private func daysLeftText(for story: Story) -> String {
        let days = appState.daysUntilErased(story)
        switch days {
        case 0: return "Erased today"
        case 1: return "Deletes in 1 day"
        default: return "Deletes in \(days) days"
        }
    }
}
