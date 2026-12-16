import Foundation
import AVFoundation
import UIKit
import MLX
import MLXLMCommon
import MLXAudioTTS
import MLXAudioCore
import HuggingFace

/// Runs Soprano on-device via Apple's MLX framework
/// (github.com/Blaizzy/mlx-audio-swift, products `MLXAudioTTS` +
/// `MLXAudioCore`). Two things make this a fundamentally different shape
/// from `AppleNarrationEngine`:
///
/// 1. MLX is Apple-Silicon-GPU-only and does NOT run in the iOS Simulator at
///    all — that's a known MLX limitation (ml-explore/mlx#2605), not a bug
///    in this file. This engine can only be exercised on a real iPhone.
/// 2. Generation is a batch call, not instant: the model has to be loaded
///    once per app session (a real "warmup" — reading its ~123MB of bundled
///    weights off disk and onto the GPU, though never over the network; see
///    `ensureModelIsCached()` below) and even once warm, turning a chunk of
///    text into audio takes a real, perceptible moment rather than starting
///    to talk immediately the way `AVSpeechSynthesizer` does. `isPreparing`
///    reflects that gap so the UI can show something other than silence.
///    `NarrationCache` is what makes a REPLAY of the same text instant
///    instead of paying that cost twice.
///
/// !!! THIS REPLACES A PRIOR, NEVER-ACTUALLY-WORKING `KokoroNarrationEngine`.
/// That file called a `TTS.loadModel(modelRepo:)` facade this package does
/// not actually have — confirmed by reading the package's source directly,
/// at both today's `main` HEAD and the exact commit this project had
/// locked in `Package.resolved` at the time (`bf14ae0c...`, now pinned for
/// real in project.yml — see its own comment on why). Kokoro itself isn't
/// in the package either, on `main` or at that commit. There's no evidence
/// the old engine had ever actually been built successfully; it was
/// probably broken from the start and nobody had a real iPhone build to
/// catch it (MLX doesn't run in the Simulator at all, so a working build
/// was the only way this could have been caught).
///
/// Soprano was chosen as the replacement specifically because it's a real,
/// present-in-that-exact-pinned-commit model whose `SopranoModel` type
/// directly conforms to `SpeechGenerationModel` — confirmed the same way,
/// by reading `Sources/MLXAudioTTS/Models/Soprano/Soprano.swift` at that
/// commit, not by guessing from a README. Everything below is written
/// against that read, but — same caveat as always with this package —
/// !!! VERIFY ON DEVICE, since there is still no way to compile-check any
/// of this without a real iPhone.
///
/// Specifically still unconfirmed end-to-end, in order of how likely each
/// is to need a follow-up fix:
///   - `repoID`/`bundledModelFolderName` below and the files actually
///     placed in `Resources/NarrationModel/Soprano-1.1-80M-8bit/` — see
///     ../../other/soprano_model_setup.md for the exact download step;
///     if the file list Hugging Face serves for this repo ever changes,
///     that doc needs updating to match.
///   - `ensureModelIsCached()`'s cache-path computation — copied by hand
///     from reading `MLXAudioCore/ModelUtils.swift`'s
///     `resolveOrDownloadModel(...)` at the pinned commit (the private
///     convention it checks before ever downloading anything:
///     `HubCache.default.cacheDirectory/mlx-audio/<repoID with "/" as
///     "_">/`) — if a future bump of this pinned commit changes that
///     convention, this needs updating to match, the same way
///     `MLXModelProvider`'s `.directory(...)` approach would need
///     re-checking after a bump of ITS pinned dependency.
///   - `SopranoModel.fromPretrained(_:cache:)`'s exact signature and the
///     `generate(text:voice:refAudio:refText:language:generationParameters:)`
///     conformance — read from source, never compiled.
///   - `GenerateParameters()` — assumed to have a usable no-argument
///     initializer, matching how this struct behaves in the wider MLX Swift
///     ecosystem, but not confirmed against this exact package version.
@MainActor
final class SopranoNarrationEngine: NSObject, NarrationEngine {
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

    /// See the type-level header comment above.
    private let repoID = "mlx-community/Soprano-1.1-80M-8bit"
    /// Must match the folder name under `Resources/NarrationModel/` (a
    /// `type: folder` source in project.yml) and whatever
    /// ../../other/soprano_model_setup.md's download step names its
    /// destination folder.
    nonisolated private static let bundledModelFolderName = "Soprano-1.1-80M-8bit"

    private var model: SpeechGenerationModel?
    /// Coalesces concurrent `speak` calls that arrive before the model has
    /// finished its first load — a second caller awaits this instead of
    /// kicking off a redundant second load. Deliberately `Task<Void, Error>`,
    /// NOT `Task<SpeechGenerationModel, Error>`: `SpeechGenerationModel`
    /// (from MLXAudioTTS) isn't `Sendable`, so a Task whose result type WAS
    /// the model couldn't hand its `.value` back across the actor boundary
    /// into this `@MainActor` class under Swift 6's strict concurrency
    /// checking — that mismatch is what a pile of "does not conform to
    /// Sendable" build errors would look like. Since the task's own closure
    /// (see `loadModelIfNeeded`) is itself MainActor-isolated and assigns
    /// `model` directly from inside itself, there's nothing non-Sendable
    /// that actually needs to cross the boundary — callers just await
    /// completion, then read `model` directly.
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
    /// `speak` call clobbering state for a newer one that's since started —
    /// same reasoning as `AppleNarrationEngine`'s `currentUtterance` check,
    /// just keyed by a counter instead of an object identity, since there's
    /// no single long-lived utterance object here.
    private var generation = 0

    /// Renders every fragment of `segments` individually — checking
    /// `NarrationCache` first, then generating and caching whatever isn't
    /// found there, clearing MLX's cache after every single generation
    /// call (see `renderFragment(_:)`) — and only once ALL of them are
    /// ready does playback begin, running through the resulting files back
    /// to back via `playQueue`/`audioPlayerDidFinishPlaying` below.
    /// `onFinish` fires once after the LAST file finishes playing, not
    /// once per fragment.
    ///
    /// This replaces an earlier version of this method that generated one
    /// chapter's worth of text as a SINGLE call — simpler, but a single
    /// real on-device call was measured at ~2.9GB of uncleared MLX cache,
    /// which is what caused this feature's on-device crashes. Rendering
    /// (and clearing the cache) once per fragment instead is the fix;
    /// rendering every fragment before playing any of them (rather than
    /// interleaving render-then-play per fragment) is what keeps playback
    /// moving from one fragment straight into the next with no
    /// render-induced gap once it starts.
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
                    if let cached = NarrationCache.url(for: segment, engine: .soprano) {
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
                // Deliberately just logged, not surfaced as an alert: this
                // is the least field-tested part of the whole feature (see
                // the type-level note above), so the console is the first
                // place to look if narration goes silent after switching to
                // Soprano.
                print("SopranoNarrationEngine: generation failed: \(error)")
                if thisGeneration == self.generation {
                    let finished = onSpeechFinished
                    onSpeechFinished = nil
                    finished?()
                }
            }
        }
    }

    /// Renders one fragment's audio fresh (the caller has already checked
    /// `NarrationCache` and found nothing) and writes it to that
    /// fragment's own cache file. Clears MLX's cache right after every
    /// single fragment — the same fix already applied to
    /// `MLXStoryTextGenerationService.callLocalModel`'s text-generation
    /// path: without it, MLX's allocator never released GPU/Metal buffers
    /// between calls, and a single whole-chapter narration call (the old
    /// behavior, before fragments were rendered separately) was measured
    /// at ~2.9GB of uncleared cache after just one call. Clearing after
    /// every fragment instead of once per chapter is what keeps that
    /// number flat across a whole chapter now, the same way it already
    /// keeps flat across a whole story's worth of text-generation calls.
    /// Mirrors `MLXStoryTextGenerationService.callLocalModel`'s own
    /// `defer { MemoryMetricsLogger.log(...) }` — clearing first, then
    /// logging, so the logged numbers show the post-cleanup state.
    /// `fileSizeOnDiskKB` is declared ahead of the `defer` (rather than
    /// inside it) specifically so the defer can read whatever it ends up
    /// holding: nil if this throws before the file is ever written, or
    /// the real on-disk size once `writeAudioFile` below has succeeded.
    private func renderFragment(_ segment: String) async throws -> URL {
        var fileSizeOnDiskKB: Double?
        defer {
            MLX.Memory.clearCache()
            MemoryMetricsLogger.log(event: "narration_request", engine: "soprano", fileSizeKB: fileSizeOnDiskKB)
            UIApplication.shared.isIdleTimerDisabled = false
        }
        let model = try await loadModelIfNeeded()
        // Same mitigation/diagnostic as `QwenNarrationEngine.renderFragment(_:)`
        // -- see that file's comment for the full reasoning (testing
        // whether an apparent "crash" is actually the OS reclaiming the
        // app once the screen auto-locks mid-generation). Soprano
        // hasn't shown that symptom, but it costs nothing to apply here
        // too.
        UIApplication.shared.isIdleTimerDisabled = true
        let generateStartTime = Date()
        MemoryMetricsLogger.log(event: "generation_start", engine: "soprano")
        // `SopranoModel`'s own recommended generation settings
        // (maxTokens: 1200, temperature: 0.7, topP: 0.95,
        // repetitionPenalty: 1.5, repetitionContextSize: 30 — read
        // directly from its source), rather than an arbitrary blank
        // `GenerateParameters()` this call used before. `QwenNarrationEngine`
        // uses the same pattern with its own model's defaults.
        let generationParameters = model.defaultGenerationParameters
        // !!! Same fix as `QwenNarrationEngine.renderFragment(_:)` --
        // see that file's comment on this exact `Task.detached` wrap for
        // the full reasoning. Soprano hasn't shown the hang/crash
        // symptom Qwen has, almost certainly just because it's cheap
        // enough that running on the main thread for ~1-2 seconds never
        // got noticed -- but it's the exact same underlying shape
        // (`SopranoModel.generate(...)` has no actor isolation and no
        // internal off-thread dispatch either), so it gets the same
        // fix rather than waiting for it to bite here too. `model` is
        // safe to hand across this boundary: `SopranoModel` is declared
        // `@unchecked Sendable`, confirmed directly from its own source.
        // `MLXArray` (the `generate(...)` call's return type) isn't
        // itself `Sendable` -- confirmed directly by the Swift 6
        // compiler, not assumed -- so it has to come back out of
        // `Task.detached` wrapped in `UncheckedSendableBox` (defined in
        // `NarrationEngine.swift`), unwrapped again immediately after.
        let audio = try await Task.detached(priority: .userInitiated) { () -> UncheckedSendableBox<MLXArray> in
            let result = try await model.generate(
                text: segment,
                // Soprano is single-voice — its own `generate`
                // implementation documents `voice` as unused, so nil
                // here isn't "no voice picked yet," it's "this model has
                // exactly one voice and no selection to make."
                voice: nil,
                refAudio: nil,
                refText: nil,
                language: nil,
                generationParameters: generationParameters
            )
            return UncheckedSendableBox(value: result)
        }.value.value
        MemoryMetricsLogger.log(event: "generation_done", engine: "soprano", durationSeconds: Date().timeIntervalSince(generateStartTime))
        let destination = NarrationCache.destinationURL(for: segment, engine: .soprano)
        try Self.writeAudioFile(samples: audio, sampleRate: Double(model.sampleRate), to: destination)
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

    /// Same off-main-thread fix as `QwenNarrationEngine.loadModelIfNeeded()`
    /// — see that file's matching comment for the full reasoning (found
    /// by inspection after a real on-device hang on Qwen's much larger
    /// bundle). Soprano's ~123MB copy is small enough that this was
    /// probably never actually a problem in practice, but there's no
    /// reason for the two engines to diverge on a fix this cheap, and it
    /// keeps both engines debuggable the same way via the same
    /// `MemoryMetricsLogger` stage events (`copy_start`/`_done`,
    /// `load_start`/`_done`, `generation_start`/`_done` -- shared,
    /// engine-agnostic names; see that type's own doc comment).
    private func loadModelIfNeeded() async throws -> SpeechGenerationModel {
        if let model { return model }
        if let loadTask {
            try await loadTask.value
        } else {
            let repoID = self.repoID
            let task = Task {
                let copyStartTime = Date()
                MemoryMetricsLogger.log(event: "copy_start", engine: "soprano")
                try await Task.detached(priority: .userInitiated) {
                    try Self.ensureModelIsCached(repoID: repoID)
                }.value
                MemoryMetricsLogger.log(event: "copy_done", engine: "soprano", durationSeconds: Date().timeIntervalSince(copyStartTime))
                let loadStartTime = Date()
                MemoryMetricsLogger.log(event: "load_start", engine: "soprano")
                self.model = try await SopranoModel.fromPretrained(repoID)
                MemoryMetricsLogger.log(event: "load_done", engine: "soprano", durationSeconds: Date().timeIntervalSince(loadStartTime))
            }
            loadTask = task
            try await task.value
        }
        // `try await ... .value` above rethrows on failure without ever
        // reaching here, so `model` is always set by this point on the
        // success path — this guard is just how that gets said to the
        // type checker (there's no non-throwing way to promise a `Task`'s
        // closure ran to completion and assigned something).
        guard let model else {
            throw NSError(domain: "SopranoNarrationEngine", code: 3, userInfo: [NSLocalizedDescriptionKey: "The Soprano model failed to load."])
        }
        return model
    }

    /// Makes sure `SopranoModel.fromPretrained(_:)` finds this model
    /// already "downloaded" before it ever gets a chance to try reaching
    /// the network for it — the actual mechanism that makes on-device
    /// narration genuinely offline, the same goal
    /// `MLXModelProvider.makeConfiguration()` serves for the text
    /// generator, just accomplished differently because this package
    /// doesn't expose a clean "load from this local directory" parameter
    /// the way `MLXLMCommon.ModelConfiguration` does.
    ///
    /// What it actually does: `fromPretrained` delegates to
    /// `MLXAudioCore.ModelUtils.resolveOrDownloadModel(...)`, which — before
    /// downloading anything — checks whether
    /// `HubCache.default.cacheDirectory/mlx-audio/<repoID with "/" replaced
    /// by "_">/` already contains a valid (non-zero-size) `*.safetensors`
    /// file and a parseable `config.json`, and if so just uses that
    /// directory as-is. This copies this app's BUNDLED copy of the model
    /// into exactly that spot — every time this is called, not just once —
    /// so it's already there (and always freshly there, even if iOS has
    /// evicted `Library/Caches` since the last launch, which it's allowed
    /// to do at any time) before `fromPretrained` ever runs its own check.
    /// `fromPretrained`'s own network-downloading path never actually runs.
    ///
    /// `throws` (with a message pointing at the setup doc) rather than
    /// `fatalError`ing outright — unlike `MLXModelProvider`'s equivalent —
    /// only because this runs inside `speak`'s existing do/catch, which
    /// already turns any failure here into a logged error and a graceful
    /// "give up on this utterance" rather than a crash; a silent fallback
    /// to a network download is still never possible either way, since
    /// nothing here calls one.
    // `nonisolated` — same fix as `QwenNarrationEngine.ensureModelIsCached(repoID:)`,
    // required for the same reason now that this runs inside
    // `Task.detached`. See that file's matching comment.
    nonisolated private static func ensureModelIsCached(repoID: String) throws {
        let cache = HubCache.default
        let modelSubdir = repoID.replacingOccurrences(of: "/", with: "_")
        let modelDir = cache.cacheDirectory
            .appendingPathComponent("mlx-audio")
            .appendingPathComponent(modelSubdir)

        // Same validity check `ModelUtils.resolveOrDownloadModel` itself
        // performs before deciding whether it needs to download anything —
        // if this already looks populated and valid, there's nothing to do.
        if let files = try? FileManager.default.contentsOfDirectory(at: modelDir, includingPropertiesForKeys: [.fileSizeKey]),
           files.contains(where: { ($0.pathExtension == "safetensors") && (((try? $0.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0) > 0) }),
           FileManager.default.fileExists(atPath: modelDir.appendingPathComponent("config.json").path) {
            return
        }

        guard let bundledDirectory = Bundle.main.url(forResource: bundledModelFolderName, withExtension: nil) else {
            throw NSError(domain: "SopranoNarrationEngine", code: 4, userInfo: [NSLocalizedDescriptionKey: "The bundled narration model (\"\(bundledModelFolderName)\") is missing from the app bundle. Run the setup steps in other/soprano_model_setup.md, then `xcodegen generate`, before selecting Soprano narration."])
        }

        // Clears out anything stale/partial before copying a fresh, known-
        // good set of files in — `copyItem(at:to:)` fails if the
        // destination already exists.
        try? FileManager.default.removeItem(at: modelDir)
        try FileManager.default.createDirectory(at: modelDir.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: bundledDirectory, to: modelDir)
    }

    /// Writes raw generated samples out as a playable file. Written by hand
    /// against plain AVFoundation + MLX (both stable, well-established
    /// APIs) rather than relying on a package-provided "save this to disk"
    /// helper. Assumes `samples` is mono — true for Soprano's single-
    /// speaker output, per its own model card.
    private static func writeAudioFile(samples: MLXArray, sampleRate: Double, to url: URL) throws {
        let floats = samples.asArray(Float.self)
        guard let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: sampleRate, channels: 1, interleaved: false) else {
            throw NSError(domain: "SopranoNarrationEngine", code: 1, userInfo: [NSLocalizedDescriptionKey: "Could not create an audio format for the generated samples."])
        }
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(floats.count)) else {
            throw NSError(domain: "SopranoNarrationEngine", code: 2, userInfo: [NSLocalizedDescriptionKey: "Could not allocate a buffer for the generated samples."])
        }
        buffer.frameLength = buffer.frameCapacity
        let channel = buffer.floatChannelData![0]
        for (index, sample) in floats.enumerated() {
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
            print("SopranoNarrationEngine: playback failed: \(error)")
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

extension SopranoNarrationEngine: AVAudioPlayerDelegate {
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
