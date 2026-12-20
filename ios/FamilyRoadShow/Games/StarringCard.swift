import SwiftUI

/// "Starring": the players in a game (not the stand-ins), each name with its part, as on a 70s game show's opening card. Shown when the wheel
/// lands, and on a saved game's intro before it is read or heard.
struct StarringCard: View {
    let cast: [GameCastMember]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Starring")
                .font(.wpSans(12, weight: .bold))
                .textCase(.uppercase)
                .tracking(1.4)
                .foregroundStyle(WPColor.amberDeep)
            ForEach(cast.starring, id: \.self) { member in
                (Text(member.name).font(.wpSans(14.5, weight: .bold)).foregroundStyle(member.isPlayer ? WPColor.ink : WPColor.inkSoft)
                 + Text(" as \(member.part)").font(.wpSans(13.5)).foregroundStyle(WPColor.inkSoft))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(WPColor.paper, in: RoundedRectangle(cornerRadius: WPMetrics.cardRadius, style: .continuous))
    }
}

/// Opened by tapping a game in My Games: the title, the trip and the Starring card, then Read It or Listen in Audio
/// Mode. (A game still in progress will resume from here once games can be paused; every saved game is finished today.)
struct GameIntroSheet: View {
    let gameID: RoadGame.ID
    var onRead: () -> Void
    var onListen: () -> Void

    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var trips = TripStore.shared
    @State private var confirmDelete = false
    @State private var showShare = false

    private var game: RoadGame? { appState.story(with: gameID) }

    var body: some View {
        VStack(spacing: 0) {
            SheetGrabber()
            if let game {
                ScrollView {
                    VStack(spacing: 12) {
                        Text(game.gameType.displayName)
                            .font(.wpSans(13, weight: .bold))
                            .textCase(.uppercase)
                            .tracking(1.2)
                            .foregroundStyle(WPColor.tealDeep)
                            .padding(.top, 8)
                        Text(game.title)
                            .font(.wpSerif(28, weight: .bold))
                            .foregroundStyle(WPColor.ink)
                            .multilineTextAlignment(.center)
                        if let trip = game.tripID.flatMap({ trips.trip(id: $0) }) {
                            Label(trip.name, systemImage: trip.kind.systemImage)
                                .font(.wpSans(13.5, weight: .semibold))
                                .foregroundStyle(WPColor.inkSoft)
                        }
                        if let cast = game.cast, !cast.isEmpty {
                            StarringCard(cast: cast)
                        }
                    }
                    .padding(.horizontal, 24)
                }

                VStack(spacing: 10) {
                    PrimaryPillButton(title: "Read It", systemImage: "book.fill", action: onRead)
                    SecondaryPillButton(title: "Listen in Audio Mode", systemImage: "headphones", action: onListen)
                    // A finished game can be shared: PDF, cover only, or a keepsake (ShareExportSheet).
                    if game.isComplete {
                        SecondaryPillButton(title: "Share", systemImage: "square.and.arrow.up") { showShare = true }
                    }
                    Button("Delete Game", role: .destructive) { confirmDelete = true }
                        .font(.wpSans(13, weight: .semibold))
                        .foregroundStyle(WPColor.error)
                        .padding(.top, 2)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 16)
            }
        }
        .background(WPColor.cream.ignoresSafeArea())
        .sheet(isPresented: $showShare) {
            ShareExportSheet(storyID: gameID)
                .presentationDetents([.large])
                .presentationDragIndicator(.hidden)
        }
        .confirmationDialog("Delete this game?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete Game", role: .destructive) {
                appState.deleteStory(gameID)
                dismiss()
            }
        } message: {
            Text("It moves to Recently Deleted in Settings, where you can restore it for \(AppState.recentlyDeletedRetentionDays) days.")
        }
    }
}
