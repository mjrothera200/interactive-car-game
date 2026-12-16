import SwiftUI

/// Settings > Players: add, edit and delete the family's players outside of game setup. Same store and editor as the
/// setup's "Who's playing?" step.
struct PlayersView: View {
    @ObservedObject private var store = PlayerStore.shared
    @State private var showNewPlayer = false
    @State private var editingPlayer: Player?

    var body: some View {
        SettingsDetailScaffold(title: "Players") {
            Text("Everyone who plays. Add each person once, then pick who's in when you start a game.")
                .font(.wpSans(13.5))
                .foregroundStyle(WPColor.inkSoft)

            AddPlayerButton { showNewPlayer = true }

            if store.players.isEmpty {
                Text("No players yet.")
                    .font(.wpSans(13.5))
                    .foregroundStyle(WPColor.inkFaint)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
            }

            ForEach(store.players) { player in
                HStack(spacing: 12) {
                    PlayerAvatar(player: player)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(player.displayName)
                            .font(.wpSans(16, weight: .bold))
                            .foregroundStyle(WPColor.ink)
                        Text(player.ageLabel)
                            .font(.wpSans(12.5))
                            .foregroundStyle(WPColor.inkSoft)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(WPColor.inkFaint)
                }
                .padding(14)
                .background(WPColor.paper, in: RoundedRectangle(cornerRadius: WPMetrics.cardRadius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: WPMetrics.cardRadius, style: .continuous).stroke(WPColor.line, lineWidth: 1.5))
                .contentShape(Rectangle())
                .onTapGesture { editingPlayer = player }
            }
        }
        .sheet(isPresented: $showNewPlayer) {
            PlayerEditorView(existing: nil)
        }
        .sheet(item: $editingPlayer) { player in
            PlayerEditorView(existing: player)
        }
    }
}

/// The dashed "Add a player" button used by the Players screen and the setup step.
struct AddPlayerButton: View {
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Label("Add a player", systemImage: "person.crop.circle.badge.plus")
                .font(.wpSans(15, weight: .semibold))
                .foregroundStyle(WPColor.amberDeep)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background(WPColor.paper, in: RoundedRectangle(cornerRadius: WPMetrics.cardRadius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: WPMetrics.cardRadius, style: .continuous)
                    .stroke(WPColor.line, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
        }
        .buttonStyle(.plain)
    }
}
