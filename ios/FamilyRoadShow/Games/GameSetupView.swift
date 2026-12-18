import SwiftUI

/// A game's setup and play, one step at a time: trip, players, category, the spin (in a sheet, ending on the Starring
/// cast, "Play in Reading Mode" or "Play in Audio Mode"), the words (text mode), then the finished story.
struct GameSetupView: View {
    let gameType: GameType
    /// Surprise Me: the latest trip, the first four players (the owner first) and a random shelf, straight to the spin.
    var surprise: Bool = false

    private enum Step { case trip, players, category, play, reveal }

    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var nav: NavCoordinator
    @State private var confirmQuit = false
    @State private var step: Step = .trip
    @State private var selectedTripID: Trip.ID?
    @State private var selectedPlayerIDs: Set<Player.ID> = []
    @State private var selectedCategory: SillyStoryCategory?
    @State private var drawnTemplate: SillyStoryTemplate?
    @State private var drawnCasting: [String: Player?] = [:]
    /// Bumped on every draw so a new spin starts from a fresh wheel even when the same story comes up.
    @State private var spinCount = 0
    @State private var spinRequest: SpinRequest?
    @State private var didStartSurprise = false
    @State private var playShort = false
    @State private var wordTimer = true
    @State private var finished: (game: RoadGame, rendering: SillyStoryRenderer.Rendering)?

    /// What one spin shows: the stories on the wheel and the one it lands on.
    private struct SpinRequest: Identifiable {
        let id: Int
        let options: [SillyStoryTemplate]
        let winner: SillyStoryTemplate
        /// The winner's cast, worked out with the draw: the sheet can't read `drawnCasting` safely (see below).
        let cast: [GameCastMember]
        let casting: [String: Player?]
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
                TripPickerStep(selectedTripID: $selectedTripID) {
                    // Start asking the on-device model about this trip now, so the flavor is ready by the spin.
                    if let selectedTrip { SillyStoryFlavorStore.shared.prefetch(selectedTrip) }
                    step = .players
                }
            case .players:
                PlayerPickerStep(selectedPlayerIDs: $selectedPlayerIDs) { step = .category }
            case .category:
                SillyStoryCategoryStep(players: pickedPlayers, selectedCategory: $selectedCategory, quickGame: $playShort, wordTimer: $wordTimer) {
                    drawTemplate()
                }
            case .play:
                if let drawnTemplate {
                    SillyStoryPlayView(template: drawnTemplate, trip: selectedTrip, players: pickedPlayers,
                                       casting: drawnCasting, short: playShort, timed: wordTimer) { game, rendering in
                        finished = (game, rendering)
                        step = .reveal
                    }
                    .id(spinCount)
                }
            case .reveal:
                if let finished {
                    SillyStoryRevealView(game: finished.game, rendering: finished.rendering)
                }
            }
        }
        .background(WPColor.cream.ignoresSafeArea())
        // `sheet(item:)` hands the sheet its own copy of what to show; reading `drawnTemplate` inside a
        // `sheet(isPresented:)` could see it before the draw landed and show a blank sheet.
        .sheet(item: $spinRequest) { request in
            SillyStorySpinStep(options: request.options, winner: request.winner,
                               cast: request.cast,
                               onStart: {
                                   spinRequest = nil
                                   step = .play
                               },
                               onSpinAgain: canDrawAgain ? { drawTemplate(avoiding: request.winner.id) } : nil,
                               onStartAudio: {
                                   spinRequest = nil
                                   let play = SillyStoryAudioPlay(template: request.winner, trip: selectedTrip,
                                                                  players: pickedPlayers, casting: request.casting,
                                                                  short: playShort, timed: wordTimer)
                                   // The host runs in Audio Mode's full-screen cover (leaving it returns to My Games),
                                   // opened once this sheet has gone so the two presentations don't collide.
                                   Task {
                                       try? await Task.sleep(for: .milliseconds(600))
                                       nav.presentAudioMode(playing: play)
                                   }
                               })
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
        .onAppear(perform: startSurprise)
        .navigationTitle(gameType.displayName)
        .navigationBarTitleDisplayMode(.inline)
        // The top-left button leaves the whole game (back to My Games); stepping back through setup is the "‹ Trip"
        // style link at the top of each setup step.
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                if step == .reveal {
                    Button("Done") { nav.returnToLibrary() }
                } else {
                    Button("Cancel") {
                        // Words already typed would be lost, so play asks first; setup just leaves.
                        if step == .play { confirmQuit = true } else { nav.returnToLibrary() }
                    }
                }
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if let back = previousStep {
                HStack {
                    Button {
                        step = back.step
                    } label: {
                        Label(back.title, systemImage: "chevron.left")
                            .labelStyle(.titleAndIcon)
                            .font(.wpSans(14, weight: .semibold))
                            .foregroundStyle(WPColor.tealDeep)
                    }
                    Spacer()
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                .background(WPColor.cream)
            }
        }
        .confirmationDialog("Quit this game?", isPresented: $confirmQuit, titleVisibility: .visible) {
            Button("Quit Game", role: .destructive) { nav.returnToLibrary() }
            Button("Keep Playing", role: .cancel) {}
        } message: {
            Text("The words so far won't be saved.")
        }
    }

    /// Where the in-setup back link goes from the current step. None on the trip step (Cancel leaves), during play
    /// (Previous word steps back through the words) or at the end.
    private var previousStep: (step: Step, title: String)? {
        switch step {
        case .trip: return nil
        case .players: return (.trip, "Trip")
        case .category: return (.players, "Players")
        case .play: return nil
        case .reveal: return nil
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

    /// Surprise Me: fills in the trip, players and shelf and spins. With no saved trip yet, setup starts as usual on the
    /// trip step (adding one); with no shelf that has a story for these players, it stops on the category step.
    private func startSurprise() {
        guard surprise, !didStartSurprise else { return }
        didStartSurprise = true
        guard let trip = trips.trips.first else { return }
        selectedTripID = trip.id
        SillyStoryFlavorStore.shared.prefetch(trip)
        let ordered = players.players.filter(\.isMe) + players.players.filter { !$0.isMe }
        let firstFour = Array(ordered.prefix(SillyStoryTemplate.castSize))
        selectedPlayerIDs = Set(firstFour.map(\.id))
        step = .category
        let shelves = SillyStoryCategory.allCases.filter {
            !SillyStoryTemplateLibrary.shared.eligible(in: $0, players: firstFour).isEmpty
        }
        guard let category = shelves.randomElement() else { return }
        selectedCategory = category
        // A beat after the screen is pushed, so the spin sheet isn't presented mid-navigation.
        Task {
            try? await Task.sleep(for: .milliseconds(450))
            drawTemplate()
        }
    }

    /// Draws a random template from the picked category; `avoiding` keeps "Draw another" from repeating the current one.
    private func drawTemplate(avoiding current: String? = nil) {
        guard let selectedCategory else { return }
        var skip = playedOnTrip
        if let current { skip.insert(current) }
        drawnTemplate = SillyStoryTemplateLibrary.shared.draw(in: selectedCategory, players: pickedPlayers, playedOnTrip: skip)
        if let drawnTemplate {
            // Ask any flavor questions of the template's own now, while the words are collected.
            if let selectedTrip { SillyStoryFlavorStore.shared.prefetch(selectedTrip, template: drawnTemplate) }
            let casting = drawnTemplate.casting(pickedPlayers)
            drawnCasting = casting
            spinCount += 1
            spinRequest = SpinRequest(id: spinCount,
                                      options: SillyStoryTemplateLibrary.shared.eligible(in: selectedCategory, players: pickedPlayers),
                                      winner: drawnTemplate,
                                      cast: SillyStoryGame.castList(template: drawnTemplate, casting: casting),
                                      casting: casting)
        }
    }
}
