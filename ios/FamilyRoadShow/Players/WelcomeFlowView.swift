import SwiftUI

/// The first-launch welcome, shown once: (1) you, (2) everyone else who plays, (3) a first trip. Every step can be
/// skipped, but setting up in advance is recommended: the host calls players by name, and Surprise Me needs a trip.
struct WelcomeFlowView: View {
    private enum Step { case me, players, trip }

    @State private var step: Step = .me
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Group {
            switch step {
            case .me:
                PlayerEditorView(existing: PlayerStore.shared.me, isFirstLaunch: true,
                                 onSaved: { _ in withAnimation { step = .players } },
                                 onSkip: { withAnimation { step = .players } })
            case .players:
                WelcomePlayersStep(onNext: { withAnimation { step = .trip } })
            case .trip:
                WelcomeTripStep(onDone: { dismiss() })
            }
        }
        .transition(.opacity)
    }
}

/// Step 2: add the other players, the same way as the setup's "Who's playing?" step (the same editor and rows).
private struct WelcomePlayersStep: View {
    var onNext: () -> Void

    @ObservedObject private var store = PlayerStore.shared
    @State private var showNewPlayer = false
    @State private var editingPlayer: Player?

    private var others: [Player] { store.players.filter { !$0.isMe } }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Step 2 of 3")
                            .font(.wpSans(12.5, weight: .semibold))
                            .foregroundStyle(WPColor.tealDeep)
                        Text("Who else plays?")
                            .font(.wpSerif(26, weight: .bold))
                            .foregroundStyle(WPColor.ink)
                        Text("Add the family and friends you'll play with: kids, grown-ups, the regulars in the car. Add each person once and pick who's in at the start of every game (up to four players a game). Optional, but it makes every game better: the host calls each player by name and picks words that fit their age.")
                            .font(.wpSans(13.5))
                            .foregroundStyle(WPColor.inkSoft)
                            .padding(.bottom, 4)

                        AddPlayerButton { showNewPlayer = true }

                        ForEach(store.players) { player in
                            WelcomePlayerRow(player: player) { if !player.isMe { editingPlayer = player } }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 16)
                }

                PrimaryPillButton(title: others.isEmpty ? "Just me for now" : "Continue with \(others.count + 1) players",
                                  systemImage: "arrow.right", action: onNext)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 16)
            }
            .background(WPColor.cream.ignoresSafeArea())
            .navigationTitle("Join the Show")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Skip for now", action: onNext)
                }
            }
            .onAppear { store.ensureOwner() }
            .sheet(isPresented: $showNewPlayer) {
                PlayerEditorView(existing: nil)
            }
            .sheet(item: $editingPlayer) { player in
                PlayerEditorView(existing: player)
            }
        }
        .tint(WPColor.amberDeep)
    }
}

private struct WelcomePlayerRow: View {
    let player: Player
    var onEdit: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            PlayerAvatar(player: player, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(player.displayName)
                    .font(.wpSans(16, weight: .bold))
                    .foregroundStyle(WPColor.ink)
                Text(player.isMe ? "You" : player.ageLabel)
                    .font(.wpSans(12.5))
                    .foregroundStyle(WPColor.inkSoft)
            }
            Spacer(minLength: 0)
            if !player.isMe {
                Image(systemName: "pencil")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(WPColor.inkSoft)
            }
        }
        .padding(12)
        .background(WPColor.paper, in: RoundedRectangle(cornerRadius: WPMetrics.cardRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: WPMetrics.cardRadius, style: .continuous).stroke(WPColor.line, lineWidth: 1.5))
        .contentShape(Rectangle())
        .onTapGesture(perform: onEdit)
    }
}

/// Step 3: at least one trip, suggested as the daily commute (everyone has one). Surprise Me starts on the latest trip,
/// so it needs at least one.
private struct WelcomeTripStep: View {
    var onDone: () -> Void

    @ObservedObject private var store = TripStore.shared
    @State private var newTripKind: TripKind?
    @State private var editingTrip: Trip?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Step 3 of 3")
                            .font(.wpSans(12.5, weight: .semibold))
                            .foregroundStyle(WPColor.tealDeep)
                        Text("Add your first trip")
                            .font(.wpSerif(26, weight: .bold))
                            .foregroundStyle(WPColor.ink)
                        Text("Family Road Show plays anywhere you're on the go: a road trip, the daily commute or school run, a workout or a hike. The host works your trip into every game, and Surprise Me starts a game on your latest trip in one tap. Your daily commute is a great first one.")
                            .font(.wpSans(13.5))
                            .foregroundStyle(WPColor.inkSoft)
                            .padding(.bottom, 4)

                        Button { newTripKind = .commute } label: {
                            WelcomeChoice(kind: .commute, title: "Add my daily commute",
                                          subtitle: "The school run, the drive to work, the bus or train", highlighted: true)
                        }
                        .buttonStyle(.plain)

                        HStack(spacing: 10) {
                            ForEach([TripKind.roadTrip, .workout, .hike]) { kind in
                                Button { newTripKind = kind } label: {
                                    VStack(spacing: 6) {
                                        Image(systemName: kind.systemImage)
                                            .font(.system(size: 20))
                                            .foregroundStyle(WPColor.tealDeep)
                                        Text(kind.label)
                                            .font(.wpSans(13, weight: .semibold))
                                            .foregroundStyle(WPColor.ink)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 14)
                                    .background(WPColor.paper, in: RoundedRectangle(cornerRadius: WPMetrics.cardRadius, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: WPMetrics.cardRadius, style: .continuous).stroke(WPColor.line, lineWidth: 1.5))
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        if !store.trips.isEmpty {
                            Text("Your trips")
                                .font(.wpSans(13, weight: .bold))
                                .foregroundStyle(WPColor.inkSoft)
                                .padding(.top, 8)
                            ForEach(store.trips) { trip in
                                HStack(spacing: 12) {
                                    Image(systemName: trip.kind.systemImage)
                                        .foregroundStyle(WPColor.tealDeep)
                                        .frame(width: 28)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(trip.name)
                                            .font(.wpSans(15, weight: .bold))
                                            .foregroundStyle(WPColor.ink)
                                        Text(trip.summary)
                                            .font(.wpSans(12.5))
                                            .foregroundStyle(WPColor.inkSoft)
                                            .lineLimit(2)
                                    }
                                    Spacer(minLength: 0)
                                    Image(systemName: "pencil")
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundStyle(WPColor.inkSoft)
                                }
                                .padding(12)
                                .background(WPColor.paper, in: RoundedRectangle(cornerRadius: WPMetrics.cardRadius, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: WPMetrics.cardRadius, style: .continuous).stroke(WPColor.line, lineWidth: 1.5))
                                .contentShape(Rectangle())
                                .onTapGesture { editingTrip = trip }
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 16)
                }

                PrimaryPillButton(title: store.trips.isEmpty ? "Add a trip later" : "Let's Play",
                                  systemImage: store.trips.isEmpty ? "clock" : "sparkle", action: onDone)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 16)
            }
            .background(WPColor.cream.ignoresSafeArea())
            .navigationTitle("Join the Show")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Skip for now", action: onDone)
                }
            }
            .sheet(item: $newTripKind) { kind in
                TripEditorView(existing: nil, initialKind: kind)
            }
            .sheet(item: $editingTrip) { trip in
                TripEditorView(existing: trip)
            }
        }
        .tint(WPColor.amberDeep)
    }
}

private struct WelcomeChoice: View {
    let kind: TripKind
    let title: String
    let subtitle: String
    var highlighted = false

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: kind.systemImage)
                .font(.system(size: 22))
                .foregroundStyle(highlighted ? WPColor.onAccent : WPColor.tealDeep)
                .frame(width: 44, height: 44)
                .background(highlighted ? WPColor.amberDeep : WPColor.cream, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.wpSans(16, weight: .bold))
                    .foregroundStyle(WPColor.ink)
                Text(subtitle)
                    .font(.wpSans(12.5))
                    .foregroundStyle(WPColor.inkSoft)
            }
            Spacer(minLength: 0)
            Image(systemName: "plus.circle.fill")
                .font(.system(size: 20))
                .foregroundStyle(WPColor.amberDeep)
        }
        .padding(14)
        .background(WPColor.paper, in: RoundedRectangle(cornerRadius: WPMetrics.cardRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: WPMetrics.cardRadius, style: .continuous)
            .stroke(highlighted ? WPColor.amberDeep : WPColor.line, lineWidth: highlighted ? 2 : 1.5))
    }
}
