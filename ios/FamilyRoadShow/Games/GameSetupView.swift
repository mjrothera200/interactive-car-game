import SwiftUI

/// A game's setup, one step at a time: trip, then players, then category (step 7). The category step shows a short
/// "coming next" note until it is built.
struct GameSetupView: View {
    let gameType: GameType

    private enum Step { case trip, players, category }

    @State private var step: Step = .trip
    @State private var selectedTripID: Trip.ID?
    @State private var selectedPlayerIDs: Set<Player.ID> = []
    @ObservedObject private var trips = TripStore.shared
    @ObservedObject private var players = PlayerStore.shared

    var body: some View {
        Group {
            switch step {
            case .trip:
                TripPickerStep(selectedTripID: $selectedTripID) { step = .players }
            case .players:
                PlayerPickerStep(selectedPlayerIDs: $selectedPlayerIDs) { step = .category }
            case .category:
                comingNext
            }
        }
        .background(WPColor.cream.ignoresSafeArea())
        .navigationTitle(gameType.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(step != .trip)
        .toolbar {
            if let back = previousStep {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        step = back.step
                    } label: {
                        Label(back.title, systemImage: "chevron.left")
                            .labelStyle(.titleAndIcon)
                    }
                }
            }
        }
    }

    /// Where the back button goes from the current step (the trip step uses the normal back button to the catalog).
    private var previousStep: (step: Step, title: String)? {
        switch step {
        case .trip: return nil
        case .players: return (.trip, "Trip")
        case .category: return (.players, "Players")
        }
    }

    /// Placeholder for the category step, until step 7 builds it. Shows what has been picked so far.
    private var comingNext: some View {
        VStack(spacing: 12) {
            Image(systemName: "square.grid.2x2.fill")
                .font(.system(size: 36))
                .foregroundStyle(WPColor.amberDeep)
            if let id = selectedTripID, let trip = trips.trip(id: id) {
                Text(trip.name)
                    .font(.wpSerif(24, weight: .bold))
                    .foregroundStyle(WPColor.ink)
            }
            Text(players.players.filter { selectedPlayerIDs.contains($0.id) }.map(\.displayName).joined(separator: ", "))
                .font(.wpSans(14, weight: .semibold))
                .foregroundStyle(WPColor.inkSoft)
                .multilineTextAlignment(.center)
            Text("Next: pick a category.")
                .font(.wpSans(14))
                .foregroundStyle(WPColor.inkSoft)
                .padding(.top, 8)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
