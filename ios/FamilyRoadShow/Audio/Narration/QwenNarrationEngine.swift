import Foundation
import AVFoundation
import UIKit
import MLX
import MLXLMCommon
import MLXAudioTTS
import MLXAudioCore
import HuggingFace

/// Runs Qwen3-TTS on-device via the same `mlx-audio-swift` package Soprano
/// already uses (`MLXAudioTTS`/`MLXAudioCore` products) — a second, newer
/// on-device voice Matt is A/B testing against Soprano, chosen through
/// Settings the same way (see `NarrationEngineKind.qwen`). Structurally
/// this is near-identical to `SopranoNarrationEngine` — same
/// `SpeechGenerationModel` protocol, same fragment-by-fragment render/
/// cache/log-then-play-sequentially architecture (see that file's own
/// header and `speak(_:onFinish:)` doc comments for the full reasoning,
/// especially why fragments are rendered individually rather than as one
/// joined chapter) — deliberately kept as its own separate file rather
/// than refactored into a shared base class with Soprano's engine, since
/// only two concrete engines exist so far; a third would be the natural
/// point to extract what's genuinely common.
///
/// Verified against the exact pinned `mlx-audio-swift` commit
/// (`bf14ae0c26e4e85553dd989571cae29d70fa6735` — see `project.yml`'s own
/// comment on why this project pins one exact commit rather than
/// `branch: main`, the mistake that broke the original Kokoro-based
/// engine) by reading `Sources/MLXAudioTTS/Models/Qwen3TTS/Qwen3TTS.swift`
/// directly, not by guessing from a README — same discipline Soprano's
/// integration used. `Qwen3TTSModel` conforms to `SpeechGenerationModel`
/// with the exact same `generate(text:voice:refAudio:refText:language:
/// generationParameters:)` shape Soprano already calls, and
/// `fromPretrained(_:cache:)` delegates to the same
/// `MLXAudioCore.ModelUtils.resolveOrDownloadModel(...)` helper, so
/// `ensureModelIsCached(repoID:)` below is the same bundle-and-reseed
/// trick unchanged.
///
/// ## Model history — why this is on its second repo
///
/// The first integration bundled `mlx-community/Qwen3-TTS-12Hz-0.6B-
/// CustomVoice-6bit`. On-device, every real generation call either hung
/// for 2+ minutes or — once heartbeat/memory logging and a few genuine
/// bug fixes (below) ruled out the obvious culprits one at a time — spiked
/// `MLX.Memory`'s active footprint from ~1.8GB to ~3.6-3.9GB within a few
/// seconds of `generation_start`, triggering a real
/// `UIApplication.didReceiveMemoryWarningNotification` and then dying with
/// no crash report at all (consistent with an OS jetsam kill, not a Swift
/// crash). That spike reproduced identically regardless of input text
/// length, `maxTokens`, or whether Metal's kernels were already warm from
/// a prior run — pointing at something structural rather than anything
/// this file's own code controlled. Separately, `mlx-audio-swift`'s own
/// documented model list (`Sources/MLXAudioTTS/Models/Qwen3TTS/README.md`)
/// never actually lists a 6-bit CustomVoice repo — only
/// `mlx-community/Qwen3-TTS-12Hz-0.6B-CustomVoice-bf16` (and the 1.7B
/// variant) for CustomVoice; 6-bit only appears for Base models.
/// `repoID`/`bundledModelFolderName` below now point at that bf16 repo
/// instead — see `other/qwen_model_setup.md` for the download steps.
///
/// Along the way, two genuine, model-independent bugs were found and
/// fixed (both worth keeping regardless of which repo is bundled):
///   - `ensureModelIsCached`'s file copy and the real `generate(...)` call
///     both now run inside `Task.detached` rather than inheriting this
///     class's `@MainActor` isolation — see the inline comments on
///     `loadModelIfNeeded()` and `renderFragment(_:)` below. Without this,
///     both the multi-GB bundle copy and the entire per-token generation
///     loop would run on the main thread.
///   - `model.defaultGenerationParameters` never sets `topK`, silently
///     inheriting `GenerateParameters`'s own generic default of 0 (= no
///     top-k restriction, sampling the full vocabulary every step) —
///     confirmed directly from `Qwen3TTSModel`'s source. The real Python
///     `generate_custom_voice(...)` this was ported from defaults
///     `top_k=50`; `renderFragment(_:)` below overrides it to match.
///
/// On-device, the bf16 repo is a clear improvement but not a fix:
/// generation now climbs gently (~2.4GB, plateauing) instead of violently
/// spiking (~1.8GB to ~3.9GB in seconds), and survives several seconds
/// longer before trouble — but a `memoryWarning` still fires a bit later
/// and generation still never completes. That shifted the suspicion from
/// "wrong model" toward "something about how the final decode step
/// handles a full codec sequence at once" — see the next section.
///
/// ## Generation path — now also experimenting with streaming
///
/// `useStreamingGeneration` below switches between the original one-shot
/// `generate(...)` call and `generateStream(...)`. Confirmed by reading
/// `generateVoiceDesign`'s streaming implementation directly in the
/// pinned commit: the streaming path decodes audio incrementally as
/// generation proceeds (`speechTokenizer.decoder.streamingStep(...)`,
/// triggered every `streamingIntervalSeconds`), rather than handing the
/// entire codec sequence to one large decode call only once generation
/// finishes. Worth trying given the paragraph above — every memory
/// problem seen on this engine so far has pointed at decode, not the
/// per-token sampling loop itself.
///
/// This also switches `language` from `nil` to `"English"` for both
/// paths — every example in mlx-audio-swift's own README passes a real
/// language string, never `nil`. Reading the source confirmed `nil`
/// harmlessly became the literal string `"auto"` internally (it only
/// affects a reference-audio-conditioning codec lookup this engine never
/// exercises, since `refAudio` is always `nil`), so this wasn't the cause
/// of anything seen so far — but matching the docs exactly removes one
/// more unvalidated divergence while this model is still being proven
/// out.
///
/// Still unconfirmed end-to-end — !!! VERIFY ON DEVICE, same as Soprano,
/// since MLX doesn't run in the iOS Simulator at all:
///   - Whether `useStreamingGeneration` actually avoids the crash — this
///     is the live question this file's current state is testing.
///   - `QwenVoice.ryan` as the active default — the 9 preset names are
///     confirmed real (read directly off this checkpoint's own model card
///     at huggingface.co/Qwen/Qwen3-TTS-12Hz-0.6B-CustomVoice), but which
///     one actually sounds best for this app's stories is still an
///     on-device judgment call. See `QwenVoice` below and the setup doc's
///     "Voice selection" section.
///   - Whether `Qwen3TTSModel.generate(...)`'s output is genuinely mono —
///     `writeAudioFile(samples:sampleRate:to:)` below (copied from
///     Soprano) assumes one channel; Soprano's own comment cites its
///     model card for that assumption, but no equivalent confirmation
///     exists yet for this model.
@MainActor
final class QwenNarrationEngine: NSObject, NarrationEngine {
    private(set) var isSpeaking = false { didSet { onStateChange?() } }
    private(set) var isPaused = false { didSet { onStateChange?() } }
    private(set) var isPreparing = false { didSet { onStateChange?() } }
    /// See `NarrationEngine.preparingFragmentIndex`. Set while rendering
    /// each fragment of a `speak(_:onFinish:)` call ahead of playback;
    /// nil for a fragment that was already cached (instant, no warm-up),
    /// and nil again once every fragment has been rendered and playback
    /// starts.
    private(set) var preparingFragmentIndex: Int? { didSet { onStateChange?() } }
    private(set) var preparingFragmentTotal: Int? { didSet { onStateChange?() } }
    /// See `NarrationEngine.playingFragmentIndex`. Set to (1, total)
    /// right as playback of the first rendered file starts, incremented
    /// by `audioPlayerDidFinishPlaying` as playback moves through
    /// `playQueue`, and cleared back to nil once the last file finishes
    /// (or narration is interrupted — see `stopSpeaking()`).
    private(set) var playingFragmentIndex: Int? { didSet { onStateChange?() } }
    private(set) var playingFragmentTotal: Int? { didSet { onStateChange?() } }
    var onStateChange: (() -> Void)?

    /// See the type-level header comment above — second model attempt,
    /// the officially-documented bf16 CustomVoice repo rather than the
    /// unlisted 6-bit one.
    private let repoID = "mlx-community/Qwen3-TTS-12Hz-0.6B-CustomVoice-bf16"
    /// Must match the folder name under `Resources/NarrationModel/` (a
    /// `type: folder` source in project.yml) and whatever
    /// ../../other/qwen_model_setup.md's download step names its
    /// destination folder.
    nonisolated private static let bundledModelFolderName = "Qwen3-TTS-12Hz-0.6B-CustomVoice-bf16"

    /// The named preset speakers this checkpoint supports, confirmed
    /// directly off its own model card
    /// (huggingface.co/Qwen/Qwen3-TTS-12Hz-0.6B-CustomVoice — the
    /// `mlx-community` repo bundled above is an MLX conversion of this
    /// exact checkpoint, so its preset speakers carry over unchanged).
    /// Each raw value is the literal string the model card's own examples
    /// pass as `speaker`; the verified Swift `generate(text:voice:...)`
    /// signature names the same parameter `voice` instead, but it's the
    /// same named-speaker-selection mechanism under mlx-audio-swift's own
    /// naming. The card recommends each speaker's native language for
    /// best results — only Ryan and Aiden are English, so they're the
    /// natural choices for this app's (English) stories until Matt tries
    /// the others.
    enum QwenVoice: String, CaseIterable, Identifiable {
        case vivian = "Vivian"
        case serena = "Serena"
        case uncleFu = "Uncle_Fu"
        case dylan = "Dylan"
        case eric = "Eric"
        case ryan = "Ryan"
        case aiden = "Aiden"
        case onoAnna = "Ono_Anna"
        case sohee = "Sohee"

        var id: String { rawValue }

        /// Shown in the Settings voice picker — same as `rawValue` except
        /// the two with an underscore (the model card's own literal
        /// speaker id), which isn't something a reader should see.
        var displayName: String {
            switch self {
            case .uncleFu: return "Uncle Fu"
            case .onoAnna: return "Ono Anna"
            default: return rawValue
            }
        }

        /// Shown under the name in the Settings voice picker — the same
        /// characterization from this checkpoint's own model card used to
        /// live as a trailing comment on each case above.
        var subtitle: String {
            switch self {
            case .vivian: return "Bright young female voice — Chinese"
            case .serena: return "Warm, gentle young female voice — Chinese"
            case .uncleFu: return "Seasoned male voice, mellow timbre — Chinese"
            case .dylan: return "Youthful Beijing male voice — Chinese (Beijing)"
            case .eric: return "Lively Chengdu male voice — Chinese (Sichuan)"
            case .ryan: return "Dynamic male voice with rhythm — English"
            case .aiden: return "Sunny American male voice — English"
            case .onoAnna: return "Playful Japanese female voice — Japanese"
            case .sohee: return "Warm Korean female voice — Korean"
            }
        }
    }

    /// The active preset speaker — reads `QwenVoicePreference` fresh every
    /// time, so a change made in `NarrationVoiceDetailView`'s new voice
    /// picker (Settings) takes effect on this engine's very next render,
    /// no restart needed. Ryan is the fallback default (see
    /// `QwenVoicePreference.selected`) since this app's stories are in
    /// English and the card's own guidance is to match speaker to
    /// language.
    private static var activeVoice: QwenVoice { QwenVoicePreference.selected }

    /// Which genre the fragment currently being rendered belongs to — set
    /// by `VoiceController.setNarrationGenre(_:)` right before a "real"
    /// story narration starts (see that function's own doc comment for
    /// why short UI-only prompts never set this). Read by
    /// `voiceInstruction(forGenre:)` below to build the emotion/style
    /// suffix sent to the model alongside `activeVoice`. nil is a normal
    /// state — every UI-prompt `speak(_:)` call, and any narration before
    /// `VoiceController` has had a chance to set this.
    var currentGenre: StoryGenreCategory?

    /// The style/emotion instruction appended to `activeVoice` for
    /// CustomVoice's "speaker, instruction" prompt format (confirmed via
    /// `parseCustomVoicePrompt` in the pinned commit, which splits on the
    /// first comma — see `renderFragment(_:)` below for where this and
    /// `activeVoice` get joined). Every genre maps to the same constant
    /// today — deliberately: picking a real per-genre tone/emotion
    /// description is a content decision, not a code one, so it's left as
    /// a single placeholder rather than guessed at here. `genre` is
    /// already threaded all the way through from `AudioModeFlowView`
    /// (via `currentGenre` above) specifically so varying this later is a
    /// one-function change — e.g. `switch genre { case .horror: ...;
    /// case .comedy: ...; default: ... }` — not a new code path to wire
    /// up.
    private static func voiceInstruction(forGenre genre: StoryGenreCategory?) -> String {
        "very happy and excited."
    }

    /// EXPERIMENTAL SWITCH — lets this engine run through either
    /// generation entry point `SpeechGenerationModel` exposes, so the two
    /// can be A/B tested without hand-editing `renderFragment(_:)` each
    /// time. See the type header's "Generation path" section for the
    /// full reasoning.
    ///   - `false`: the original one-shot `generate(...)` call — waits
    ///     for the entire token sequence, then decodes it all at once.
    ///   - `true` (current default): `generateStream(...)` — decodes
    ///     incrementally as generation proceeds instead.
    /// Both paths share every other step in `renderFragment(_:)` below
    /// (model load, padding guard, topK fix, idle-timer handling, every
    /// `MemoryMetricsLogger` event this file already logs) — only the
    /// actual generation call and how its output is collected differs.
    private static let useStreamingGeneration = true

    /// Started at `0.32` -- the exact value mlx-audio-swift's own
    /// Streaming example uses -- and that first on-device run completed
    /// successfully, repeatedly, for the first time all session. But
    /// `MemoryMetricsLogger`'s CSV still showed a `memoryWarning` firing
    /// on nearly every render, with `mlxPeakMB`/`AudioGenerationInfo
    /// .peakMemoryUsage` both plateauing right around 2.7-2.9GB each
    /// time -- survivable there, but still real, repeated pressure this
    /// app shouldn't rely on surviving once something else (another app
    /// in the background, a longer real story segment) is also competing
    /// for memory. Now testing whether decoding in smaller, more frequent
    /// pieces (half the interval) lowers that peak -- no confirmed
    /// evidence yet either way, so treat this as a live experiment, easy
    /// to tune further or revert to `0.32` depending on what the next
    /// on-device run's CSV shows.
    private static let streamingIntervalSeconds: Double = 0.16

    /// DIAGNOSTIC SWITCH -- normally OFF so a run's CSV log stays down
    /// to just the "critical memory logging" + "key events in the
    /// narration flow" both engines now share (see
    /// `MemoryMetricsLogger`'s own doc comment for the shared event
    /// shape). TEMPORARILY back ON: the first real-text run (after
    /// removing `debugOverrideGenerationText`) failed from memory
    /// pressure with no visibility into how far generation actually got
    /// before the app was killed, since the one signal that would have
    /// shown that -- the heartbeat below -- was off. Needed again now to
    /// confirm whether the per-chunk `MLX.Memory.clearCache()` added to
    /// the streaming loop (see `case .audio` below) actually keeps
    /// memory bounded over a real, multi-minute generation and not just
    /// a 10-20s debug sentence. Set back to `false` once a real-text run
    /// completes cleanly a few times in a row. When `true`, also brings
    /// back two other Qwen-specific diagnostics: the full
    /// `generationParameters` dump (same values every render, useful
    /// once, not per-call) and `generateStream`'s own
    /// `tokensPerSecond`/`peakMemoryUsage` telemetry (redundant with
    /// `generation_done`'s own `durationSeconds` plus
    /// `MemoryMetricsLogger`'s existing `mlxPeakMB` column, but cheap to
    /// leave on alongside the heartbeat).
    private static let verboseDiagnosticLogging = false

    private var model: SpeechGenerationModel?
    /// Coalesces concurrent `speak` calls that arrive before the model has
    /// finished its first load — see `SopranoNarrationEngine.loadTask`'s
    /// own doc comment for the full Sendable-related reasoning, unchanged
    /// here.
    private var loadTask: Task<Void, Error>?
    private var player: AVAudioPlayer?
    /// Remaining fragment files to play, from the CURRENT `speak(_:onFinish:)`
    /// call, once `player` finishes the one it's playing now — see
    /// `audioPlayerDidFinishPlaying`. Every fragment has already been
    /// rendered to its own file before playback of the first one ever
    /// starts (see `speak(_:onFinish:)`), so working through this queue is
    /// pure sequential playback with no further rendering involved.
    private var playQueue: [URL] = []
    private var onSpeechFinished: (() -> Void)?
    /// Guards against a finished/failed generation from a superseded
    /// `speak` call clobbering state for a newer one that's since started.
    private var generation = 0

    /// Renders every fragment of `segments` individually — checking
    /// `NarrationCache` first, then generating and caching whatever isn't
    /// found there, clearing MLX's cache after every single generation
    /// call (see `renderFragment(_:)`) — and only once ALL of them are
    /// ready does playback begin, running through the resulting files back
    /// to back via `playQueue`/`audioPlayerDidFinishPlaying` below.
    /// `onFinish` fires once after the LAST file finishes playing, not
    /// once per fragment. See `SopranoNarrationEngine.speak(_:onFinish:)`
    /// for the full reasoning behind this per-fragment shape — identical
    /// here.
    func speak(_ segments: [String], onFinish: @escaping () -> Void) {
        let trimmedSegments = segments
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !trimmedSegments.isEmpty else { onFinish(); return }

        stopSpeaking()
        generation += 1
        let thisGeneration = generation
        onSpeechFinished = onFinish

        Task {
            do {
                var fileURLs: [URL] = []
                for (index, segment) in trimmedSegments.enumerated() {
                    guard thisGeneration == self.generation else { return } // superseded mid-render
                    if let cached = NarrationCache.url(for: segment, engine: .qwen) {
                        // Already rendered before (e.g. "Play It Again", or
                        // a fragment repeated across an earlier session) —
                        // instant, so this one never flips `isPreparing`.
                        fileURLs.append(cached)
                        continue
                    }
                    preparingFragmentIndex = index + 1
                    preparingFragmentTotal = trimmedSegments.count
                    isPreparing = true
                    fileURLs.append(try await renderFragment(segment))
                }
                guard thisGeneration == self.generation else { return } // superseded while rendering
                isPreparing = false
                preparingFragmentIndex = nil
                preparingFragmentTotal = nil
                guard let first = fileURLs.first else {
                    let finished = onSpeechFinished
                    onSpeechFinished = nil
                    finished?()
                    return
                }
                playQueue = Array(fileURLs.dropFirst())
                playingFragmentIndex = 1
                playingFragmentTotal = fileURLs.count
                play(fileURL: first, generation: thisGeneration)
            } catch {
                isPreparing = false
                preparingFragmentIndex = nil
                preparingFragmentTotal = nil
                // Deliberately just logged, not surfaced as an alert —
                // same reasoning as SopranoNarrationEngine, doubly true
                // here since this engine is even less field-tested.
                print("QwenNarrationEngine: generation failed: \(error)")
                if thisGeneration == self.generation {
                    let finished = onSpeechFinished
                    onSpeechFinished = nil
                    finished?()
                }
            }
        }
    }

    /// Below this many words, `paddedGenerationText(for:)` below pads
    /// before calling `generate(...)` — a safety margin over the real
    /// crash boundary documented there, not a precisely measured
    /// threshold (the exact boundary depends on the tokenizer's own BPE
    /// merges at the ChatML template's edges, not just a raw word count).
    private static let minimumSafeWordCount = 6

    /// Qwen's `generate(...)` doesn't fail gracefully on very short text —
    /// it's a Swift fatal range-out-of-bounds precondition failure (an
    /// instant crash, not a catchable `Error`), confirmed by reading
    /// `prepareGenerationInputs` directly in the pinned `mlx-audio-swift`
    /// commit: it slices `textEmbed[4 ..< (textEmbed.dim(1) - 5)]`,
    /// assuming the ChatML-wrapped prompt tokenizes to enough tokens for
    /// that range to be valid. A hardcoded "Hello World" segment
    /// reproduced this on-device — it failed almost instantly (zero
    /// heartbeat lines), a completely different symptom from genuine
    /// slow-but-alive generation. A Python run of the same text through
    /// mlx-audio's own reference implementation handled "Hello World"
    /// fine, confirming this is specific to how the Swift port slices its
    /// own intermediate tensors for short input, not a model/library-level
    /// bug — and independent of which repo is bundled, so this guard
    /// stays regardless of the model-history above.
    ///
    /// Real story segments are always multi-sentence and have never come
    /// close to this floor, so this is very unlikely to ever fire on real
    /// content — but voice-directed input or an unusually terse generated
    /// fragment could in principle hit it, and a crash there takes the
    /// whole app down, not just this one fragment. There's no fix
    /// available from our side short of patching the vendored package, so
    /// this pads the text actually sent to `generate(...)` instead:
    /// repeating the segment's own words (rather than appending unrelated
    /// filler) keeps whatever ends up spoken on-topic, if a little
    /// repetitive, which is a small price for "doesn't crash." This only
    /// changes what's handed to `generate(...)` — the cache key in
    /// `renderFragment(_:)` below stays the real `segment` text, so
    /// caching/playback are unaffected either way.
    private static func paddedGenerationText(for segment: String) -> String {
        let wordCount = segment.split(whereSeparator: { $0.isWhitespace }).count
        guard wordCount > 0, wordCount < minimumSafeWordCount else { return segment }
        print("QwenNarrationEngine: segment has only \(wordCount) word(s) -- padding before calling generate() to avoid the short-input crash (see paddedGenerationText(for:)'s doc comment).")
        var padded = segment
        while padded.split(whereSeparator: { $0.isWhitespace }).count < minimumSafeWordCount {
            padded += " " + segment
        }
        return padded
    }

    /// Renders one fragment's audio fresh (the caller has already checked
    /// `NarrationCache` and found nothing) and writes it to that
    /// fragment's own cache file. Clears MLX's cache right after every
    /// single fragment — see `SopranoNarrationEngine.renderFragment(_:)`
    /// for the full reasoning (the same ~2.9GB-uncleared-cache crash this
    /// fix addresses was measured against Soprano specifically, but the
    /// underlying MLX-allocator behavior this works around isn't
    /// model-specific, so the same per-fragment clear applies here too).
    /// `fileSizeOnDiskKB` is declared ahead of the `defer` so the defer
    /// can read whatever it ends up holding: nil if this throws before
    /// the file is ever written, or the real on-disk size once
    /// `writeAudioFile` below has succeeded.
    private func renderFragment(_ segment: String) async throws -> URL {
        var fileSizeOnDiskKB: Double?
        defer {
            MLX.Memory.clearCache()
            MemoryMetricsLogger.log(event: "narration_request", engine: "qwen", fileSizeKB: fileSizeOnDiskKB)
            UIApplication.shared.isIdleTimerDisabled = false
        }
        let model = try await loadModelIfNeeded()
        let generationText = Self.paddedGenerationText(for: segment)
        // Prevents the screen from auto-locking (which backgrounds the
        // app) for the duration of this one render. Added while ruling
        // out whether an earlier failure was the OS reclaiming the app
        // once the screen locked mid-generation — ruled out by
        // `scenePhase_*` logging in FamilyRoadShowApp.swift (never showed
        // `background` during a failed run), but harmless and still
        // worth keeping: there's no reason to let the screen lock during
        // an active render regardless. Reset in the `defer` above — MUST
        // run even if `generate(...)` throws, or the screen would never
        // be allowed to lock again for the rest of the session.
        UIApplication.shared.isIdleTimerDisabled = true
        // `Qwen3TTSModel.defaultGenerationParameters` sets maxTokens/
        // temperature/topP/repetitionPenalty explicitly but never touches
        // `topK` — confirmed directly from its source — so it silently
        // inherited `GenerateParameters`'s own generic default of 0 (= no
        // top-k restriction, sampling the full vocabulary every step).
        // The real `generate_custom_voice(...)` Python function this was
        // ported from defaults `top_k=50`, and `other/qwen_python_tester.py`
        // — which completes quickly and cleanly on this model — uses that
        // same 50. This is a direct, source-verified fix for a real gap
        // in the port, independent of which repo is bundled.
        var generationParameters = model.defaultGenerationParameters
        generationParameters.topK = 50
        // Logged once per render so the exact values actually used can be
        // compared directly against `other/qwen_python_tester.py`'s own
        // `GENERATION_KWARGS` — confirms or rules out a parameter mismatch
        // as the difference between the Python and on-device runs, rather
        // than assuming `model.defaultGenerationParameters` resolves to
        // the values this comment claims it does.
        if Self.verboseDiagnosticLogging {
            // Comparable across renders within THIS run but not across
            // engines (Soprano has no equivalent parameters dump) --
            // kept behind the switch above rather than deleted, since
            // this is still the fastest way to confirm a parameter
            // regression if generation ever needs re-diagnosing against
            // `other/qwen_python_tester.py`'s own `GENERATION_KWARGS`.
            MemoryMetricsLogger.log(event: "qwen_generationParameters maxTokens=\(String(describing: generationParameters.maxTokens)) temperature=\(generationParameters.temperature) topP=\(generationParameters.topP) topK=\(generationParameters.topK) repetitionPenalty=\(String(describing: generationParameters.repetitionPenalty)) repetitionContextSize=\(generationParameters.repetitionContextSize)", engine: "qwen")
        }
        let generateStartTime = Date()
        MemoryMetricsLogger.log(event: "generation_start", engine: "qwen")
        // Fires every 5 seconds for as long as `generate(...)` below is
        // still running, so the persisted CSV shows real elapsed time
        // whether or not the console itself goes quiet (Qwen3TTSModel
        // only prints twice, at setup — nothing during the actual
        // per-token loop). Heartbeat lines that keep climbing and then a
        // `generation_done` means it was just slow; lines that stop
        // advancing (or never start) points at something stuck or killed.
        // Deliberately NOT a timeout/abort — cancelling `generate(...)`
        // from here wouldn't reliably stop it anyway (Swift task
        // cancellation is cooperative, and there's no reason to assume
        // MLX's own kernels check for it), and a `withThrowingTaskGroup`-
        // based race wouldn't even let this function return early: a task
        // group's scope can't exit until every child task it started has
        // actually finished, cancellation or not.
        let heartbeat: Task<Void, Never>?
        if Self.verboseDiagnosticLogging {
            heartbeat = Task.detached(priority: .utility) {
                var elapsedSeconds = 0
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 5_000_000_000)
                    guard !Task.isCancelled else { return }
                    elapsedSeconds += 5
                    MemoryMetricsLogger.log(event: "qwen_generate_still_running_\(elapsedSeconds)s", engine: "qwen")
                }
            }
        } else {
            heartbeat = nil
        }
        defer { heartbeat?.cancel() }
        // Captured as local, Sendable-safe values BEFORE either
        // `Task.detached` below specifically so neither closure ever
        // touches `self` -- same reasoning as `loadModelIfNeeded()`'s own
        // `repoID` capture below.
        // "Name, instruction" — CustomVoice's documented style-prompting
        // format (see QwenVoice.subtitle and voiceInstruction(forGenre:)
        // above). A bare name (no comma) is also valid -- parseCustomVoicePrompt
        // falls back to (speaker: voice, instruction: nil) -- but without
        // an instruction, tone/emotion was coming out inconsistent run to
        // run (nothing was conditioning it, just temperature=0.9's own
        // randomness), which is what prompted adding this.
        let voice = "\(Self.activeVoice.rawValue), \(Self.voiceInstruction(forGenre: currentGenre))"
        // See the type header's "Generation path" section for why this
        // is "English" now rather than nil.
        let language = "English"
        // Captured as a local for the same reason `voice`/`language`
        // are: `Self.streamingIntervalSeconds` is a static member of this
        // `@MainActor` class, so it's itself MainActor-isolated under
        // Swift 6 and can't be read from inside the detached closure
        // below directly.
        let streamingInterval = Self.streamingIntervalSeconds
        let verboseDiagnosticLogging = Self.verboseDiagnosticLogging
        let samples: [Float]
        if Self.useStreamingGeneration {
            // See `useStreamingGeneration`'s doc comment for why this
            // path is being tried. Runs entirely inside `Task.detached`
            // for the same reason the batch path below does (see its own
            // comment) -- consuming an AsyncThrowingStream is just as
            // much ordinary synchronous-between-suspensions Swift/MLX
            // code as `generate(...)` itself, so without this every
            // `.audio`/`.info` event would still resume on the
            // MainActor's serial executor. Unlike the batch path, nothing
            // here needs `UncheckedSendableBox`: the stream is created
            // AND fully consumed inside this one detached closure, so
            // only the final `[Float]` (already Sendable) ever has to
            // cross back out.
            samples = try await Task.detached(priority: .userInitiated) { () -> [Float] in
                var collected: [Float] = []
                for try await event in model.generateStream(
                    text: generationText,
                    voice: voice,
                    refAudio: nil,
                    refText: nil,
                    language: language,
                    generationParameters: generationParameters,
                    streamingInterval: streamingInterval
                ) {
                    switch event {
                    case .token:
                        break // per-token events -- too high-volume to log individually; the qwen_generate_still_running_*s heartbeat below already reports progress
                    case .progress:
                        break // not documented on mlx-audio-swift's own README -- the compiler's exhaustiveness check is the only reason we know this case exists at all; nothing to log from it yet
                    case .audio(let chunk):
                        collected.append(contentsOf: chunk.asArray(Float.self))
                        // See the comment above this switch's `case
                        // .audio` for why this is here: without a clear
                        // INSIDE the streaming loop, the only
                        // `MLX.Memory.clearCache()` in this file was the
                        // one in `renderFragment(_:)`'s own `defer`,
                        // which never runs until the entire generation
                        // call returns -- fine for a 10-20s debug
                        // sentence, not fine for a real multi-minute
                        // story fragment, where that let MLX's cache
                        // grow for the full duration instead of being
                        // reclaimed between decode steps.
                        MLX.Memory.clearCache()
                    case .info(let info):
                        // New, additive diagnostic -- not a replacement for
                        // any event this file already logs, just extra data
                        // this call hands back for free. peakMemoryUsage is
                        // mlx-audio-swift's own internal measurement, worth
                        // comparing directly against this file's own
                        // MemoryMetricsLogger numbers for the same run.
                        // Gated behind verboseDiagnosticLogging -- see that
                        // switch's doc comment. Reads the LOCAL captured
                        // just above the Task.detached this closure runs
                        // inside of, not `Self.verboseDiagnosticLogging`
                        // directly -- same MainActor-isolation fix as
                        // `streamingInterval`/`voice`/`language` above.
                        if verboseDiagnosticLogging {
                            MemoryMetricsLogger.log(event: "qwen_generateStream_info tokensPerSecond=\(info.tokensPerSecond) generationTokenCount=\(info.generationTokenCount) peakMemoryUsage=\(info.peakMemoryUsage)", engine: "qwen")
                        }
                    }
                }
                return collected
            }.value
        } else {
            // The original one-shot call. Wraps `generate(...)` in
            // `Task.detached` — the other half of the same main-thread-
            // blocking bug class `loadModelIfNeeded()`'s file-copy fix
            // addresses, found by reading `Qwen3TTSModel.generate(...)`'s
            // own source directly: it's declared with NO actor isolation
            // and its per-token sampling loop has no internal off-thread
            // dispatch of its own — just ordinary synchronous Swift/MLX
            // code inside an `async` function. `renderFragment(_:)` is a
            // method on this `@MainActor` class, and the `Task { }` that
            // calls it (in `speak(_:onFinish:)` above) is NOT detached,
            // so without this, every suspension point inside
            // `generate(...)` would resume back on the MainActor's serial
            // executor — i.e. the whole multi-second-to-multi-minute
            // token loop would run on the main thread the entire time.
            // `model` is safe to hand across this boundary:
            // `Qwen3TTSModel` is declared `@unchecked Sendable`,
            // confirmed directly from its own source. `MLXArray` (the
            // call's return type) is NOT itself `Sendable` — confirmed by
            // the Swift 6 compiler — so it comes back out of
            // `Task.detached` wrapped in `UncheckedSendableBox` (defined
            // in `NarrationEngine.swift`), unwrapped again immediately
            // after.
            let audio = try await Task.detached(priority: .userInitiated) { () -> UncheckedSendableBox<MLXArray> in
                let result = try await model.generate(
                    text: generationText,
                    voice: voice,
                    refAudio: nil,
                    refText: nil,
                    language: language,
                    generationParameters: generationParameters
                )
                return UncheckedSendableBox(value: result)
            }.value.value
            samples = audio.asArray(Float.self)
        }
        MemoryMetricsLogger.log(event: "generation_done", engine: "qwen", durationSeconds: Date().timeIntervalSince(generateStartTime))
        let destination = NarrationCache.destinationURL(for: segment, engine: .qwen)
        try Self.writeAudioFile(samples: samples, sampleRate: Double(model.sampleRate), to: destination)
        fileSizeOnDiskKB = Self.fileSizeKB(at: destination)
        return destination
    }

    /// The size, in KB, of the file just written to `NarrationCache` —
    /// nil if the file somehow can't be stat'd (shouldn't happen right
    /// after a successful write, but this is metrics logging, not a
    /// load-bearing path, so it degrades to an empty CSV field via
    /// `MemoryMetricsLogger.format(_:)` rather than throwing).
    private static func fileSizeKB(at url: URL) -> Double? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let bytes = attributes[.size] as? UInt64 else { return nil }
        return Double(bytes) / 1024
    }

    /// `Task { }` here is deliberately NOT plain — see the two inline
    /// comments below. A plain `Task { }` created inside an `@MainActor`
    /// class inherits MainActor isolation, so `ensureModelIsCached`'s
    /// synchronous multi-GB file copy would otherwise run ON THE MAIN
    /// THREAD, long enough to plausibly trip iOS's main-thread watchdog.
    /// `MemoryMetricsLogger.log(event:)` calls bracket every step below
    /// and persist to a file (see that type's own doc comment)
    /// specifically so that if loading ever hangs, the last line in
    /// `Documents/DebugLogs/memory_metrics.csv` says exactly which step it
    /// never returned from.
    private func loadModelIfNeeded() async throws -> SpeechGenerationModel {
        if let model { return model }
        if let loadTask {
            try await loadTask.value
        } else {
            // Captured as a local `let` (a plain `String`, unconditionally
            // safe to hand to a detached task) specifically so the
            // detached closure below never needs to touch `self` — it
            // couldn't assign `self.model` from off the main actor
            // without its own extra hop back anyway, and there's nothing
            // else it needs from `self`.
            let repoID = self.repoID
            let task = Task {
                let copyStartTime = Date()
                MemoryMetricsLogger.log(event: "copy_start", engine: "qwen")
                // The actual off-main-thread fix: `ensureModelIsCached`'s
                // blocking file copy runs on `Task.detached`'s own
                // thread, not on this `Task { }`'s inherited MainActor —
                // same `Task.detached(priority: .userInitiated)` idiom
                // `ShareExportSheet.preparePDF()` already uses for the
                // same reason (keeping real file I/O off the UI thread).
                try await Task.detached(priority: .userInitiated) {
                    try Self.ensureModelIsCached(repoID: repoID)
                }.value
                MemoryMetricsLogger.log(event: "copy_done", engine: "qwen", durationSeconds: Date().timeIntervalSince(copyStartTime))
                let loadStartTime = Date()
                MemoryMetricsLogger.log(event: "load_start", engine: "qwen")
                self.model = try await Qwen3TTSModel.fromPretrained(repoID)
                MemoryMetricsLogger.log(event: "load_done", engine: "qwen", durationSeconds: Date().timeIntervalSince(loadStartTime))
            }
            loadTask = task
            try await task.value
        }
        // `try await ... .value` above rethrows on failure without ever
        // reaching here, so `model` is always set by this point on the
        // success path — this guard is just how that gets said to the
        // type checker.
        guard let model else {
            throw NSError(domain: "QwenNarrationEngine", code: 3, userInfo: [NSLocalizedDescriptionKey: "The Qwen narration model failed to load."])
        }
        return model
    }

    /// Makes sure `Qwen3TTSModel.fromPretrained(_:)` finds this model
    /// already "downloaded" before it ever gets a chance to try reaching
    /// the network for it — identical mechanism to
    /// `SopranoNarrationEngine.ensureModelIsCached(repoID:)`, see that
    /// function's own doc comment for the full explanation of what
    /// `ModelUtils.resolveOrDownloadModel(...)` actually checks and why
    /// this is a reverse-engineered, private convention rather than a
    /// documented public API.
    // `nonisolated` — required since this runs inside `Task.detached`
    // (see `loadModelIfNeeded()` above): a plain `static func` on an
    // `@MainActor` class is ITSELF main-actor-isolated by default, same
    // as an instance member. Safe to mark `nonisolated`: everything this
    // function touches (`FileManager`, `HubCache.default`, `Bundle.main`,
    // `bundledModelFolderName` above, now also `nonisolated`) is either a
    // plain value type or already safe to use from any thread.
    nonisolated private static func ensureModelIsCached(repoID: String) throws {
        let cache = HubCache.default
        let modelSubdir = repoID.replacingOccurrences(of: "/", with: "_")
        let modelDir = cache.cacheDirectory
            .appendingPathComponent("mlx-audio")
            .appendingPathComponent(modelSubdir)

        if let files = try? FileManager.default.contentsOfDirectory(at: modelDir, includingPropertiesForKeys: [.fileSizeKey]),
           files.contains(where: { ($0.pathExtension == "safetensors") && (((try? $0.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0) > 0) }),
           FileManager.default.fileExists(atPath: modelDir.appendingPathComponent("config.json").path) {
            return
        }

        guard let bundledDirectory = Bundle.main.url(forResource: bundledModelFolderName, withExtension: nil) else {
            throw NSError(domain: "QwenNarrationEngine", code: 4, userInfo: [NSLocalizedDescriptionKey: "The bundled narration model (\"\(bundledModelFolderName)\") is missing from the app bundle. Run the setup steps in other/qwen_model_setup.md, then `xcodegen generate`, before selecting Qwen narration."])
        }

        // Clears out anything stale/partial before copying a fresh, known-
        // good set of files in — `copyItem(at:to:)` fails if the
        // destination already exists.
        try? FileManager.default.removeItem(at: modelDir)
        try FileManager.default.createDirectory(at: modelDir.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: bundledDirectory, to: modelDir)
    }

    /// Writes raw generated samples out as a playable file — copied from
    /// `SopranoNarrationEngine.writeAudioFile(samples:sampleRate:to:)`,
    /// adapted to take `[Float]` directly (rather than an `MLXArray`) so
    /// both of `renderFragment(_:)`'s generation paths can share it: the
    /// streaming path accumulates `[Float]` chunks as they arrive, the
    /// batch path does its one `.asArray(Float.self)` call at its own
    /// call site instead. Assumes `samples` is mono; unlike Soprano's
    /// equivalent comment, this hasn't been confirmed against this
    /// model's own card — see this file's header comment's "VERIFY ON
    /// DEVICE" list. If narration comes out garbled/wrong-speed rather
    /// than silent or crashing, a channel-count mismatch here is the
    /// first thing to check.
    private static func writeAudioFile(samples: [Float], sampleRate: Double, to url: URL) throws {
        guard let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: sampleRate, channels: 1, interleaved: false) else {
            throw NSError(domain: "QwenNarrationEngine", code: 1, userInfo: [NSLocalizedDescriptionKey: "Could not create an audio format for the generated samples."])
        }
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)) else {
            throw NSError(domain: "QwenNarrationEngine", code: 2, userInfo: [NSLocalizedDescriptionKey: "Could not allocate a buffer for the generated samples."])
        }
        buffer.frameLength = buffer.frameCapacity
        let channel = buffer.floatChannelData![0]
        for (index, sample) in samples.enumerated() {
            channel[index] = sample
        }

        let audioFile = try AVAudioFile(forWriting: url, settings: format.settings)
        try audioFile.write(from: buffer)
    }

    private func play(fileURL: URL, generation thisGeneration: Int) {
        guard thisGeneration == generation else { return }
        do {
            let player = try AVAudioPlayer(contentsOf: fileURL)
            player.delegate = self
            self.player = player
            isSpeaking = true
            isPaused = false
            player.play()
        } catch {
            print("QwenNarrationEngine: playback failed: \(error)")
            playQueue = []
            playingFragmentIndex = nil
            playingFragmentTotal = nil
            let finished = onSpeechFinished
            onSpeechFinished = nil
            finished?()
        }
    }

    func stopSpeaking() {
        generation += 1 // supersede anything still in flight
        onSpeechFinished = nil
        playQueue = []
        player?.stop()
        player = nil
        isSpeaking = false
        isPaused = false
        isPreparing = false
        preparingFragmentIndex = nil
        preparingFragmentTotal = nil
        playingFragmentIndex = nil
        playingFragmentTotal = nil
    }

    func togglePauseSpeaking() {
        guard let player, isSpeaking else { return }
        if isPaused {
            player.play()
            isPaused = false
        } else {
            player.pause()
            isPaused = true
        }
    }
}

extension QwenNarrationEngine: AVAudioPlayerDelegate {
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            guard self.player === player else { return }
            // More fragments queued up from this same
            // `speak(_:onFinish:)` call — play the next one straight
            // through instead of firing `onFinish` yet. `generation` is
            // unchanged (this is a continuation, not a new call), so
            // `play(fileURL:generation:)`'s own guard still passes.
            if !playQueue.isEmpty {
                let next = playQueue.removeFirst()
                playingFragmentIndex = (playingFragmentIndex ?? 0) + 1
                play(fileURL: next, generation: generation)
                return
            }
            isSpeaking = false
            isPaused = false
            playingFragmentIndex = nil
            playingFragmentTotal = nil
            let finished = onSpeechFinished
            onSpeechFinished = nil
            finished?()
        }
    }
}
