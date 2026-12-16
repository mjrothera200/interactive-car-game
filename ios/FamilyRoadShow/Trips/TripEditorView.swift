import SwiftUI

/// Add or edit one trip. Name, from and to are required; car nickname, plans and sights are optional.
struct TripEditorView: View {
    /// The trip being edited, or nil to add a new one.
    let existing: Trip?
    /// Called with the saved trip after Save.
    var onSaved: (Trip) -> Void = { _ in }

    @ObservedObject private var store = TripStore.shared
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var from = ""
    @State private var to = ""
    @State private var carNickname = ""
    @State private var activitiesText = ""
    @State private var sightsText = ""

    private var draft: Trip {
        var trip = existing ?? Trip(name: "", from: "", to: "")
        trip.name = String(name.trimmedText.prefix(Trip.maxNameLength))
        trip.from = String(from.trimmedText.prefix(Trip.maxPlaceLength))
        trip.to = String(to.trimmedText.prefix(Trip.maxPlaceLength))
        trip.carNickname = String(carNickname.trimmedText.prefix(Trip.maxNameLength))
        trip.activities = [String].fromCommaList(activitiesText).map(SillyStoryFlavorCheck.tidiedActivity).filter { !$0.isEmpty }
        trip.sights = [String].fromCommaList(sightsText).map { SillyStoryFlavorCheck.tidiedSight($0, place: trip.to) }.filter { !$0.isEmpty }
        return trip
    }

    /// Every typed answer that the kid-safe screen blocks; Save stays off while there is one (the games read these
    /// words aloud and put them in stories).
    private var blockedFields: [String] {
        InputSafety.blockedLabels([("trip name", name), ("From", from), ("To", to), ("car nickname", carNickname),
                                   ("things to do", activitiesText), ("things to see", sightsText)])
    }

    /// How the extras will read in a story, after tidying ("Beach" -> "going to the beach").
    private var storyPreview: String {
        var lines: [String] = []
        if !draft.activities.isEmpty { lines.append("In a story: " + draft.activities.joined(separator: " · ")) }
        if !draft.sights.isEmpty { lines.append("On the way: " + draft.sights.joined(separator: " · ")) }
        return lines.joined(separator: "\n")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Trip name, e.g. Boston or Bust, or School Run", text: $name)
                    TextField("From, e.g. New York, or Home", text: $from)
                    TextField("To, e.g. Boston, or Lincoln Elementary", text: $to)
                } header: {
                    Text("The trip")
                } footer: {
                    Text("A trip can be a big road trip or a drive you make every day, like the school run or your commute. Add it once and reuse it. The host works it into the games: where you're headed, the car, what you'll do there and what you'll see on the way.")
                }
                Section {
                    TextField("Car nickname, e.g. the Blue Bus", text: $carNickname)
                    TextField("Things to do there, e.g. swimming at the beach, riding a roller coaster", text: $activitiesText, axis: .vertical)
                    TextField("Things to see on the way, e.g. a lighthouse, a giant water tower", text: $sightsText, axis: .vertical)
                } header: {
                    Text("Optional extras")
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Separate each one with a comma. Things to do read best starting with an -ing word (swimming, visiting Grandma); things to see, as one thing each (a red barn).")
                        if !draft.activities.isEmpty || !draft.sights.isEmpty {
                            Text(storyPreview)
                                .foregroundStyle(WPColor.tealDeep)
                        }
                    }
                }
                if !blockedFields.isEmpty {
                    Section {
                        InputSafetyNotice(labels: blockedFields)
                    }
                }
                if let existing {
                    Section {
                        Button("Delete Trip", role: .destructive) {
                            store.delete(existing.id)
                            dismiss()
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(WPColor.cream.ignoresSafeArea())
            .navigationTitle(existing == nil ? "New Trip" : "Edit Trip")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let trip = draft
                        store.save(trip)
                        onSaved(trip)
                        dismiss()
                    }
                    .disabled(!draft.isComplete || !blockedFields.isEmpty)
                }
            }
            .onAppear {
                guard let existing else { return }
                name = existing.name
                from = existing.from
                to = existing.to
                carNickname = existing.carNickname
                activitiesText = existing.activities.commaList
                sightsText = existing.sights.commaList
            }
        }
        .tint(WPColor.amberDeep)
    }
}
