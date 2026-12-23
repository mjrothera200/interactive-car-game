import SwiftUI
import UIKit
import Combine

enum AudioScreen {
    case explainer, nowPlaying, outline
    /// The host collecting a Silly Story's words by voice (`SillyStoryAudioPlay`), before the story is narrated.
    case hosting
}

/// Audio Only Mode: narrates a saved game, chapter by chapter, with the car's controls. (Family Road
/// Show step 8b: the Wander Story turn loop, "What happens next?" plus three spoken options, is removed; the game host
/// comes in step 10.) It used to live inside `AudioModeFlowView`, a SwiftUI screen, so the loop only existed while that screen
/// did, and a story picked from CarPlay while another one was playing left the old loop running. Now there is exactly one
/// controller for the whole process (`SharedApp.audio`), and it owns the `VoiceController`. `AudioModeFlowView` only shows
/// its state and forwards taps, so the phone's screen and the car (through `NavCoordinator.presentAudioMode`) start, switch
/// and end Audio Mode the same way, with or without a phone window.
///
/// What starts a session: `begin(_:)`, called by `NavCoordinator.presentAudioMode`. What ends it: `exitAudioMode()` (the reader backs
/// out, pauses, or the story ends its flow), `end()` (also used internally when another session replaces this one), or
/// `nav.audioModeSession` becoming nil by any other route. The logic below is the former `AudioModeFlowView` loop, moved
/// as it was; `@State` properties became `@Published` ones, and every closure that outlives a call captures `self`.
@MainActor
final class AudioModeController: ObservableObject {
    let voice = VoiceController()

    /// True from `begin` until `end`.
    @Published private(set) var isActive = false

    /// The game being heard.
    @Published var storyID: RoadGame.ID = UUID()
    @Published var screen: AudioScreen = .nowPlaying {
        // The car's status line follows the phase ("What Happens Next" on the Your Turn screen).
        didSet { if isActive, screen != oldValue { refreshNowPlayingInfo() } }
    }

    /// Which chapter Now Playing/Outline are currently showing. nil means "follow the latest chapter" (the default for a
    /// story still in progress, and where this resets to after adding new content); a specific index when the reader jumps
    /// to an earlier chapter from the Outline, or 0 for a story that was already complete when Audio Mode opened.
    @Published var currentChapterIndex: Int? = nil {
        didSet { if isActive { refreshNowPlayingInfo() } }
    }
    /// Still passed to Now Playing, which no longer uses it (see the long comment on its own property).
    @Published var showsFirstFragmentOfChapter = false

    private var startChapter: Int?

    // Silly Story host (see the "Silly Story host" section).
    private var play: SillyStoryAudioPlay?
    /// The bundled cover for the game being hosted (its category or game cover), shown faintly behind the host screen.
    var hostCoverName: String? { play?.template.coverName }
    private var playWords: [String: String] = [:]
    /// Fits each word to its slot with the on-device model as soon as it's heard (SillyStoryWordFitter).
    private var playFitting: SillyStoryWordFitting?
    private var playIndex = 0
    /// The turn call picked for each word ("OK Ava, it's your turn."), chosen when hosting starts.
    private var playTurnCalls: [String] = []
    private var playRetries = 0
    /// Bumped at every listen, so a listen that was cut short (Pick for me, leaving) can't act when it ends.
    private var listenGeneration = 0
    private var countdownTimer: Timer?
    /// The player being asked, the ask, which word of how many, the seconds left and the last word heard, for the
    /// host screen.
    @Published var hostPlayer: Player?
    @Published var hostAsk = ""
    @Published var hostWordNumber = 0
    @Published var hostWordCount = 0
    @Published var hostSecondsLeft: Int?
    @Published var hostLastWord: String?
    private var skipExplainer = false
    /// What was most recently narrated (as separate per-fragment segments), so "Play It Again" can repeat exactly that.
    private var lastNarratedText: [String]?
    /// Changes at every `begin` and `end`, so work that outlives a call can tell when its session has been replaced or ended.
    private var token = UUID()

    private let appState: AppState
    private let nav: NavCoordinator
    private let onboarding: OnboardingState
    private let subscriptionManager: SubscriptionManager
    private var cancellables = Set<AnyCancellable>()
    /// Refreshes the car's status line every 10 seconds while narration is being prepared or the next part is being written, so
    /// the rounded countdown moves and a phone that has just locked is noticed.
    private var statusTimer: Timer?

    init(appState: AppState, nav: NavCoordinator, onboarding: OnboardingState, subscriptionManager: SubscriptionManager) {
        self.appState = appState
        self.nav = nav
        self.onboarding = onboarding
        self.subscriptionManager = subscriptionManager

        // Keeps Control Center / the lock screen / CarPlay's Now Playing screen right. Deferred one run-loop turn so the
        // published value has been set by the time `updateNowPlayingInfo` reads the voice's state.
        voice.$isSpeaking.dropFirst().receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refreshNowPlayingInfo() }
            .store(in: &cancellables)
        voice.$isPaused.dropFirst().receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refreshNowPlayingInfo() }
            .store(in: &cancellables)
        voice.$playingFragmentIndex.dropFirst().receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refreshNowPlayingInfo() }
            .store(in: &cancellables)
        // The car's status line (see `statusLine`) follows these too.
        voice.$isPreparing.dropFirst().receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.refreshNowPlayingInfo()
                self?.updateStatusTimer()
            }
            .store(in: &cancellables)
        voice.$isListening.dropFirst().receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refreshNowPlayingInfo() }
            .store(in: &cancellables)
        voice.$preparingEstimatedFinish.dropFirst().receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.refreshNowPlayingInfo() }
            .store(in: &cancellables)
        // A cover or title that arrives while Audio Mode is open (the automatic cover of a Myself story is made in the background
        // after the first scene) reaches the lock screen and CarPlay's Now Playing card at once. The key is built from the NEW
        // lists the publishers hand over (not from `story`, which would read the lists before they change), and covers both
        // lists. The artwork is cached by its size, so this costs nothing when the cover has not changed. Because the car has
        // been seen to be slow to redraw a changed cover, the card is published twice more a few seconds later.
        appState.$soloStories
            .receive(on: DispatchQueue.main)
            .map { [weak self] solo -> String in
                guard let self else { return "" }
                let story = solo.first(where: { $0.id == self.storyID })
                return "\(story?.coverImageData?.count ?? 0)|\(story?.coverImageName ?? "")|\(story?.title ?? "")"
            }
            .removeDuplicates()
            .dropFirst()
            .sink { [weak self] key in
                guard let self else { return }
                AudioDiagnosticsLog.log("NowPlaying: cover or title changed (\(key.prefix(60))), republishing")
                self.refreshNowPlayingInfo()
                for delay in [3.0, 8.0] {
                    Task { @MainActor [weak self] in
                        try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                        self?.refreshNowPlayingInfo()
                    }
                }
            }
            .store(in: &cancellables)
        // The phone locking or leaving the foreground stops narration being prepared (iOS refuses the GPU then), and the
        // status line says so.
        let appStateChanges: [Notification.Name] = [
            UIApplication.didBecomeActiveNotification,
            UIApplication.willResignActiveNotification,
            UIApplication.didEnterBackgroundNotification,
            UIApplication.protectedDataDidBecomeAvailableNotification,
            UIApplication.protectedDataWillBecomeUnavailableNotification
        ]
        for name in appStateChanges {
            NotificationCenter.default.publisher(for: name).receive(on: DispatchQueue.main)
                .sink { [weak self] _ in self?.refreshNowPlayingInfo() }
                .store(in: &cancellables)
        }
        // The car was unplugged or turned off (CarPlay scene disconnected): pause rather than carry on through the phone speaker.
        NotificationCenter.default.publisher(for: .carPlayDidDisconnect)
            .sink { [weak self] _ in
                guard let self, self.isActive else { return }
                self.voice.pauseForNavigation()
            }
            .store(in: &cancellables)
        // Safety net: if the session is cleared by any route that did not call `end()`, stop everything.
        nav.$audioModeSession.dropFirst().receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self, self.nav.audioModeSession == nil else { return }
                self.end()
            }
            .store(in: &cancellables)
    }

    // MARK: - Session start and end

    /// Starts Audio Mode on `session`, replacing (and stopping) whatever was running. This is what the phone's buttons and
    /// the car's lists both reach through `NavCoordinator.presentAudioMode`.
    func begin(_ session: NavCoordinator.AudioModeSession) {
        // Whatever was running is stopped, but the audio session is kept: the new session is about to use it.
        end(releasingSession: false)
        token = UUID()
        isActive = true

        storyID = session.id
        play = session.play
        playWords = [:]
        playFitting = nil
        playIndex = 0
        playRetries = 0
        hostPlayer = nil
        hostAsk = ""
        hostLastWord = nil
        hostWordNumber = 0
        hostWordCount = session.play?.slots.count ?? 0
        startChapter = session.startChapter
        skipExplainer = onboarding.hasSeenAudioModeIntro
        lastNarratedText = nil

        // A finished story reads start to finish, so Chapter 1 is what shows from the very first frame; a chosen chapter
        // (the car's chapter list) shows that chapter.
        let startsComplete = appState.story(with: session.id)?.isComplete ?? false
        currentChapterIndex = session.startChapter ?? (startsComplete ? 0 : nil)
        showsFirstFragmentOfChapter = startsComplete
        screen = skipExplainer ? (session.play != nil ? .hosting : .nowPlaying) : .explainer

        // Requesting here means the system permission prompts appear while the reader is still on the explainer.
        voice.requestPermissionsIfNeeded()
        // Switched on again here because `end()` releases it (the first time it is switched on by the line above).
        voice.activateAudioSession()
        // Background head start for narration: warms up the on-device voice and renders the standard prompts ahead of time.
        voice.prewarmNarration()
        voice.prerenderNarration(StandardVoicePrompt.allTexts)
        if skipExplainer {
            startInitialNarration()
        }
        voice.onPreviousTrack = { [weak self] in
            guard let self else { return }
            self.goToChapter(self.effectiveChapterIndex - 1)
        }
        voice.onNextTrack = { [weak self] in
            guard let self else { return }
            self.goToChapter(self.effectiveChapterIndex + 1)
        }
        voice.configureRemoteCommands()
        // A phone call or a navigation prompt closed the microphone while the reader was being listened to: once it is over,
        // ask again and listen.
        voice.onListeningInterruptionEnded = { [weak self] in
            guard let self, self.isActive else { return }
            if self.screen == .hosting, self.play != nil {
                self.voice.resumeShowTheme()
                self.askCurrentWord()
            }
        }
        refreshNowPlayingInfo()
        // Keep the phone from auto-locking while Audio Only Mode is open: the on-device narration voice renders on the GPU,
        // which iOS refuses to the app once the screen is locked. Undone in `end()`.
        UIApplication.shared.isIdleTimerDisabled = true
    }

    /// Stops everything and releases the phone. Safe to call when nothing is running.
    func end(releasingSession: Bool = true) {
        token = UUID()
        isActive = false
        voice.stopShowTheme(fade: 0)
        stopCountdown()
        listenGeneration += 1
        statusTimer?.invalidate()
        statusTimer = nil
        UIApplication.shared.isIdleTimerDisabled = false
        voice.cancelBackgroundNarrationRendering()
        voice.teardownRemoteCommands()
        voice.stopEverything()
        // Lets go of the audio session so the car's other sources (the radio, a streaming app) and anything we interrupted
        // can have the audio again, on the phone and in CarPlay.
        if releasingSession { voice.releaseAudioSession() }
    }

    /// The reader leaves Audio Mode (back, pause, the end of the flow): stop, close the screen, and return to the library.
    func exitAudioMode() {
        end()
        nav.dismissAudioMode()
    }

    /// "Let's Go" on the explainer, the first time ever: from now on the explainer is skipped.
    func explainerAccepted() {
        onboarding.hasSeenAudioModeIntro = true
        skipExplainer = true
        voice.requestPermissionsIfNeeded()
        withAnimation { screen = play != nil ? .hosting : .nowPlaying }
        startInitialNarration()
    }

    // MARK: - Screen actions

    private var story: RoadGame? { appState.story(with: storyID) }

    var effectiveChapterIndex: Int {
        guard let story, !story.chapters.isEmpty else { return 0 }
        return min(currentChapterIndex ?? story.chapters.count - 1, story.chapters.count - 1)
    }

    /// A pause, not a full stop: the Outline is a detour, not an exit (see `VoiceController.pauseForNavigation`).
    func openOutline() {
        voice.pauseForNavigation()
        withAnimation { screen = .outline }
    }

    func closeOutline() {
        withAnimation { screen = .nowPlaying }
    }

    /// The game's last chapter ("Skip to the end" reads it from its beginning).
    var lastChapterIndex: Int {
        max(0, (story?.chapters.count ?? 1) - 1)
    }

    func replayWholeStory() {
        currentChapterIndex = nil
        narrateWholeStoryFromBeginning()
    }

    /// Keeps Control Center / the lock screen / CarPlay's Now Playing screen showing the right chapter and play/pause state.
    /// For the cover-art trace: the cover size last logged for the story on the Now Playing card, so a change is logged once.
    private var lastTracedCoverBytes: Int?

    private func refreshNowPlayingInfo() {
        guard isActive else { return }
        if AppConfig.logCoverArt, let story, lastTracedCoverBytes != (story.coverImageData?.count ?? 0) {
            lastTracedCoverBytes = story.coverImageData?.count ?? 0
            CoverArtLog.log("audio_mode_refresh_now_playing", story: story.id, type: story.storyType,
                            "Audio Mode is republishing Now Playing; the story's cover is now \(CoverArtLog.describePicture(story.coverImageData))")
        }
        if let play, screen == .hosting || story == nil {
            // The cover stays put; the words around it follow the game: whose turn it is, then the progress.
            voice.updateNowPlayingInfo(
                storyTitle: "\(play.template.title) · \(GameType.sillyStory.displayName)",
                chapterTitle: hostTurnLine,
                chapterNumber: 1,
                totalChapters: 1,
                albumLine: hostProgressLine,
                artwork: NowPlayingArtwork.placeholder(coverName: play.template.coverName)
            )
            return
        }
        guard let story, story.chapters.indices.contains(effectiveChapterIndex) else {
            voice.clearNowPlayingInfo()
            return
        }
        voice.updateNowPlayingInfo(
            storyTitle: story.title,
            chapterTitle: story.chapters[effectiveChapterIndex].title,
            chapterNumber: effectiveChapterIndex + 1,
            totalChapters: story.chapters.count,
            albumLine: statusLine(for: story),
            artwork: NowPlayingArtwork.artwork(for: story)
        )
    }

    /// The big Now Playing line while hosting: "Welcome to the show!", "Ava's turn", "Ava's turn · listening".
    private var hostTurnLine: String {
        guard hostWordNumber > 0 else { return "Welcome to the show!" }
        let name = hostPlayer?.displayName ?? "Everyone"
        return voice.isListening ? "\(name)'s turn · listening" : "\(name)'s turn"
    }

    /// The third line while hosting: "Word 3 of 10 · last word: llama".
    private var hostProgressLine: String {
        guard hostWordNumber > 0 else { return "Starring the family" }
        let progress = "Word \(hostWordNumber) of \(hostWordCount)"
        guard let last = hostLastWord, !last.isEmpty else { return progress }
        return "\(progress) · last word: \(last)"
    }

    /// The short status on the car's third Now Playing line (the album field), most urgent first: the phone must be unlocked
    /// or open for narration to be prepared; then preparing (with a rounded estimate, so it does not tick every second);
    /// then listening for the reader's answer; then paused; otherwise where the story is.
    private func statusLine(for story: RoadGame) -> String {
        let blocked = UIApplication.shared.applicationState != .active
        if blocked && voice.isPreparing {
            return UIApplication.shared.isProtectedDataAvailable ? "Open Family Road Show on your phone" : "Unlock your phone to continue"
        }
        if voice.isPreparing {
            if let finish = voice.preparingEstimatedFinish {
                let seconds = max(0, Int(finish.timeIntervalSinceNow.rounded()))
                if seconds >= 90 {
                    return "Preparing narration · about \(Int((Double(seconds) / 60).rounded())) min"
                }
                if seconds > 5 {
                    return "Preparing narration · about \(((seconds + 9) / 10) * 10) s"
                }
            }
            return "Preparing narration"
        }
        if voice.isListening { return "Listening for your answer" }
        if voice.isPaused { return "Paused" }
        return story.chapters.count > 1 ? "Chapter \(effectiveChapterIndex + 1) of \(story.chapters.count)" : story.gameType.displayName
    }

    /// Runs the 10-second status refresh only while narration is being prepared.
    private func updateStatusTimer() {
        let needed = isActive && voice.isPreparing
        if needed, statusTimer == nil {
            statusTimer = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.refreshNowPlayingInfo() }
            }
        } else if !needed {
            statusTimer?.invalidate()
            statusTimer = nil
        }
    }

    /// Jumps Now Playing to `index` (clamped to the story's chapter range) and narrates that chapter fresh from its own
    /// beginning: the previous/next-chapter and skip-to-beginning buttons, the system previous/next-track commands, and the
    /// Outline's chapter jump all come here.
    func goToChapter(_ index: Int) {
        guard let story, !story.chapters.isEmpty else { return }
        let clamped = min(max(index, 0), story.chapters.count - 1)
        currentChapterIndex = clamped
        withAnimation { screen = .nowPlaying }
        narrateAndAdvance(chapterNarrationSegments(clamped), showsFirstFragmentOfChapter: true)
    }

    // MARK: - First narration

    /// Starts the very first narration of this session: a chosen chapter reads from there on, a finished story is heard
    /// start to finish, one still in progress is picked up where it left off.
    private func startInitialNarration() {
        if play != nil {
            startHosting()
            return
        }
        // The genre's intro music plays first (see `narrateAfterIntroMusic`).
        if let chapter = startChapter, let current = story, current.chapters.indices.contains(chapter) {
            narrateAfterIntroMusic { [self] in narrateChapters(startingAt: chapter, of: current) }
        } else if story?.isComplete == true {
            narrateAfterIntroMusic { [self] in narrateWholeStoryFromBeginning() }
        } else {
            narrateAfterIntroMusic { [self] in narrateAndAdvance([latestFragmentText()], showsFirstFragmentOfChapter: false) }
        }
    }

    /// Plays the genre's intro music (up to 15 seconds, fading over the last 5; nothing when the genre has no sound file),
    /// then runs `narrate`. The narration is started at the SAME time as the music, but held back: the voice is rendered
    /// while the music plays and starts the moment the music ends. An engine that can't hold playback falls back to
    /// narrating after the music.
    private func narrateAfterIntroMusic(_ narrate: @escaping () -> Void) {
        if voice.startIntroMusic(for: story?.narrationGenre) {
            narrate()
            voice.releaseIntroHoldPending()
        } else {
            voice.playIntroMusic(for: story?.narrationGenre, then: narrate)
        }
    }

    // MARK: - Voice loop

    /// Speaks `segments`, then stays on Now Playing once narration finishes naturally.
    private func narrateAndAdvance(_ segments: [String], showsFirstFragmentOfChapter: Bool) {
        self.showsFirstFragmentOfChapter = showsFirstFragmentOfChapter
        let nonEmpty = segments
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !nonEmpty.isEmpty else {
            narrationFinished()
            return
        }
        lastNarratedText = nonEmpty
        // `story.narrationGenre` (not `story.richDetails?...` directly) so this still carries a real genre for a
        // Microfiction/Local story, which has no `richDetails` at all.
        voice.setNarrationGenre(story?.narrationGenre)
        let narrationRequestedAt = Date()
        audioTimingLog("turn: narration of \(nonEmpty.count) segment(s) requested")
        // A finished story that has to be rendered first plays its music during the wait (see `waitMusicGenre`).
        voice.speak(nonEmpty, waitMusicFor: waitMusicGenre) { [self] in
            audioTimingLog("turn: narration finished after \(String(format: "%.1f", Date().timeIntervalSince(narrationRequestedAt))) s in all (render wait plus playing)")
            // Only the story's very last chapter ends with "The End."; a middle chapter of a finished story does not.
            let isLastChapter = story.map { effectiveChapterIndex == $0.chapters.count - 1 } ?? false
            narrationFinished(afterLastPart: isLastChapter)
        }
    }

    /// The genre whose music should cover a wait while narration is rendered: only for a FINISHED story. For a story still
    /// in progress this is nil and the usual "Stand by. Warming up narration." announcement is spoken instead.
    private var waitMusicGenre: StoryGenreCategory? {
        story?.isComplete == true ? story?.narrationGenre : nil
    }

    /// Narration has stopped at the end of what was asked for: stay on Now Playing. After the game's last part the music
    /// comes back softly, then "The End.", then the music rises.
    private func narrationFinished(afterLastPart: Bool = false) {
        withAnimation { screen = .nowPlaying }
        if afterLastPart {
            voice.stopListening()
            voice.playStoryEnding(genre: story?.narrationGenre)
        } else {
            voice.stopEverything()
        }
    }

    // MARK: - Silly Story host

    /// The opening (welcome, title, Starring, how it works), then the first word.
    private func startHosting() {
        guard let play else { return }
        withAnimation { screen = .hosting }
        // Usually ready already (asked when the trip was picked and the story drawn); the story uses whatever has
        // arrived by the last word.
        if let trip = play.trip { SillyStoryFlavorStore.shared.prefetch(trip, template: play.template) }
        voice.setNarrationGenre(nil)
        playTurnCalls = SillyStoryAudioPlay.pickTurnCalls(count: play.slots.count)
        playFitting = SillyStoryWordFitting(template: play.template, trip: play.trip, players: play.players,
                                            casting: play.casting, askedOf: play.askedOf, short: play.short, picks: [:])
        voice.prerenderNarration(play.linesToPrepare(turnCalls: playTurnCalls))
        refreshNowPlayingInfo()
        // The theme opens the show, then sits softly under the host.
        voice.startShowTheme { [self] in
            guard isActive, self.play != nil else { return }
            voice.speak(play.openingLines) { [self] in askCurrentWord() }
        }
    }

    /// "Ava, give me an animal, like a llama or a shark!", then listen.
    private func askCurrentWord() {
        guard isActive, let play else { return }
        guard play.slots.indices.contains(playIndex) else { finishHosting(); return }
        let slot = play.slots[playIndex]
        hostPlayer = play.askedOf[slot.key]
        hostAsk = play.ask(for: slot)
        hostWordNumber = playIndex + 1
        refreshNowPlayingInfo()
        voice.setShowThemeListening(false)
        let ask = play.askLine(for: slot)
        let call = playTurnCalls.indices.contains(playIndex) ? playTurnCalls[playIndex] : SillyStoryAudioPlay.turnCalls[0]
        guard let turn = play.turnLine(for: slot, call: call) else {
            voice.speak(ask) { [self] in listenForWord() }
            return
        }
        // The turn call on its own, a beat, then the ask, so the name doesn't run into the question.
        let index = playIndex
        voice.speak(turn) { [self] in
            Task { @MainActor in
                try? await Task.sleep(for: SillyStoryAudioPlay.pauseAfterTurnCall)
                guard self.isActive, self.play != nil, self.playIndex == index, self.screen == .hosting else { return }
                self.voice.speak(ask) { [self] in listenForWord() }
            }
        }
    }

    /// Listens for one word, for at most the word's time (the Word Countdown Timer, or a longer cap when it is off).
    private func listenForWord() {
        guard isActive, let play else { return }
        listenGeneration += 1
        let generation = listenGeneration
        startCountdown(play.listenSeconds, shown: play.timed)
        voice.setShowThemeListening(true)
        voice.startListeningForCommand(
            silenceTimeout: 1.4,
            overallTimeout: TimeInterval(play.listenSeconds),
            onFinal: { [self] transcript in
                guard generation == listenGeneration, isActive else { return }
                stopCountdown()
                voice.setShowThemeListening(false)
                heardWord(transcript)
            },
            onTimeout: { [self] in
                guard generation == listenGeneration, isActive else { return }
                stopCountdown()
                voice.setShowThemeListening(false)
                wordTimedOut()
            }
        )
    }

    private func heardWord(_ transcript: String) {
        guard let play, play.slots.indices.contains(playIndex) else { return }
        let slot = play.slots[playIndex]
        switch SillyStoryAudioPlay.heard(transcript) {
        case .pickForMe:
            useExample(saying: SillyStoryAudioPlay.HostLine.noProblem)
        case .repeatAsk:
            voice.speak(play.askLine(for: slot)) { [self] in listenForWord() }
        case .nothing:
            wordTimedOut()
        case .word(let word):
            // Every spoken word gets the same on-device safety check as a typed one.
            guard InputSafety.isAllowed(word) else {
                playRetries += 1
                if playRetries >= 2 {
                    useExample(saying: SillyStoryAudioPlay.HostLine.pickingClean)
                } else {
                    voice.speak(SillyStoryAudioPlay.HostLine.tryAgainClean) { [self] in listenForWord() }
                }
                return
            }
            accept(word, saying: "\(word)! Got it.")
        }
    }

    /// Nothing heard in time: with the timer on the host picks; with it off the host asks once more first.
    private func wordTimedOut() {
        guard let play else { return }
        if !play.timed, playRetries == 0 {
            playRetries += 1
            voice.speak(SillyStoryAudioPlay.HostLine.didntHear) { [self] in askCurrentWord() }
        } else {
            useExample(saying: SillyStoryAudioPlay.HostLine.timeUp)
        }
    }

    /// "Pick for me" on the host screen.
    func pickWordForPlayer() {
        guard screen == .hosting, play != nil else { return }
        listenGeneration += 1
        stopCountdown()
        voice.stopEverything()
        voice.setShowThemeListening(false)
        useExample(saying: SillyStoryAudioPlay.HostLine.noProblem)
    }

    private func useExample(saying line: String) {
        guard let play, play.slots.indices.contains(playIndex) else { return }
        let example = play.slots[playIndex].example
        accept(example, saying: "\(line) \(example).")
    }

    private func accept(_ word: String, saying line: String) {
        guard let play, play.slots.indices.contains(playIndex) else { return }
        let key = play.slots[playIndex].key
        playWords[key] = word
        // Fitted while the host says it back and asks the next player; done long before the story is filled in.
        playFitting?.fit(word, slotKey: key, words: playWords)
        hostLastWord = word
        playRetries = 0
        playIndex += 1
        voice.speak(line) { [self] in askCurrentWord() }
    }

    /// Every word is in: fill the story in, save the game, then narrate it (title and Starring first).
    private func finishHosting() {
        guard let play else { return }
        stopCountdown()
        let fitting = playFitting ?? SillyStoryWordFitting(template: play.template, trip: play.trip, players: play.players,
                                                            casting: play.casting, askedOf: play.askedOf, short: play.short, picks: [:])
        let words = playWords
        let session = token
        voice.setShowThemeListening(false)
        hostAsk = SillyStoryAudioPlay.HostLine.allDone
        // While the host thanks everyone: any word still being fitted is waited for (usually none), the story is
        // filled in and the model names it; then the game is saved under its own title.
        let preparing = Task { @MainActor in
            let fittedWords = await fitting.finalWords(words)
            let renderer = fitting.renderer(words: fittedWords)
            let rendering = renderer.render()
            let titled = await GameTitleService.title(for: GameTitleService.sillyStoryRequest(story: SillyStoryGame.storyText(rendering), template: play.template, words: fittedWords))
            return (renderer: renderer, rendering: rendering, titled: titled)
        }
        voice.speak(SillyStoryAudioPlay.HostLine.allDone) { [self] in
            Task { @MainActor in
                let (renderer, rendering, titled) = await preparing.value
                guard self.isActive, self.token == session else { return }
                let sections = [(title: "WORD FITTING", lines: fitting.logLines),
                                (title: "GAME TITLE", lines: ["title: \(titled.title) [\(titled.source)]"] + titled.log)]
                let game = SillyStoryGame.makeGame(template: play.template, trip: play.trip, players: play.players,
                                                   casting: play.casting, rendering: rendering,
                                                   markupExport: renderer.exportText(rendering, note: "Played in Audio Mode.", sections: sections), title: titled.title)
                self.appState.addGame(game)
                self.storyID = game.id
                self.currentChapterIndex = 0
                // Start rendering the story now, so it is ready (or nearly) when the host finishes talking.
                self.voice.prerenderNarration(self.chapterNarrationSegments(0))
                // With a plan cover left, the custom cover is drawn in the background (Matt, Dec 22). The template's default
                // cover shows meanwhile; when the custom one is saved, the cover observer above republishes Now Playing, so
                // the phone and CarPlay switch to it. Narration doesn't wait for it.
                if CustomCoverArtMaker.isEntitled && self.appState.coverArtGenerationsRemaining(for: game.id) > 0 {
                    Task { await CustomCoverArtMaker.shared.drawLater(for: game, appState: self.appState) }
                }
                self.play = nil
                withAnimation { self.screen = .nowPlaying }
                self.refreshNowPlayingInfo()
                self.voice.speak([SillyStoryAudioPlay.HostLine.hereItIs]) { [self] in
                    // The theme fades out as the story starts; it comes back under "The End.".
                    voice.stopShowTheme(fade: AppConfig.showThemeOutroFadeSeconds)
                    narrateWholeStoryFromBeginning()
                }
            }
        }
    }

    private func startCountdown(_ seconds: Int, shown: Bool) {
        stopCountdown()
        guard shown else { return }
        hostSecondsLeft = seconds
        countdownTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, let left = self.hostSecondsLeft else { return }
                self.hostSecondsLeft = max(0, left - 1)
            }
        }
    }

    private func stopCountdown() {
        countdownTimer?.invalidate()
        countdownTimer = nil
        hostSecondsLeft = nil
    }


    // MARK: - What to narrate

    /// "Chapter 1. The Departure." spoken right before that chapter's first fragment, wherever narration reaches it.
    ///
    /// A one-chapter game with a cast (every Silly Story) opens like a game show instead: "The Great Snack Heist.
    /// Starring Ava as the detective who cracks the case, Dad as the snack thief, …"
    private func chapterAnnouncement(_ chapterIndex: Int, title: String) -> String {
        if let story, story.chapters.count == 1, let cast = story.cast, !cast.isEmpty {
            let names = cast.starring.map(\.line)
            let list = names.count > 1 ? names.dropLast().joined(separator: ", ") + ", and " + (names.last ?? "") : names[0]
            return "\(story.title). Featuring \(list)."
        }
        return "Chapter \(chapterIndex + 1). \(title)."
    }

    private func latestFragmentText() -> String {
        guard let story, story.chapters.indices.contains(effectiveChapterIndex) else { return "" }
        let chapter = story.chapters[effectiveChapterIndex]
        guard let last = chapter.fragments.last else { return "" }
        // Only the chapter's very first fragment counts as "the start of the chapter".
        guard chapter.fragments.count == 1 else { return last.text }
        return chapterAnnouncement(effectiveChapterIndex, title: chapter.title) + "\n\n" + last.text
    }

    /// This chapter's fragments as separate segments, the chapter announcement folded into the first fragment's text so it
    /// is spoken as part of that fragment's single render/cache entry (splitting at fragment boundaries was the fix for a
    /// real on-device memory crash; see `SopranoNarrationEngine`).
    private func chapterNarrationSegments(_ chapterIndex: Int) -> [String] {
        guard let story, story.chapters.indices.contains(chapterIndex) else { return [] }
        let chapter = story.chapters[chapterIndex]
        guard !chapter.fragments.isEmpty else { return [] }
        var segments = chapter.fragments.map(\.text)
        segments[0] = chapterAnnouncement(chapterIndex, title: chapter.title) + "\n\n" + segments[0]
        return segments
    }

    /// Narrates the whole story chapter by chapter, starting at Chapter 1 and advancing `currentChapterIndex` as each one
    /// finishes, ending with "The End." after the last chapter.
    func narrateWholeStoryFromBeginning() {
        guard let story, !story.chapters.isEmpty else {
            narrationFinished()
            return
        }
        narrateChapters(startingAt: 0, of: story)
    }

    private func narrateChapters(startingAt index: Int, of story: RoadGame) {
        guard story.chapters.indices.contains(index) else {
            // Read through to the end of the last chapter.
            narrationFinished(afterLastPart: true)
            return
        }
        currentChapterIndex = index
        // Every chapter in a whole-story replay is being narrated from ITS own first fragment, all the way through.
        showsFirstFragmentOfChapter = true
        let segments = chapterNarrationSegments(index)
        lastNarratedText = segments
        voice.setNarrationGenre(story.narrationGenre)
        // A finished story: the genre's music covers the wait if this chapter has to be rendered first.
        voice.speak(segments, waitMusicFor: story.isComplete ? story.narrationGenre : nil) { [self] in
            narrateChapters(startingAt: index + 1, of: story)
        }
    }
}
