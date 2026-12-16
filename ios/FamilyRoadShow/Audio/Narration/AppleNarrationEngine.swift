import Foundation
import AVFoundation

/// Wraps `AVSpeechSynthesizer` — the on-device Apple voice that narrated
/// every story before an on-device neural voice existed as a second option.
/// Behavior here is unchanged from before this file existed; the
/// AVSpeechSynthesizer-specific code just moved out of `VoiceController` and
/// into its own type so it can sit next to `SopranoNarrationEngine` behind
/// the same `NarrationEngine` protocol.
@MainActor
final class AppleNarrationEngine: NSObject, NarrationEngine {
    private(set) var isSpeaking = false { didSet { onStateChange?() } }
    private(set) var isPaused = false { didSet { onStateChange?() } }
    /// Apple's synthesizer starts talking essentially instantly — there's
    /// never a meaningful "preparing" window worth surfacing, so this just
    /// stays false for the lifetime of this engine.
    let isPreparing = false
    /// Apple's engine has no multi-segment rendering phase to report
    /// progress through — see `NarrationEngine.preparingFragmentIndex`.
    let preparingFragmentIndex: Int? = nil
    let preparingFragmentTotal: Int? = nil
    /// No per-segment playback boundary to report — segments are joined
    /// into one utterance before playback ever starts. See
    /// `NarrationEngine.playingFragmentIndex`.
    let playingFragmentIndex: Int? = nil
    let playingFragmentTotal: Int? = nil
    var onStateChange: (() -> Void)?

    private let synthesizer = AVSpeechSynthesizer()
    private var onSpeechFinished: (() -> Void)?
    /// The utterance `speak(_:onFinish:)` most recently started. Delegate
    /// callbacks compare against this and ignore themselves if they don't
    /// match — a callback for an already-superseded utterance can otherwise
    /// arrive late and clobber state for whichever one is actually talking
    /// now.
    private var currentUtterance: AVSpeechUtterance?

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    func speak(_ segments: [String], onFinish: @escaping () -> Void) {
        // No per-fragment rendering step to preserve here — Apple's
        // synthesizer starts talking essentially instantly regardless of
        // how long the text is — so segments are simply joined back into
        // one utterance, exactly the behavior this engine always had
        // before `speak(_:onFinish:)` grew a segments parameter.
        let text = segments.joined(separator: " ")
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { onFinish(); return }

        // If something is already talking (e.g. the reader tapped "Stop &
        // Ask" or fast-forward mid-narration), `stopSpeaking()` below cuts
        // it off — but `AVSpeechSynthesizer` can silently drop a `speak(_:)`
        // call made in the very same run-loop tick as `stopSpeaking(at:
        // .immediate)`. Deferring the new utterance to the next run loop
        // tick gives the synthesizer a moment to actually finish stopping
        // first, which is what previously made the mic reliably turn on
        // after a manual interrupt.
        let wasSpeaking = synthesizer.isSpeaking
        stopSpeaking()
        onSpeechFinished = onFinish

        if wasSpeaking {
            // A closure literal written directly here (rather than a
            // `let startUtterance: () -> Void = { ... }` passed in via
            // `execute:`) is what keeps this warning-free under Swift 6:
            // `DispatchQueue.main.async` wants a `@MainActor @Sendable`
            // closure, and the compiler can infer those attributes for a
            // literal created right at the call site, but not for an
            // already-typed plain `() -> Void` value being handed to it
            // from elsewhere — that's a "conversion" the compiler can't
            // vouch for, even though this class is `@MainActor` throughout
            // and the closure only ever runs there in practice.
            DispatchQueue.main.async { [weak self] in
                self?.startUtterance(trimmed)
            }
        } else {
            startUtterance(trimmed)
        }
    }

    private func startUtterance(_ text: String) {
        let utterance = AVSpeechUtterance(string: text)
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        currentUtterance = utterance
        isSpeaking = true
        isPaused = false
        synthesizer.speak(utterance)
    }

    func stopSpeaking() {
        onSpeechFinished = nil
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        isSpeaking = false
        isPaused = false
    }

    func togglePauseSpeaking() {
        guard isSpeaking else { return }
        if isPaused {
            synthesizer.continueSpeaking()
            isPaused = false
        } else {
            synthesizer.pauseSpeaking(at: .word)
            isPaused = true
        }
    }
}

extension AppleNarrationEngine: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            guard utterance === currentUtterance else { return }
            isSpeaking = false
            isPaused = false
            let finished = onSpeechFinished
            onSpeechFinished = nil
            finished?()
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        // Cancellation happens via our own `stopSpeaking()`, which has
        // already cleared `onSpeechFinished` and reset state — nothing
        // further to do here. This override exists so a cancel is never
        // mistaken for a natural finish by the default delegate behavior.
        Task { @MainActor in
            guard utterance === currentUtterance else { return }
            isSpeaking = false
            isPaused = false
        }
    }
}
