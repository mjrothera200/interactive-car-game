import SwiftUI

/// Add or edit one trip. A segmented control at the top picks the kind (road trip, commute, workout, hike); the
/// explanation and the questions below change with it. Name and destination are required (and a start for a road
/// trip or commute); everything else is optional.
struct TripEditorView: View {
    /// The trip being edited, or nil to add a new one.
    let existing: Trip?
    /// The kind a new trip starts on (first launch suggests the daily commute).
    var initialKind: TripKind = .roadTrip
    /// Called with the saved trip after Save.
    var onSaved: (Trip) -> Void = { _ in }

    @ObservedObject private var store = TripStore.shared
    @Environment(\.dismiss) private var dismiss

    @State private var kind: TripKind = .roadTrip
    @State private var mode = ""
    @State private var goal = ""
    @State private var name = ""
    @State private var from = ""
    @State private var to = ""
    @State private var carNickname = ""
    @State private var activitiesText = ""
    @State private var sightsText = ""

    private var draft: Trip {
        var trip = existing ?? Trip(name: "", from: "", to: "")
        trip.kind = kind
        trip.mode = kind.modes.contains(mode) ? mode : ""
        trip.goal = kind.goalPlaceholder == nil ? "" : String(goal.trimmedText.prefix(Trip.maxPlaceLength))
        trip.name = String(name.trimmedText.prefix(Trip.maxNameLength))
        trip.from = String(from.trimmedText.prefix(Trip.maxPlaceLength))
        trip.to = String(to.trimmedText.prefix(Trip.maxPlaceLength))
        trip.carNickname = kind.ridePlaceholder == nil ? "" : String(carNickname.trimmedText.prefix(Trip.maxNameLength))
        trip.activities = [String].fromCommaList(activitiesText).map(SillyStoryFlavorCheck.tidiedActivity).filter { !$0.isEmpty }
        trip.sights = [String].fromCommaList(sightsText).map { SillyStoryFlavorCheck.tidiedSight($0, place: trip.to) }.filter { !$0.isEmpty }
        return trip
    }

    /// Every typed answer that the kid-safe screen blocks; Save stays off while there is one (the games read these
    /// words aloud and put them in stories).
    private var blockedFields: [String] {
        InputSafety.blockedLabels([("name", name), ("start", from), ("destination", to), ("nickname", carNickname),
                                   ("goal", goal), ("things to do", activitiesText), ("things to see", sightsText)])
    }

    /// How the extras will read in a story, after tidying ("Beach" -> "going to the beach").
    private var storyPreview: String {
        var lines: [String] = []
        if !draft.activities.isEmpty { lines.append("In a game: " + draft.activities.joined(separator: " · ")) }
        if !draft.sights.isEmpty { lines.append("Along the way: " + draft.sights.joined(separator: " · ")) }
        return lines.joined(separator: "\n")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Kind of trip", selection: $kind) {
                        ForEach(TripKind.allCases) { kind in
                            Text(kind.label).tag(kind)
                        }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        Label(kind.label, systemImage: kind.systemImage)
                            .font(.wpSans(14, weight: .bold))
                            .foregroundStyle(WPColor.ink)
                        Text(kind.intro)
                            .font(.wpSans(13))
                            .foregroundStyle(WPColor.inkSoft)
                    }
                    .padding(.top, 8)
                }

                Section {
                    TextField(kind.namePlaceholder, text: $name)
                    TextField(kind.fromPlaceholder, text: $from)
                    TextField(kind.toPlaceholder, text: $to)
                    if !kind.modes.isEmpty {
                        Picker(kind.modeTitle, selection: $mode) {
                            Text("Choose").tag("")
                            ForEach(kind.modes, id: \.self) { Text($0).tag($0) }
                        }
                    }
                } header: {
                    Text("The basics")
                } footer: {
                    Text("Add it once and reuse it. The host works it into the games: where you're headed, how you get there, what you'll do and what you'll see.")
                }

                Section {
                    if let ride = kind.ridePlaceholder {
                        TextField(ride, text: $carNickname)
                    }
                    if let goalHint = kind.goalPlaceholder {
                        TextField(goalHint, text: $goal)
                    }
                    TextField(kind.activitiesPlaceholder, text: $activitiesText, axis: .vertical)
                    TextField(kind.sightsPlaceholder, text: $sightsText, axis: .vertical)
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
            // The keyboard closes with a drag, a tap outside a text box, or the Done bar above it.
            .scrollDismissesKeyboard(.interactively)
            .dismissesKeyboardOnTapOutside()
            .keyboardDoneBar()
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
                guard let existing else {
                    kind = initialKind
                    return
                }
                kind = existing.kind
                mode = existing.mode
                goal = existing.goal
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
