import SwiftUI

/// Text-mode play: the host asks each player, by name and in words sized to their age, for one silly word at a time.
/// Every word runs through the on-device safety check (`InputSafety`) before it can be used. After the last word the
/// story is filled in with the trip's flavor, saved to My Games (with its Markup Mode export) and handed to `onFinished`.
struct SillyStoryPlayView: View {
    let template: SillyStoryTemplate
    let trip: Trip?
    let players: [Player]
    let casting: [String: Player?]
    /// A short game asks only the core words; the rest use their examples.
    let short: Bool
    /// Word Countdown Timer: each word gets `wordTimerSeconds`; when time runs out a valid typed word is kept, otherwise
    /// the slot's example is used, and play moves on. Audio Mode will need the same limit (the microphone can't stay open).
    var timed: Bool = true
    static let wordTimerSeconds = 20
    /// The template choices already shown on the ready screen (Markup Mode preview), so the story matches it.
    var picks: [String: String] = [:]
    var onFinished: (RoadGame, SillyStoryRenderer.Rendering) -> Void

    @EnvironmentObject private var appState: AppState
    @ObservedObject private var flavorStore = SillyStoryFlavorStore.shared
    @State private var index = 0
    @State private var words: [String: String] = [:]
    @State private var draft = ""
    @State private var isSaving = false
    @FocusState private var fieldFocused: Bool
    @State private var secondsLeft = SillyStoryPlayView.wordTimerSeconds
    /// Fits each word to its slot with the on-device model as soon as it's in (SillyStoryWordFitter).
    @State private var fitting: SillyStoryWordFitting?

    private var slots: [SillyStoryTemplate.WordSlot] { template.slots(short: short) }
    private var askedOf: [String: Player] { template.wordAssignments(players, short: short) }
    private var slot: SillyStoryTemplate.WordSlot? { slots.indices.contains(index) ? slots[index] : nil }
    private var player: Player? { slot.flatMap { askedOf[$0.key] } }
    private var cleaned: String { SillyStoryGame.cleanedWord(draft) }
    private var isBlocked: Bool { !InputSafety.isAllowed(cleaned) }

    var body: some View {
        VStack(spacing: 0) {
            if let slot {
                ScrollView {
                    VStack(spacing: 18) {
                        progress
                        // The player's picture on the left, the countdown on the right.
                        HStack(alignment: .center) {
                            if let player {
                                VStack(spacing: 6) {
                                    PlayerAvatar(player: player, size: 72)
                                    Text("\(player.displayName), you're up!")
                                        .font(.wpSans(15, weight: .bold))
                                        .foregroundStyle(WPColor.tealDeep)
                                }
                            }
                            if timed {
                                Spacer()
                                CountdownRing(secondsLeft: secondsLeft, total: Self.wordTimerSeconds)
                            }
                        }
                        .padding(.top, 8)
                        .padding(.horizontal, timed ? 12 : 0)
                        Text(SillyStoryRenderer.fillSetup(slot.asks.text(for: SillyStoryTemplate.band(forAge: player?.age)), trip: trip))
                            .font(.wpSerif(26, weight: .bold))
                            .foregroundStyle(WPColor.ink)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        TextField("e.g. " + slot.allExamples.prefix(3).joined(separator: ", "), text: $draft)
                            .font(.wpSans(20, weight: .semibold))
                            .multilineTextAlignment(.center)
                            .textInputAutocapitalization(.never)
                            .submitLabel(.next)
                            .focused($fieldFocused)
                            .onSubmit(next)
                            .padding(.vertical, 14)
                            .padding(.horizontal, 16)
                            .background(WPColor.paper, in: RoundedRectangle(cornerRadius: WPMetrics.cardRadius, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: WPMetrics.cardRadius, style: .continuous)
                                .stroke(isBlocked ? WPColor.error : WPColor.line, lineWidth: 1.5))
                            .onChange(of: draft) { _, value in
                                if value.count > SillyStoryGame.maxWordLength { draft = String(value.prefix(SillyStoryGame.maxWordLength)) }
                            }
                        if isBlocked {
                            Label("That word can't be used in a family game. Try another one!", systemImage: "exclamationmark.triangle.fill")
                                .font(.wpSans(13, weight: .semibold))
                                .foregroundStyle(WPColor.error)
                        }
                        Button("Stuck? Use \"\(slot.example)\"") { useExample() }
                            .font(.wpSans(13, weight: .semibold))
                            .foregroundStyle(WPColor.inkSoft)
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 16)
                    .frame(maxWidth: .infinity)
                    // Tapping anywhere off the text box closes the keyboard (the box and buttons take their own taps).
                    .contentShape(Rectangle())
                    .onTapGesture { fieldFocused = false }
                }
                // Dragging the screen closes the keyboard too.
                .scrollDismissesKeyboard(.interactively)

                VStack(spacing: 10) {
                    PrimaryPillButton(title: index == slots.count - 1 ? "Read the story" : "Next word",
                                      systemImage: index == slots.count - 1 ? "book.fill" : "arrow.right", action: next)
                        .disabled(cleaned.isEmpty || isBlocked || isSaving)
                        .opacity(cleaned.isEmpty || isBlocked || isSaving ? 0.45 : 1)
                    if index > 0 {
                        SecondaryPillButton(title: "Previous word", systemImage: "arrow.left", action: previous)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 16)
            } else {
                ProgressView("Putting your story together…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        // A "Done" bar above the keyboard closes it.
        .keyboardDoneBar(isShown: fieldFocused)
        .onAppear {
            fieldFocused = true
            if fitting == nil {
                fitting = SillyStoryWordFitting(template: template, trip: trip, players: players, casting: casting,
                                                askedOf: askedOf, short: short, picks: picks)
            }
        }
        // One countdown per word: restarts whenever the word changes (forward or back).
        .task(id: index) {
            guard timed, slot != nil else { return }
            secondsLeft = Self.wordTimerSeconds
            while secondsLeft > 0 {
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled || isSaving { return }
                secondsLeft -= 1
            }
            timeUp()
        }
        .overlay { if isSaving { namingOverlay } }
        // Usually ready already (asked when the trip was picked); the story uses whatever has arrived by the last word.
        .task {
            if let trip { _ = await flavorStore.flavor(for: trip, template: template) }
        }
    }

    private var progress: some View {
        VStack(spacing: 6) {
            Text("Word \(index + 1) of \(slots.count)")
                .font(.wpSans(12, weight: .bold))
                .foregroundStyle(WPColor.inkFaint)
            ProgressView(value: Double(index), total: Double(max(1, slots.count)))
                .tint(WPColor.amberDeep)
        }
    }

    private func next() {
        guard let slot, !cleaned.isEmpty, !isBlocked, !isSaving else { return }
        keep(cleaned, for: slot)
        advance()
    }

    /// The countdown ran out: keep what the player typed if it can be used, otherwise the host picks the example.
    private func timeUp() {
        guard let slot, !isSaving else { return }
        keep((!cleaned.isEmpty && !isBlocked) ? cleaned : slot.example, for: slot)
        advance()
    }

    private func useExample() {
        guard let slot else { return }
        keep(slot.example, for: slot)
        advance()
    }

    /// Keeps the word and starts fitting it to its slot in the background (done by the next word, usually).
    private func keep(_ word: String, for slot: SillyStoryTemplate.WordSlot) {
        words[slot.key] = word
        fitting?.fit(word, slotKey: slot.key, words: words)
    }

    private func previous() {
        guard index > 0 else { return }
        if let slot, !cleaned.isEmpty, !isBlocked { keep(cleaned, for: slot) }
        index -= 1
        draft = words[slots[index].key] ?? ""
        fieldFocused = true
    }

    private func advance() {
        if index + 1 < slots.count {
            index += 1
            draft = words[slots[index].key] ?? ""
            fieldFocused = true
        } else {
            finish()
        }
    }

    /// Fills the story in, gives it its own title (`GameTitleService`), saves the game and hands it on.
    private func finish() {
        isSaving = true
        fieldFocused = false
        let fitting = self.fitting ?? SillyStoryWordFitting(template: template, trip: trip, players: players, casting: casting,
                                                             askedOf: askedOf, short: short, picks: picks)
        Task {
            // Any word still being fitted (usually none) is waited for, then the story is filled in.
            let fittedWords = await fitting.finalWords(words)
            let renderer = fitting.renderer(words: fittedWords)
            let rendering = renderer.render()
            let titled = await GameTitleService.title(for: GameTitleService.sillyStoryRequest(story: SillyStoryGame.storyText(rendering), template: template, words: fittedWords))
            let export = renderer.exportText(rendering, note: "Played in text mode.",
                                             sections: [("WORD FITTING", fitting.logLines),
                                                        ("GAME TITLE", ["title: \(titled.title) [\(titled.source)]"] + titled.log)])
            let game = SillyStoryGame.makeGame(template: template, trip: trip, players: players, casting: casting,
                                               rendering: rendering, markupExport: export, title: titled.title)
            appState.addGame(game)
            index = slots.count
            // With a plan cover left, the custom cover is drawn in the background (Matt, Dec 22); the reveal shows the
            // default cover until it lands. Without one, the reveal offers "Add Custom Cover Art" (the plans carousel).
            if CustomCoverArtMaker.isEntitled && appState.coverArtGenerationsRemaining(for: game.id) > 0 {
                Task { await CustomCoverArtMaker.shared.drawLater(for: game, appState: appState) }
            }
            onFinished(game, rendering)
        }
    }

    /// Shown while the finished story gets its title.
    private var namingOverlay: some View {
        VStack(spacing: 12) {
            ProgressView()
            Text("Coming up with a title…")
                .font(.wpSans(15, weight: .semibold))
                .foregroundStyle(WPColor.inkSoft)
                .multilineTextAlignment(.center)
        }
        .padding(24)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
    }
}

/// The word countdown: a ring that empties over the seconds left, with the number in the middle; red for the last 5.
struct CountdownRing: View {
    let secondsLeft: Int
    let total: Int
    /// The number's color when time isn't short (the car palette's cream on Audio Mode's dark screen).
    var textColor: Color = WPColor.ink
    var trackColor: Color = WPColor.line

    private var urgent: Bool { secondsLeft <= 5 }

    var body: some View {
        ZStack {
            Circle().stroke(trackColor, lineWidth: 8)
            Circle()
                .trim(from: 0, to: CGFloat(secondsLeft) / CGFloat(max(1, total)))
                .stroke(urgent ? WPColor.error : WPColor.amberDeep, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.linear(duration: 1), value: secondsLeft)
            Text("\(secondsLeft)")
                .font(.wpSans(26, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(urgent ? WPColor.error : textColor)
                .contentTransition(.numericText(countsDown: true))
                .animation(.default, value: secondsLeft)
        }
        .frame(width: 76, height: 76)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(secondsLeft) seconds left")
    }
}

/// The end of a round: the finished story (highlighted in Markup Mode), with Done and, above it, the cover's state:
/// "Customizing your cover art" while it's drawn automatically (plan cover left), Add Custom Cover Art when there's no
/// plan cover (or the drawing failed), or Share once the game has its cover. Add Custom Cover Art runs `CustomCoverFlow`: draw then Share with a plan cover
/// left, otherwise the plans carousel.
struct SillyStoryRevealView: View {
    let game: RoadGame
    let rendering: SillyStoryRenderer.Rendering

    @EnvironmentObject private var nav: NavCoordinator
    @EnvironmentObject private var appState: AppState
    @State private var exportURL: URL?
    @State private var coverFlow: CustomCoverStart?
    @ObservedObject private var coverMaker = CustomCoverArtMaker.shared

    /// The saved game as it is now, so a custom cover that lands after the reveal opens shows up.
    private var current: RoadGame { appState.story(with: game.id) ?? game }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    CoverArtView(palette: current.coverPalette, coverImageName: current.displayCoverImageName,
                                 coverImageData: current.coverImageData, title: current.title, cornerRadius: 12)
                        .frame(width: 150, height: 194)
                        .shadow(color: .black.opacity(0.15), radius: 10, y: 6)
                        .frame(maxWidth: .infinity)
                    Text("Here's your story!")
                        .font(.wpSans(14, weight: .semibold))
                        .foregroundStyle(WPColor.inkSoft)
                    Text(game.title)
                        .font(.wpSerif(30, weight: .bold))
                        .foregroundStyle(WPColor.ink)
                    if AppConfig.sillyStoryMarkupMode {
                        HStack {
                            Label("Markup Mode", systemImage: "highlighter")
                                .font(.wpSans(12, weight: .bold))
                                .foregroundStyle(WPColor.inkSoft)
                            Spacer()
                            if let exportURL {
                                ShareLink(item: exportURL) {
                                    Label("Export Markup", systemImage: "square.and.arrow.up")
                                        .font(.wpSans(12.5, weight: .semibold))
                                }
                            }
                        }
                        Text(rendering.markupAttributed)
                            .font(.wpSerif(17))
                            .foregroundStyle(WPColor.ink)
                            .lineSpacing(6)
                            .textSelection(.enabled)
                    } else {
                        Text(rendering.cleanText)
                            .font(.wpSerif(17))
                            .foregroundStyle(WPColor.ink)
                            .lineSpacing(7)
                            .textSelection(.enabled)
                    }
                    Text("Saved to My Games.")
                        .font(.wpSans(12.5))
                        .foregroundStyle(WPColor.inkFaint)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 16)
            }

            VStack(spacing: 10) {
                if coverMaker.drawing.contains(game.id) {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("Customizing your cover art. It appears above in about a minute.")
                            .font(.wpSans(13, weight: .semibold))
                            .foregroundStyle(WPColor.inkSoft)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 6)
                } else if current.coverImageData == nil {
                    PrimaryPillButton(title: "Add Custom Cover Art", systemImage: "sparkles") { coverFlow = .addCover }
                } else {
                    PrimaryPillButton(title: "Share", systemImage: "square.and.arrow.up") { coverFlow = .share }
                }
                SecondaryPillButton(title: "Done", systemImage: "checkmark") {
                    nav.returnToLibrary()
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
        }
        .customCoverFlow(gameID: game.id, start: $coverFlow)
        .onAppear(perform: writeExport)
    }

    private func writeExport() {
        guard AppConfig.sillyStoryMarkupMode, exportURL == nil, let text = game.markupExport else { return }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(game.templateID ?? "silly-story")-markup.txt")
        if (try? text.write(to: url, atomically: true, encoding: .utf8)) != nil { exportURL = url }
    }
}
