import SwiftUI
import UIKit
import Combine

enum AudioScreen {
    case explainer, nowPlaying, yourTurn, outline
    /// A new story is being made ("Stand by. Generating the start of your story."): shown before the first narration.
    case creating
}

/// The whole hands-free voice loop of Audio Only Mode: narrate, ask "What happens next?", listen, parse the command, act,
/// narrate again. It used to live inside `AudioModeFlowView`, a SwiftUI screen, so the loop only existed while that screen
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

    /// The story being heard. Changes during a session only when a new story begun in Audio Only Mode has been made (`creation`).
    @Published var storyID: Story.ID = UUID()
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
    /// The (up to) three options the reader chooses between on the current turn: the story's "what happens next" ideas, or,
    /// when the next part is the last one, ways to end the story. Empty while they are being fetched, or when none.
    @Published var options: [String] = []
    /// True when `options` are ways to end the story rather than ways to continue it.
    @Published var optionsAreEndings = false
    /// The name of the new chapter the next part starts, when the story flow says a new phase begins there. Announced with
    /// the options; choosing an option then starts that chapter. nil: the next part continues the chapter.
    @Published var newChapterTitle: String? = nil
    /// True while the ending options are being fetched.
    @Published var isLoadingOptions = false
    /// True from the moment an option is chosen until the new part of the story is ready to narrate.
    @Published var isGenerating = false {
        didSet { if isActive { refreshNowPlayingInfo(); updateStatusTimer() } }
    }
    /// True while the "Welcome back! Would you like a quick recap?" offer is open: Now Playing shows "Hear recap" and "Skip".
    @Published var recapOfferPending = false
    /// While a new Mini Story is made, a reader without a Short Story plan also sees (and may hear) a short pitch.
    @Published var showsPitch = false

    private var pitchLines: [String] = []
    private var waitSpeechActive = false
    private var createdStory: Story?
    private var creation: (@MainActor () async throws -> Story)?
    /// The stock cover the car shows while a new story is being made.
    private var placeholderCoverName: String?
    private var startChapter: Int?
    private var creationStarted = false
    private var creationCancelled = false
    private var skipExplainer = false
    /// What was most recently narrated (as separate per-fragment segments), so "Play It Again" can repeat exactly that.
    private var lastNarratedText: [String]?
    /// How many times in a row "What happens next?" has gone unanswered; after 3 the loop waits for a manual tap.
    private var noInputAttempts = 0
    /// Changes at every `begin` and `end`. Work that outlives a call (story creation, fetching endings, generating the next
    /// part) remembers the token it started under and does nothing if it no longer matches, so a session that has been
    /// replaced or ended never speaks or changes the screen of the one that replaced it.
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
        Publishers.CombineLatest(appState.$soloStories, appState.$togetherStories)
            .receive(on: DispatchQueue.main)
            .map { [weak self] solo, together -> String in
                guard let self else { return "" }
                let story = solo.first(where: { $0.id == self.storyID }) ?? together.first(where: { $0.id == self.storyID })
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
        creation = session.creation
        placeholderCoverName = session.placeholderCoverName
        startChapter = session.startChapter
        skipExplainer = onboarding.hasSeenAudioModeIntro
        creationStarted = false
        creationCancelled = false
        showsPitch = false
        pitchLines = []
        waitSpeechActive = false
        createdStory = nil
        lastNarratedText = nil
        noInputAttempts = 0
        options = []
        optionsAreEndings = false
        newChapterTitle = nil
        isLoadingOptions = false
        isGenerating = false
        recapOfferPending = false

        // A finished story reads start to finish, so Chapter 1 is what shows from the very first frame; a chosen chapter
        // (the car's chapter list) shows that chapter.
        let startsComplete = appState.story(with: session.id)?.isComplete ?? false
        currentChapterIndex = session.startChapter ?? (startsComplete ? 0 : nil)
        showsFirstFragmentOfChapter = startsComplete
        screen = session.creation != nil ? .creating : (skipExplainer ? .nowPlaying : .explainer)

        // Requesting here means the system permission prompts appear while the reader is still on the explainer.
        voice.requestPermissionsIfNeeded()
        // Switched on again here because `end()` releases it (the first time it is switched on by the line above).
        voice.activateAudioSession()
        // Background head start for narration: warms up the on-device voice and renders the standard prompts ahead of time.
        voice.prewarmNarration()
        voice.prerenderNarration(StandardVoicePrompt.allTexts)
        if creation != nil {
            beginCreation()
        } else if skipExplainer {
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
            if self.recapOfferPending {
                self.voice.speak(StandardVoicePrompt.welcomeBack.text) { [weak self] in
                    guard let self, self.recapOfferPending else { return }
                    self.listenForRecapAnswer()
                }
            } else if self.screen == .yourTurn, !self.isGenerating {
                self.voice.speak(StandardVoicePrompt.whichOption.text) { [weak self] in self?.listenForTurn() }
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
        creationCancelled = true
        isActive = false
        recapOfferPending = false
        isGenerating = false
        isLoadingOptions = false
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
        withAnimation { screen = .nowPlaying }
        startInitialNarration()
    }

    // MARK: - Screen actions

    private var story: Story? { appState.story(with: storyID) }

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

    /// "Skip to the end" means the story's actual tip, so this also clears any Outline-jump selection back to "follow the latest".
    func skipToEnd() {
        currentChapterIndex = nil
        promptForNextTurn()
    }

    func replayWholeStory() {
        currentChapterIndex = nil
        narrateWholeStoryFromBeginning()
    }

    /// The reader tapped option `number` on the Your Turn screen.
    func chooseOptionByTap(_ number: Int) {
        voice.stopEverything()
        choose(optionNumber: number)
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
        guard let story, story.chapters.indices.contains(effectiveChapterIndex) else {
            if story == nil, creation != nil, !creationCancelled {
                // A new story is still being made: the car shows the stock cover and "Stand by" instead of a blank screen.
                voice.updateNowPlayingInfo(
                    storyTitle: "Family Road Show",
                    chapterTitle: "Your new story",
                    chapterNumber: 1,
                    totalChapters: 1,
                    albumLine: "Stand by. Generating story",
                    artwork: NowPlayingArtwork.placeholder(coverName: placeholderCoverName)
                )
            } else {
                voice.clearNowPlayingInfo()
            }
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

    /// The short status on the car's third Now Playing line (the album field), most urgent first: the phone must be unlocked
    /// or open for narration to be prepared; then preparing (with a rounded estimate, so it does not tick every second);
    /// then writing the next part; then listening for the reader's answer; then paused; otherwise where the story is.
    private func statusLine(for story: Story) -> String {
        let blocked = UIApplication.shared.applicationState != .active
        if blocked && (voice.isPreparing || isGenerating) {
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
        if isGenerating { return "Writing the next part" }
        if screen == .yourTurn { return voice.isListening ? "What Happens Next · Listening" : "What Happens Next" }
        if voice.isListening { return "Listening for your answer" }
        if voice.isPaused { return "Paused" }
        return "Chapter \(effectiveChapterIndex + 1) of \(story.chapters.count)"
    }

    /// Runs the 10-second status refresh only while something is being prepared or written.
    private func updateStatusTimer() {
        let needed = isActive && (voice.isPreparing || isGenerating)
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

    // MARK: - A new story begun in Audio Only Mode

    /// Says "Stand by. Generating the start of your story." (the screen shows the same), makes the story, then carries on as
    /// if Audio Mode had opened on it: the explainer the first time, else straight into narration. If it cannot be made,
    /// Audio Mode closes and the setup screen shows why.
    private func beginCreation() {
        guard let creation, !creationStarted else { return }
        creationStarted = true
        let myToken = token
        showsPitch = ShortStoryPitch.shouldShow(subscriptionManager)
        // The pitch is shown (the carousel) but, for now, not spoken (`AppConfig.audioShortStoryPitchSpoken`).
        pitchLines = (showsPitch && AppConfig.audioShortStoryPitchSpoken) ? ShortStoryPitch.spokenLines : []
        waitSpeechActive = true
        voice.speak(StandardVoicePrompt.generatingOpening.text) { [self] in speakNextWaitLine() }
        Task { [self] in
            do {
                let story = try await creation()
                guard myToken == token, !creationCancelled else { return }
                if waitSpeechActive {
                    // A line of the pitch is being said: let it finish, then carry on (see `speakNextWaitLine`). If the
                    // voice never reports that it finished, carry on anyway after a few seconds.
                    createdStory = story
                    try? await Task.sleep(nanoseconds: 15_000_000_000)
                    if myToken == token, let waiting = createdStory, !creationCancelled {
                        createdStory = nil
                        waitSpeechActive = false
                        voice.stopEverything()
                        openCreatedStory(waiting)
                    }
                } else {
                    openCreatedStory(story)
                }
            } catch {
                guard myToken == token, !creationCancelled else { return }
                pitchLines = []
                waitSpeechActive = false
                voice.stopEverything()
                nav.audioCreationError = error.localizedDescription
                end()
                nav.audioModeSession = nil
            }
        }
    }

    /// Says the next line of the wait ("Stand by", then the Short Story pitch). Once the story is ready, the line being said
    /// is finished and the story takes over, so nothing is cut off mid-sentence.
    private func speakNextWaitLine() {
        guard !creationCancelled else { return }
        if let story = createdStory {
            createdStory = nil
            waitSpeechActive = false
            openCreatedStory(story)
            return
        }
        guard !pitchLines.isEmpty else {
            waitSpeechActive = false
            return
        }
        let line = pitchLines.removeFirst()
        voice.speak(line) { [self] in speakNextWaitLine() }
    }

    /// The story has been made: carry on as if Audio Mode had opened on it (the explainer the first time, else narration).
    private func openCreatedStory(_ story: Story) {
        storyID = story.id
        if skipExplainer {
            withAnimation { screen = .nowPlaying }
            startInitialNarration()
        } else {
            withAnimation { screen = .explainer }
        }
        refreshNowPlayingInfo()
    }

    /// Back from the Stand By screen: back to the setup screen. The story may still finish being made in the background; it
    /// will then be in the library.
    func cancelCreation() {
        end()
        nav.audioModeSession = nil
    }

    // MARK: - First narration

    /// Starts the very first narration of this session: a chosen chapter reads from there on, a finished story is heard
    /// start to finish, one still in progress is picked up where it left off (with a recap offer when there is a recap).
    private func startInitialNarration() {
        // The genre's intro music plays first (see `narrateAfterIntroMusic`), except when the reader is offered a recap:
        // then the offer is spoken at once, and the music comes after the answer (and after the recap, on a yes).
        if let chapter = startChapter, let current = story, current.chapters.indices.contains(chapter) {
            narrateAfterIntroMusic { [self] in narrateChapters(startingAt: chapter, of: current) }
        } else if story?.isComplete == true {
            narrateAfterIntroMusic { [self] in narrateWholeStoryFromBeginning() }
        } else if shouldOfferRecap {
            offerRecap()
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

    // MARK: - Recap (story so far)

    /// The saved recap of the story so far as it is spoken, or nil when the newest part has none. Everything that offers,
    /// speaks or lists the recap goes through this, so none of it appears when there is nothing to say.
    private var recapSpokenText: String? {
        guard AppConfig.recapEnabled,
              let text = story?.latestRecap?.text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        return text
    }

    /// Re-opening an unfinished story that has a recap: ask first whether to hear it. A story with a single part, a finished
    /// story (read from the beginning) and a story with no recap carry on without the offer.
    private var shouldOfferRecap: Bool {
        guard recapSpokenText != nil, let story else { return false }
        return !story.isComplete && story.fragmentCount >= 2
    }

    /// "Welcome back! Would you like a quick recap?" A yes or no is listened for only after the prompt. Silence is a no. The
    /// on-screen "Hear recap" and "Skip" buttons do the same as the voice answers.
    private func offerRecap() {
        recapOfferPending = true
        voice.speak(StandardVoicePrompt.welcomeBack.text) { [self] in
            guard recapOfferPending else { return }
            listenForRecapAnswer()
        }
    }

    private func listenForRecapAnswer() {
        voice.startListeningForCommand(
            onFinal: { [self] transcript in answerRecapOffer(VoiceCommandParser.parseAnswer(transcript)) },
            onTimeout: { [self] in answerRecapOffer(.no) }
        )
    }

    /// Closes the offer. A yes reads the recap, then the music, then the newest part in full; a no plays the music and then
    /// the newest part. Only the first answer counts.
    func answerRecapOffer(_ answer: SpokenAnswer) {
        guard recapOfferPending else { return }
        recapOfferPending = false
        voice.stopListening()
        // Yes or no, the genre's music plays before the newest part: right away on a no, after the recap on a yes, so the
        // recap and the story are not run together.
        let narrateLatest = { [self] in
            narrateAfterIntroMusic { [self] in narrateAndAdvance([latestFragmentText()], showsFirstFragmentOfChapter: false) }
        }
        if answer == .yes, recapSpokenText != nil {
            speakRecap(then: narrateLatest)
        } else {
            narrateLatest()
        }
    }

    /// "OK, just a moment.", then "OK, here's the story so far." and the saved recap, then `next`. With no recap it just
    /// carries on. The recap takes a few seconds to render and the voice plays nothing until everything in one request is
    /// ready, so the short "just a moment" is said at once (it is a standard prompt, already rendered) and the recap starts
    /// rendering in the background at the same time. It is listed first so the standard prompts still being rendered ahead
    /// carry on after it.
    private func speakRecap(then next: @escaping () -> Void) {
        guard let text = recapSpokenText else {
            next()
            return
        }
        voice.setNarrationGenre(story?.narrationGenre)
        voice.prerenderNarration([text] + StandardVoicePrompt.allTexts)
        voice.speak(StandardVoicePrompt.okJustAMoment.text) { [self] in
            voice.speak([StandardVoicePrompt.okRecap.text, text]) { next() }
        }
    }

    // MARK: - Voice loop

    /// Speaks `segments`, then moves on to the next-turn prompt once narration finishes naturally. Passing nothing to say
    /// skips straight to the prompt.
    private func narrateAndAdvance(_ segments: [String], showsFirstFragmentOfChapter: Bool) {
        self.showsFirstFragmentOfChapter = showsFirstFragmentOfChapter
        let nonEmpty = segments
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !nonEmpty.isEmpty else {
            promptForNextTurn()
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
            promptForNextTurn(afterNarrationOfLastPart: isLastChapter)
        }
    }

    /// The genre whose music should cover a wait while narration is rendered: only for a FINISHED story. For a story still
    /// in progress this is nil and the usual "Stand by. Warming up narration." announcement is spoken instead.
    private var waitMusicGenre: StoryGenreCategory? {
        story?.isComplete == true ? story?.narrationGenre : nil
    }

    /// Speaks a command's confirmation ("Playing that again."), then carries on with `next`.
    private func confirm(_ prompt: StandardVoicePrompt, then next: @escaping () -> Void) {
        voice.speak(prompt.text) { next() }
    }

    /// Starts a fresh turn: works out the options the reader can choose between, then reads them aloud and starts listening.
    /// The on-screen "Your Turn" cards are the backup for when voice isn't working or isn't wanted. Resets the no-input
    /// counter; re-listening after a timeout, an unrecognised answer or "Help" goes through `listenForTurn()` directly.
    func promptForNextTurn(afterNarrationOfLastPart: Bool = false) {
        // An unfinished Short or Long Story whose plan has ended can't take another turn: say so (once, after the last part
        // has been read) and stay on Now Playing, where the story can still be replayed.
        if let lockedType = appState.lockedStoryType(for: storyID), story?.isComplete != true {
            voice.speak(PlanEndedNotice.spoken(for: lockedType)) { [self] in
                voice.stopEverything()
                withAnimation { screen = .nowPlaying }
            }
            return
        }
        // A story that has been ended, or has written its whole fragment allowance, can't take another turn: don't ask
        // "What happens next?" or listen. Stay on Now Playing; the reader can replay the story from there or go back.
        if appState.isStoryFinished(storyID) {
            withAnimation { screen = .nowPlaying }
            if afterNarrationOfLastPart {
                // The last part has just been read: the music comes back softly, then "The End.", then the music rises.
                voice.stopListening()
                voice.playStoryEnding(genre: story?.narrationGenre)
            } else {
                voice.stopEverything()
            }
            return
        }
        noInputAttempts = 0
        withAnimation { screen = .yourTurn }
        loadOptions()
    }

    /// Fills `options` for this turn and announces them. The story's own "what happens next" ideas are already on file (they
    /// came with the last part); when the next part is the story's last, the ways to end it are fetched fresh.
    private func loadOptions() {
        guard let story else { return }
        if appState.mustEndStoryOnly(storyID) {
            optionsAreEndings = true
            newChapterTitle = nil
            options = []
            fetchEndingOptions(spoken: [StandardVoicePrompt.gettingEndings.text], restoring: nil)
        } else {
            optionsAreEndings = false
            newChapterTitle = appState.suggestedNewChapterTitle(for: storyID)
            options = Array((story.suggestedNextIdeas ?? []).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.prefix(3))
            announceOptions(announcingNewChapter: true)
        }
    }

    /// Fetches the ways to end the story and announces them. Fetching takes a few seconds, so `spoken` is said first, out
    /// loud, so the wait is never silent; the options announcement replaces it when they arrive. `previous` is the turn the
    /// reader was on when they asked to end the story by voice: if no endings come back, that turn is restored and offered again.
    private func fetchEndingOptions(spoken: [String], restoring previous: (options: [String], areEndings: Bool, chapterTitle: String?)?) {
        isLoadingOptions = true
        voice.speak(spoken) {}
        let myToken = token
        let id = storyID
        Task { [self] in
            let fetched = (try? await appState.suggestConclusions(for: id)) ?? []
            guard myToken == token else { return }
            let ideas = Array(fetched.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.prefix(3))
            isLoadingOptions = false
            // The reader may have left the screen while these were being fetched.
            guard screen == .yourTurn else { options = ideas; return }
            if ideas.isEmpty, let previous {
                options = previous.options
                optionsAreEndings = previous.areEndings
                newChapterTitle = previous.chapterTitle
                voice.speak(StandardVoicePrompt.generationFailed.text) { [self] in announceOptions() }
                return
            }
            options = ideas
            announceOptions()
        }
    }

    /// "What happens next? Select between the following options. Option one. ... Which option do you want? You can also say
    /// Help if you need more help." The standard phrases are separate segments so each comes from the shared standard-voice
    /// folder; the options themselves are story text. Listening starts when it has finished.
    ///
    /// `announcingNewChapter`: a new turn (not "options again" or a retry) opens with "New chapter, <name>." when the next
    /// part starts a new chapter.
    func announceOptions(leading: StandardVoicePrompt? = nil, announcingNewChapter: Bool = false) {
        guard !options.isEmpty else {
            print("AudioModeController: no options to offer for this turn")
            voice.speak(StandardVoicePrompt.noOptions.text) { [self] in listenForTurn() }
            return
        }
        var segments = [String]()
        if let leading { segments.append(leading.text) }
        if announcingNewChapter, !optionsAreEndings, let title = newChapterTitle {
            segments.append("New chapter, \(title.trimmingCharacters(in: CharacterSet(charactersIn: ".!?: ")))." )
        }
        segments.append((optionsAreEndings ? StandardVoicePrompt.howToEnd : StandardVoicePrompt.whatHappensNext).text)
        for (index, option) in options.enumerated() {
            segments.append(StandardVoicePrompt.option(index + 1).text)
            segments.append(option)
        }
        segments.append(StandardVoicePrompt.whichOption.text)
        voice.speak(segments) { [self] in
            listenForTurn()
        }
    }

    /// Starts listening for a command, with a hard ~15s timeout in case nothing is said at all. On timeout, re-asks "Which
    /// option do you want?" up to twice more before giving up and waiting for a manual tap.
    func listenForTurn() {
        audioTimingLog("turn: listening for the reader")
        voice.startListeningForCommand(
            onFinal: { [self] transcript in
                noInputAttempts = 0
                handle(transcript: transcript)
            },
            onTimeout: { [self] in
                noInputAttempts += 1
                if noInputAttempts >= 3 {
                    noInputAttempts = 0
                    voice.speak(StandardVoicePrompt.leaveItHere.text) {}
                } else {
                    voice.speak(StandardVoicePrompt.whichOption.text) { [self] in
                        listenForTurn()
                    }
                }
            }
        )
    }

    private func handle(transcript: String) {
        audioTimingLog("turn: heard \"\(transcript)\"")
        switch VoiceCommandParser.parse(transcript) {
        case .help:
            // The recap command is listed only when there is a recap to read.
            let helpPrompt: StandardVoicePrompt = recapSpokenText != nil ? .helpWithRecap : .help
            voice.speak([StandardVoicePrompt.okHelp.text, helpPrompt.text]) { [self] in
                listenForTurn()
            }
        case .recap:
            // Reads the recap, then asks "What happens next?" again. With no recap the narrator says so and listens again.
            if recapSpokenText != nil {
                speakRecap { [self] in announceOptions() }
            } else {
                voice.speak(StandardVoicePrompt.noRecapYet.text) { [self] in listenForTurn() }
            }
        case .repeatOptions:
            announceOptions(leading: .okOptionsAgain)
        case .chooseOption(let number):
            if options.indices.contains(number - 1) {
                choose(optionNumber: number, spokenBack: true)
            } else {
                // "Option three" when there are only two.
                voice.speak(StandardVoicePrompt.didntCatch.text) { [self] in
                    listenForTurn()
                }
            }
        case .unrecognized:
            voice.speak(StandardVoicePrompt.didntCatch.text) { [self] in
                listenForTurn()
            }
        case .playAgain:
            withAnimation { screen = .nowPlaying }
            // Repeating exactly what was last narrated, verbatim, so this reuses whichever fragment-counter mode was showing.
            let showsFirst = showsFirstFragmentOfChapter
            confirm(.okPlayAgain) { [self] in
                narrateAndAdvance(lastNarratedText ?? [latestFragmentText()], showsFirstFragmentOfChapter: showsFirst)
            }
        case .playChapterFromBeginning:
            withAnimation { screen = .nowPlaying }
            confirm(.okPlayChapter) { [self] in
                narrateAndAdvance(chapterNarrationSegments(effectiveChapterIndex), showsFirstFragmentOfChapter: true)
            }
        case .playStoryFromBeginning:
            withAnimation { screen = .nowPlaying }
            confirm(.okPlayStory) { [self] in narrateWholeStoryFromBeginning() }
        case .pause:
            confirm(.okPause) { [self] in exitAudioMode() }
        case .endStory:
            // The normal ending flow, the same as the "End the Story" tab of the Reading Pane's sheet: the ways to end the
            // story are fetched and read out, and the story ends with the one the reader picks (never just marked
            // complete). When the options on offer already are the endings, they are simply read again.
            if optionsAreEndings, !options.isEmpty {
                announceOptions(leading: .okOptionsAgain)
            } else {
                let previous = (options: options, areEndings: optionsAreEndings, chapterTitle: newChapterTitle)
                optionsAreEndings = true
                newChapterTitle = nil
                options = []
                fetchEndingOptions(spoken: [StandardVoicePrompt.okEndStory.text, StandardVoicePrompt.gettingEndings.text], restoring: previous)
            }
        }
    }

    /// The reader picked option `number` (1...3): writes the next part from that option, or the story's ending when the
    /// options were ways to end it. The options came from the app, so they are not sent for moderation.
    ///
    /// `spokenBack`: the choice was made by voice, so it is repeated back ("OK, generating option one. Stand by.") in place
    /// of the plain "Stand by. Generating the next part of your story."
    func choose(optionNumber number: Int, spokenBack: Bool = false) {
        guard options.indices.contains(number - 1) else { return }
        let option = options[number - 1]
        let isEnding = optionsAreEndings
        let id = storyID
        currentChapterIndex = nil
        let announcement: StandardVoicePrompt = spokenBack
            ? .choosing(option: number, isEnding: isEnding)
            : .generating
        let chapterTitle = isEnding ? nil : newChapterTitle
        generateAndNarrate(announcing: announcement) { [appState] in
            if isEnding {
                try await appState.endStory(id, withPrompt: option, moderateInput: false)
            } else if let chapterTitle {
                // The story flow reached a new phase: the option opens a new chapter with the announced name.
                try await appState.startNewChapter(id, title: chapterTitle, openingPrompt: option, moderateInput: false)
            } else {
                try await appState.continueStory(id, withPrompt: option, moderateInput: false)
            }
        }
    }

    /// Runs a generation call and, on success, narrates whatever is now the latest fragment. These are real network calls,
    /// so on failure this speaks a short apology instead of narrating stale text, then falls back to the normal "what
    /// happens next?" prompt so the hands-free loop doesn't stall. If the session was replaced or ended meanwhile, the story
    /// is still saved but nothing is spoken or shown.
    private func generateAndNarrate(announcing announcement: StandardVoicePrompt = .generating, _ generate: @escaping () async throws -> Void) {
        // Stay on the Your Turn screen (showing "Stand by") and say so out loud, so the wait is never silent.
        isGenerating = true
        withAnimation { screen = .yourTurn }
        voice.speak(announcement.text) {}
        let generationAskedAt = Date()
        let myToken = token
        audioTimingLog("turn: next part asked for")
        Task { [self] in
            do {
                try await generate()
                guard myToken == token else { return }
                audioTimingLog("turn: next part written and saved after \(String(format: "%.1f", Date().timeIntervalSince(generationAskedAt))) s")
                isGenerating = false
                // The new part is ready: back to Now Playing while it is narrated.
                withAnimation { screen = .nowPlaying }
                // A fragment was just generated: always show it as the newest one.
                narrateAndAdvance([latestFragmentText()], showsFirstFragmentOfChapter: false)
            } catch {
                guard myToken == token else { return }
                // Back to the same options, so the reader can pick again.
                isGenerating = false
                withAnimation { screen = .yourTurn }
                voice.speak(StandardVoicePrompt.generationFailed.text) { [self] in
                    announceOptions()
                }
            }
        }
    }

    // MARK: - What to narrate

    /// "Chapter 1. The Departure." spoken right before that chapter's first fragment, wherever narration reaches it.
    private func chapterAnnouncement(_ chapterIndex: Int, title: String) -> String {
        "Chapter \(chapterIndex + 1). \(title)."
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
    /// finishes, then falls into the normal "what happens next?" prompt after the last chapter.
    func narrateWholeStoryFromBeginning() {
        guard let story, !story.chapters.isEmpty else {
            promptForNextTurn()
            return
        }
        narrateChapters(startingAt: 0, of: story)
    }

    private func narrateChapters(startingAt index: Int, of story: Story) {
        guard story.chapters.indices.contains(index) else {
            // Read through to the end of the last chapter.
            promptForNextTurn(afterNarrationOfLastPart: true)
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
