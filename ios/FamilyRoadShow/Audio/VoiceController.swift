import Foundation
import Combine
import AVFoundation
import Speech
import MediaPlayer
import CallKit

/// Drives the hands-free voice loop for Audio Only Mode: text-to-speech
/// narration via a swappable `NarrationEngine` (Apple's on-device
/// synthesizer by default, or Soprano via MLXAudioTTS — see
/// `NarrationEngineFactory`), and live speech-to-text via
/// `SFSpeechRecognizer` + `AVAudioEngine` for answering "What happens
/// next?". Speech recognition always runs through Apple's on-device APIs
/// regardless of which narration engine is selected — only the "speak this
/// text aloud" half of the loop is swappable. `AudioModeFlowView` owns a
/// single instance of this and treats it as the one source of truth for "is
/// the story currently talking, or currently listening" — the sub-screens
/// (Now Playing, Your Turn) just reflect its published state rather than
/// running their own timers or mock delays.
///
/// Narration and recognition never run at the same time: listening for the
/// reader's answer only ever starts inside an `onFinish` callback, after
/// whatever prompted it has already finished speaking (see
/// `AudioModeFlowView.promptForNextTurn()`). There used to be a "Stop"
/// barge-in word watched for WHILE narrating, which meant the mic really
/// was open alongside the speaker — that's been removed; interrupting
/// narration is a manual tap now (the "Stop & Ask"/fast-forward controls in
/// `AudioModeNowPlayingView`), not a spoken command. That's what keeps this
/// simple: the session stays in `.spokenAudio` mode — Apple's own mode for
/// continuous narration/audiobook-style playback, which lets a brief prompt
/// from another app (Maps navigation, an alarm) duck or pause our narration
/// instead of the two fighting for the speaker, useful for CarPlay — for
/// the entire Audio Mode session, with no need for `.voiceChat`'s echo
/// cancellation. That mode exists specifically for when playback and
/// recording happen through the same mic/speaker at once, which no longer
/// happens here.
@MainActor
final class VoiceController: NSObject, ObservableObject {
    @Published private(set) var isSpeaking = false
    @Published private(set) var isPaused = false
    /// Mirrors the active `NarrationEngine`'s own `isPreparing` — true while
    /// it's synthesizing audio for a chunk of text but hasn't started
    /// playing it yet. Always false for the Apple engine; can be
    /// momentarily true for Soprano. See `NarrationEngine.isPreparing`.
    @Published private(set) var isPreparing = false
    /// Mirrors the active engine's own `preparingFragmentIndex`/`Total` —
    /// see `NarrationEngine.preparingFragmentIndex`. Both nil except
    /// while Soprano is rendering a multi-fragment chapter ahead of
    /// playback.
    @Published private(set) var preparingFragmentIndex: Int?
    @Published private(set) var preparingFragmentTotal: Int?
    /// Mirrors the active engine's own `playingFragmentIndex`/`Total` —
    /// see `NarrationEngine.playingFragmentIndex`. Both nil except while
    /// Soprano is actually playing back one of a multi-fragment
    /// chapter's rendered files.
    @Published private(set) var playingFragmentIndex: Int?
    @Published private(set) var playingFragmentTotal: Int?
    /// Mirrors the active engine's `preparingEstimatedFinish` -- when the
    /// current batch of fragment renders is projected to be done. Drives
    /// the "time left" countdown overlay in Audio Mode. Nil when there's
    /// no estimate (see `NarrationEngine.preparingEstimatedFinish`).
    @Published private(set) var preparingEstimatedFinish: Date?
    @Published private(set) var isListening = false
    /// True while the genre's intro music is playing, before the story is narrated (see `playIntroMusic`).
    @Published private(set) var isPlayingIntro = false
    @Published private(set) var introIsPaused = false
    @Published private(set) var liveTranscript = ""
    /// Set if mic or speech-recognition permission was denied (or the audio
    /// session itself failed to configure) — the UI falls back to
    /// tap-only controls when this is true, per "the screens are there as a
    /// backup."
    @Published var permissionDenied = false

    /// The actual "speak this text" backend — Apple's synthesizer or
    /// Soprano, picked once at init time from `NarrationPreference.selected` via
    /// `NarrationEngineFactory`. Everything below that isn't in the
    /// "Speaking" section is speech RECOGNITION plumbing, which is unrelated
    /// to this choice and always runs through Apple's on-device APIs.
    private let narrationEngine: NarrationEngine
    /// Says "Stand by" and the 30-second time-left announcements while the engine is preparing narration.
    private let preparationAnnouncer: PreparationAnnouncer
    /// A new engine for every listen (`beginRecognition`): an engine that was built while the phone was on another audio
    /// route (speaker or AirPods playing) keeps that route's microphone format, which is wrong once the mic moves to
    /// Bluetooth (AirPods' mic is 16 kHz mono) and left the recognizer hearing nothing.
    private var audioEngine = AVAudioEngine()
    private let introMusic = IntroMusicPlayer()
    /// Music under the "wait" while a finished story's narration renders, and under "The End." (see
    /// `speak(_:waitMusicFor:onFinish:)` and `playStoryEnding`).
    private let backgroundMusic = BackgroundMusicPlayer()
    /// The game show theme under the Silly Story host (see `startShowTheme`). Its own player, so the wait and ending
    /// music and `stopEverything` (used by "Pick for me") leave it alone; Audio Mode stops it with `stopShowTheme`.
    private let showTheme = BackgroundMusicPlayer()
    private var showThemeTask: Task<Void, Never>?
    /// The music file to play if the NEXT narration has to be prepared first (set by `speak`, nil when there is none).
    private var waitMusicURL: URL?
    private var isPlayingWaitMusic = false
    /// Changes whenever the story ending is cancelled, so a stale "The End." step does nothing.
    private var endingToken = UUID()
    /// True between `startIntroMusic` and the `speak` that follows it, so that speak does not cut the music off.
    private var introHoldPending = false
    private let speechRecognizer = SFSpeechRecognizer(locale: .current) ?? SFSpeechRecognizer()

    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    // Diagnostics (AppConfig.logAudioDiagnostics): see AudioDiagnosticsLog at the end of this file.
    private var currentGate: MicGate?
    private var engineChangeObserver: NSObjectProtocol?
    private var listenCount = 0
    private var listenSerial = 0
    private var silenceWorkItem: DispatchWorkItem?
    /// The hard ~15s "nothing was said at all" backstop scheduled by
    /// `startListeningForCommand`. Has to be an instance property (not just
    /// a local var captured by its own closure) so `stopListening()` can
    /// cancel it directly — otherwise leaving Audio Mode mid-listen didn't
    /// actually stop this timer, and it would still fire minutes later,
    /// invoking that turn's `onTimeout` (which re-prompts "What happens
    /// next?" and starts listening all over again) even though the screen
    /// showing that turn was long gone.
    private var overallTimeoutWorkItem: DispatchWorkItem?

    private var didRequestPermissions = false

    override init() {
        let engine = NarrationEngineFactory.make()
        narrationEngine = engine
        preparationAnnouncer = PreparationAnnouncer(clipURL: { [weak engine] text in engine?.standardClipURL(for: text) })
        super.init()
        engine.onStateChange = { [weak self] in self?.syncNarrationState() }
    }

    /// Copies the active `NarrationEngine`'s state into this object's own
    /// `@Published` properties — SwiftUI needs the `@Published` object
    /// itself to change for views to re-render, not just the engine behind
    /// it, which is why every engine reports back through `onStateChange`
    /// instead of `VoiceController` reading its properties directly.
    private func syncNarrationState() {
        isSpeaking = narrationEngine.isSpeaking
        isPaused = narrationEngine.isPaused
        isPreparing = narrationEngine.isPreparing
        preparingFragmentIndex = narrationEngine.preparingFragmentIndex
        preparingFragmentTotal = narrationEngine.preparingFragmentTotal
        playingFragmentIndex = narrationEngine.playingFragmentIndex
        playingFragmentTotal = narrationEngine.playingFragmentTotal
        preparingEstimatedFinish = narrationEngine.preparingEstimatedFinish
        updateWaitingMusic()
        preparationAnnouncer.update(isPreparing: isPreparing, estimatedFinish: preparingEstimatedFinish)
    }

    /// Starts the wait music when the engine begins preparing narration that `speak` marked for it, and fades it out when
    /// the preparation ends. The spoken "Stand by" / time-left announcements stay silent while it plays.
    private func updateWaitingMusic() {
        if isPreparing {
            guard let url = waitMusicURL, !isPlayingWaitMusic, !isPlayingIntro else { return }
            if backgroundMusic.play(url: url, volume: Float(AppConfig.audioWaitMusicVolume)) {
                isPlayingWaitMusic = true
                preparationAnnouncer.silenceUntil = .distantFuture
            }
        } else if isPlayingWaitMusic {
            isPlayingWaitMusic = false
            preparationAnnouncer.silenceUntil = nil
            backgroundMusic.fadeOutAndStop(after: 0, fade: 1.2)
        }
    }

    /// Stops the wait music / story-ending music at once and cancels a story ending that has not finished.
    private func stopBackgroundMusic() {
        endingToken = UUID()
        backgroundMusic.stop()
        if isPlayingWaitMusic {
            isPlayingWaitMusic = false
            preparationAnnouncer.silenceUntil = nil
        }
    }

    // MARK: - Permissions

    /// Requests microphone + speech-recognition permission once, up front
    /// (called from `AudioModeFlowView` as soon as the flow appears) rather
    /// than the first time a voice feature is actually needed mid-narration
    /// — asking then would be a jarring interruption to something that's
    /// supposed to be hands-free. Safe to call more than once; only
    /// actually prompts the first time.
    func requestPermissionsIfNeeded() {
        guard !didRequestPermissions else { return }
        didRequestPermissions = true
        AudioDiagnosticsLog.installObserversIfNeeded()
        diagnosticSnapshot("Audio Mode opened (before asking for permissions)")

        SFSpeechRecognizer.requestAuthorization { [weak self] status in
            Task { @MainActor in
                guard let self else { return }
                audioTrace("[FamilyRoadShow/Audio] speech recognition permission answer: \(status.rawValue) (3 = allowed)")
                if status != .authorized { self.permissionDenied = true }
            }
        }
        AVAudioApplication.requestRecordPermission { [weak self] granted in
            Task { @MainActor in
                guard let self else { return }
                audioTrace("[FamilyRoadShow/Audio] microphone permission answer: \(granted ? "allowed" : "DENIED")")
                if !granted { self.permissionDenied = true }
            }
        }

        do {
            let session = AVAudioSession.sharedInstance()
            // `.spokenAudio` — Apple's mode for continuous narration/
            // audiobook-style playback — for the entire Audio Mode session.
            // See the type-level note above for why `.voiceChat`'s echo
            // cancellation isn't needed: narration and recognition never
            // run at the same time here.
            try session.setCategory(.playAndRecord, mode: .spokenAudio, options: [.defaultToSpeaker, .allowBluetoothHFP, .allowBluetoothA2DP])
            try session.setActive(true, options: .notifyOthersOnDeactivation)
            diagnosticSnapshot("audio session configured")
        } catch {
            permissionDenied = true
            audioTrace("VoiceController: failed to configure AVAudioSession: \(error)")
        }
    }

    // MARK: - Audio session

    /// Switches the audio session on, as `requestPermissionsIfNeeded` does the first time. Called whenever Audio Mode starts,
    /// because `releaseAudioSession()` switches it off when Audio Mode ends.
    func activateAudioSession() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .spokenAudio, options: [.defaultToSpeaker, .allowBluetoothHFP, .allowBluetoothA2DP])
            try session.setActive(true)
        } catch {
            audioTrace("[FamilyRoadShow/Audio] could not switch the audio session on: \(error)")
        }
    }

    /// Switches the audio session off and tells other apps that were interrupted (and the car) they can have the audio back.
    /// Call it after everything is stopped; iOS refuses while anything of ours is still playing or recording, which is only
    /// logged. Safe to call when it is already off.
    func releaseAudioSession() {
        do {
            try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            audioTrace("[FamilyRoadShow/Audio] audio session released")
        } catch {
            audioTrace("[FamilyRoadShow/Audio] could not release the audio session: \(error)")
        }
    }

    // MARK: - Speaking

    /// Every call here just forwards to the active `NarrationEngine` — see
    /// that protocol for the actual behavior contract. Keeping these as
    /// thin pass-throughs (rather than having callers reach
    /// `narrationEngine` directly) is what let the rename from
    /// `AVSpeechSynthesizer`-specific code to a swappable engine happen
    /// without touching `AudioModeFlowView`, `AudioModeNowPlayingView`, or
    /// `AudioModeYourTurnView` at all.
    ///
    /// `waitMusicFor`: when the narration has to be prepared before it can play and this genre has music, the music
    /// plays during the wait INSTEAD of the spoken "Stand by. Warming up narration." / time-left announcements.
    func speak(_ segments: [String], waitMusicFor genre: StoryGenreCategory? = nil, onFinish: @escaping () -> Void) {
        stopBackgroundMusic()
        // Only a caller that names a genre gets wait music (with no genre file that is the show theme); plain host lines never do.
        waitMusicURL = (AppConfig.audioWaitMusic && genre != nil) ? IntroMusic.url(for: genre) : nil
        // Anything that starts the voice (a chapter jump, a skip button ...) also ends the intro music, and the
        // narration the music was waiting to start is not started a second time.
        if introHoldPending {
            introHoldPending = false
        } else {
            stopIntroMusic()
        }
        narrationEngine.speak(segments, onFinish: onFinish)
    }

    // MARK: - Intro music

    /// Plays the genre's intro music (`IntroMusic`), then calls `onFinish` so the caller can start the voice. With no
    /// sound file for the genre (or the music turned off in `AppConfig`) `onFinish` is called at once. If the music is
    /// cut short (`stopIntroMusic`, `speak`, leaving Audio Mode) `onFinish` is NOT called.
    func playIntroMusic(for genre: StoryGenreCategory?, then onFinish: @escaping () -> Void) {
        stopIntroMusic()
        guard let url = IntroMusic.url(for: genre) else {
            onFinish()
            return
        }
        isPlayingIntro = true
        introIsPaused = false
        // The music covers the wait while the narration is prepared, so "Stand by" and the time-left announcements
        // are not spoken for that wait (until shortly after the music ends).
        preparationAnnouncer.silenceUntil = .distantFuture
        let started = introMusic.play(url: url, narrationIsReady: nil) { [weak self] in
            self?.isPlayingIntro = false
            self?.introIsPaused = false
            self?.preparationAnnouncer.silenceUntil = Date().addingTimeInterval(20)
            onFinish()
        }
        if !started {
            isPlayingIntro = false
            preparationAnnouncer.silenceUntil = nil
            onFinish()
        }
    }

    /// Starts the genre's intro music AND holds the narration engine's playback, so the caller can `speak(...)` the first
    /// narration straight away: it is rendered while the music plays (the engine shows its "Preparing narration"
    /// countdown) and starts when the music ends. Returns false (nothing started) when there is no music for the genre
    /// or the engine can't hold playback; use `playIntroMusic(for:then:)` then. Follow with `speak`, then
    /// `releaseIntroHoldPending()`.
    func startIntroMusic(for genre: StoryGenreCategory?) -> Bool {
        stopIntroMusic()
        guard narrationEngine.supportsPlaybackHold, let url = IntroMusic.url(for: genre) else { return false }
        narrationEngine.setPlaybackHold(true)
        isPlayingIntro = true
        introIsPaused = false
        preparationAnnouncer.silenceUntil = .distantFuture
        let started = introMusic.play(url: url, narrationIsReady: { [weak self] in
            !(self?.narrationEngine.isPreparing ?? false)
        }) { [weak self] in
            guard let self else { return }
            self.isPlayingIntro = false
            self.introIsPaused = false
            self.preparationAnnouncer.silenceUntil = Date().addingTimeInterval(20)
            self.narrationEngine.setPlaybackHold(false)
        }
        if !started {
            isPlayingIntro = false
            narrationEngine.setPlaybackHold(false)
            preparationAnnouncer.silenceUntil = nil
            return false
        }
        introHoldPending = true
        return true
    }

    /// Call right after the `speak` that follows `startIntroMusic` (also when no speak happened).
    func releaseIntroHoldPending() {
        introHoldPending = false
    }

    func stopIntroMusic() {
        introHoldPending = false
        narrationEngine.setPlaybackHold(false)
        // Music cut short (not finished): a wait that follows is not covered by it, so announce as usual.
        if isPlayingIntro { preparationAnnouncer.silenceUntil = nil }
        introMusic.stop()
        isPlayingIntro = false
        introIsPaused = false
    }

    /// Convenience for the common case of a single short UI prompt ("What
    /// happens next?", "Your story is complete.") rather than a chapter's
    /// worth of story fragments — every one of those call sites throughout
    /// `AudioModeFlowView` stays exactly as it was, unaffected by
    /// `speak(_:onFinish:)` above growing a segments parameter.
    func speak(_ text: String, onFinish: @escaping () -> Void) {
        speak([text], onFinish: onFinish)
    }

    /// Tells the active engine which genre the story being narrated
    /// belongs to, so it can vary tone/emotion if it knows how to —
    /// currently only `QwenNarrationEngine` does anything with this (see
    /// its `currentGenre`/`voiceInstruction(forGenre:)`); a no-op
    /// downcast miss for every other engine. Called once from
    /// `AudioModeFlowView` right before a "real" story narration starts
    /// (`narrateAndAdvance(_:showsFirstFragmentOfChapter:)`,
    /// `narrateChapters(startingAt:of:)`) — deliberately NOT called
    /// before short UI-only prompts like "What happens next?", which have
    /// no genre of their own to speak of.
    func setNarrationGenre(_ genre: StoryGenreCategory?) {
        (narrationEngine as? QwenNarrationEngine)?.currentGenre = genre
    }

    /// The end of a story: the genre's music comes back softly, then "The End." is spoken over it; once that has
    /// finished the music rises, holds, and fades out. `onFinish` runs when "The End." has been spoken. A genre with no
    /// music (or the music turned off) just gets "The End.". Anything that stops the voice cancels the rest.
    func playStoryEnding(genre: StoryGenreCategory?, onFinish: @escaping () -> Void = {}) {
        stopBackgroundMusic()
        waitMusicURL = nil
        let url = AppConfig.audioEndMusic ? IntroMusic.url(for: genre) : nil
        let musicStarted = url.map { backgroundMusic.play(url: $0, volume: Float(AppConfig.audioEndMusicSoftVolume)) } ?? false
        let token = endingToken
        Task { @MainActor [weak self] in
            if musicStarted {
                try? await Task.sleep(nanoseconds: UInt64(AppConfig.audioEndMusicLeadSeconds * 1_000_000_000))
            }
            guard let self, token == self.endingToken else { return }
            self.narrationEngine.speak([StandardVoicePrompt.theEnd.text]) { [weak self] in
                guard let self, token == self.endingToken else { return }
                if musicStarted {
                    self.backgroundMusic.setVolume(Float(AppConfig.audioEndMusicLoudVolume), fade: AppConfig.audioEndMusicRiseSeconds)
                    self.backgroundMusic.fadeOutAndStop(
                        after: AppConfig.audioEndMusicRiseSeconds + AppConfig.audioEndMusicHoldSeconds,
                        fade: AppConfig.audioEndMusicFadeSeconds
                    )
                }
                onFinish()
            }
        }
    }

    // MARK: - Game show theme (Silly Story host)

    /// The theme plays out loud for `AppConfig.showThemeOpenSeconds`, then fades down to a soft bed under the host, and
    /// `onReady` runs once the fade is done (at once when there is no music). It loops until `stopShowTheme`.
    func startShowTheme(then onReady: @escaping () -> Void) {
        stopShowTheme(fade: 0)
        guard AppConfig.showThemeMusic, let url = ShowTheme.url,
              showTheme.play(url: url, volume: Float(AppConfig.showThemeLoudVolume)) else {
            onReady()
            return
        }
        showThemeTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(AppConfig.showThemeOpenSeconds * 1_000_000_000))
            guard !Task.isCancelled, let self else { return }
            self.showTheme.setVolume(Float(AppConfig.showThemeBedVolume), fade: AppConfig.showThemeFadeSeconds)
            try? await Task.sleep(nanoseconds: UInt64(AppConfig.showThemeFadeSeconds * 1_000_000_000))
            guard !Task.isCancelled else { return }
            onReady()
        }
    }

    /// While the microphone is open the theme drops to `showThemeListeningVolume` (default silent: the mic would hear it
    /// through the speaker and mishear the word), and comes back to the soft bed when the host speaks again.
    func setShowThemeListening(_ listening: Bool) {
        guard showTheme.isPlaying else { return }
        if listening {
            showTheme.setVolume(Float(AppConfig.showThemeListeningVolume), fade: 0.25)
        } else {
            showTheme.setVolume(Float(AppConfig.showThemeBedVolume), fade: 0.8)
        }
    }

    /// After a phone call or navigation prompt (iOS pauses the player): back to the soft bed.
    func resumeShowTheme() {
        showTheme.resume()
        setShowThemeListening(false)
    }

    func stopShowTheme(fade: TimeInterval) {
        showThemeTask?.cancel()
        showThemeTask = nil
        if fade > 0 { showTheme.fadeOutAndStop(after: 0, fade: fade) } else { showTheme.stop() }
    }

    func stopSpeaking() {
        stopIntroMusic()
        stopBackgroundMusic()
        narrationEngine.stopSpeaking()
        preparationAnnouncer.stop()
    }

    /// See `NarrationEngine.prewarm()`.
    func prewarmNarration() {
        narrationEngine.prewarm()
    }

    /// See `NarrationEngine.prerender(_:)`.
    func prerenderNarration(_ segments: [String]) {
        narrationEngine.prerender(segments)
    }

    /// See `NarrationEngine.cancelBackgroundRendering()`.
    func cancelBackgroundNarrationRendering() {
        narrationEngine.cancelBackgroundRendering()
    }

    func togglePauseSpeaking() {
        // Resuming (the player is paused): make sure the audio session is on, as an interruption can have switched it off
        // and resuming then does nothing. Already on is a no-op. Never when pausing: pausing during an interruption must
        // not touch the session (taking it back would fight the call or the navigation prompt).
        if (isPlayingIntro && introIsPaused) || (isSpeaking && isPaused) {
            try? AVAudioSession.sharedInstance().setActive(true)
        }
        if isPlayingIntro {
            introMusic.togglePause()
            introIsPaused = introMusic.isPaused
            return
        }
        narrationEngine.togglePauseSpeaking()
    }

    /// Pauses narration in place — rather than stopping it outright — and
    /// cancels any in-flight listening. Used when leaving Now Playing for a
    /// screen that isn't part of the narrate-then-listen loop (the
    /// Outline), so coming back finds something to resume instead of a
    /// speaker that's gone fully silent: `stopSpeaking()` clears `isSpeaking`
    /// entirely, and Now Playing's play/pause button is disabled whenever
    /// `isSpeaking` is false, so a hard stop here used to leave no way to
    /// restart playback at all. Safe to call when nothing's playing, or
    /// when already paused — does nothing extra either way.
    func pauseForNavigation() {
        if isPlayingIntro && !introIsPaused {
            togglePauseSpeaking()
        }
        if isSpeaking && !isPaused {
            togglePauseSpeaking()
        }
        stopListening()
    }

    // MARK: - System remote controls (Control Center / lock screen / CarPlay)

    private var playTarget: Any?
    private var pauseTarget: Any?
    private var toggleTarget: Any?
    private var previousTrackTarget: Any?
    private var nextTrackTarget: Any?

    /// Set by `AudioModeFlowView` to its own previous/next-chapter actions —
    /// `VoiceController` has no idea what a "chapter" is, it just forwards
    /// the system's previous/next-track button presses (Control Center, the
    /// lock screen, CarPlay's Now Playing screen, a paired remote or
    /// headphones) to whoever owns that concept.
    var onPreviousTrack: (() -> Void)?
    var onNextTrack: (() -> Void)?

    /// Wires this session's playback up to the system-level Now Playing
    /// surfaces. All of Control Center, the lock screen, CarPlay's Now
    /// Playing screen, and a paired remote/headphones read from
    /// `MPNowPlayingInfoCenter` and post through `MPRemoteCommandCenter`
    /// rather than talking to this app directly — nothing here is
    /// CarPlay-specific, so this benefits the phone's own lock screen too.
    /// Safe to call more than once; only wires the commands the first time.
    /// There's no real scrub position to offer — a chapter now narrates as
    /// separate per-fragment segments rather than one joined utterance (see
    /// `AudioModeFlowView.chapterNarrationSegments`), but playback of those
    /// segments is still sequential with no exposed mid-chapter seek — so
    /// the interval-skip pair and the scrubber are deliberately left
    /// disabled rather than wired to something that can't actually seek.
    func configureRemoteCommands() {
        guard playTarget == nil else { return }
        installInterruptionHandling()
        let center = MPRemoteCommandCenter.shared()

        playTarget = center.playCommand.addTarget { [weak self] _ in
            guard let self else { return .commandFailed }
            if (self.isSpeaking && self.isPaused) || (self.isPlayingIntro && self.introIsPaused) {
                self.togglePauseSpeaking()
                return .success
            }
            if self.isSpeaking && !self.isPaused {
                // The app thinks it is playing and the reader pressed play: the audio was stopped without the app being
                // told (an interruption it missed). Pause and play once to start it again; the second step switches the
                // audio session on first.
                try? AVAudioSession.sharedInstance().setActive(true)
                self.togglePauseSpeaking()
                self.togglePauseSpeaking()
                return .success
            }
            return .commandFailed
        }
        pauseTarget = center.pauseCommand.addTarget { [weak self] _ in
            guard let self, self.isSpeaking, !self.isPaused else { return .commandFailed }
            self.togglePauseSpeaking()
            return .success
        }
        toggleTarget = center.togglePlayPauseCommand.addTarget { [weak self] _ in
            guard let self, self.isSpeaking else { return .commandFailed }
            self.togglePauseSpeaking()
            return .success
        }
        previousTrackTarget = center.previousTrackCommand.addTarget { [weak self] _ in
            guard let onPreviousTrack = self?.onPreviousTrack else { return .commandFailed }
            onPreviousTrack()
            return .success
        }
        nextTrackTarget = center.nextTrackCommand.addTarget { [weak self] _ in
            guard let onNextTrack = self?.onNextTrack else { return .commandFailed }
            onNextTrack()
            return .success
        }
        center.skipForwardCommand.isEnabled = false
        center.skipBackwardCommand.isEnabled = false
        center.changePlaybackPositionCommand.isEnabled = false
    }

    // MARK: - Interruptions (phone call, Siri, a navigation prompt that stops other audio, another app)

    private var interruptionObserver: NSObjectProtocol?
    /// True from an interruption that stopped narration or the intro music until it is resumed or given up on.
    private var wasPlayingWhenInterrupted = false
    private var wasListeningWhenInterrupted = false
    private var wasPreparingWhenInterrupted = false
    private var interruptionBegan: Date?
    private var interruptionWatchTimer: Timer?
    private var sawOtherActivity = false
    private var quietPolls = 0
    private let callObserver = CXCallObserver()

    /// An interruption that iOS ends WITHOUT saying "resume" still starts the narration again when it ends within this many
    /// seconds of beginning: a prompt or a short call. A longer one (the car taking the audio for its radio, another app's
    /// music) stays paused until the reader presses play.
    private static let shortInterruptionSeconds: TimeInterval = 30
    /// How long after an interruption began the watch below may still start the narration again by itself.
    private static let interruptionWatchSeconds: TimeInterval = 90

    /// Set by `AudioModeController`: called when an interruption that stopped the microphone has ended and listening should
    /// start again (the controller decides what to say first).
    var onListeningInterruptionEnded: (() -> Void)?

    private func installInterruptionHandling() {
        guard AppConfig.handleAudioInterruptions, interruptionObserver == nil else { return }
        interruptionObserver = NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let typeValue = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let optionsValue = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt
            MainActor.assumeIsolated { self?.handleInterruption(typeValue: typeValue, optionsValue: optionsValue) }
        }
    }

    private func removeInterruptionHandling() {
        if let interruptionObserver { NotificationCenter.default.removeObserver(interruptionObserver) }
        interruptionObserver = nil
        wasPlayingWhenInterrupted = false
        wasListeningWhenInterrupted = false
        wasPreparingWhenInterrupted = false
        stopInterruptionWatch()
        onListeningInterruptionEnded = nil
    }

    /// iOS has already stopped our audio when "began" arrives, so the app's own state is brought in line (paused, microphone
    /// closed) and remembered. That alone makes the play button work again, because it is accepted only while the app
    /// believes it is paused, and a manual play switches the audio session on first (`togglePauseSpeaking`). When iOS says
    /// the interruption has "ended" the narration starts again if iOS says to resume, or if the interruption was short
    /// (`shortInterruptionSeconds`). It never starts by itself without an "ended" from iOS, so a car that took the audio for
    /// its own source is not given it back by the app.
    private func handleInterruption(typeValue: UInt?, optionsValue: UInt?) {
        guard let typeValue, let type = AVAudioSession.InterruptionType(rawValue: typeValue) else { return }
        switch type {
        case .began:
            audioTrace("[FamilyRoadShow/Audio] interruption began: pausing")
            // iOS can send "began" twice within a second (the car's navigation prompt did): what was playing stays
            // remembered from the first one, and the clock starts at the first one.
            if interruptionBegan == nil { interruptionBegan = Date() }
            if isPreparing { wasPreparingWhenInterrupted = true }
            if isPlayingIntro && !introIsPaused {
                togglePauseSpeaking()
                wasPlayingWhenInterrupted = true
            } else if isSpeaking && !isPaused {
                togglePauseSpeaking()
                wasPlayingWhenInterrupted = true
            }
            if isListening {
                wasListeningWhenInterrupted = true
                stopListening()
            }
            if wasPlayingWhenInterrupted || wasListeningWhenInterrupted || wasPreparingWhenInterrupted { startInterruptionWatch() }
        case .ended:
            let shouldResume = optionsValue.map { AVAudioSession.InterruptionOptions(rawValue: $0).contains(.shouldResume) } ?? false
            let seconds = interruptionBegan.map { Date().timeIntervalSince($0) } ?? .infinity
            let short = seconds <= Self.shortInterruptionSeconds
            audioTrace("[FamilyRoadShow/Audio] interruption ended after \(Int(min(seconds, 9999))) s: \(shouldResume ? "iOS says resume" : "iOS does not say to resume"); \(short ? "short" : "long")")
            guard shouldResume || short else {
                // The watch (if still running) may still resume; otherwise this one is given up on.
                return
            }
            resumeAfterInterruption()
        @unknown default:
            break
        }
    }

    /// The log of the car test showed that iOS sent no "ended" at all after a phone call or a navigation prompt, only
    /// "began". So the app also watches for the moment the interruption is over: once another app's audio (the navigation
    /// voice) or a phone call has been seen during the interruption and then is gone for two checks in a row, it starts
    /// again. It does NOT start when nothing else was ever heard (the car took the audio for its own source, such as the
    /// Sirius tuner), and it gives up after 90 seconds, leaving the play button.
    private func startInterruptionWatch() {
        guard interruptionWatchTimer == nil else { return }
        sawOtherActivity = false
        quietPolls = 0
        interruptionWatchTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.interruptionWatchTick() }
        }
    }

    private func stopInterruptionWatch() {
        interruptionWatchTimer?.invalidate()
        interruptionWatchTimer = nil
        interruptionBegan = nil
        sawOtherActivity = false
        quietPolls = 0
    }

    private func interruptionWatchTick() {
        guard let began = interruptionBegan else { stopInterruptionWatch(); return }
        let stillStopped = (isPlayingIntro && introIsPaused) || (isSpeaking && isPaused) || isPreparing || wasListeningWhenInterrupted
        if Date().timeIntervalSince(began) > Self.interruptionWatchSeconds || !stillStopped {
            audioTrace("[FamilyRoadShow/Audio] interruption watch gives up (\(stillStopped ? "too long" : "the reader or the app changed things"))")
            wasPlayingWhenInterrupted = false
            wasListeningWhenInterrupted = false
            wasPreparingWhenInterrupted = false
            stopInterruptionWatch()
            return
        }
        let otherAudio = AVAudioSession.sharedInstance().isOtherAudioPlaying
        let callActive = callObserver.calls.contains { !$0.hasEnded }
        if otherAudio || callActive {
            if !sawOtherActivity { audioTrace("[FamilyRoadShow/Audio] interruption watch: \(callActive ? "a call is in progress" : "other audio is playing")") }
            sawOtherActivity = true
            quietPolls = 0
            return
        }
        guard sawOtherActivity else { return }
        quietPolls += 1
        guard quietPolls >= 3 else { return }
        audioTrace("[FamilyRoadShow/Audio] interruption watch: the other audio or call is over; resuming")
        resumeAfterInterruption()
        if interruptionWatchTimer != nil { quietPolls = 0 }
    }

    /// Switches the audio session on and carries on with what was stopped (only what is still stopped: if the reader pressed
    /// play, skip or stop meanwhile, that is left alone).
    private func resumeAfterInterruption() {
        guard wasPlayingWhenInterrupted || wasListeningWhenInterrupted || wasPreparingWhenInterrupted else {
            stopInterruptionWatch()
            return
        }
        do {
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            // Not yet (a call or the navigation voice still has the audio): what was stopped stays remembered, the watch
            // tries again, and the play button also works.
            audioTrace("[FamilyRoadShow/Audio] could not switch the audio session on after an interruption yet: \(error)")
            return
        }
        let wasPlaying = wasPlayingWhenInterrupted
        let wasListening = wasListeningWhenInterrupted
        let wasPreparing = wasPreparingWhenInterrupted
        wasPlayingWhenInterrupted = false
        wasListeningWhenInterrupted = false
        wasPreparingWhenInterrupted = false
        stopInterruptionWatch()
        audioTrace("[FamilyRoadShow/Audio] resuming after an interruption")
        if wasPlaying {
            if isPlayingIntro && introIsPaused {
                togglePauseSpeaking()
            } else if isSpeaking && isPaused {
                togglePauseSpeaking()
            }
        }
        if wasPreparing, !wasPlaying, isSpeaking, !isPaused {
            // Narration that finished rendering during the interruption tried to start while the session was off and
            // stayed silent: pause and play it once to start it.
            togglePauseSpeaking()
            togglePauseSpeaking()
        }
        if wasListening { onListeningInterruptionEnded?() }
    }

    /// Undoes `configureRemoteCommands()` — called when Audio Mode is
    /// exited. `MPRemoteCommandCenter` is a process-wide singleton, so
    /// leaving these targets registered would pile up across repeated Audio
    /// Mode sessions and keep firing into a `VoiceController` nobody's
    /// looking at anymore.
    func teardownRemoteCommands() {
        removeInterruptionHandling()
        let center = MPRemoteCommandCenter.shared()
        if let target = playTarget { center.playCommand.removeTarget(target) }
        if let target = pauseTarget { center.pauseCommand.removeTarget(target) }
        if let target = toggleTarget { center.togglePlayPauseCommand.removeTarget(target) }
        if let target = previousTrackTarget { center.previousTrackCommand.removeTarget(target) }
        if let target = nextTrackTarget { center.nextTrackCommand.removeTarget(target) }
        playTarget = nil
        pauseTarget = nil
        toggleTarget = nil
        previousTrackTarget = nil
        nextTrackTarget = nil
        onPreviousTrack = nil
        onNextTrack = nil
        clearNowPlayingInfo()
    }

    /// Publishes what's currently playing to Control Center / the lock
    /// screen / CarPlay's Now Playing screen. There's no automatic bridge
    /// from this app's own state to `MPNowPlayingInfoCenter` — the owner
    /// (`AudioModeFlowView`) calls this whenever the chapter, story, or
    /// play/pause state changes.
    ///
    /// `artwork` is the cover image for the lock screen card (see
    /// `NowPlayingArtwork`). Elapsed time and duration are included only
    /// when the active engine knows them (`NarrationEngine.playbackProgress`
    /// -- the on-device Kokoro engine does, since it plays pre-rendered
    /// files); without them iOS draws an empty bar with dashes either side.
    /// iOS advances the elapsed time on its own at the published playback
    /// rate, so this only needs republishing when play/pause or the
    /// playing segment changes. The scrubber itself stays non-interactive
    /// (`changePlaybackPositionCommand` is disabled above).
    func updateNowPlayingInfo(storyTitle: String, chapterTitle: String, chapterNumber: Int, totalChapters: Int, albumLine: String? = nil, artwork: MPMediaItemArtwork? = nil) {
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: chapterTitle,
            MPMediaItemPropertyArtist: storyTitle,
            // CarPlay shows this as its third line: `albumLine` is a short status (see `AudioModeController.statusLine`); without one it repeats the story title.
            MPMediaItemPropertyAlbumTitle: albumLine ?? storyTitle,
            MPNowPlayingInfoPropertyPlaybackQueueIndex: chapterNumber - 1,
            MPNowPlayingInfoPropertyPlaybackQueueCount: totalChapters,
            MPNowPlayingInfoPropertyPlaybackRate: (isSpeaking && !isPaused) ? 1.0 : 0.0,
        ]
        if let artwork {
            info[MPMediaItemPropertyArtwork] = artwork
        }
        if let progress = narrationEngine.playbackProgress {
            info[MPMediaItemPropertyPlaybackDuration] = progress.duration
            info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = progress.elapsed
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    func clearNowPlayingInfo() {
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    // MARK: - Listening for a full spoken command

    /// Starts capturing the reader's spoken answer to "What happens next?"
    /// There's no reliable, device-agnostic signal for "the reader is done
    /// talking," so a normal answer finalizes after a short pause (no new
    /// words for `silenceTimeout`). But that debounce only starts once
    /// *some* speech has actually come in — if the reader says nothing at
    /// all, no partial result ever arrives to start it, and listening would
    /// sit open forever. `overallTimeout` is the independent, absolute
    /// backstop for that: total silence for that long calls `onTimeout`
    /// instead of `onFinal`. `finishListeningNow()` is the manual override
    /// for a reader who'd rather not wait out the pause.
    func startListeningForCommand(
        silenceTimeout: TimeInterval = 1.6,
        overallTimeout: TimeInterval = 15,
        onFinal: @escaping (String) -> Void,
        onTimeout: @escaping () -> Void
    ) {
        liveTranscript = ""
        isListening = true
        var finalized = false
        listenCount += 1
        audioTrace("[FamilyRoadShow/Audio] ---- LISTEN #\(listenCount) begins (silence timeout \(silenceTimeout) s, overall timeout \(overallTimeout) s)")
        diagnosticSnapshot("listen #\(listenCount) begins")
        // A failed start used to leave `permissionDenied` set for the rest of the session; recompute it from the real
        // permissions each time listening starts.
        if permissionDenied && permissionsAreGranted { permissionDenied = false }

        let finish: (Bool, String) -> Void = { [weak self] gotSpeech, text in
            guard let self, !finalized else { return }
            finalized = true
            self.overallTimeoutWorkItem?.cancel()
            self.overallTimeoutWorkItem = nil
            self.isListening = false
            audioTrace("[FamilyRoadShow/Audio] LISTEN #\(self.listenCount) ends: \(gotSpeech ? "heard \"\(text.prefix(80))\"" : "NOTHING HEARD (timeout)")")
            if !gotSpeech { self.diagnosticSnapshot("listen #\(self.listenCount) heard nothing") }
            self.teardownRecognition()
            if gotSpeech {
                onFinal(text)
            } else {
                onTimeout()
            }
        }

        let timeoutWork = DispatchWorkItem { Task { @MainActor in finish(false, "") } }
        overallTimeoutWorkItem = timeoutWork
        DispatchQueue.main.asyncAfter(deadline: .now() + overallTimeout, execute: timeoutWork)

        // The route can still be changing (AirPods switching to their two-way mode) when the recognizer first starts, so a
        // failed start is retried a few times, picking the microphone again each time, before giving up.
        var startAttempts = 0
        var restartsForDeadMicrophone = 0
        var liveHandled = false
        // Runs once per start attempt, when the microphone is really delivering audio (for a Bluetooth headset: real
        // sound, not the zeros it sends while the route is still switching). Only now does the chime play, so it means
        // "talk now" and is not lost in the route change; the recognizer is fed audio once the chime has finished.
        let handleLive: () -> Void = { [weak self] in
            guard let self, self.isListening, !finalized, !liveHandled else { return }
            liveHandled = true
            audioTrace("[FamilyRoadShow/Audio] microphone is live (\(self.currentGate?.secondsSinceStart().map { String(format: "%.2f", $0) } ?? "?") s after the engine started); playing the chime")
            self.playListeningCue(then: { [weak self] in
                guard let self, self.isListening, !finalized else { return }
                self.currentGate?.openGate()
                audioTrace("[FamilyRoadShow/Audio] chime finished; speech recognition is now receiving audio")
            })
        }
        var begin: () -> Void = {}
        begin = { [weak self] in
            guard let self, self.isListening, !finalized else { return }
            startAttempts += 1
            liveHandled = false
            audioTrace("[FamilyRoadShow/Audio] recognizer start attempt \(startAttempts): route -- \(audioRouteSummary(AVAudioSession.sharedInstance().currentRoute)); \(Int(AVAudioSession.sharedInstance().sampleRate)) Hz")
            do {
                try self.beginRecognition(onLive: { handleLive() }, onPartial: { [weak self] text, isFinal in
                    guard let self else { return }
                    self.liveTranscript = text
                    self.silenceWorkItem?.cancel()
                    if isFinal {
                        finish(true, text)
                        return
                    }
                    let work = DispatchWorkItem { Task { @MainActor in finish(true, text) } }
                    self.silenceWorkItem = work
                    DispatchQueue.main.asyncAfter(deadline: .now() + silenceTimeout, execute: work)
                })
                // If the microphone has not delivered usable audio 1.5 s after the engine started (a car's Bluetooth
                // link flipping back to the phone's microphone and back), start the listen over once; if it is still
                // not live after that, carry on anyway (chime, then listen) rather than waiting for ever.
                let attempt = startAttempts
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                    Task { @MainActor in
                        guard let self, self.isListening, !finalized, startAttempts == attempt, !liveHandled else { return }
                        if restartsForDeadMicrophone < 1 {
                            restartsForDeadMicrophone += 1
                            audioTrace("[FamilyRoadShow/Audio] MICROPHONE NOT LIVE 1.5 s after the engine started (\(self.currentGate?.summary() ?? "no gate")); starting the listen over")
                            self.teardownRecognition()
                            _ = self.selectBluetoothMicrophoneIfAvailable()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { Task { @MainActor in begin() } }
                        } else {
                            audioTrace("[FamilyRoadShow/Audio] microphone still not live after the restart; carrying on anyway (\(self.currentGate?.summary() ?? "no gate"))")
                            handleLive()
                        }
                    }
                }
            } catch {
                audioTrace("[FamilyRoadShow/Audio] listening could not start (attempt \(startAttempts) of 3): \(error)")
                self.teardownRecognition()
                if startAttempts < 3 {
                    _ = self.selectBluetoothMicrophoneIfAvailable()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { Task { @MainActor in begin() } }
                } else if !self.permissionsAreGranted {
                    timeoutWork.cancel()
                    self.overallTimeoutWorkItem = nil
                    self.isListening = false
                    self.permissionDenied = true
                } else {
                    // Permissions are fine, so this is a failed start, not a denial: leave the tap-only fallback off and
                    // let the normal no-answer handling (re-ask, up to three times) take over.
                    finish(false, "")
                }
            }
        }
        // With AirPods (or any Bluetooth headset) connected, ask for its microphone first and give the route a moment
        // to switch from playback-only to the headset's two-way mode before the recognizer starts.
        if selectBluetoothMicrophoneIfAvailable() {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
                Task { @MainActor in
                    audioTrace("[FamilyRoadShow/Audio] route 0.7 s after choosing the Bluetooth microphone -- \(audioRouteSummary(AVAudioSession.sharedInstance().currentRoute)); \(Int(AVAudioSession.sharedInstance().sampleRate)) Hz")
                    begin()
                }
            }
        } else {
            begin()
        }
    }

    /// True when both the microphone and speech recognition have actually been allowed.
    private var permissionsAreGranted: Bool {
        SFSpeechRecognizer.authorizationStatus() == .authorized && AVAudioApplication.shared.recordPermission == .granted
    }

    /// The short "start talking" sound: a two-note rising chime played through the app's own audio session (so it follows
    /// the media volume and is not silenced by the ringer switch, which is what happened with the system
    /// begin-recording tone, SystemSoundID 1113, while the session is in record mode). The recognizer starts only after
    /// the chime has finished, so it is not picked up by the microphone. Starts at once when
    /// `AppConfig.audioListeningCue` is off or the chime can't be played.
    private func playListeningCue(then proceed: @escaping () -> Void) {
        guard AppConfig.audioListeningCue else {
            proceed()
            return
        }
        // Over a Bluetooth headset's two-way (hands-free) link the sound path takes a moment to open after the route
        // switches, and a short chime played at once is swallowed (nothing is heard). So on that link the chime starts
        // with a short stretch of silence, which opens the path, and the notes follow.
        let outputIsHandsFree = AVAudioSession.sharedInstance().currentRoute.outputs.contains { $0.portType == .bluetoothHFP }
        let leadIn = outputIsHandsFree ? Self.handsFreeCueLeadIn : 0
        do {
            let player = try AVAudioPlayer(data: Self.listeningCueData(leadInSeconds: leadIn))
            player.volume = 1
            player.prepareToPlay()
            let started = player.play()
            audioTrace("[FamilyRoadShow/Audio] chime: play() returned \(started); length \(String(format: "%.2f", player.duration)) s (lead-in \(String(format: "%.2f", leadIn)) s); route -- \(audioRouteSummary(AVAudioSession.sharedInstance().currentRoute))")
            guard started else {
                proceed()
                return
            }
            // Stopped before it is let go: a player released just as it finishes can crash the app, because iOS still sends
            // it a "finished playing" message on the main thread. So the player is also kept until the next chime.
            listeningCuePlayer?.stop()
            listeningCuePlayer = player
            // A little after the end of the chime, so its tail is not heard by the recognizer.
            DispatchQueue.main.asyncAfter(deadline: .now() + player.duration + 0.12) {
                player.stop()
                proceed()
            }
        } catch {
            audioTrace("VoiceController: could not play the listening cue: \(error)")
            proceed()
        }
    }

    /// Keeps the chime's player alive while it plays, and after it until the next chime replaces it (see `playListeningCue`).
    private var listeningCuePlayer: AVAudioPlayer?

    /// Seconds of silence before the notes when the output is a Bluetooth headset's hands-free link.
    private static let handsFreeCueLeadIn = 0.5

    private static let plainCueData = makeListeningCueData(leadInSeconds: 0)
    private static let handsFreeCueData = makeListeningCueData(leadInSeconds: handsFreeCueLeadIn)

    private static func listeningCueData(leadInSeconds: Double) -> Data {
        leadInSeconds > 0 ? handsFreeCueData : plainCueData
    }

    /// The chime as an in-memory 16-bit mono WAV: optional silence, then A5 and E6, each with a soft attack and release.
    private static func makeListeningCueData(leadInSeconds: Double) -> Data {
        let sampleRate = 44_100.0
        let notes: [(frequency: Double, seconds: Double)] = [(880, 0.09), (1318.5, 0.16)]
        var samples = [Int16](repeating: 0, count: Int(sampleRate * leadInSeconds))
        for note in notes {
            let count = Int(sampleRate * note.seconds)
            for index in 0..<count {
                let time = Double(index) / sampleRate
                let attack = min(1, Double(index) / (sampleRate * 0.008))
                let release = min(1, Double(count - index) / (sampleRate * 0.04))
                let value = sin(2 * Double.pi * note.frequency * time) * 0.5 * attack * release
                samples.append(Int16(value * Double(Int16.max)))
            }
        }
        func le32(_ value: UInt32) -> [UInt8] { (0..<4).map { UInt8((value >> (8 * UInt32($0))) & 0xFF) } }
        func le16(_ value: UInt16) -> [UInt8] { (0..<2).map { UInt8((value >> (8 * UInt16($0))) & 0xFF) } }
        let dataSize = UInt32(samples.count * 2)
        var bytes = [UInt8]()
        bytes += Array("RIFF".utf8) + le32(36 + dataSize) + Array("WAVE".utf8)
        bytes += Array("fmt ".utf8) + le32(16) + le16(1) + le16(1) + le32(UInt32(sampleRate)) + le32(UInt32(sampleRate) * 2) + le16(2) + le16(16)
        bytes += Array("data".utf8) + le32(dataSize)
        for sample in samples { bytes += le16(UInt16(bitPattern: sample)) }
        return Data(bytes)
    }

    /// If a Bluetooth headset microphone (AirPods ...) is available but not yet the active input, makes it the preferred
    /// input and returns true (the route needs a moment to change). Logs the audio route either way, so a problem
    /// with a particular headset shows in the console.
    private func selectBluetoothMicrophoneIfAvailable() -> Bool {
        let session = AVAudioSession.sharedInstance()
        func describe(_ route: AVAudioSessionRouteDescription) -> String {
            let inputs = route.inputs.map { "\($0.portName) [\($0.portType.rawValue)]" }.joined(separator: ", ")
            let outputs = route.outputs.map { "\($0.portName) [\($0.portType.rawValue)]" }.joined(separator: ", ")
            return "in: \(inputs.isEmpty ? "none" : inputs); out: \(outputs.isEmpty ? "none" : outputs)"
        }
        do {
            // Another component may have changed the session since Audio Mode started.
            try session.setCategory(.playAndRecord, mode: .spokenAudio, options: [.defaultToSpeaker, .allowBluetoothHFP, .allowBluetoothA2DP])
            try session.setActive(true)
        } catch {
            audioTrace("VoiceController: could not re-activate the audio session before listening: \(error)")
        }
        let activeInput = session.currentRoute.inputs.first?.portType
        audioTrace("[FamilyRoadShow/Audio] available inputs: \((session.availableInputs ?? []).map { "\($0.portName) [\($0.portType.rawValue)]" }.joined(separator: ", "))")
        guard let headset = session.availableInputs?.first(where: { $0.portType == .bluetoothHFP }) else {
            audioTrace("[FamilyRoadShow/Audio] listening route (no Bluetooth microphone available) -- \(describe(session.currentRoute))")
            return false
        }
        if activeInput == .bluetoothHFP {
            audioTrace("[FamilyRoadShow/Audio] listening route (Bluetooth microphone active) -- \(describe(session.currentRoute))")
            return false
        }
        do {
            try session.setPreferredInput(headset)
        } catch {
            audioTrace("[FamilyRoadShow/Audio] could not select the Bluetooth microphone \(headset.portName): \(error)")
            return false
        }
        audioTrace("[FamilyRoadShow/Audio] setPreferredInput(\(headset.portName)) accepted by iOS; preferred input now \(session.preferredInput?.portName ?? "none")")
        audioTrace("[FamilyRoadShow/Audio] selecting Bluetooth microphone \(headset.portName); route was -- \(describe(session.currentRoute))")
        return true
    }

    /// Ends listening right now and submits whatever's been heard so far —
    /// the mic button's manual fallback to the silence-based auto-submit
    /// above, for a reader who'd rather not wait out the pause.
    func finishListeningNow() {
        silenceWorkItem?.cancel()
        recognitionRequest?.endAudio()
    }

    func stopListening() {
        silenceWorkItem?.cancel()
        silenceWorkItem = nil
        overallTimeoutWorkItem?.cancel()
        overallTimeoutWorkItem = nil
        isListening = false
        teardownRecognition()
    }

    /// Belt-and-suspenders cleanup for every way Audio Mode can be exited
    /// (back, Pause, ending the story) — leaving the recognition engine
    /// running in the background after leaving the screen would be both a
    /// resource leak and a real privacy problem.
    func stopEverything() {
        stopSpeaking()
        stopListening()
    }

    // MARK: - Diagnostics

    /// One block of lines in the audio diagnostics log: permissions, the session's setup and numbers, the route, every input
    /// iOS offers, the recognizer, and what the narration is doing. No-op while `AppConfig.logAudioDiagnostics` is off.
    private func diagnosticSnapshot(_ label: String) {
        guard AppConfig.logAudioDiagnostics else { return }
        let session = AVAudioSession.sharedInstance()
        var options = [String]()
        let flags = session.categoryOptions
        if flags.contains(.mixWithOthers) { options.append("mixWithOthers") }
        if flags.contains(.duckOthers) { options.append("duckOthers") }
        if flags.contains(.allowBluetoothHFP) { options.append("allowBluetoothHFP") }
        if flags.contains(.allowBluetoothA2DP) { options.append("allowBluetoothA2DP") }
        if flags.contains(.allowAirPlay) { options.append("allowAirPlay") }
        if flags.contains(.defaultToSpeaker) { options.append("defaultToSpeaker") }
        let micPermission: String
        switch AVAudioApplication.shared.recordPermission {
        case .granted: micPermission = "granted"
        case .denied: micPermission = "DENIED"
        default: micPermission = "not asked yet"
        }
        let speechPermission: String
        switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized: speechPermission = "authorized"
        case .denied: speechPermission = "DENIED"
        case .restricted: speechPermission = "RESTRICTED"
        default: speechPermission = "not asked yet"
        }
        let inputs = (session.availableInputs ?? []).map { "\($0.portName) [\($0.portType.rawValue)]" }.joined(separator: ", ")
        AudioDiagnosticsLog.log("""
        [FamilyRoadShow/Audio] SNAPSHOT: \(label)
            permissions: microphone \(micPermission); speech recognition \(speechPermission); app flag permissionDenied=\(permissionDenied)
            session: category \(session.category.rawValue); mode \(session.mode.rawValue); options \(options.joined(separator: "+")); input available \(session.isInputAvailable)
            numbers: \(Int(session.sampleRate)) Hz (preferred \(Int(session.preferredSampleRate))); io buffer \(String(format: "%.4f", session.ioBufferDuration)) s; input channels \(session.inputNumberOfChannels); output channels \(session.outputNumberOfChannels); output volume \(String(format: "%.2f", session.outputVolume))
            route: \(audioRouteSummary(session.currentRoute))
            offered inputs: \(inputs.isEmpty ? "none" : inputs); preferred input: \(session.preferredInput?.portName ?? "none")
            other audio playing: \(session.isOtherAudioPlaying); silence-secondary hint: \(session.secondaryAudioShouldBeSilencedHint)
            recognizer: \(speechRecognizer.map { "locale \($0.locale.identifier), available \($0.isAvailable), on-device \($0.supportsOnDeviceRecognition)" } ?? "none")
            narration: speaking \(isSpeaking), paused \(isPaused), preparing \(isPreparing)
        """)
    }

    // MARK: - Recognition plumbing

    /// `onLive` runs (on the main thread) once the microphone is delivering usable audio. Until the caller opens the gate
    /// (`MicGate.openGate`, after the chime) the audio is NOT given to the recognizer, so the chime is not transcribed and
    /// nothing is heard before the reader is told to talk.
    private func beginRecognition(
        onLive: @escaping () -> Void,
        onPartial: @escaping (_ text: String, _ isFinal: Bool) -> Void
    ) throws {
        recognitionTask?.cancel()
        recognitionTask = nil

        guard let speechRecognizer, speechRecognizer.isAvailable else {
            throw NSError(domain: "VoiceController", code: 1, userInfo: [NSLocalizedDescriptionKey: "Speech recognizer unavailable"])
        }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        recognitionRequest = request

        // A fresh engine, so its microphone format is the current route's (see `audioEngine`).
        audioEngine = AVAudioEngine()
        let inputNode = audioEngine.inputNode
        let recordingFormat = inputNode.outputFormat(forBus: 0)
        audioTrace("[FamilyRoadShow/Audio] microphone format: \(Int(recordingFormat.sampleRate)) Hz, \(recordingFormat.channelCount) channel(s); \(AVAudioSession.sharedInstance().currentRoute.inputs.map { $0.portName }.joined(separator: ", "))")
        guard recordingFormat.sampleRate > 0, recordingFormat.channelCount > 0 else {
            throw NSError(domain: "VoiceController", code: 2, userInfo: [NSLocalizedDescriptionKey: "The microphone reported no usable format"])
        }
        inputNode.removeTap(onBus: 0)
        // A Bluetooth headset can send digital silence while its route is still switching, so for it "live" means real
        // sound; the phone's own microphone is live at its first buffer.
        let viaBluetooth = AVAudioSession.sharedInstance().currentRoute.inputs.first?.portType == .bluetoothHFP
        // `onLive` is dropped if a restart of the listen has replaced this gate in the meantime.
        var gateReference: MicGate?
        let gate = MicGate(requireSignal: viaBluetooth, onLive: { [weak self] in
            DispatchQueue.main.async {
                if let self, let gateReference, self.currentGate === gateReference { onLive() }
            }
        })
        gateReference = gate
        currentGate = gate
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { buffer, _ in
            gate.process(buffer, into: request)
        }

        audioEngine.prepare()
        do {
            gate.markEngineStart()
            try audioEngine.start()
        } catch {
            let nsError = error as NSError
            audioTrace("[FamilyRoadShow/Audio] AUDIO ENGINE FAILED TO START: \(nsError.domain) code \(nsError.code): \(nsError.localizedDescription)")
            throw error
        }
        audioTrace("[FamilyRoadShow/Audio] audio engine started; recognizer available \(speechRecognizer.isAvailable), on-device \(speechRecognizer.supportsOnDeviceRecognition)")
        if AppConfig.logAudioDiagnostics {
            if let engineChangeObserver { NotificationCenter.default.removeObserver(engineChangeObserver) }
            engineChangeObserver = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: audioEngine, queue: .main) { _ in
                audioTrace("[FamilyRoadShow/Audio] AUDIO ENGINE CONFIGURATION CHANGED while listening -- \(audioRouteSummary(AVAudioSession.sharedInstance().currentRoute))")
            }
            listenSerial += 1
            let serial = listenSerial
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
                guard let self, self.listenSerial == serial, let gate = self.currentGate else { return }
                audioTrace("[FamilyRoadShow/Audio] microphone check 2 s after start: \(gate.summary()); gate open \(gate.isOpen)")
            }
        }

        recognitionTask = speechRecognizer.recognitionTask(with: request) { [weak self] result, error in
            guard let self else { return }
            if let result {
                audioTrace("[FamilyRoadShow/Audio] recognizer \(result.isFinal ? "FINAL" : "partial"): \"\(result.bestTranscription.formattedString.prefix(80))\"")
                Task { @MainActor in
                    // Ignore a recognizer that has been replaced by a restart of the listen.
                    if self.recognitionRequest === request { onPartial(result.bestTranscription.formattedString, result.isFinal) }
                }
            }
            if let error {
                let nsError = error as NSError
                audioTrace("[FamilyRoadShow/Audio] speech recognition ended with an error: \(nsError.domain) code \(nsError.code): \(nsError.localizedDescription)")
            }
            if error != nil || (result?.isFinal ?? false) {
                Task { @MainActor in
                    if self.recognitionRequest === request { self.teardownRecognition() }
                }
            }
        }
    }

    private func teardownRecognition() {
        if let gate = currentGate {
            audioTrace("[FamilyRoadShow/Audio] listening stopped; microphone delivered: \(gate.summary())")
            currentGate = nil
        }
        if let engineChangeObserver {
            NotificationCenter.default.removeObserver(engineChangeObserver)
            self.engineChangeObserver = nil
        }
        if audioEngine.isRunning {
            audioEngine.stop()
            audioEngine.inputNode.removeTap(onBus: 0)
        }
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        recognitionTask?.cancel()
        recognitionTask = nil
    }
}


// MARK: - Intro music (Audio Mode)

/// Which sound file introduces a story in Audio Mode, by genre. Drop a sound file with the listed name (any of the
/// extensions below) into the app's `Sounds` folder and the genre has an intro; a genre whose file is missing simply
/// plays no music. The genre is the story's `narrationGenre`, so a Mini Story (whose genre is one of the first six
/// below) and a Short or Long Story use the same files.
enum IntroMusic {
    static let fileNames: [StoryGenreCategory: String] = [
        .mystery: "mystery",
        .fantasy: "fantasy",
        .scienceFiction: "scifi",
        .horror: "horror",
        .romance: "romance",
        .adventure: "adventure",
        .thriller: "adventure",
        .crime: "mystery",
        .historicalFiction: "historical",
        .literaryFiction: "historical",
        .drama: "historical",
        .comedy: "comedy",
        .western: "western",
        .warAndMilitary: "war",
        .youngAdult: "youngadult",
        .childrens: "childrens"
    ]
    static let extensions = ["m4a", "mp3", "wav", "caf", "aac"]

    /// The bundled sound file for the genre, else the game show theme (`ShowTheme`), or nil when intro music is off.
    static func url(for genre: StoryGenreCategory?) -> URL? {
        guard AppConfig.audioIntroMusic else { return nil }
        guard let genre, let name = fileNames[genre] else { return ShowTheme.url }
        for ext in extensions {
            if let url = Bundle.main.url(forResource: name, withExtension: ext)
                ?? Bundle.main.url(forResource: name, withExtension: ext, subdirectory: "Sounds") {
                return url
            }
        }
        return ShowTheme.url
    }
}

/// The game show theme: "Happy Happy Game Show" by Kevin MacLeod (CC BY 4.0, credited in Settings > Licenses).
enum ShowTheme {
    static let fileName = "Happy Happy Game Show"

    static var url: URL? {
        Bundle.main.url(forResource: fileName, withExtension: "mp3")
            ?? Bundle.main.url(forResource: fileName, withExtension: "mp3", subdirectory: "Sounds")
    }
}

/// Plays one sound file as the intro music: full volume, then a fade to silence over the last
/// `AppConfig.audioIntroFadeSeconds` of `AppConfig.audioIntroMaxSeconds` (15 s limit, 5 s fade: full volume to 10 s, silent
/// at 15 s). A file shorter than the limit fades over its own last seconds.
///
/// If `narrationIsReady` says the narration is STILL being prepared when the fade is due, the music does not fade yet:
/// it keeps playing (the file loops) and the fade starts only once the narration is ready. So a story that needs no
/// preparation gets the standard music with its fade, and a story that needs a long warm-up gets music for as long as
/// it takes (never longer than `AppConfig.audioIntroMaxWaitSeconds`).
///
/// The clock is the time the music has actually been PLAYING (not the file position, which wraps when it loops), so
/// pausing pauses the schedule too.
@MainActor
final class IntroMusicPlayer {
    private enum Phase { case playing, fading }

    private var player: AVAudioPlayer?
    private var timer: Timer?
    private var onFinish: (() -> Void)?
    private var narrationIsReady: (() -> Bool)?
    private var userPaused = false
    private var phase = Phase.playing
    private var playedSeconds: TimeInterval = 0
    private var lastTick = Date()
    private var fadeStartTime: TimeInterval = 0
    private var fadeEndTime: TimeInterval = 0

    /// True while a file is loaded and the reader has paused it.
    var isPaused: Bool { player != nil && userPaused }

    /// Starts the file; returns false (and calls nothing) when it can't be played. `onFinish` runs when the music ends
    /// by itself, never when it is stopped with `stop()`. `narrationIsReady` nil means "always ready" (the standard
    /// music with its fade).
    func play(url: URL, narrationIsReady: (() -> Bool)? = nil, onFinish: @escaping () -> Void) -> Bool {
        stop()
        do {
            let newPlayer = try AVAudioPlayer(contentsOf: url)
            newPlayer.volume = 1
            // Loops only matter when the narration is not ready in time; the schedule below ends it otherwise.
            newPlayer.numberOfLoops = -1
            newPlayer.prepareToPlay()
            let musicLength = min(AppConfig.audioIntroMaxSeconds, newPlayer.duration)
            fadeStartTime = max(0, musicLength - AppConfig.audioIntroFadeSeconds)
            phase = .playing
            playedSeconds = 0
            userPaused = false
            guard musicLength > 0, newPlayer.play() else { return false }
            player = newPlayer
            self.onFinish = onFinish
            self.narrationIsReady = narrationIsReady
            lastTick = Date()
            timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.tick() }
            }
            return true
        } catch {
            print("IntroMusicPlayer: could not play \(url.lastPathComponent): \(error)")
            return false
        }
    }

    func togglePause() {
        guard let player else { return }
        if userPaused {
            userPaused = false
            lastTick = Date()
            player.play()
        } else {
            userPaused = true
            player.pause()
        }
    }

    /// Ends the music at once without calling the finish handler.
    func stop() {
        timer?.invalidate()
        timer = nil
        player?.stop()
        player = nil
        onFinish = nil
        narrationIsReady = nil
        userPaused = false
    }

    private func tick() {
        guard let player else { return }
        let now = Date()
        if !userPaused { playedSeconds += now.timeIntervalSince(lastTick) }
        lastTick = now

        switch phase {
        case .playing:
            guard playedSeconds >= fadeStartTime else { break }
            let ready = narrationIsReady?() ?? true
            if ready || playedSeconds >= AppConfig.audioIntroMaxWaitSeconds {
                phase = .fading
                let fade = max(AppConfig.audioIntroFadeSeconds, 0.1)
                fadeEndTime = playedSeconds + fade
                player.setVolume(0, fadeDuration: fade)
            }
        case .fading:
            if playedSeconds >= fadeEndTime - 0.02 { finish() }
        }
        // A phone call or another app can stop the player; do not wait on it forever.
        if self.player != nil, !player.isPlaying, !userPaused { finish() }
    }

    private func finish() {
        let done = onFinish
        stop()
        done?()
    }
}

/// Plain looping background music with volume control, used under the wait for a finished story's narration and under
/// "The End.". (The intro music has its own player, `IntroMusicPlayer`, with its fixed schedule.)
@MainActor
final class BackgroundMusicPlayer {
    private var player: AVAudioPlayer?
    private var task: Task<Void, Never>?

    var isPlaying: Bool { player?.isPlaying ?? false }

    /// Starts `url` looping at `volume`; false when it can't be played.
    func play(url: URL, volume: Float) -> Bool {
        stop()
        do {
            let newPlayer = try AVAudioPlayer(contentsOf: url)
            newPlayer.numberOfLoops = -1
            newPlayer.volume = volume
            newPlayer.prepareToPlay()
            guard newPlayer.play() else { return false }
            player = newPlayer
            return true
        } catch {
            print("BackgroundMusicPlayer: could not play \(url.lastPathComponent): \(error)")
            return false
        }
    }

    func setVolume(_ volume: Float, fade: TimeInterval) {
        player?.setVolume(volume, fadeDuration: max(fade, 0))
    }

    /// Plays again after iOS paused it (an interruption). Does nothing when stopped.
    func resume() {
        guard let player, !player.isPlaying else { return }
        player.play()
    }

    /// After `delay` seconds, fades to silence over `fade` seconds and stops.
    func fadeOutAndStop(after delay: TimeInterval, fade: TimeInterval) {
        task?.cancel()
        task = Task { @MainActor [weak self] in
            if delay > 0 { try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000)) }
            guard !Task.isCancelled, let self, let current = self.player else { return }
            current.setVolume(0, fadeDuration: max(fade, 0.1))
            try? await Task.sleep(nanoseconds: UInt64((max(fade, 0.1) + 0.1) * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self.stop()
        }
    }

    func stop() {
        task?.cancel()
        task = nil
        player?.stop()
        player = nil
    }
}


// MARK: - Audio diagnostics log (microphone / Bluetooth troubleshooting)

/// When `AppConfig.logAudioDiagnostics` is on, prints to the console and appends to the diagnostics file; does nothing when it is off.
func audioTrace(_ message: String) {
    guard AppConfig.logAudioDiagnostics else { return }
    print(message)
    AudioDiagnosticsLog.log(message)
}

/// "in: AirPods [BluetoothHFP]; out: AirPods [BluetoothA2DPOutput]".
func audioRouteSummary(_ route: AVAudioSessionRouteDescription) -> String {
    let inputs = route.inputs.map { "\($0.portName) [\($0.portType.rawValue)]" }.joined(separator: ", ")
    let outputs = route.outputs.map { "\($0.portName) [\($0.portType.rawValue)]" }.joined(separator: ", ")
    return "in: \(inputs.isEmpty ? "none" : inputs); out: \(outputs.isEmpty ? "none" : outputs)"
}

/// A text file on the phone (Application Support/Diagnostics/audio-diagnostics.txt) that collects what is needed to work out
/// why the microphone or speech recognition fails (AirPods in particular): device and iOS version, permissions, the audio
/// session setup, every route change, every attempt to listen with the route and the microphone's format, how much sound the
/// microphone actually delivered, and what the recognizer reported. Settings > Advanced shows "Share Audio Log" while
/// `AppConfig.logAudioDiagnostics` is on. The file is capped (the oldest half is dropped past `maxBytes`).
final class AudioDiagnosticsLog: @unchecked Sendable {
    static let shared = AudioDiagnosticsLog()
    private let queue = DispatchQueue(label: "FamilyRoadShow.AudioDiagnosticsLog")
    private let maxBytes = 300_000
    private var headerWritten = false
    private static var observersInstalled = false

    static let fileURL: URL = {
        let base = (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true))
            ?? FileManager.default.temporaryDirectory
        let directory = base.appendingPathComponent("Diagnostics", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appendingPathComponent("audio-diagnostics.txt")
    }()

    static func log(_ message: String) {
        guard AppConfig.logAudioDiagnostics else { return }
        let now = Date()
        shared.queue.async { shared.append(message, at: now) }
    }

    /// Size of the log file in bytes (0 when there is none).
    static func fileSize() -> Int {
        let attributes = try? FileManager.default.attributesOfItem(atPath: fileURL.path)
        return (attributes?[.size] as? Int) ?? 0
    }

    /// Deletes the log so the next test starts clean.
    static func clear() {
        shared.queue.sync {
            try? FileManager.default.removeItem(at: fileURL)
            shared.headerWritten = false
        }
    }

    /// A copy in the temporary folder, named for sharing; nil when there is no log yet.
    static func exportCopy() -> URL? {
        shared.queue.sync {
            guard FileManager.default.fileExists(atPath: fileURL.path) else { return nil }
            let copy = FileManager.default.temporaryDirectory.appendingPathComponent("FamilyRoadShow-audio-diagnostics.txt")
            try? FileManager.default.removeItem(at: copy)
            do {
                try FileManager.default.copyItem(at: fileURL, to: copy)
                return copy
            } catch {
                return nil
            }
        }
    }

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        return formatter
    }()

    private func append(_ message: String, at date: Date) {
        var text = ""
        if !headerWritten {
            headerWritten = true
            text += Self.header()
        }
        text += "\(Self.timeFormatter.string(from: date))  \(message)\n"
        guard let data = text.data(using: .utf8) else { return }
        let url = Self.fileURL
        if !FileManager.default.fileExists(atPath: url.path) {
            FileManager.default.createFile(atPath: url.path, contents: nil)
        }
        if let handle = try? FileHandle(forWritingTo: url) {
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
            try? handle.close()
        }
        trimIfNeeded()
    }

    private func trimIfNeeded() {
        let url = Self.fileURL
        guard Self.fileSize() > maxBytes, let data = try? Data(contentsOf: url) else { return }
        let kept = data.suffix(maxBytes / 2)
        // Start at a line boundary.
        let start = kept.firstIndex(of: 0x0A).map { kept.index(after: $0) } ?? kept.startIndex
        var trimmed = Data("(older lines dropped)\n".utf8)
        trimmed.append(kept[start...])
        try? trimmed.write(to: url, options: .atomic)
    }

    private static func header() -> String {
        var system = utsname()
        uname(&system)
        let model = withUnsafePointer(to: &system.machine) {
            $0.withMemoryRebound(to: CChar.self, capacity: 1) { String(cString: $0) }
        }
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return """

        ===== Family Road Show audio diagnostics: new app launch =====
        app \(version) (\(build)); device \(model); \(ProcessInfo.processInfo.operatingSystemVersionString)
        locale \(Locale.current.identifier); languages \(Locale.preferredLanguages.prefix(3).joined(separator: ", "))
        low power mode \(ProcessInfo.processInfo.isLowPowerModeEnabled); thermal state \(ProcessInfo.processInfo.thermalState.rawValue)

        """
    }

    /// Logs every route change, interruption and media-services reset from now on (installed once).
    @MainActor static func installObserversIfNeeded() {
        guard AppConfig.logAudioDiagnostics, !observersInstalled else { return }
        observersInstalled = true
        let center = NotificationCenter.default
        center.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { note in
            let rawReason = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt ?? 0
            let reason = AVAudioSession.RouteChangeReason(rawValue: rawReason)
            let name: String
            switch reason {
            case .newDeviceAvailable: name = "new device available"
            case .oldDeviceUnavailable: name = "old device unavailable"
            case .categoryChange: name = "category change"
            case .override: name = "override"
            case .wakeFromSleep: name = "wake from sleep"
            case .noSuitableRouteForCategory: name = "no suitable route for category"
            case .routeConfigurationChange: name = "route configuration change"
            default: name = "unknown (\(rawReason))"
            }
            let previous = (note.userInfo?[AVAudioSessionRouteChangePreviousRouteKey] as? AVAudioSessionRouteDescription).map(audioRouteSummary) ?? "?"
            let session = AVAudioSession.sharedInstance()
            audioTrace("[FamilyRoadShow/Audio] ROUTE CHANGE: \(name). was -- \(previous). now -- \(audioRouteSummary(session.currentRoute)); \(Int(session.sampleRate)) Hz; category \(session.category.rawValue), mode \(session.mode.rawValue)")
        }
        center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { note in
            let type = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt).flatMap(AVAudioSession.InterruptionType.init(rawValue:))
            let options = (note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt).map { AVAudioSession.InterruptionOptions(rawValue: $0).contains(.shouldResume) ? ", shouldResume" : ", no shouldResume" } ?? ""
            let reason = (note.userInfo?[AVAudioSessionInterruptionReasonKey] as? UInt).map { ", reason \($0)" } ?? ""
            audioTrace("[FamilyRoadShow/Audio] INTERRUPTION: \(type == .began ? "began" : "ended")\(options)\(reason); other audio playing: \(AVAudioSession.sharedInstance().isOtherAudioPlaying)")
        }
        center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main) { _ in
            audioTrace("[FamilyRoadShow/Audio] MEDIA SERVICES WERE RESET")
        }
    }
}

/// What the microphone tap does with each buffer (it runs on the audio thread): counts it for the diagnostics log, reports
/// once when the microphone is "live" (the first buffer, or for a Bluetooth headset the first buffer with real sound, since
/// a headset sends digital silence while its route is still switching), and hands the buffer to the speech recognizer
/// only after `openGate()` (called when the chime has finished).
final class MicGate: @unchecked Sendable {
    private let lock = NSLock()
    private var buffers = 0
    private var frames = 0
    private var peak: Float = 0
    private var sampleRate = 0.0
    private var open = false
    private var liveReported = false
    private var engineStart: Date?
    private let requireSignal: Bool
    private let onLive: () -> Void

    init(requireSignal: Bool, onLive: @escaping () -> Void) {
        self.requireSignal = requireSignal
        self.onLive = onLive
    }

    func markEngineStart() {
        lock.lock()
        engineStart = Date()
        lock.unlock()
    }

    func secondsSinceStart() -> Double? {
        lock.lock()
        defer { lock.unlock() }
        return engineStart.map { Date().timeIntervalSince($0) }
    }

    func openGate() {
        lock.lock()
        open = true
        lock.unlock()
    }

    var isOpen: Bool {
        lock.lock()
        defer { lock.unlock() }
        return open
    }

    func process(_ buffer: AVAudioPCMBuffer, into request: SFSpeechAudioBufferRecognitionRequest) {
        let count = Int(buffer.frameLength)
        var localPeak: Float = 0
        if let channel = buffer.floatChannelData?[0] {
            for index in 0..<count { localPeak = max(localPeak, abs(channel[index])) }
        } else if let channel = buffer.int16ChannelData?[0] {
            for index in 0..<count { localPeak = max(localPeak, abs(Float(channel[index]) / 32768)) }
        }
        lock.lock()
        buffers += 1
        frames += count
        peak = max(peak, localPeak)
        sampleRate = buffer.format.sampleRate
        let becomesLive = !liveReported && (!requireSignal || localPeak > 0)
        if becomesLive { liveReported = true }
        let passToRecognizer = open
        lock.unlock()
        if becomesLive { onLive() }
        if passToRecognizer { request.append(buffer) }
    }

    func summary() -> String {
        lock.lock()
        defer { lock.unlock() }
        guard buffers > 0 else { return "NO AUDIO BUFFERS RECEIVED (the microphone delivered nothing)" }
        let seconds = sampleRate > 0 ? Double(frames) / sampleRate : 0
        let level = peak > 0 ? String(format: "%.1f dBFS", 20 * log10(Double(peak))) : "0 (digital silence)"
        return "\(buffers) buffers, \(frames) frames (\(String(format: "%.1f", seconds)) s at \(Int(sampleRate)) Hz), peak level \(level)"
    }
}
