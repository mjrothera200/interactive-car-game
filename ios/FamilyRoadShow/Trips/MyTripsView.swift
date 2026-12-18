import SwiftUI

/// Settings > My Trips: add, edit and delete saved trips and everyday drives, outside of game setup. Uses the same
/// store and editor as the setup's trip step, so a change here shows up there too.
struct MyTripsView: View {
    @ObservedObject private var store = TripStore.shared
    @State private var showNewTrip = false
    @State private var editingTrip: Trip?
    @State private var tripPendingDelete: Trip?

    var body: some View {
        SettingsDetailScaffold(title: "My Trips") {
            Text("Road trips and everyday drives, like the school run or your commute. Add each one once and pick it when you start a game.")
                .font(.wpSans(13.5))
                .foregroundStyle(WPColor.inkSoft)

            Button {
                showNewTrip = true
            } label: {
                Label("Add a trip: road trip, commute, workout or hike", systemImage: "plus.circle.fill")
                    .font(.wpSans(15, weight: .semibold))
                    .foregroundStyle(WPColor.amberDeep)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(WPColor.paper, in: RoundedRectangle(cornerRadius: WPMetrics.cardRadius, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: WPMetrics.cardRadius, style: .continuous)
                        .stroke(WPColor.line, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
            }
            .buttonStyle(.plain)

            if store.trips.isEmpty {
                Text("No trips yet.")
                    .font(.wpSans(13.5))
                    .foregroundStyle(WPColor.inkFaint)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
            }

            ForEach(store.trips) { trip in
                HStack(spacing: 12) {
                    Image(systemName: trip.kind.systemImage)
                        .font(.system(size: 18))
                        .foregroundStyle(WPColor.tealDeep)
                        .frame(width: 28)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(trip.name)
                            .font(.wpSans(16, weight: .bold))
                            .foregroundStyle(WPColor.ink)
                        Text(trip.summary)
                            .font(.wpSans(12.5))
                            .foregroundStyle(WPColor.inkSoft)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 0)
                    Menu {
                        Button {
                            editingTrip = trip
                        } label: {
                            Label("Edit", systemImage: "pencil")
                        }
                        Button(role: .destructive) {
                            tripPendingDelete = trip
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.system(size: 20))
                            .foregroundStyle(WPColor.inkSoft)
                            .frame(width: 36, height: 36)
                    }
                    .accessibilityLabel("Options for \(trip.name)")
                }
                .padding(14)
                .background(WPColor.paper, in: RoundedRectangle(cornerRadius: WPMetrics.cardRadius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: WPMetrics.cardRadius, style: .continuous).stroke(WPColor.line, lineWidth: 1.5))
                .contentShape(Rectangle())
                .onTapGesture { editingTrip = trip }
            }
        }
        .sheet(isPresented: $showNewTrip) {
            TripEditorView(existing: nil)
        }
        .sheet(item: $editingTrip) { trip in
            TripEditorView(existing: trip)
        }
        .confirmationDialog("Delete \(tripPendingDelete?.name ?? "this trip")?",
                            isPresented: Binding(get: { tripPendingDelete != nil }, set: { if !$0 { tripPendingDelete = nil } }),
                            titleVisibility: .visible) {
            Button("Delete Trip", role: .destructive) {
                if let trip = tripPendingDelete { store.delete(trip.id) }
                tripPendingDelete = nil
            }
            Button("Cancel", role: .cancel) { tripPendingDelete = nil }
        } message: {
            Text("This can't be undone.")
        }
    }
}
