import SwiftUI

/// A game's setup, one step at a time: trip, then players (step 5), then category (step 7). Steps not built yet show
/// a short "coming next" note.
struct GameSetupView: View {
    let gameType: GameType

    private enum Step { case trip, players }

    @State private var step: Step = .trip
    @State private var selectedTripID: Trip.ID?
    @ObservedObject private var trips = TripStore.shared

    var body: some View {
        Group {
            switch step {
            case .trip:
                TripPickerStep(selectedTripID: $selectedTripID) { step = .players }
            case .players:
                comingNext
            }
        }
        .background(WPColor.cream.ignoresSafeArea())
        .navigationTitle(gameType.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(step != .trip)
        .toolbar {
            if step != .trip {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        step = .trip
                    } label: {
                        Label("Trip", systemImage: "chevron.left")
                    }
                }
            }
        }
    }

    /// Placeholder for the steps after the trip, until step 5 (players) and step 7 (category) build them.
    private var comingNext: some View {
        VStack(spacing: 12) {
            Image(systemName: "person.3.fill")
                .font(.system(size: 36))
                .foregroundStyle(WPColor.amberDeep)
            if let id = selectedTripID, let trip = trips.trip(id: id) {
                Text(trip.name)
                    .font(.wpSerif(24, weight: .bold))
                    .foregroundStyle(WPColor.ink)
                Text(trip.summary)
                    .font(.wpSans(13.5))
                    .foregroundStyle(WPColor.inkSoft)
                    .multilineTextAlignment(.center)
            }
            Text("Next: pick who's playing, then a category.")
                .font(.wpSans(14))
                .foregroundStyle(WPColor.inkSoft)
                .multilineTextAlignment(.center)
                .padding(.top, 8)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
