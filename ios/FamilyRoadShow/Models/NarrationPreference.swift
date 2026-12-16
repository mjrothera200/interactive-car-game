import Foundation

/// Which text-to-speech backend narrates stories in Audio Only Mode and
/// CarPlay. `.apple` is Apple's own on-device `AVSpeechSynthesizer` — the
/// only option that existed before an on-device neural voice; `.soprano`
/// and `.qwen` each run a different neural TTS model on-device via the
/// MLXAudioTTS package (Soprano formerly Kokoro — see
/// `SopranoNarrationEngine`'s header comment for why that changed; Qwen
/// added later specifically to A/B against Soprano — see
/// `QwenNarrationEngine`'s header comment). See `NarrationEngine.swift`
/// for how a selection here becomes an actual running engine, and
/// `NarrationCache` for why switching this mid-story always produces the
/// newly-selected engine's own audio rather than replaying a stale
/// cached clip from whichever engine was selected before.
///
/// `.qwen` is RETIRED but not removed — on-device memory pressure never
/// got fully resolved (see `QwenNarrationEngine`'s header comment for
/// the full history, ending with a real-text run that finally stayed
/// under memory but took too long to be usable) and the bundled model
/// folder is being deleted from `Resources/NarrationModel/` to recover
/// app size. The case, the engine class, and every Settings voice-picker
/// bit for it stay in the codebase untouched, specifically so this is a
/// one-line revert (see `selectableCases` below) if a future, more
/// capable iPhone makes it worth another try — just no longer offered
/// as a choice, and no longer the engine a stale persisted selection
/// can resolve to (see `NarrationPreference.selected`'s getter below).
enum NarrationEngineKind: String, CaseIterable, Identifiable {
    case apple
    case soprano
    case qwen
    /// Kokoro-82M running its decoder/generator stack through Apple's
    /// Core ML / Neural Engine (via the bundled `KokoroCoreML` Swift
    /// package) -- the on-device AI voice, and the default on a real
    /// iPhone. See `KokoroCoreMLNarrationEngine.swift`'s header for the
    /// full story. (An earlier from-scratch MLX port of Kokoro was
    /// removed in Oct 2026; a stale stored "kokoro" selection simply
    /// resolves to the default, see `NarrationPreference.selected`.)
    case kokoroCoreML

    var id: String { rawValue }

    var title: String {
        switch self {
        case .apple: return "Standard Apple"
        case .soprano: return "Soprano"
        case .qwen: return "Qwen"
        case .kokoroCoreML: return "iPhone AI Text To Speech"
        }
    }

    var subtitle: String {
        switch self {
        case .apple:
            return "Apple's built-in voice — instant, works everywhere, nothing to download. Change the voice in iPhone Settings."
        case .soprano:
            return "A neural voice model that runs entirely on-device — bundled with the app, so nothing to download and no network needed. Only works on a real iPhone, not in Xcode's Simulator."
        case .qwen:
            return "A second neural voice model, for comparing against Soprano — same on-device, bundled, real-iPhone-only setup. Multiple preset voices, picked below."
        case .kokoroCoreML:
            return "A natural-sounding AI voice that runs entirely on your iPhone — nothing to download, no internet needed. Pick a voice and speed below."
        }
    }

    /// What `NarrationVoiceDetailView`'s picker actually offers: exactly
    /// two choices, in display order -- the on-device AI voice
    /// (`.kokoroCoreML`, the default) and Apple's built-in voice
    /// (`.apple`). `.soprano` and `.qwen`
    /// are both kept in the codebase (cases, engines, factory branches,
    /// Settings sub-pickers) but are no longer offered, and a stale
    /// persisted selection of either of them (or of the removed MLX
    /// `.kokoro`) resolves to the default (see
    /// `NarrationPreference.selected`). `allCases` itself is left alone:
    /// `NarrationEngineFactory.make()`'s switch still handles every case
    /// exhaustively, and this project's convention is that `allCases`
    /// means literally "every case," not "every case currently offered."
    static var selectableCases: [NarrationEngineKind] {
        [.kokoroCoreML, .apple]
    }

    /// What a fresh install (or a stale, no-longer-offered stored value)
    /// resolves to: the on-device AI voice on a real iPhone. The
    /// Simulator can't run the Core ML/Neural Engine pipeline reliably
    /// (see `KokoroCoreMLNarrationEngine`'s header), so there it falls
    /// back to Apple's voice rather than defaulting to something that
    /// would fail.
    static var defaultKind: NarrationEngineKind {
        #if targetEnvironment(simulator)
        return .apple
        #else
        return .kokoroCoreML
        #endif
    }
}

/// The persisted `QwenNarrationEngine.QwenVoice` choice — the Qwen
/// counterpart to `NarrationPreference` above, same single-small-value-in-
/// `UserDefaults` shape. Read fresh by `QwenNarrationEngine.activeVoice`
/// on every render (not cached at engine-init time), so picking a
/// different voice in `NarrationVoiceDetailView` takes effect on the very
/// next narration without needing Audio Mode restarted. Lives here rather
/// than in `QwenNarrationEngine.swift` itself so it's beside its sibling
/// preference, the same reasoning `NarrationPreference` already follows.
enum QwenVoicePreference {
    private static let key = "qwenNarrationVoice"

    static var selected: QwenNarrationEngine.QwenVoice {
        get {
            guard let raw = UserDefaults.standard.string(forKey: key),
                  let voice = QwenNarrationEngine.QwenVoice(rawValue: raw) else { return .ryan }
            return voice
        }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: key) }
    }
}

/// The persisted `KokoroCoreMLNarrationEngine.Voice` choice — same shape
/// as `QwenVoicePreference` above, just for the Core ML Kokoro engine's
/// American-voice picker. Defaults to `.afHeart`, hexgrad's own flagship,
/// Grade-A voice (see `KokoroCoreMLNarrationEngine.Voice`'s doc comment),
/// not an incidental alphabetically-first voice.
enum KokoroCoreMLVoicePreference {
    private static let key = "kokoroCoreMLNarrationVoice"

    static var selected: KokoroCoreMLNarrationEngine.Voice {
        get {
            guard let raw = UserDefaults.standard.string(forKey: key),
                  let voice = KokoroCoreMLNarrationEngine.Voice(rawValue: raw) else { return .afHeart }
            return voice
        }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: key) }
    }
}

/// The persisted narration speed for `KokoroCoreMLNarrationEngine`,
/// passed straight through as `KokoroPipeline.synthesize(speed:)`
/// (1.0 = the model's natural pace; below 1.0 is slower). 1.0 is the
/// value all on-device testing so far used, so it's the default. The
/// range is a deliberate story-narration window, not the model's
/// theoretical limit. Part of the narration cache key (see
/// `KokoroCoreMLNarrationEngine.cacheKey`), so changing it re-renders
/// rather than replaying audio rendered at the old speed.
enum KokoroCoreMLSpeedPreference {
    private static let key = "kokoroCoreMLNarrationSpeed"
    static let defaultSpeed: Float = 1.0
    static let range: ClosedRange<Float> = 0.7...1.3
    static let step: Float = 0.05

    static var selected: Float {
        get {
            guard UserDefaults.standard.object(forKey: key) != nil else { return defaultSpeed }
            let stored = UserDefaults.standard.float(forKey: key)
            return min(max(stored, range.lowerBound), range.upperBound)
        }
        set {
            let clamped = min(max(newValue, range.lowerBound), range.upperBound)
            // Snap to the slider's step so cache keys don't fragment on
            // float noise (0.8500001 vs 0.85).
            let snapped = (clamped / step).rounded() * step
            UserDefaults.standard.set(snapped, forKey: key)
        }
    }
}

/// How quoted speech (dialogue) is read by `KokoroCoreMLNarrationEngine`, so it stands out from the narration: its own
/// voice, and a pace relative to the narration pace. (The short pauses around a quote are fixed, in the engine.)
/// Both are part of the narration cache key for text that contains a quote, so a change re-renders that text.
enum KokoroDialoguePreference {
    private static let voiceKey = "kokoroCoreMLDialogueVoice"
    private static let speedKey = "kokoroCoreMLDialogueSpeed"

    /// `voiceChoice` values besides a voice's raw value (such as "af_bella").
    static let automaticChoice = "automatic"
    static let sameChoice = "same"

    /// Dialogue pace as a fraction of the narration speed: a little slower by default.
    static let defaultSpeedFactor: Float = 0.95
    static let speedRange: ClosedRange<Float> = 0.8...1.1
    static let speedStep: Float = 0.05

    /// "automatic" (the default): a different voice of the same kind as the narrator; "same": the narrator's own
    /// voice; or any voice's raw value.
    static var voiceChoice: String {
        get { UserDefaults.standard.string(forKey: voiceKey) ?? automaticChoice }
        set { UserDefaults.standard.set(newValue, forKey: voiceKey) }
    }

    static var speedFactor: Float {
        get {
            guard UserDefaults.standard.object(forKey: speedKey) != nil else { return defaultSpeedFactor }
            let stored = UserDefaults.standard.float(forKey: speedKey)
            return min(max(stored, speedRange.lowerBound), speedRange.upperBound)
        }
        set {
            let clamped = min(max(newValue, speedRange.lowerBound), speedRange.upperBound)
            UserDefaults.standard.set((clamped / speedStep).rounded() * speedStep, forKey: speedKey)
        }
    }

    /// The voice quoted speech is read in, given the narrator's.
    static func voice(for narrator: KokoroCoreMLNarrationEngine.Voice) -> KokoroCoreMLNarrationEngine.Voice {
        switch voiceChoice {
        case sameChoice:
            return narrator
        case automaticChoice:
            return contrastingVoice(to: narrator)
        default:
            return KokoroCoreMLNarrationEngine.Voice(rawValue: voiceChoice) ?? contrastingVoice(to: narrator)
        }
    }

    /// A different voice of the same kind (female for a female narrator, male for a male one), so the change is
    /// clear without a woman's lines suddenly being read by a man: Bella for a female narrator, Michael for a male
    /// one (Heart and Fenrir if the narrator already is Bella or Michael). Pick a voice of the other kind in
    /// Settings for a stronger contrast.
    static func contrastingVoice(to narrator: KokoroCoreMLNarrationEngine.Voice) -> KokoroCoreMLNarrationEngine.Voice {
        if narrator.rawValue.hasPrefix("af_") { return narrator == .afBella ? .afHeart : .afBella }
        return narrator == .amMichael ? .amFenrir : .amMichael
    }
}

/// The one persisted narration-engine choice: read by `VoiceController` (via
/// `NarrationEngineFactory`) when Audio Mode starts, and written by
/// `NarrationVoiceDetailView` the moment the reader taps a different option.
/// This is a single small value, not a document, so — unlike
/// `StoryPersistence` — it goes straight into `UserDefaults` rather than a
/// JSON file of its own.
enum NarrationPreference {
    private static let key = "narrationEngineKind"

    static var selected: NarrationEngineKind {
        get {
            // Anything not currently offered (retired `.qwen`, plus
            // `.soprano`, which is kept in code but no longer
            // selectable, and the removed `.kokoro`), or no stored value at all, resolves to the
            // default rather than leaving a dangling selection the
            // Settings picker offers no way back out of.
            guard let raw = UserDefaults.standard.string(forKey: key),
                  let kind = NarrationEngineKind(rawValue: raw),
                  NarrationEngineKind.selectableCases.contains(kind) else {
                return NarrationEngineKind.defaultKind
            }
            return kind
        }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: key) }
    }
}
