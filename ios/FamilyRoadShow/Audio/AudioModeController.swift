import SwiftUI
import UIKit
import Combine

enum AudioScreen {
    case explainer, nowPlaying, outline
}

/// Audio Only Mode: narrates a saved game, chapter by chapter, with the recap offer and the car's controls. (Family Road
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
    /// True while the "Welcome back! Would you like a quick recap?" offer is open: Now Playing shows "Hear recap" and "Skip".
    @Published var recapOfferPending = false

    private var startChapter: Int?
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
        startChapter = session.startChapter
        skipExplainer = onboarding.hasSeenAudioModeIntro
        lastNarratedText = nil
        recapOfferPending = false

        // A finished story reads start to finish, so Chapter 1 is what shows from the very first frame; a chosen chapter
        // (the car's chapter list) shows that chapter.
        let startsComplete = appState.story(with: session.id)?.isComplete ?? false
        currentChapterIndex = session.startChapter ?? (startsComplete ? 0 : nil)
        showsFirstFragmentOfChapter = startsComplete
        screen = skipExplainer ? .nowPlaying : .explainer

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
            if self.recapOfferPending {
                self.voice.speak(StandardVoicePrompt.welcomeBack.text) { [weak self] in
                    guard let self, self.recapOfferPending else { return }
                    self.listenForRecapAnswer()
                }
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
        recapOfferPending = false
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
        return "Chapter \(effectiveChapterIndex + 1) of \(story.chapters.count)"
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

    // MARK: - What to narrate

    /// "Chapter 1. The Departure." spoken right before that chapter's first fragment, wherever narration reaches it.
    ///
    /// A one-chapter game with a cast (every Silly Story) opens like a game show instead: "The Great Snack Heist.
    /// Starring Ava as the detective who cracks the case, Dad as the snack thief, …"
    private func chapterAnnouncement(_ chapterIndex: Int, title: String) -> String {
        if let story, story.chapters.count == 1, let cast = story.cast, !cast.isEmpty {
            let names = cast.map(\.line)
            let list = names.count > 1 ? names.dropLast().joined(separator: ", ") + ", and " + (names.last ?? "") : names[0]
            return "\(story.title). Starring \(list)."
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
