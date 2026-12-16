import Foundation
import AVFoundation

/// Speaks while the narration engine is still preparing audio, so the reader is not left in silence:
///
///  - "Stand by. Warming up narration." once, as soon as a wait is expected (the engine has given a time-left
///    estimate, the same condition that shows the "Preparing narration" countdown on screen) or has gone on
///    for a few seconds anyway;
///  - then "Thirty seconds left.", "One minute left." ... at every 30 second mark still ahead. A 45 second
///    wait gives one announcement (30), a 2 minute wait gives three (90, 60, 30). A mark is only spoken if the
///    countdown is really at it (within a few seconds), so a revised estimate never produces a late or wrong
///    announcement.
///
/// The phrases are standard voice prompts (`StandardVoicePrompt`), played from the engine's stored clips with
/// their own player, so they do not need the (busy) narration engine. If a clip has not been rendered yet,
/// Apple's built-in voice says the words instead. Anything still playing is cut off the moment preparation
/// ends, because the narration itself is about to start.
@MainActor
final class PreparationAnnouncer: NSObject, AVAudioPlayerDelegate, AVSpeechSynthesizerDelegate {
    /// Finds the stored audio for a standard prompt's text (nil when it has not been rendered).
    private let clipURL: (String) -> URL?

    /// Preparing for at least this long, with no estimate, still earns the "Stand by" announcement.
    private static let standByAfterSeconds: TimeInterval = 4
    /// A time-left mark is announced only if the countdown is within this many seconds of it.
    private static let markSlackSeconds: TimeInterval = 6
    /// Marks are not announced when they are within this many seconds of the first estimate (a 2 minute
    /// estimate gives 90, 60 and 30, not "two minutes left" right at the start).
    private static let startMarginSeconds: TimeInterval = 3
    private static let marks = Array(stride(from: 30, through: 300, by: 30))

    private var timer: Timer?
    private var episodeStart: Date?
    private var finish: Date?
    private var firstEstimateSeconds: TimeInterval?
    private var announcedStandBy = false

    /// A wait that begins before this moment is not announced at all (no "Stand by", no time-left marks): the intro
    /// music is covering it. Set by `VoiceController` while the music plays and for a short while after it ends.
    var silenceUntil: Date?
    private var episodeSilenced = false
    private var announcedMarks = Set<Int>()

    private var queue: [StandardVoicePrompt] = []
    private var isPlaying = false
    private var player: AVAudioPlayer?
    private let synthesizer = AVSpeechSynthesizer()

    init(clipURL: @escaping (String) -> URL?) {
        self.clipURL = clipURL
        super.init()
        synthesizer.delegate = self
    }

    /// Called whenever the engine's preparing state or its estimate changes.
    func update(isPreparing: Bool, estimatedFinish: Date?) {
        if isPreparing {
            if episodeStart == nil { begin() }
            finish = estimatedFinish
            if firstEstimateSeconds == nil, let estimatedFinish {
                firstEstimateSeconds = estimatedFinish.timeIntervalSinceNow
            }
            tick()
        } else if episodeStart != nil {
            stop()
        }
    }

    /// Ends the current wait and silences anything still being said.
    func stop() {
        timer?.invalidate()
        timer = nil
        episodeStart = nil
        finish = nil
        firstEstimateSeconds = nil
        announcedStandBy = false
        episodeSilenced = false
        announcedMarks.removeAll()
        queue.removeAll()
        isPlaying = false
        player?.stop()
        player = nil
        if synthesizer.isSpeaking { synthesizer.stopSpeaking(at: .immediate) }
    }

    // MARK: - Timing

    private func begin() {
        episodeStart = Date()
        episodeSilenced = (silenceUntil ?? .distantPast) > Date()
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func tick() {
        guard let start = episodeStart, !episodeSilenced else { return }
        let now = Date()

        if !announcedStandBy, finish != nil || now.timeIntervalSince(start) >= Self.standByAfterSeconds {
            announcedStandBy = true
            enqueue(.standBy)
        }

        guard let finish, let first = firstEstimateSeconds else { return }
        let remaining = finish.timeIntervalSince(now)
        let due = Self.marks.filter { Double($0) >= remaining && Double($0) < first - Self.startMarginSeconds && !announcedMarks.contains($0) }
        guard let closest = due.min() else { return }
        announcedMarks.formUnion(due)
        if Double(closest) - remaining <= Self.markSlackSeconds, let prompt = StandardVoicePrompt.timeLeft(seconds: closest) {
            enqueue(prompt)
        }
    }

    // MARK: - Speaking

    private func enqueue(_ prompt: StandardVoicePrompt) {
        queue.append(prompt)
        playNext()
    }

    private func playNext() {
        guard !isPlaying, !queue.isEmpty else { return }
        let prompt = queue.removeFirst()
        isPlaying = true
        if let url = clipURL(prompt.text), let clip = try? AVAudioPlayer(contentsOf: url) {
            clip.delegate = self
            player = clip
            if clip.play() { return }
        }
        // No stored clip yet: Apple's voice says it instead.
        player = nil
        let utterance = AVSpeechUtterance(string: prompt.text)
        synthesizer.speak(utterance)
    }

    private func finishedOne() {
        isPlaying = false
        player = nil
        playNext()
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in self.finishedOne() }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in self.finishedOne() }
    }
}
