import SwiftUI

/// Setup step 2: who's playing. Everyone is picked by default the first time; after that, the people from the last
/// game. "Add a player" stays at the top, and a new player is picked as soon as they are saved.
struct PlayerPickerStep: View {
    @Binding var selectedPlayerIDs: Set<Player.ID>
    var onContinue: () -> Void

    @ObservedObject private var store = PlayerStore.shared
    @State private var showNewPlayer = false
    @State private var editingPlayer: Player?

    /// Only players that still exist count (one may have been deleted while editing).
    private var validSelection: [Player] { store.players.filter { selectedPlayerIDs.contains($0.id) } }
    private var allSelected: Bool { !store.players.isEmpty && validSelection.count == store.players.count }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Who's playing?")
                        .font(.wpSerif(26, weight: .bold))
                        .foregroundStyle(WPColor.ink)
                    Text(introText)
                        .font(.wpSans(13.5))
                        .foregroundStyle(WPColor.inkSoft)
                        .padding(.bottom, 4)

                    AddPlayerButton { showNewPlayer = true }

                    if store.players.count > 1 {
                        Button(allSelected ? "Clear all" : "Everyone") {
                            selectedPlayerIDs = allSelected ? [] : Set(store.players.map(\.id))
                        }
                        .font(.wpSans(13.5, weight: .semibold))
                        .foregroundStyle(WPColor.amberDeep)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                    }

                    ForEach(store.players) { player in
                        PlayerPickRow(player: player, isSelected: selectedPlayerIDs.contains(player.id),
                                      onToggle: { toggle(player.id) },
                                      onEdit: { editingPlayer = player })
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
            }

            PrimaryPillButton(title: continueTitle, systemImage: "arrow.right") {
                store.lastSelection = validSelection.map(\.id)
                onContinue()
            }
            .disabled(validSelection.isEmpty)
            .opacity(validSelection.isEmpty ? 0.45 : 1)
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
        }
        .onAppear {
            store.ensureOwner()
            guard validSelection.isEmpty else { return }
            let last = Set(store.lastSelection).intersection(store.players.map(\.id))
            selectedPlayerIDs = last.isEmpty ? Set(store.players.map(\.id)) : last
        }
        .sheet(isPresented: $showNewPlayer) {
            PlayerEditorView(existing: nil) { saved in selectedPlayerIDs.insert(saved.id) }
        }
        .sheet(item: $editingPlayer) { player in
            PlayerEditorView(existing: player)
        }
    }

    /// Tells the owner they're already in the list, so they don't add themselves again.
    private var introText: String {
        let others = store.players.filter { !$0.isMe }
        let you = store.me.map { $0.name.trimmedText.isEmpty ? "You're" : "You're in as \($0.name)," } ?? "You're"
        if others.isEmpty {
            return "\(you) already a player (from My Profile). Add everyone else in the car once, and the host will call each player by name."
        }
        return "\(you) already a player (from My Profile). Tap to pick who's in this game."
    }

    private var continueTitle: String {
        switch validSelection.count {
        case 0: return "Pick at least one player"
        case 1: return "Continue with 1 player"
        default: return "Continue with \(validSelection.count) players"
        }
    }

    private func toggle(_ id: Player.ID) {
        if selectedPlayerIDs.contains(id) { selectedPlayerIDs.remove(id) } else { selectedPlayerIDs.insert(id) }
    }
}

/// One player in the picker: tap to pick or unpick, pencil to edit.
private struct PlayerPickRow: View {
    let player: Player
    let isSelected: Bool
    var onToggle: () -> Void
    var onEdit: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 22))
                .foregroundStyle(isSelected ? WPColor.amberDeep : WPColor.inkFaint)
            PlayerAvatar(player: player, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(player.displayName)
                    .font(.wpSans(16, weight: .bold))
                    .foregroundStyle(WPColor.ink)
                Text(player.ageLabel)
                    .font(.wpSans(12.5))
                    .foregroundStyle(WPColor.inkSoft)
            }
            Spacer(minLength: 0)
            Button(action: onEdit) {
                Image(systemName: "pencil")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(WPColor.inkSoft)
                    .frame(width: 36, height: 36)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Edit \(player.displayName)")
        }
        .padding(12)
        .background(WPColor.paper, in: RoundedRectangle(cornerRadius: WPMetrics.cardRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: WPMetrics.cardRadius, style: .continuous)
            .stroke(isSelected ? WPColor.amberDeep : WPColor.line, lineWidth: isSelected ? 2 : 1.5))
        .contentShape(Rectangle())
        .onTapGesture(perform: onToggle)
    }
}
