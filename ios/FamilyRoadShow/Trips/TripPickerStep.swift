import SwiftUI

/// Setup step 1: pick a saved trip or add a new one. "Add a trip" stays at the top; saved trips follow, the most
/// recently played listed (and selected) first. A trip can be a road trip or an everyday drive (school run, commute).
struct TripPickerStep: View {
    @Binding var selectedTripID: Trip.ID?
    var onContinue: () -> Void

    @ObservedObject private var store = TripStore.shared
    @State private var showNewTrip = false
    @State private var editingTrip: Trip?

    private var selectionIsValid: Bool {
        guard let selectedTripID else { return false }
        return store.trip(id: selectedTripID) != nil
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Which trip?")
                        .font(.wpSerif(26, weight: .bold))
                        .foregroundStyle(WPColor.ink)
                    Text(store.trips.isEmpty
                         ? "A trip can be a big road trip or an everyday drive, like the school run or your commute. Add it once and every game can use it."
                         : "Pick the drive you're on, or add a new one. Everyday drives like the school run count too.")
                        .font(.wpSans(13.5))
                        .foregroundStyle(WPColor.inkSoft)
                        .padding(.bottom, 4)

                    Button {
                        showNewTrip = true
                    } label: {
                        Label("Add a trip or everyday drive", systemImage: "plus.circle.fill")
                            .font(.wpSans(15, weight: .semibold))
                            .foregroundStyle(WPColor.amberDeep)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(16)
                            .background(WPColor.paper, in: RoundedRectangle(cornerRadius: WPMetrics.cardRadius, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: WPMetrics.cardRadius, style: .continuous)
                                .stroke(WPColor.line, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
                    }
                    .buttonStyle(.plain)

                    ForEach(store.trips) { trip in
                        TripRow(trip: trip, isSelected: trip.id == selectedTripID,
                                onSelect: { selectedTripID = trip.id },
                                onEdit: { editingTrip = trip })
                    }

                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
            }

            PrimaryPillButton(title: "Continue", systemImage: "arrow.right") {
                if let selectedTripID { store.markPlayed(selectedTripID) }
                onContinue()
            }
            .disabled(!selectionIsValid)
            .opacity(selectionIsValid ? 1 : 0.45)
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
        }
        .onAppear {
            if !selectionIsValid { selectedTripID = store.trips.first?.id }
        }
        .onChange(of: store.trips) { _, trips in
            // A deleted trip can't stay selected.
            if let id = selectedTripID, !trips.contains(where: { $0.id == id }) { selectedTripID = trips.first?.id }
        }
        .sheet(isPresented: $showNewTrip) {
            TripEditorView(existing: nil) { saved in selectedTripID = saved.id }
        }
        .sheet(item: $editingTrip) { trip in
            TripEditorView(existing: trip)
        }
    }
}

/// One saved trip in the picker: tap to select, pencil to edit.
private struct TripRow: View {
    let trip: Trip
    let isSelected: Bool
    var onSelect: () -> Void
    var onEdit: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 22))
                .foregroundStyle(isSelected ? WPColor.amberDeep : WPColor.inkFaint)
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
            Button(action: onEdit) {
                Image(systemName: "pencil")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(WPColor.inkSoft)
                    .frame(width: 36, height: 36)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Edit \(trip.name)")
        }
        .padding(14)
        .background(WPColor.paper, in: RoundedRectangle(cornerRadius: WPMetrics.cardRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: WPMetrics.cardRadius, style: .continuous)
            .stroke(isSelected ? WPColor.amberDeep : WPColor.line, lineWidth: isSelected ? 2 : 1.5))
        .contentShape(Rectangle())
        .onTapGesture(perform: onSelect)
    }
}
