import SwiftUI

/// Cards about iCloud Sync. iCloud Sync is on by default, so the `.notice` card (an OK / Turn Off question for
/// existing readers) is no longer shown anywhere; it is kept only in case a question is wanted again.
///  - `.restoring`: at the top of My Stories after a reinstall or on a new iPhone, "Restoring your stories" while
///    they come back from iCloud.
struct ICloudSyncNoticeCard: View {
    enum Kind { case notice, restoring }

    let kind: Kind
    @EnvironmentObject private var sync: CloudSyncManager
    @State private var busy = false

    var body: some View {
        if kind == .notice, sync.noticePending {
            card {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Your stories can now sync with iCloud")
                        .font(.wpSans(15, weight: .bold))
                        .foregroundStyle(WPColor.ink)
                    Text("Family Road Show can keep your stories, covers and plan usage the same on all your devices, and bring them back if you ever reinstall the app. They are stored in your own iCloud account, not on a Three Coves server. A backup copy of your library is saved on this iPhone first. You can change this any time in Settings > iCloud Sync.")
                        .font(.wpSans(12.5))
                        .foregroundStyle(WPColor.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 10) {
                        Button {
                            answer(on: true)
                        } label: {
                            Text("OK")
                                .font(.wpSans(14, weight: .semibold))
                                .foregroundStyle(WPColor.onAccent)
                                .padding(.horizontal, 26)
                                .padding(.vertical, 10)
                                .background(WPColor.amberDeep, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        Button {
                            answer(on: false)
                        } label: {
                            Text("Turn Off")
                                .font(.wpSans(14, weight: .semibold))
                                .foregroundStyle(WPColor.amberDeep)
                                .padding(.horizontal, 20)
                                .padding(.vertical, 10)
                                .background(WPColor.amberTint, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                    .disabled(busy)
                }
            }
        } else if kind == .restoring, sync.status == .restoring {
            card {
                HStack(spacing: 10) {
                    ProgressView()
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Restoring your stories")
                            .font(.wpSans(14.5, weight: .bold))
                            .foregroundStyle(WPColor.ink)
                        Text("They're coming back from your iCloud. This can take a minute.")
                            .font(.wpSans(12.5))
                            .foregroundStyle(WPColor.inkSoft)
                    }
                }
            }
        }
    }

    private func answer(on: Bool) {
        busy = true
        Task {
            if on { await sync.turnOn() } else { await sync.turnOff() }
            busy = false
        }
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(WPColor.paper, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(WPColor.line, lineWidth: 1.5))
    }
}
