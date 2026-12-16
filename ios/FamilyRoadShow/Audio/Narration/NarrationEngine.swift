import Foundation

/// The narration playback backend `VoiceController` delegates the actual
/// "speak this text" work to — either Apple's on-device `AVSpeechSynthesizer`
/// (`AppleNarrationEngine`) or the Soprano neural model via MLXAudioTTS
/// (`SopranoNarrationEngine`). `VoiceController` still owns every published
/// property the rest of the app reads (`isSpeaking`, `isPaused`, ...) and the
/// whole narrate/listen loop — an engine only has to know how to start
/// talking, stop, and pause/resume, plus report its own state back up.
/// Swapping engines is choosing which of these two `NarrationEngineFactory`
/// builds; the voice loop in `AudioModeFlowView` never has to know which one
/// is actually running underneath it.
@MainActor
protocol NarrationEngine: AnyObject {
    /// Whether this engine is currently producing audible speech.
    var isSpeaking: Bool { get }
    /// Whether `isSpeaking` is true but paused mid-utterance.
    var isPaused: Bool { get }
    /// True while this engine is synthesizing audio for a chunk of text but
    /// hasn't started playing it yet. Apple's synthesizer is fast enough
    /// that this is never really observable and just stays false; Soprano's
    /// on-device generation is NOT instant (see that engine's own notes), so
    /// the UI uses this to show a short "warming up" state instead of dead
    /// air.
    var isPreparing: Bool { get }

    /// While `isPreparing` is true and this engine renders multiple
    /// segments ahead of playback (see `speak(_:onFinish:)` below), the
    /// 1-based index of the segment currently being rendered, and the
    /// total segment count — e.g. (2, 5) means "rendering fragment 2 of
    /// 5." Both nil whenever there's nothing segment-level to report:
    /// always for `AppleNarrationEngine` (it has no rendering phase at
    /// all), and for `SopranoNarrationEngine` whenever `isPreparing` is
    /// false. Lets the UI show "Warming up narration for fragment 2 of
    /// 5…" instead of a generic "warming up" with no progress.
    var preparingFragmentIndex: Int? { get }
    var preparingFragmentTotal: Int? { get }

    /// The live counterpart to `preparingFragmentIndex`/`preparingFragmentTotal`,
    /// for once rendering has finished and playback has actually started:
    /// the 1-based index of the segment currently playing, and the total
    /// segment count for this `speak(_:onFinish:)` call — e.g. (3, 5)
    /// means "playing fragment 3 of 5." Both nil whenever there's no live
    /// playback position to report: always for `AppleNarrationEngine`
    /// (its segments are joined into one utterance with no per-segment
    /// boundary to report), and for `SopranoNarrationEngine` whenever
    /// `isSpeaking` is false. Lets the UI show "Narrating fragment 3 of
    /// 5" instead of the chapter-wide fragment span it otherwise falls
    /// back to.
    var playingFragmentIndex: Int? { get }
    var playingFragmentTotal: Int? { get }

    /// While `isPreparing`, an engine that can predict its own render time
    /// (today only `KokoroCoreMLNarrationEngine`) reports the projected
    /// wall-clock moment all pending fragments will be rendered, so the UI
    /// can show a "time left" countdown. Nil whenever there's no estimate
    /// (every other engine -- see the default below -- and short renders
    /// not worth a countdown).
    var preparingEstimatedFinish: Date? { get }

    /// Where playback is within everything the current `speak(_:onFinish:)`
    /// call is narrating (all of its segments end to end), in seconds, so
    /// the lock-screen Now Playing card can show a real progress bar. Nil
    /// when the engine can't know (Apple's synthesizer streams speech with
    /// no known length) or nothing is playing.
    var playbackProgress: NarrationPlaybackProgress? { get }

    /// Called whenever `isSpeaking`/`isPaused`/`isPreparing` changes, so
    /// `VoiceController` can copy the new values into its own `@Published`
    /// properties — SwiftUI needs the `@Published` object itself to change,
    /// not just the engine behind it, for views to actually re-render. Set
    /// once by `VoiceController` right after creating the engine.
    var onStateChange: (() -> Void)? { get set }

    /// Speaks `segments` aloud in order, calling `onFinish` once the LAST
    /// one finishes playing naturally. Calling this while something is
    /// already speaking cuts that off first, without firing its `onFinish`
    /// — the same queue-of-one behavior `AVSpeechSynthesizer` already had.
    ///
    /// `segments` is almost always a chapter's fragments kept separate
    /// (rather than one joined string) so each fragment gets its own cache
    /// entry, its own on-device render call, and — for
    /// `SopranoNarrationEngine` specifically — its own MLX cache-clear
    /// between renders; see that engine's own notes for why narrating a
    /// whole chapter as a single call was a real memory problem.
    /// `AppleNarrationEngine` just joins them back into one utterance,
    /// since none of that applies to it. A single-element array is the
    /// normal case for a short UI prompt like "What happens next?" — see
    /// `VoiceController`'s single-`String` convenience overload.
    func speak(_ segments: [String], onFinish: @escaping () -> Void)

    /// Cuts off narration immediately WITHOUT firing the in-flight
    /// `onFinish` — the caller is interrupting on purpose (a manual "Stop &
    /// Ask"/fast-forward tap, or starting a new `speak(_:)` mid-utterance)
    /// and decides what happens next itself.
    func stopSpeaking()

    func togglePauseSpeaking()

    /// Gets the engine's first real render over with early: called when
    /// Audio Mode opens, so the one-time cold-start cost (first use of
    /// each Core ML model variant after launch -- about 12 s in total for
    /// `KokoroCoreMLNarrationEngine`) is paid in the background while the
    /// reader is still on the explainer screen, not by the first chapter.
    /// Safe to call repeatedly. Never delays a real `speak(_:onFinish:)`
    /// by more than the one render step already in flight.
    func prewarm()

    /// Renders and caches `segments` now, in the background, so a later
    /// `speak(_:onFinish:)` of exactly the same text starts instantly --
    /// used for the fixed "What happens next?" prompts. Background work
    /// always yields to a real `speak`. Replaces any earlier pre-render
    /// still running.
    func prerender(_ segments: [String])

    /// True when the engine can render a `speak(_:onFinish:)` right away but wait to PLAY it until the hold is lifted
    /// (`setPlaybackHold(false)`). Used for the intro music: the narration is rendered while the music plays and
    /// starts the moment the music ends.
    var supportsPlaybackHold: Bool { get }
    func setPlaybackHold(_ hold: Bool)

    /// Stops any `prewarm()`/`prerender(_:)` work still queued, e.g. when
    /// Audio Mode closes. Does not touch live narration.
    func cancelBackgroundRendering()

    /// The stored audio for a standard prompt's text (see `StandardVoicePrompt`), when this engine keeps
    /// one; `PreparationAnnouncer` plays these while the engine is busy preparing narration.
    func standardClipURL(for text: String) -> URL?
}

extension NarrationEngine {
    /// Engines that can't estimate their render time just report none.
    var preparingEstimatedFinish: Date? { nil }
    var playbackProgress: NarrationPlaybackProgress? { nil }

    /// Engines with no cold start or no render step (Apple's synthesizer,
    /// the older MLX engines) have nothing to do here.
    func prewarm() {}
    func prerender(_ segments: [String]) {}
    var supportsPlaybackHold: Bool { false }
    func setPlaybackHold(_ hold: Bool) {}
    func cancelBackgroundRendering() {}
    func standardClipURL(for text: String) -> URL? { nil }
}

/// Elapsed/total playback time for the current narration, see
/// `NarrationEngine.playbackProgress`.
struct NarrationPlaybackProgress: Equatable {
    let elapsed: TimeInterval
    let duration: TimeInterval
}

/// A trivial `@unchecked Sendable` box, used ONLY to carry an
/// `MLXArray` back across a `Task.detached` boundary in
/// `QwenNarrationEngine.renderFragment(_:)` and
/// `SopranoNarrationEngine.renderFragment(_:)` -- both wrap their
/// `model.generate(...)` call in `Task.detached` to keep that heavy,
/// synchronous, non-actor-isolated computation off the main thread
/// (see either file's own comment on that `Task.detached` for the full
/// reasoning), but `MLXArray` itself doesn't conform to `Sendable` --
/// confirmed directly by the Swift 6 compiler ("Type 'MLXArray' does
/// not conform to the 'Sendable' protocol"), not assumed -- so the raw
/// array can't cross back out of the detached task's `.value` on its
/// own under strict concurrency. This is safe precisely because the
/// handoff is single-ownership and sequential: the detached task
/// produces the array and returns immediately, nothing reads or
/// mutates it concurrently from two places at once, which is exactly
/// the situation `@unchecked Sendable` exists for -- the model classes
/// doing the actual generation (`Qwen3TTSModel`, `SopranoModel`) use
/// the identical escape hatch for the same reason, confirmed directly
/// from their own source.
struct UncheckedSendableBox<Wrapped>: @unchecked Sendable {
    let value: Wrapped
}
