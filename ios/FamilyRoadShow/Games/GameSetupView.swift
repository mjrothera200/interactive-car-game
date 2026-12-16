import SwiftUI

/// A game's setup, one step at a time: trip, then players, then category, then the story that was drawn.
struct GameSetupView: View {
    let gameType: GameType

    private enum Step { case trip, players, category, ready }

    @EnvironmentObject private var appState: AppState
    @State private var step: Step = .trip
    @State private var selectedTripID: Trip.ID?
    @State private var selectedPlayerIDs: Set<Player.ID> = []
    @State private var selectedCategory: SillyStoryCategory?
    @State private var drawnTemplate: SillyStoryTemplate?
    @State private var drawnCasting: [String: Player?] = [:]
    /// Bumped on every draw so a new spin starts from a fresh wheel even when the same story comes up.
    @State private var spinCount = 0
    @State private var spinRequest: SpinRequest?

    /// What one spin shows: the stories on the wheel and the one it lands on.
    private struct SpinRequest: Identifiable {
        let id: Int
        let options: [SillyStoryTemplate]
        let winner: SillyStoryTemplate
    }
    @ObservedObject private var trips = TripStore.shared
    @ObservedObject private var players = PlayerStore.shared

    /// The picked players in list order (the owner is always in; see `PlayerPickerStep`).
    private var pickedPlayers: [Player] {
        players.players.filter { $0.isMe || selectedPlayerIDs.contains($0.id) }
    }

    private var selectedTrip: Trip? { selectedTripID.flatMap { trips.trip(id: $0) } }

    var body: some View {
        Group {
            switch step {
            case .trip:
                TripPickerStep(selectedTripID: $selectedTripID) { step = .players }
            case .players:
                PlayerPickerStep(selectedPlayerIDs: $selectedPlayerIDs) { step = .category }
            case .category:
                SillyStoryCategoryStep(players: pickedPlayers, selectedCategory: $selectedCategory) {
                    drawTemplate()
                }
            case .ready:
                if let drawnTemplate {
                    SillyStoryReadyStep(template: drawnTemplate, trip: selectedTrip, players: pickedPlayers, casting: drawnCasting,
                                        onDrawAgain: canDrawAgain ? { drawTemplate(avoiding: drawnTemplate.id) } : nil)
                        .id(spinCount)
                }
            }
        }
        .background(WPColor.cream.ignoresSafeArea())
        // `sheet(item:)` hands the sheet its own copy of what to show; reading `drawnTemplate` inside a
        // `sheet(isPresented:)` could see it before the draw landed and show a blank sheet.
        .sheet(item: $spinRequest) { request in
            SillyStorySpinStep(options: request.options, winner: request.winner) {
                spinRequest = nil
                step = .ready
            }
            .presentationDetents([.fraction(0.8), .large])
            .presentationDragIndicator(.visible)
        }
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
        case .ready: return (.category, "Category")
        }
    }

    /// Template ids already played on the picked trip, so the draw skips them.
    private var playedOnTrip: Set<String> {
        guard let selectedTripID else { return [] }
        return Set(appState.soloStories.filter { $0.tripID == selectedTripID }.compactMap(\.templateID))
    }

    /// "Spin again" is offered whenever there's a category; with one story it lands on the same one, which is fine
    /// while the library is small.
    private var canDrawAgain: Bool { selectedCategory != nil }

    /// Draws a random template from the picked category; `avoiding` keeps "Draw another" from repeating the current one.
    private func drawTemplate(avoiding current: String? = nil) {
        guard let selectedCategory else { return }
        var skip = playedOnTrip
        if let current { skip.insert(current) }
        drawnTemplate = SillyStoryTemplateLibrary.shared.draw(in: selectedCategory, players: pickedPlayers, playedOnTrip: skip)
        if let drawnTemplate {
            drawnCasting = drawnTemplate.casting(pickedPlayers)
            spinCount += 1
            spinRequest = SpinRequest(id: spinCount,
                                      options: SillyStoryTemplateLibrary.shared.eligible(in: selectedCategory, players: pickedPlayers),
                                      winner: drawnTemplate)
        }
    }
}
