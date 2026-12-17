import SwiftUI

struct AudioModeExplainerView: View {
    var storyID: RoadGame.ID
    var onLetsGo: () -> Void

    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var nav: NavCoordinator

    private struct Row: Identifiable {
        let id = UUID()
        let icon: String
        let title: String
        let subtitle: String
    }

    private let rows: [Row] = [
        Row(icon: "speaker.wave.2.fill", title: "Your host runs the game out loud", subtitle: "Every question, every turn and the big finish, spoken for the whole car"),
        Row(icon: "mic.fill", title: "Just say your answer", subtitle: "No typing. The host calls each player by name, so say your word when it's your turn"),
        Row(icon: "hand.tap.fill", title: "Hands-free, with big simple controls", subtitle: "Nothing to read. Glance at the screen only if you want to"),
        Row(icon: "lock.open.fill", title: "Keep your phone unlocked", subtitle: "Your screen stays on by default while you use Audio Only Mode. If you lock your phone, the host's voice and your spoken answers may not work reliably.")
    ]

    var body: some View {
        ZStack {
            WPColor.cream.ignoresSafeArea()

            // Top-aligned rather than pinned to the bottom of the screen —
            // a bottom-anchored card left a large empty stretch of plain
            // background above it on anything but the shortest phones.
            // Wrapped in a ScrollView as cheap insurance against overflow
            // on smaller devices now that nothing is pushing it down to
            // compensate.
            ScrollView {
                VStack(spacing: 0) {
                    // No SheetGrabber here — that capsule reads as "drag to
                    // dismiss," which fit when this content sat inside a
                    // bottom-anchored card, but not now that it's plain
                    // top-aligned content inside a full-screen cover with
                    // its own explicit back button.
                    VStack(spacing: 3) {
                        Text("Audio Only Mode")
                            .font(.wpSerif(21, weight: .semibold))
                        Text("How Family Road Show plays with just your voices")
                            .font(.wpSans(12.5))
                            .foregroundStyle(WPColor.inkSoft)
                    }
                    .padding(.bottom, 16)

                    VStack(spacing: 12) {
                        ForEach(rows) { row in
                            HStack(spacing: 14) {
                                Image(systemName: row.icon)
                                    .foregroundStyle(WPColor.tealDeep)
                                    .frame(width: 38, height: 38)
                                    .background(WPColor.paper, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(WPColor.line, lineWidth: 1.5))
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(row.title).font(.wpSans(14, weight: .bold)).foregroundStyle(WPColor.ink)
                                    Text(row.subtitle).font(.wpSans(11.5)).foregroundStyle(WPColor.inkSoft)
                                }
                                Spacer()
                            }
                        }
                    }
                    .padding(.bottom, 18)

                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: "eye")
                            .foregroundStyle(WPColor.amberDeep)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Stay aware of your surroundings")
                                .font(.wpSans(13, weight: .bold))
                                .foregroundStyle(WPColor.ink)
                            Text("Great for the car, a walk or a hike. Drivers, keep your eyes on the road, and everyone stay mindful of traffic, trails and the people around you.")
                                .font(.wpSans(11.5))
                                .foregroundStyle(WPColor.inkSoft)
                        }
                    }
                    .padding(12)
                    .background(WPColor.amberTint, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(WPColor.amber.opacity(0.5), lineWidth: 1.5))
                    .padding(.bottom, 18)

                    PrimaryPillButton(title: "Let's Go", systemImage: "sparkle", action: onLetsGo)
                }
                .padding(.horizontal, 24)
                // Clears the back chevron overlaid in the top-leading corner.
                .padding(.top, 52)
                .padding(.bottom, 24)
            }
        }
        .overlay(alignment: .topLeading) {
            // A single back chevron, consistent with every other Audio Mode
            // screen — this used to be a separate "X" close button, which
            // just duplicated what the back button already does.
            Button { nav.dismissAudioMode() } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(WPColor.ink)
                    .frame(width: 32, height: 32)
                    .background(WPColor.paper, in: Circle())
                    .overlay(Circle().stroke(WPColor.line, lineWidth: 1.5))
            }
            .padding(.top, 16)
            .padding(.leading, 20)
        }
    }
}
