import SwiftUI

/// Setup step 2: who's playing. Everyone is picked by default the first time; after that, the people from the last
/// game. "Add a player" stays at the top, and a new player is picked as soon as they are saved.
struct PlayerPickerStep: View {
    @Binding var selectedPlayerIDs: Set<Player.ID>
    var onContinue: () -> Void

    @ObservedObject private var store = PlayerStore.shared
    @State private var showNewPlayer = false
    @State private var editingPlayer: Player?

    /// Only players that still exist count (one may have been deleted while editing). The owner (`isMe`) is always in.
    private var validSelection: [Player] { store.players.filter { $0.isMe || selectedPlayerIDs.contains($0.id) } }
    private var allSelected: Bool { !store.players.isEmpty && validSelection.count == store.players.count }
    private var ownerIDs: Set<Player.ID> { Set(store.players.filter(\.isMe).map(\.id)) }
    /// A game has 1 to 4 players (every game's story has a cast of four; parts with no player get a stand-in).
    static let maxPlayers = SillyStoryTemplate.castSize
    private var isFull: Bool { validSelection.count >= Self.maxPlayers }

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

                    if store.players.count > 1 && store.players.count <= Self.maxPlayers {
                        Button(allSelected ? "Clear all" : "Everyone") {
                            selectedPlayerIDs = allSelected ? ownerIDs : Set(store.players.map(\.id))
                        }
                        .font(.wpSans(13.5, weight: .semibold))
                        .foregroundStyle(WPColor.amberDeep)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                    }

                    ForEach(store.players) { player in
                        let picked = player.isMe || selectedPlayerIDs.contains(player.id)
                        PlayerPickRow(player: player, isSelected: picked, isAvailable: picked || !isFull,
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
            guard selectedPlayerIDs.isDisjoint(with: store.players.map(\.id)) else { return }
            let last = Set(store.lastSelection).intersection(store.players.map(\.id))
            let start = last.isEmpty ? Set(store.players.map(\.id)) : last
            // The owner first, then others in list order, up to the limit.
            let ordered = store.players.filter { $0.isMe } + store.players.filter { !$0.isMe && start.contains($0.id) }
            selectedPlayerIDs = Set(ordered.prefix(Self.maxPlayers).map(\.id))
        }
        .sheet(isPresented: $showNewPlayer) {
            PlayerEditorView(existing: nil) { saved in if !isFull { selectedPlayerIDs.insert(saved.id) } }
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
        return "\(you) always in the game. Pick up to \(Self.maxPlayers - 1) more to play with you."
    }

    private var continueTitle: String {
        switch validSelection.count {
        case 0: return "Pick at least one player"
        case 1: return "Continue with just you"
        default: return "Continue with \(validSelection.count) players"
        }
    }

    private func toggle(_ id: Player.ID) {
        guard !ownerIDs.contains(id) else { return }
        if selectedPlayerIDs.contains(id) { selectedPlayerIDs.remove(id) } else if !isFull { selectedPlayerIDs.insert(id) }
    }
}

/// One player in the picker: tap to pick or unpick, pencil to edit. The owner is always picked and can't be unpicked.
private struct PlayerPickRow: View {
    let player: Player
    let isSelected: Bool
    /// False when the game is already full and this player isn't in it.
    var isAvailable: Bool = true
    var onToggle: () -> Void
    var onEdit: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: player.isMe ? "lock.circle.fill" : (isSelected ? "checkmark.circle.fill" : "circle"))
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
        .opacity(isAvailable ? 1 : 0.5)
        .onTapGesture { if !player.isMe { onToggle() } }
        .accessibilityHint(player.isMe ? "You're always in the game" : "")
    }
}
