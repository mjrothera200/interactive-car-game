import Foundation
import AVFoundation
import UIKit
import MLX
import CoreML

/// Runs Kokoro-82M's decoder/generator stack on Apple's Neural Engine via
/// Core ML, through the bundled `KokoroPipeline` sources (Audio/Narration/KokoroPipeline,
/// copied from mattmireles/kokoro-coreml, evaluated and validated first on Matt's Mac
/// via that repo's own `scripts/setup_bakeoff.sh` + `bakeoff_listen.py` --
/// the exported .wav files sounded "amazing and perfect" on first listen).
/// History: this replaced an earlier from-scratch MLX Swift port of
/// Kokoro (`KokoroNarrationEngine`, removed Oct 2026) whose generator
/// never produced clean audio on a real iPhone. The Core ML path was
/// validated first on Matt's Mac (the bakeoff above), then on device, and
/// is now the only Kokoro path in the app.
///
/// What this file reuses from the app's own code vs. brings in new:
///   - `KokoroG2P`/`KokoroPhonemeTable` (text -> phoneme tokens): REUSED
///     as-is, unmodified. The `KokoroCoreML` package has its own `KokoroG2P`
///     product too (a Swift port of a DIFFERENT G2P, backed by a prebuilt
///     NeMo text-normalization engine), but this app already has a working,
///     tested G2P pipeline producing the real hexgrad/Kokoro-82M vocab
///     token ids -- reusing it avoids a second G2P implementation and the
///     extra `NemoTextProcessing` binary dependency entirely.
///   - `voices.safetensors` (already bundled in `Resources/NarrationModel/
///     Kokoro-82M/`): REUSED as-is for the per-voice
///     256-float style vectors -- `MLX.loadArrays(url:)` is used here only
///     to parse that file and slice out one row as a plain `[Float]`; MLX
///     does no actual computation in this engine (no GPU graph, no
///     `MLXArray` math), it's just a convenient existing safetensors reader
///     already linked into this target.
///   - Everything else is new: the `KokoroCoreML` Swift package itself
///     (`KokoroPipeline`, the Core ML orchestration across duration / F0+
///     noise / decoder-pre / generator) and its four bundled multifunction
///     Core ML packages in `Resources/NarrationModel/KokoroCoreML/` (see
///     that folder's own project.yml comment) -- ~180MB, all prepackaged,
///     nothing downloaded at runtime, requiring the iOS 18 Core ML
///     multifunction runtime (see project.yml's deploymentTarget comment).
///
/// !!! VERIFY ON DEVICE -- none of this file has been compiled or run on a
/// real iPhone yet:
///   - The BOS/EOS boundary-token convention below (`[0] + ids + [0]`,
///     padded with trailing `0`s, matching `kokoro/pipeline.py`'s own "We
///     expect at least 3: <bos>, token, <eos>" comment in the real Python
///     package) -- confirmed from reading that source directly, but never
///     exercised end-to-end through this exact Swift path before.
///   - The voice-style row index (`unpaddedTokenCount - 1`, clamped) --
///     same StyleTTS2-lineage convention, computed from the padded-with-
///     boundary-tokens count.
///   - Everything Core ML/Neural-Engine specific: first-launch compile time
///     for four multifunction/flexible packages, `compiledModelCache`
///     actually persisting that compile across app launches, and whether
///     the Simulator can run any of this at all (the Mac bakeoff ran as a
///     native arm64 CLI binary, not Simulator -- Core ML's Neural Engine
///     compute unit may behave differently or be unavailable there).
@MainActor
final class KokoroCoreMLNarrationEngine: NSObject, NarrationEngine {
    private(set) var isSpeaking = false { didSet { onStateChange?() } }
    private(set) var isPaused = false { didSet { onStateChange?() } }
    private(set) var isPreparing = false { didSet { onStateChange?() } }
    private(set) var preparingFragmentIndex: Int? { didSet { onStateChange?() } }
    private(set) var preparingFragmentTotal: Int? { didSet { onStateChange?() } }
    private(set) var playingFragmentIndex: Int? { didSet { onStateChange?() } }
    private(set) var playingFragmentTotal: Int? { didSet { onStateChange?() } }
    /// Projected wall-clock time the whole chapter finishes rendering,
    /// re-estimated before every fragment (see `KokoroCoreMLTimeEstimator`).
    /// Nil unless there's a long enough render ahead to be worth showing
    /// a countdown for. The UI turns this into "time left".
    private(set) var preparingEstimatedFinish: Date? { didSet { onStateChange?() } }
    var onStateChange: (() -> Void)?

    /// Length (seconds) of each file the current `speak` call is playing,
    /// in order -- lets `playbackProgress` report a real elapsed/total for
    /// the lock-screen progress bar.
    private var segmentDurations: [TimeInterval] = []

    var playbackProgress: NarrationPlaybackProgress? {
        guard let index = playingFragmentIndex, index >= 1, index <= segmentDurations.count else { return nil }
        let finished = segmentDurations[..<(index - 1)].reduce(0, +)
        let total = segmentDurations.reduce(0, +)
        guard total > 0 else { return nil }
        let elapsed = min(finished + (player?.currentTime ?? 0), total)
        return NarrationPlaybackProgress(elapsed: elapsed, duration: total)
    }

    private static func audioDuration(of url: URL) -> TimeInterval {
        guard let file = try? AVAudioFile(forReading: url), file.processingFormat.sampleRate > 0 else { return 0 }
        return Double(file.length) / file.processingFormat.sampleRate
    }

    /// Renders estimated to take less than this don't get a countdown --
    /// e.g. the short "What happens next?" prompts, where an overlay would
    /// just flash.
    private static let minimumSecondsForCountdown = 4.0
    private var timeEstimator = KokoroCoreMLTimeEstimator()

    // MARK: Logging

    /// Detailed, per-step diagnostics (phonemizing, chunk sizes and timings,
    /// pipeline load, pre-warm / pre-render, countdown estimator). Printed
    /// only when `AppConfig.logKokoroCoreMLDebug` is on. Warnings and
    /// errors (failed renders, an overflow split-and-retry, playback
    /// failures) always print; the basic event/memory CSV is its own
    /// switch (`AppConfig.logMemoryMetrics`).
    private static func debugLog(_ message: @autoclosure () -> String) {
        guard AppConfig.logKokoroCoreMLDebug else { return }
        print("[FamilyRoadShow/KokoroCoreML] \(message())")
    }

    // MARK: Render lock and background work
    //
    // `KokoroPipeline.synthesize` is not something to run twice at once, and
    // the engine now has up to three callers: the live chapter/prompt
    // (`speak`), the cold-start warm-up (`prewarm`) and the prompt
    // pre-render (`prerender`). They take turns through this lock, one
    // CHUNK at a time (~1-3 s), with live narration always jumping ahead of
    // background work -- so a chapter never waits for more than the chunk
    // already in flight.
    private struct RenderWaiter {
        let highPriority: Bool
        let continuation: CheckedContinuation<Void, Never>
    }
    private var renderBusy = false
    /// Live `speak` calls currently rendering (from the call until its last
    /// fragment is done or it is cancelled). While one is active, background
    /// work (pre-warm, pre-render) waits entirely, so a chapter is never
    /// slowed by it -- not even between two of its own chunks or fragments.
    private var liveRenderSessions = 0
    private var renderWaiters: [RenderWaiter] = []
    /// Bumped by `cancelBackgroundRendering()` / a new `prerender(_:)`;
    /// background loops compare the value they started with and stop when
    /// it changed.
    private var prewarmGeneration = 0
    private var prerenderGeneration = 0
    private var isPrewarming = false
    private var didPrewarm = false
    /// Narration speed investigation (`AppConfig.logAudioTimings`): the generator input lengths used so far this launch (each
    /// new one may cost a GPU compile), the stage totals since the last narration request, and whether the one-time
    /// compute-plan report has been started.
    private var seenGeneratorLengths = Set<Int>()
    private var timingTotals = AudioTimingTotals()
    private var didStartComputePlanReport = false
    /// Cache keys the live `speak` path is rendering right now, so a
    /// background render of the very same text steps aside instead of
    /// doing the work twice.
    private var foregroundKeys: Set<String> = []

    /// American English voices actually present in the bundled
    /// `voices.safetensors` (confirmed by reading its header directly --
    /// all 20 of hexgrad/Kokoro-82M's published American voices are
    /// there; the 8 British `bf_*`/`bm_*` voices are also bundled but
    /// intentionally left out of this picker per Matt's ask). Raw value
    /// is the exact safetensors key. hexgrad publishes quality grades for
    /// these (https://huggingface.co/hexgrad/Kokoro-82M/blob/main/
    /// VOICES.md#american-english: `af_heart` is the only Grade-A voice,
    /// `af_bella` A-, `af_nicole` B-, most others C/D, `am_adam` F+) --
    /// deliberately NOT shown in the UI, only the gender label is.
    /// `.afHeart` is the default.
    enum Voice: String, CaseIterable, Identifiable {
        case afHeart = "af_heart"
        case afAlloy = "af_alloy"
        case afAoede = "af_aoede"
        case afBella = "af_bella"
        case afJessica = "af_jessica"
        case afKore = "af_kore"
        case afNicole = "af_nicole"
        case afNova = "af_nova"
        case afRiver = "af_river"
        case afSarah = "af_sarah"
        case afSky = "af_sky"
        case amAdam = "am_adam"
        case amEcho = "am_echo"
        case amEric = "am_eric"
        case amFenrir = "am_fenrir"
        case amLiam = "am_liam"
        case amMichael = "am_michael"
        case amOnyx = "am_onyx"
        case amPuck = "am_puck"
        case amSanta = "am_santa"

        var id: String { rawValue }

        /// The name past the `af_`/`am_` prefix, capitalized -- e.g.
        /// `af_heart` -> "Heart".
        var displayName: String {
            let name = rawValue.split(separator: "_", maxSplits: 1).last.map(String.init) ?? rawValue
            return name.prefix(1).uppercased() + name.dropFirst()
        }

        private var isFemale: Bool { rawValue.hasPrefix("af_") }

        var subtitle: String {
            isFemale ? "American Female" : "American Male"
        }
    }

    /// Fixed Kokoro-82M output rate.
    private static let sampleRate: Double = 24_000

    /// Building `KokoroPipeline` discovers and (for the multifunction
    /// packages) compiles every bundled Core ML package up front -- real,
    /// possibly multi-second work on first launch (see this package's own
    /// `KokoroPipeline.init` doc comment) -- so it's cached after the
    /// first successful load.
    private var cachedPipeline: KokoroPipeline?
    /// Loaded once from the bundled `voices.safetensors` (see this
    /// file's header). Kept separate from
    /// `cachedPipeline` since it's a different bundle resource with its
    /// own independent failure mode.
    private var cachedVoicePacks: [String: MLXArray]?
    private var cachedDefaultVoiceName: String?

    private var player: AVAudioPlayer?
    private var playQueue: [URL] = []
    private var onSpeechFinished: (() -> Void)?
    /// Same cancellation-guard pattern every other on-device engine here
    /// uses.
    private var generation = 0

    /// While true, a finished render is kept ready instead of being played (see `NarrationEngine.supportsPlaybackHold`).
    /// Deliberately NOT reset by `stopSpeaking()` / `speak(...)`: the owner sets and lifts it.
    private var playbackHold = false
    var supportsPlaybackHold: Bool { true }
    func setPlaybackHold(_ hold: Bool) { playbackHold = hold }

    /// Same shape as every other engine's `speak(_:onFinish:)` -- see
    /// `NarrationEngine.swift`.
    func speak(_ segments: [String], onFinish: @escaping () -> Void) {
        let trimmedSegments = segments
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !trimmedSegments.isEmpty else { onFinish(); return }

        stopSpeaking()
        generation += 1
        let thisGeneration = generation
        onSpeechFinished = onFinish

        // Read once so a whole chapter is rendered with one consistent
        // voice and speed, and so the cache key matches what is rendered.
        let voice = KokoroCoreMLVoicePreference.selected
        let speed = KokoroCoreMLSpeedPreference.selected
        let chunkBudget = Self.wordChunkTokenBudget(speed: speed)

        // Word counts of the not-yet-cached fragments from `start` on, in
        // order -- what still has to be rendered.
        func pendingWordCounts(from start: Int) -> [Int] {
            trimmedSegments[start...]
                .filter { Self.cachedURL($0, voice: voice, speed: speed) == nil }
                .map { Self.wordCount($0) }
        }
        let initialEstimate = timeEstimator
            .predict(wordCounts: pendingWordCounts(from: 0), speed: speed, chunkTokenBudget: chunkBudget)
            .reduce(0, +)
        let showCountdown = initialEstimate >= Self.minimumSecondsForCountdown

        let speakRequestedAt = Date()
        AudioTimingDiagnostics.logEnvironment("narration request")
        timingTotals = AudioTimingTotals()
        audioTimingLog("narration requested: \(trimmedSegments.count) fragment(s), \(trimmedSegments.reduce(0) { $0 + Self.wordCount($1) }) word(s), \(pendingWordCounts(from: 0).count) still to render, estimated \(String(format: "%.0f", initialEstimate)) s")
        beginLiveRendering()
        Task {
            defer { endLiveRendering() }
            do {
                var fileURLs: [URL] = []
                for (index, segment) in trimmedSegments.enumerated() {
                    guard thisGeneration == self.generation else { return }
                    if let cached = Self.cachedURL(segment, voice: voice, speed: speed) {
                        fileURLs.append(cached)
                        continue
                    }

                    // Prediction for THIS fragment plus everything after it,
                    // using what the estimator has learned so far.
                    let predictions = timeEstimator.predict(wordCounts: pendingWordCounts(from: index), speed: speed, chunkTokenBudget: chunkBudget)
                    let predictedForThis = predictions.first ?? 0
                    if showCountdown {
                        preparingEstimatedFinish = Date().addingTimeInterval(predictions.reduce(0, +))
                    }

                    preparingFragmentIndex = index + 1
                    preparingFragmentTotal = trimmedSegments.count
                    isPreparing = true

                    let rendered = try await renderFragment(
                        segment, voice: voice, speed: speed,
                        highPriority: true,
                        isCancelled: { thisGeneration != self.generation }
                    )
                    fileURLs.append(rendered.url)

                    if rendered.didRender {
                        timeEstimator.record(actualSeconds: rendered.seconds, predictedSeconds: predictedForThis, bucketsUsed: rendered.buckets)
                        Self.debugLog("fragment \(index + 1)/\(trimmedSegments.count): predicted \(String(format: "%.1f", predictedForThis))s, actual \(String(format: "%.1f", rendered.seconds))s (estimator scale now \(String(format: "%.2f", timeEstimator.scale)))")
                    } else {
                        Self.debugLog("fragment \(index + 1)/\(trimmedSegments.count): already rendered in the background")
                    }
                }
                guard thisGeneration == self.generation else { return }
                isPreparing = false
                preparingEstimatedFinish = nil
                preparingFragmentIndex = nil
                preparingFragmentTotal = nil
                // Intro music is still playing: the narration is ready, so wait for the music to end, then start it.
                while playbackHold {
                    try await Task.sleep(nanoseconds: 100_000_000)
                    guard thisGeneration == self.generation else { return }
                }
                guard let first = fileURLs.first else {
                    let finished = onSpeechFinished
                    onSpeechFinished = nil
                    finished?()
                    return
                }
                playQueue = Array(fileURLs.dropFirst())
                segmentDurations = fileURLs.map { Self.audioDuration(of: $0) }
                playingFragmentIndex = 1
                playingFragmentTotal = fileURLs.count
                audioTimingLog("narration summary: \(timingTotals.summary)")
                if !didStartComputePlanReport {
                    didStartComputePlanReport = true
                    Task.detached(priority: .background) { await ComputePlanReport.run() }
                }
                audioTimingLog("narration ready: playback starts \(String(format: "%.1f", Date().timeIntervalSince(speakRequestedAt))) s after the request (\(fileURLs.count) fragment(s), \(String(format: "%.0f", segmentDurations.reduce(0, +))) s of audio)")
                play(fileURL: first, generation: thisGeneration)
            } catch {
                // Superseded by a newer speak()/stop (including a render
                // abandoned while waiting its turn): that call owns the
                // state now, so leave it alone.
                guard thisGeneration == self.generation else { return }
                isPreparing = false
                preparingEstimatedFinish = nil
                preparingFragmentIndex = nil
                preparingFragmentTotal = nil
                print("KokoroCoreMLNarrationEngine: generation failed: \(error)")
                let finished = onSpeechFinished
                onSpeechFinished = nil
                finished?()
            }
        }
    }

    /// Two constraints, the second of which the first used to ignore:
    ///  1. Token count: `[0] + ids + [0]` must fit a duration bucket
    ///     (and stay under `PipelineConstants.maxCallerChunkTokens`).
    ///  2. Audio length: the flexible generator accepts at most 2400
    ///     frames = 30.0 s of audio per call. Token count doesn't bound
    ///     that -- a slower voice (e.g. `am_michael`: ~2.6 frames/token,
    ///     so 448 tokens ~ 29.2 s) can land right at the ceiling, and a
    ///     bit more pause-heavy text tips it over
    ///     ("generator: 2404 frames exceed the flexible program's 2400").
    /// 382 + 2 boundary tokens = 384 = a duration bucket exactly (so the
    /// duration model also runs its smaller 384 variant), and ~17% shorter
    /// than before => ~24 s typical. `synthesizeChunk` still splits and
    /// retries if a chunk overflows anyway, so this is the common-case
    /// fast path, not the only safeguard.
    ///
    /// Slower speeds stretch the audio (duration ~ 1/speed), so the budget
    /// shrinks in proportion below 1.0 to keep chunks under the 30 s
    /// limit; faster speeds shorten audio, so they keep the full budget.
    /// `synthesizeChunk`'s split-and-retry still catches anything left.
    private static func wordChunkTokenBudget(speed: Float) -> Int {
        let base = min(382, max(PipelineConstants.maxCallerChunkTokens - 2, 1))
        let scaled = Int(Double(base) * Double(min(max(speed, 0.1), 1.0)))
        return max(scaled, 40)
    }

    /// Cache key for a fragment: the text PLUS the voice and speed it was
    /// rendered with. `NarrationCache` only keys on text + engine, so
    /// without this, picking a different voice or speed would silently
    /// replay audio cached under the old one for any text already
    /// narrated.
    ///
    /// `textProcessingVersion` is part of the key too: bump it whenever the
    /// text front end changes how a given string is spoken (number
    /// handling, punctuation, pauses), so audio rendered by the old
    /// front end isn't replayed from cache. v2 = numbers spelled out,
    /// punctuation tokens, paragraph/sentence pauses.
    /// v3 = quoted speech rendered as separate chunks with its own voice/speed and pauses either side.
    /// v46 = detour: "tour" keeps a secondary stress (UH2), it was "dee-ter" with UH0.
    /// v45 = detour(s/ed/ing) read "DEE-tour" (pronunciation override).
    /// v44 = a semicolon in the middle of a sentence ends its chunk and is followed by 0.30 s of silence (`Pause.semicolon`), as a dash is.
    /// v43 = meringue(s) read "muh-RANG" (pronunciation override).
    /// v42 = a dialogue tag after a quote that ends in ? or ! is spoken in the dialogue voice at the dialogue speed, unshaped (with `DialogueFlow.joinTags`); "Matt said" after `?",` or `?"` with a name is recognised as a tag (stray comma dropped).
    /// v41 = a quote that ends in a comma is rendered together with its dialogue tag (and the quote that continues after it) in one pass in the dialogue voice (`DialogueFlow`), instead of three separate pieces; a tag that ends a sentence is followed by 0.30 s, not 0.40 s.
    /// v40 = beeswax, bootlace(s) have their own sounds (pronunciation overrides; found by the Pronunciation Scan).
    /// v39 = crinkle, crinkles, crinkled, crinkling, crinkly are said "crink-uhl", not "crink-led" (pronunciation overrides; found by the Pronunciation Scan).
    /// v38 = decades are spoken as words (1880s -> "eighteen eighties", '80s, 40s); before, only the "s" was heard (`KokoroTextNormalizer`).
    /// v37 = genre(s) and subgenre(s) are said with a "j" sound, not a hard G (pronunciation overrides; design/kokoro-genre-j-sound-v1.md).
    /// v36 = a clause-final "it" and "you" lose their stress like a clause-final "to" (`strandedWeakForms`).
    /// v35 = "so" before a word is unstressed ("so many", `anywhereWeakForms`).
    /// v34 = a quoted word inside a sentence ("the word “finished” remained") is narration, not dialogue (`isQuotedMention`).
    /// v33 = no clause-break comma after an -ing word ("remained standing while ...").
    /// v32 = no tapped "t" before a final "-n" (Martin, button, cotton, kitten: `KokoroPhonemeTable.isFlap`).
    /// v31 = a quiet comma before "while", "whereas", "although" and "though" after a long run of words (`insertClauseBreaks`).
    /// v30 = a dash in the middle of a sentence ends its chunk with a short pause (`Pause.dash`).
    /// v5 = a dialogue tag ("he said") after a quote is rendered as its own quieter, faster, lower chunk.
    /// v7 = a "?" is preceded by Kokoro's rising-intonation symbol (did nothing audible; default now off).
    /// v8 = a question ends its own chunk and the end of it is pitched up by `liftQuestionEnd`.
    /// v23 = a chunk that ends in an ellipsis ("...you should...") trails off: slower, lower and fading, then a longer pause (`TrailOff`, `trailOffEnd`).
    /// v9 = "read", "lead" and "live" take their other sound after "to", "will", "didn't", ... (`chooseHeteronyms`).
    /// v19 = the prefix "un-" (unsteady, uneasy, unsure ...) is "ʌn" with a light stress, not a vague schwa (`restressUnPrefix`).
    /// v18 = "an", "if" and "its" are unstressed too (`softenSubjectPronouns`).
    /// v17 = subject pronouns they / he / she / we (and a sentence-opening "It") are unstressed (`softenSubjectPronouns`).
    /// v16 = a short punchy fragment of narration ("The orchard.") is its own, slower, louder chunk (`markPunchFragments`, `Punch`).
    /// v15 = American flap: "t" between a vowel and an unstressed vowel is "ɾ" (water, city, better).
    /// v14 = an action beat that continues a dialogue tag and ends at the speaker's next opening quote is delivered as part of the tag.
    /// v13 = dove, bow(s), bass, polish choose their sound by context (`chooseContextSounds`).
    /// v12 = wind, close, use(s), tear(s), wound, excuse, perfect, separate choose their sound by context (`chooseContextSounds`).
    /// v11 = "lives" (L AY1 V Z noun / L IH1 V Z verb) added to the noun/verb pairs.
    /// v10 = noun/verb pairs such as record(s), object(s), project(s) take the noun or verb sound by context (`chooseNounVerbSounds`).
    private static let textProcessingVersion = 46

    private static func containsQuote(_ text: String) -> Bool {
        text.contains("\"") || text.contains("\u{201C}") || text.contains("\u{201D}")
    }

    /// The part of the cache key that depends on the dialogue settings. Empty for text with no quote mark, so the
    /// standard prompts and quote-free fragments are not re-rendered when only a dialogue setting changes.
    private static func dialogueKeyPart(_ segment: String, voice: Voice) -> String {
        guard containsQuote(segment) else { return "" }
        let dialogueVoice = KokoroDialoguePreference.voice(for: voice)
        return " dialogue=\(dialogueVoice.rawValue)@\(String(format: "%.2f", KokoroDialoguePreference.speedFactor))\(DialogueFlow.joinTags ? " join=1" : "")"
    }

    /// Empty for text with no "?", for the same reason as `dialogueKeyPart`.
    private static func questionKeyPart(_ segment: String) -> String {
        segment.contains("?") ? " q=\(KokoroPhonemeTable.questionMarker)/\(QuestionRise.semitones)/\(QuestionRise.seconds)/\(QuestionRise.exponent)/\(QuestionRise.dip)" : ""
    }

    private static func cacheKey(_ segment: String, voice: Voice, speed: Float) -> String {
        "\(segment)\n[kokoroCoreML v\(textProcessingVersion) voice=\(voice.rawValue) speed=\(String(format: "%.2f", speed))\(dialogueKeyPart(segment, voice: voice))\(questionKeyPart(segment))]"
    }

    /// The short lowercase voice name used in the standard-prompt folder and file names ("af_heart" -> "heart").
    private static func standardVoiceName(_ voice: Voice) -> String {
        voice.rawValue.split(separator: "_", maxSplits: 1).last.map(String.init)?.lowercased() ?? voice.rawValue
    }

    /// Where an already-rendered clip of `segment` is: a standard prompt ("What happens next? ...") is kept in
    /// the shared `standardvoice/<voice>/` folder (see `StandardVoiceLibrary`); anything else, in the per-engine
    /// narration cache.
    private static func cachedURL(_ segment: String, voice: Voice, speed: Float) -> URL? {
        let key = cacheKey(segment, voice: voice, speed: speed)
        if let clip = StandardVoiceLibrary.clip(forSegment: segment, voice: standardVoiceName(voice)) {
            return StandardVoiceLibrary.existingURL(for: clip, key: key)
        }
        return NarrationCache.url(for: key, engine: .kokoroCoreML)
    }

    func standardClipURL(for text: String) -> URL? {
        guard StandardVoicePrompt.matching(text) != nil else { return nil }
        return Self.cachedURL(text, voice: KokoroCoreMLVoicePreference.selected, speed: KokoroCoreMLSpeedPreference.selected)
    }

    /// Where a clip of `segment` that has just been rendered is written (the counterpart of `cachedURL`).
    private static func destinationURL(_ segment: String, voice: Voice, speed: Float) -> URL {
        let key = cacheKey(segment, voice: voice, speed: speed)
        if let clip = StandardVoiceLibrary.clip(forSegment: segment, voice: standardVoiceName(voice)) {
            return StandardVoiceLibrary.destinationURL(for: clip, key: key)
        }
        return NarrationCache.destinationURL(for: key, engine: .kokoroCoreML)
    }

    private static func wordCount(_ text: String) -> Int {
        text.split(whereSeparator: { $0.isWhitespace }).count
    }

    /// Seconds of silence added after a piece of audio, by what ended it.
    /// Kokoro pads its own output a little after a final mark, so these
    /// are on top of that. Tunable by ear.
    private enum Pause {
        /// After a blank line in the text -- including between a chapter
        /// announcement ("Chapter one. The Departure.") and the story.
        static let paragraph = 0.60
        /// A chunk that ended at . ! ? or an ellipsis.
        static let sentence = 0.30
        /// A chunk that ended at , ; : or a dash.
        static let clause = 0.15
        /// A chunk that had to end mid-sentence (no punctuation to split at).
        static let midSentence = 0.05
        /// The end of every fragment, so back-to-back fragments don't
        /// run together.
        static let fragmentEnd = 0.40
        /// Before a quote opens (narration -> dialogue) and after it closes (dialogue -> narration). Whichever is
        /// longer of this and the normal pause for the punctuation before it is used. Tunable by ear.
        static let quoteOpen = 0.25
        static let quoteClose = 0.15
        /// Between a quote and the dialogue tag that follows it ("he said"): almost none, so the tag drops straight in.
        static let quoteTag = 0.02
        /// After a tag that ends a sentence, before whatever comes next (the next quote, usually).
        static let tagEnd = 0.30
        /// Before a punchy fragment ("The orchard.") and after it, in place of the normal pause if longer.
        static let beforePunch = 0.35
        static let afterPunch = 0.40
        /// After a chunk that ends in an ellipsis: longer than a full stop, so the voice trails off into a pause.
        static let ellipsis = 0.55
        /// At a dash in the middle of a sentence ("Union pickets—don't fire!"): Kokoro's own pause at a dash inside a
        /// chunk is barely there, so the chunk is cut at the dash and this silence put in.
        static let dash = 0.22
        /// At a semicolon in the middle of a sentence ("...toward the pass; on the opposite bank, ..."): Kokoro barely
        /// pauses at ";" inside a chunk, so the chunk is cut there and this silence put in (a little under a full stop).
        static let semicolon = 0.30
    }

    /// How a chunk that ends in an ellipsis ("...and I think you should...") trails off, as if the speaker lost the thread:
    /// the last `seconds` of speech are read back slower and slower, which lowers the pitch by `semitones` by the end and
    /// stretches the last word, while the level fades to `endGain` (see `trailOffEnd`). Set `seconds` to 0 to turn it off.
    /// Tune by ear; bump `textProcessingVersion` after changing.
    private enum TrailOff {
        static let seconds = 0.60
        static let semitones = 3.0
        static let endGain: Float = 0.08
    }

    /// How a short punchy fragment of narration ("The orchard.") is delivered: slower (so it lands) and louder. Applied
    /// as the render speed and a gain on the rendered audio. 1.0 / 1.0 turns it off. Tune by ear; bump
    /// `textProcessingVersion` after changing.
    private enum Punch {
        static let speedFactor: Float = 0.88
        static let volume: Float = 1.15
    }

    /// How a dialogue tag ("Johnson said,") is delivered, so it reads as the narrator quietly stepping back in. Kokoro
    /// has no volume or pitch control, so these are applied to the rendered audio (`shapeTag`). Tune by ear; after
    /// changing one, bump `textProcessingVersion` (or Reset Audio) so cached narration is re-rendered.
    private enum DialogueTag {
        /// Tempo of the tag compared with the narration (1.10 = 10% faster: it "tumbles out").
        static let speedFactor: Float = 1.10
        /// Playback ratio the rendered tag is resampled by: 0.95 lowers its pitch by about 5% (a little under a
        /// semitone) and, with `speedFactor`, is compensated for in the render speed so the tempo stays as above.
        /// 1.0 turns the pitch drop off.
        static let pitchRatio: Float = 0.95
        /// Overall level (1.0 = unchanged).
        static let volume: Float = 0.75
        /// Level at the end of the tag compared with the start: it fades out across the tag.
        static let fadeOutEnd: Float = 0.6
    }

    /// How a dialogue tag sits with the speech around it. With `joinTags` on, `"Stay close," Jim said, and ...` is
    /// rendered as ONE piece in the dialogue voice -- the quote, then the tag -- and in `"I think," he said, "that ..."`
    /// the quote that continues after the tag is joined too. The voice then carries on through the tag instead of
    /// stopping, restarting in another voice and landing on the tag as if it were a new sentence (which is what made
    /// tags sound disconnected and over-emphasised). The tag's words are already de-stressed (`softenDialogueTags`).
    /// A quote that ends in "?" or "!" is not joined: its end is lifted as a question or lands as an exclamation, and
    /// its tag stays a separate, shaped piece (`DialogueTag`). `var` only so the device test can compare; part of the
    /// cache key.
    enum DialogueFlow {
        nonisolated(unsafe) static var joinTags = true
    }

    /// Question intonation. Kokoro ignores "?" and the intonation symbols for pitch, so a chunk that ends in a question
    /// is lifted afterwards: the last `seconds` of speech are read back faster and faster, which raises the pitch by
    /// `semitones` by the end (see `liftQuestionEnd`). Set `semitones` to 0 to turn it off. `var` only so the device
    /// test can try values; both are part of the cache key.
    enum QuestionRise {
        nonisolated(unsafe) static var semitones: Double = 4.0
        nonisolated(unsafe) static var seconds: Double = 0.40
        /// Shape of the rise: pitch offset = semitones x progress^exponent, progress 0...1 across the window. 1 = a straight
        /// ramp; 2 or 3 = flat at first, climbing steeply at the very end (like a real question).
        nonisolated(unsafe) static var exponent: Double = 1.0
        /// Semitones the pitch first sinks below normal early in the window (a low point before the rise, as in a spoken
        /// question). 0 = none.
        nonisolated(unsafe) static var dip: Double = 0.0
    }

    /// A run of words rendered in one model call, and the silence to put
    /// after it.
    private struct TextChunk {
        var words: [KokoroG2P.Word]
        var pauseAfter: Double
        /// True when every word in the chunk is quoted speech (`Word.inQuote`); `chunkWords` never mixes the two.
        var isDialogue = false
        /// True when every word is a dialogue tag (`Word.inTag`); rendered by `shapeTag`.
        var isTag = false
        /// True when the chunk ends in a question mark (and is not a dialogue tag); `liftQuestionEnd` raises its end.
        var isQuestion = false
        /// True when every word is a punchy fragment (`Word.inPunch`).
        var isPunch = false
        /// True when the chunk ends in an ellipsis (and is not a dialogue tag or a question); `trailOffEnd` fades its end.
        var isTrailOff = false
    }

    private static let strongEnders: Set<String> = [".", "!", "?", "\u{2026}"]
    private static let weakEnders: Set<String> = [",", ";", ":", "\u{2014}"]
    private static let closers: Set<String> = [")", "\u{201D}"]

    private static func isPunctuation(_ word: KokoroG2P.Word, in set: Set<String>) -> Bool {
        word.kind == .punctuation && set.contains(word.text)
    }

    /// How many leading items to keep when a run has to be split: just
    /// after the last sentence ender in the later 60% of the run, else
    /// the last comma/dash there, else all of it (a plain word split).
    /// Closing quotes/brackets stay with the mark they close. Splitting
    /// at sentence ends instead of at an arbitrary word is what keeps the
    /// seam between chunks from landing mid-sentence.
    private static func splitPoint(_ items: [KokoroG2P.Word]) -> Int {
        let earliest = max(items.count * 2 / 5, 1)
        for enders in [strongEnders, weakEnders] {
            for index in stride(from: items.count - 1, through: earliest - 1, by: -1) where isPunctuation(items[index], in: enders) {
                var keep = index + 1
                while keep < items.count, isPunctuation(items[keep], in: closers) { keep += 1 }
                return keep
            }
        }
        return items.count
    }

    /// True when `word` should stay in the same chunk as `current` although one is quoted speech and the other a dialogue
    /// tag (see `DialogueFlow`): a tag right after a quote that ended in a comma, and a quote that carries on after a
    /// tag that ended in a comma.
    private static func joinsTagAndQuote(_ current: [KokoroG2P.Word], next word: KokoroG2P.Word) -> Bool {
        guard DialogueFlow.joinTags, let last = current.last, !last.inPunch, !word.inPunch,
              let lastMark = current.last(where: { !isPunctuation($0, in: closers) }),
              isPunctuation(lastMark, in: [","]) else { return false }
        // Quote -> its tag. The chunk so far is only that quote.
        if last.inQuote, !last.inTag, word.inTag, !word.inQuote {
            return current.allSatisfy { $0.inQuote && !$0.inTag }
        }
        // Tag -> the quote that continues. The chunk so far is a quote followed by its tag.
        if last.inTag, word.inQuote, !word.inTag {
            return current.contains(where: { $0.inQuote })
        }
        return false
    }

    /// Silence for a chunk that ends with `items`, by its last real mark
    /// (ignoring closing quotes/brackets after it).
    private static func pause(after items: [KokoroG2P.Word]) -> Double {
        guard let last = items.last(where: { !isPunctuation($0, in: closers) }) else { return Pause.midSentence }
        if isPunctuation(last, in: ["\u{2026}"]) { return Pause.ellipsis }
        if isPunctuation(last, in: strongEnders) { return Pause.sentence }
        if isPunctuation(last, in: [";"]) { return Pause.semicolon }
        if isPunctuation(last, in: weakEnders) { return Pause.clause }
        return Pause.midSentence
    }

    /// Splits the phonemized text into chunks that each fit the token
    /// budget. Chunk boundaries, in order of preference: a paragraph
    /// break (forced, with a long pause), a sentence end, a comma/dash,
    /// and only as a last resort between two words (never inside one).
    /// Core ML's packages are fixed, pre-sized graphs per bucket, so
    /// chunking is about staying under the largest duration bucket and
    /// the 30 s audio limit, not about bounding peak memory.
    ///
    /// Token counts are exact: each item's own tokens, plus the one
    /// separator token (vocab id 16) `tokenIds(forWords:)` puts wherever
    /// the source text had whitespace. (An earlier version summed
    /// per-word counts without separators and undercounted by one token
    /// per word -- a "448" chunk was really 532.)
    private static func chunkWords(_ words: [KokoroG2P.Word], tokenBudget: Int) -> [TextChunk] {
        func cost(of word: KokoroG2P.Word, isFirst: Bool) -> Int {
            let own = KokoroPhonemeTable.tokenIds(forWords: [word]).count
            return own + ((word.spaceBefore && !isFirst && own > 0) ? 1 : 0)
        }
        func total(of items: [KokoroG2P.Word]) -> Int {
            items.enumerated().reduce(0) { $0 + cost(of: $1.element, isFirst: $1.offset == 0) }
        }

        var chunks: [TextChunk] = []
        var current: [KokoroG2P.Word] = []
        var currentTokens = 0

        for word in words {
            if word.kind == .paragraphBreak {
                if !current.isEmpty {
                    chunks.append(TextChunk(words: current, pauseAfter: Pause.paragraph, isDialogue: current.last?.inQuote ?? false, isTag: current.last?.inTag ?? false))
                    current = []
                    currentTokens = 0
                } else if !chunks.isEmpty {
                    chunks[chunks.count - 1].pauseAfter = Pause.paragraph
                }
                continue
            }
            // A question always ends its chunk (so its end can be lifted): start a new chunk at the next sentence.
            if let last = current.last, last.inQuote == word.inQuote, last.inTag == word.inTag,
               !isPunctuation(word, in: closers),
               let lastMark = current.last(where: { !isPunctuation($0, in: closers) }), isPunctuation(lastMark, in: ["?"]) {
                chunks.append(TextChunk(words: current, pauseAfter: pause(after: current), isDialogue: last.inQuote, isTag: last.inTag))
                current = []
                currentTokens = 0
            }
            // A dash or a semicolon with more speech after it ends its chunk (with `Pause.dash` / `Pause.semicolon` of
            // silence), so it is heard as a beat.
            if let last = current.last, current.contains(where: { $0.kind == .word }), isPunctuation(last, in: ["\u{2014}", ";"]),
               last.inQuote == word.inQuote, last.inTag == word.inTag, last.inPunch == word.inPunch,
               word.kind == .word {
                chunks.append(TextChunk(words: current, pauseAfter: last.text == ";" ? Pause.semicolon : Pause.dash, isDialogue: last.inQuote, isTag: last.inTag))
                current = []
                currentTokens = 0
            }
            // Narration, quoted speech and a dialogue tag never share a chunk: cut where a quote opens or closes or a
            // tag starts or ends, with a pause that depends on which.
            if let last = current.last, last.inQuote != word.inQuote || last.inTag != word.inTag || last.inPunch != word.inPunch,
               !joinsTagAndQuote(current, next: word) {
                var gap: Double
                if last.inTag {
                    gap = pause(after: current)
                    if gap == Pause.sentence { gap = Pause.tagEnd }
                    if word.inQuote { gap = max(gap, Pause.quoteOpen) }
                } else if word.inTag {
                    gap = Pause.quoteTag
                } else if word.inPunch {
                    gap = max(pause(after: current), Pause.beforePunch)
                } else if last.inPunch {
                    gap = max(pause(after: current), word.inQuote ? Pause.quoteOpen : Pause.afterPunch)
                } else {
                    gap = max(pause(after: current), word.inQuote ? Pause.quoteOpen : Pause.quoteClose)
                }
                chunks.append(TextChunk(words: current, pauseAfter: gap, isDialogue: last.inQuote, isTag: last.inTag))
                current = []
                currentTokens = 0
            }
            if !current.isEmpty && currentTokens + cost(of: word, isFirst: false) > tokenBudget {
                let keep = splitPoint(current)
                let head = Array(current[..<keep])
                chunks.append(TextChunk(words: head, pauseAfter: pause(after: head), isDialogue: head.last?.inQuote ?? false, isTag: head.last?.inTag ?? false))
                current = Array(current[keep...])
                currentTokens = total(of: current)
            }
            currentTokens += cost(of: word, isFirst: current.isEmpty)
            current.append(word)
        }
        if !current.isEmpty {
            chunks.append(TextChunk(words: current, pauseAfter: pause(after: current), isDialogue: current.last?.inQuote ?? false, isTag: current.last?.inTag ?? false))
        }
        return chunks.enumerated().map { position, chunk in
            var marked = chunk
            // A chunk that holds any quoted speech is rendered as dialogue (a quote joined with its tag is one chunk).
            marked.isDialogue = chunk.words.contains(where: { $0.inQuote })
            marked.isTag = !marked.isDialogue && (chunk.words.last?.inTag ?? false)
            if !marked.isTag, let lastMark = chunk.words.last(where: { !isPunctuation($0, in: closers) }) {
                if isPunctuation(lastMark, in: ["?"]) {
                    marked.isQuestion = true
                } else if isPunctuation(lastMark, in: ["\u{2026}"]) {
                    marked.isTrailOff = true
                }
            }
            marked.isPunch = chunk.words.last?.inPunch ?? false
            // A tag that could not be joined to its quote (the quote ended in ? or !, so its end is lifted on its own)
            // continues in the same voice, speed and level as the quote instead of being the quieter, lower narrator
            // piece: only the break between the two remains, and that is short (`Pause.quoteTag`).
            if DialogueFlow.joinTags, marked.isTag, position > 0, chunks[position - 1].words.contains(where: { $0.inQuote }) {
                marked.isTag = false
                marked.isDialogue = true
            }
            return marked
        }
    }

    /// Raises the pitch at the end of a question: finds where the speech ends (the chunk may end in a little silence),
    /// then plays the last `QuestionRise.seconds` back at a speed that climbs smoothly from 1x to 2^(semitones/12)x.
    /// Playing faster raises the pitch (and shortens that stretch by about a tenth); the start of the glide is at normal
    /// speed, so there is no seam.
    private static func liftQuestionEnd(_ samples: [Float]) -> [Float] {
        guard QuestionRise.semitones > 0, QuestionRise.seconds > 0 else { return samples }
        let peak = samples.reduce(Float(0)) { max($0, abs($1)) }
        guard peak > 0, let lastLoud = samples.lastIndex(where: { abs($0) > peak * 0.03 }) else { return samples }
        let end = lastLoud + 1
        let glide = min(Int(QuestionRise.seconds * sampleRate), end)
        guard glide > 200 else { return samples }
        let start = end - glide
        var out = Array(samples[..<start])
        out.reserveCapacity(samples.count)
        var position = Double(start)
        let lastIndex = Double(end - 1)
        while position < lastIndex {
            let progress = (position - Double(start)) / Double(glide)
            let low = Int(position)
            let fraction = Float(position - Double(low))
            out.append(samples[low] * (1 - fraction) + samples[low + 1] * fraction)
            let bump = sin(Double.pi * progress) * (1 - progress) * 1.6
            let offset = QuestionRise.semitones * pow(progress, QuestionRise.exponent) - QuestionRise.dip * bump
            position += pow(2.0, offset / 12.0)
        }
        out.append(contentsOf: samples[end...])
        print("[FamilyRoadShow/KokoroCoreML] question lift: +\(QuestionRise.semitones) semitones (curve ^\(QuestionRise.exponent), dip \(QuestionRise.dip)) over \(String(format: "%.2f", Double(glide) / sampleRate)) s, speech ends at \(String(format: "%.2f", Double(end) / sampleRate)) s of \(String(format: "%.2f", Double(samples.count) / sampleRate)) s")
        return out
    }

    /// Makes the end of a chunk that ends in an ellipsis trail off: finds where the speech ends, then plays the last
    /// `TrailOff.seconds` back at a speed that slows from 1x to 2^(-semitones/12)x (lower and longer) while the level fades
    /// to `TrailOff.endGain`, with a short fade to zero at the very end. The start of the stretch is at normal speed and
    /// level, so there is no seam.
    private static func trailOffEnd(_ samples: [Float]) -> [Float] {
        guard TrailOff.seconds > 0 else { return samples }
        let peak = samples.reduce(Float(0)) { max($0, abs($1)) }
        guard peak > 0, let lastLoud = samples.lastIndex(where: { abs($0) > peak * 0.03 }) else { return samples }
        let end = lastLoud + 1
        let window = min(Int(TrailOff.seconds * sampleRate), end)
        guard window > 200 else { return samples }
        let start = end - window
        var out = Array(samples[..<start])
        out.reserveCapacity(samples.count + window / 4)
        var position = Double(start)
        let lastIndex = Double(end - 1)
        while position < lastIndex {
            let progress = (position - Double(start)) / Double(window)
            let low = Int(position)
            let fraction = Float(position - Double(low))
            let high = min(low + 1, end - 1)
            let gain = 1 - (1 - TrailOff.endGain) * Float(pow(progress, 1.3))
            out.append((samples[low] * (1 - fraction) + samples[high] * fraction) * gain)
            position += pow(2.0, -TrailOff.semitones * pow(progress, 1.5) / 12.0)
        }
        let endFade = min(Int(0.010 * sampleRate), out.count - start)
        if endFade > 1 {
            for k in 0..<endFade {
                out[out.count - 1 - k] *= Float(k) / Float(endFade)
            }
        }
        out.append(contentsOf: samples[end...])
        return out
    }

    /// Delivers a rendered dialogue tag the way `DialogueTag` describes: resampled by `pitchRatio` (lower pitch, longer),
    /// at `volume`, fading to `fadeOutEnd` of that level by its last sample, with a 5 ms fade to zero at the very end.
    private static func shapeTag(_ samples: [Float]) -> [Float] {
        guard samples.count > 1 else { return samples }
        let ratio = Double(DialogueTag.pitchRatio)
        let outCount = max(Int(Double(samples.count) / ratio), 1)
        let endFade = max(min(Int(0.005 * sampleRate), outCount / 2), 1)
        var out = [Float](repeating: 0, count: outCount)
        for i in 0..<outCount {
            let position = Double(i) * ratio
            let low = min(Int(position), samples.count - 1)
            let high = min(low + 1, samples.count - 1)
            let fraction = Float(position - Double(low))
            var value = samples[low] * (1 - fraction) + samples[high] * fraction
            let progress = Float(i) / Float(max(outCount - 1, 1))
            value *= DialogueTag.volume * (1 - (1 - DialogueTag.fadeOutEnd) * progress)
            let fromEnd = outCount - 1 - i
            if fromEnd < endFade { value *= Float(fromEnd) / Float(endFade) }
            out[i] = value
        }
        return out
    }

    private static func silence(seconds: Double) -> [Float] {
        [Float](repeating: 0, count: max(Int(seconds * sampleRate), 0))
    }

    /// What `renderFragment` hands back.
    private struct RenderedFragment {
        let url: URL
        /// Render time excluding any time spent waiting for the render
        /// lock (what the countdown estimator should learn from).
        let seconds: Double
        /// Time-bucket sizes (seconds) the fragment's chunks used.
        let buckets: [Int]
        /// False when the audio turned out to be cached already (e.g. the
        /// background pre-render finished it while this call waited).
        let didRender: Bool
    }

    // MARK: Render lock

    private func acquireRenderLock(highPriority: Bool) async {
        // Background work may only take a free lock while no live
        // narration is rendering (see `liveRenderSessions`).
        if !renderBusy && (highPriority || liveRenderSessions == 0) {
            renderBusy = true
            return
        }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let waiter = RenderWaiter(highPriority: highPriority, continuation: continuation)
            if highPriority {
                // Ahead of every background waiter, behind earlier live ones.
                let index = renderWaiters.firstIndex(where: { !$0.highPriority }) ?? renderWaiters.endIndex
                renderWaiters.insert(waiter, at: index)
            } else {
                renderWaiters.append(waiter)
            }
        }
    }

    private func releaseRenderLock() {
        renderBusy = false
        grantRenderLock()
    }

    /// Gives a free lock to the next waiter: live narration first; a
    /// background waiter only when no live render is in progress. (Handing
    /// it to a background waiter merely because it was waiting let one
    /// background chunk slip in between every two chunks of a chapter,
    /// because the chapter only asks again after it has released.)
    private func grantRenderLock() {
        guard !renderBusy else { return }
        if let index = renderWaiters.firstIndex(where: { $0.highPriority }) {
            renderBusy = true
            renderWaiters.remove(at: index).continuation.resume()
        } else if liveRenderSessions == 0, !renderWaiters.isEmpty {
            renderBusy = true
            renderWaiters.removeFirst().continuation.resume()
        }
    }

    private func beginLiveRendering() {
        liveRenderSessions += 1
    }

    private func endLiveRendering() {
        liveRenderSessions -= 1
        grantRenderLock()
    }

    /// Pipeline + the selected voice's style pack, loading either on first
    /// use. Only called while holding the render lock, so two callers can't
    /// both build the pipeline.
    private func loadEngineResources(voice: Voice) async throws -> (pipeline: KokoroPipeline, styles: VoiceStyleRows) {
        let wasPipelineLoaded = cachedPipeline != nil
        let pipelineLoadStart = Date()
        let pipeline = try await loadPipelineIfNeeded()
        if !wasPipelineLoaded {
            // Not visible in the generation timings, so log it: this is the
            // one number the countdown estimator had to assume (see
            // KokoroCoreMLTimeEstimator). Measured on device: ~0.01 s.
            Self.debugLog("pipeline load took \(String(format: "%.2f", Date().timeIntervalSince(pipelineLoadStart)))s")
            audioTimingLog("narration engine loaded in \(String(format: "%.2f", Date().timeIntervalSince(pipelineLoadStart))) s (first use since launch)")
        }
        let (voicePacks, voiceName) = try await loadVoicePacksIfNeeded(voiceName: voice.rawValue)
        if let styles = cachedStyleRows[voiceName] { return (pipeline, styles) }
        guard let voicePack = voicePacks[voiceName] else {
            throw NSError(domain: "KokoroCoreMLNarrationEngine", code: 6, userInfo: [NSLocalizedDescriptionKey: "Unknown Kokoro voice '\(voiceName)' -- not present in the bundled voices.safetensors."])
        }
        // Read the whole style pack out of MLX ONCE, here (always while the
        // app is in the foreground -- see `acquireRenderLockWhenActive`),
        // into plain Swift arrays. Looking a row up per chunk through MLX
        // ran a GPU evaluation on every chunk, and MLX throws an
        // uncaught C++ exception (killing the app) if that happens after
        // the screen locks.
        let rowCount = max(voicePack.shape[0], 1)
        let styles = VoiceStyleRows(flat: voicePack.asArray(Float.self), rowCount: rowCount)
        cachedStyleRows[voiceName] = styles
        return (pipeline, styles)
    }

    /// A voice's style pack as plain floats: `rowCount` rows (one per
    /// token-count length) of equal stride.
    private struct VoiceStyleRows {
        let flat: [Float]
        let rowCount: Int
        var stride: Int { max(flat.count / max(rowCount, 1), 1) }

        func row(_ index: Int) -> [Float] {
            let clamped = min(max(index, 0), rowCount - 1)
            return Array(flat[(clamped * stride)..<((clamped + 1) * stride)])
        }
    }
    private var cachedStyleRows: [String: VoiceStyleRows] = [:]

    // MARK: App state

    /// GPU work is only allowed while the app is in the foreground: once the
    /// screen locks or the app is backgrounded, iOS rejects any command
    /// buffer ("Insufficient Permission (to submit GPU work from
    /// background)") and MLX turns that into an uncaught exception that
    /// kills the app. So no render step starts unless the app is active.
    private static var appIsActive: Bool {
        UIApplication.shared.applicationState == .active
    }

    /// Takes the render lock, but only while the app is active -- waiting
    /// (polling) while it isn't, and re-checking after the lock is granted,
    /// since the screen may have locked while waiting for it. Throws
    /// `CancellationError` (not holding the lock) if cancelled meanwhile.
    private func acquireRenderLockWhenActive(highPriority: Bool, isCancelled: () -> Bool) async throws {
        while true {
            while !Self.appIsActive {
                if isCancelled() { throw CancellationError() }
                try await Task.sleep(nanoseconds: 500_000_000)
            }
            await acquireRenderLock(highPriority: highPriority)
            if Self.appIsActive && !isCancelled() { return }
            releaseRenderLock()
            if isCancelled() { throw CancellationError() }
        }
    }

    /// Phonemizes `segment` with this app's existing G2P (see this file's
    /// header), then runs each word-chunk through the Core ML pipeline and
    /// concatenates the resulting per-chunk audio into one file.
    ///
    /// `highPriority` is true for live narration and false for background
    /// work (see the render-lock notes above). `isCancelled` is checked
    /// before every chunk; when it returns true the render stops with
    /// `CancellationError`.
    private func renderFragment(
        _ segment: String,
        voice: Voice,
        speed: Float,
        highPriority: Bool,
        isCancelled: () -> Bool
    ) async throws -> RenderedFragment {
        let key = Self.cacheKey(segment, voice: voice, speed: speed)
        if let cached = Self.cachedURL(segment, voice: voice, speed: speed) {
            return RenderedFragment(url: cached, seconds: 0, buckets: [], didRender: false)
        }
        if highPriority { foregroundKeys.insert(key) }
        defer { if highPriority { foregroundKeys.remove(key) } }

        // Background renders (pre-render) log under their own engine tag so
        // the CSV's per-fragment rows for the live chapter stay clean.
        let metricsEngine = highPriority ? "kokoroCoreML" : "kokoroCoreML_bg"
        var fileSizeOnDiskKB: Double?
        defer {
            MemoryMetricsLogger.log(event: "narration_request", engine: metricsEngine, fileSizeKB: fileSizeOnDiskKB)
        }

        let renderStart = Date()
        var waitedSeconds = 0.0

        let words = KokoroG2P.phonemize(segment)
        let spokenWords = words.filter { $0.kind == .word }
        let fallbackCount = spokenWords.filter { !$0.fromDictionary && !$0.phonemes.isEmpty }.count
        let markCount = words.filter { $0.kind == .punctuation }.count
        let paragraphCount = words.filter { $0.kind == .paragraphBreak }.count
        let tag = highPriority ? "" : " (background)"
        Self.debugLog("phonemized \(spokenWords.count) word(s) + \(markCount) punctuation mark(s) + \(paragraphCount) paragraph break(s) (\(fallbackCount) word(s) via letter-to-sound fallback)\(tag)")

        // Quoted speech is read in its own voice and at its own pace (see `KokoroDialoguePreference`).
        let dialogueVoice = KokoroDialoguePreference.voice(for: voice)
        let dialogueSpeed = max(speed * KokoroDialoguePreference.speedFactor, 0.5)
        // A dialogue tag is rendered faster than it will sound: `shapeTag` then resamples it by `pitchRatio`, which
        // lowers its pitch and stretches it back to the tempo `DialogueTag.speedFactor` asks for.
        let tagSpeed = min(speed * DialogueTag.speedFactor / DialogueTag.pitchRatio, 1.6)
        let chunkBudget = Self.wordChunkTokenBudget(speed: min(speed, dialogueSpeed))
        let wordChunks = Self.chunkWords(words, tokenBudget: chunkBudget)
        guard !wordChunks.isEmpty else {
            throw NSError(domain: "KokoroCoreMLNarrationEngine", code: 10, userInfo: [NSLocalizedDescriptionKey: "No phoneme tokens to synthesize for this segment."])
        }
        if wordChunks.count > 1 {
            Self.debugLog("split into \(wordChunks.count) chunk(s) of at most \(chunkBudget) phoneme token(s) each\(tag)")
        }

        // Keep the screen awake during a live render, then put the setting back to what it was (Audio Only Mode keeps
        // it on for the whole session, so this must not turn it off again).
        let idleTimerBefore = UIApplication.shared.isIdleTimerDisabled
        if highPriority { UIApplication.shared.isIdleTimerDisabled = true }
        defer { if highPriority { UIApplication.shared.isIdleTimerDisabled = idleTimerBefore } }
        MemoryMetricsLogger.log(event: "generation_start", engine: metricsEngine)
        let generateStartTime = Date()

        var buckets: [Int] = []
        var chunkAudio: [[Float]] = []
        chunkAudio.reserveCapacity(wordChunks.count)
        for (chunkIndex, chunk) in wordChunks.enumerated() {
            // One chunk at a time under the lock, so live narration never
            // waits behind more than a single background chunk.
            var chunkSamples: [Float]?
            var emptyRetries = 0
            while true {
                let waitStart = Date()
                try await acquireRenderLockWhenActive(highPriority: highPriority, isCancelled: isCancelled)
                waitedSeconds += Date().timeIntervalSince(waitStart)
                do {
                    if isCancelled() || (!highPriority && foregroundKeys.contains(key)) {
                        throw CancellationError()
                    }
                    let (pipeline, styles) = try await loadEngineResources(voice: chunk.isDialogue ? dialogueVoice : voice)
                    let chunkSpeed = chunk.isDialogue ? dialogueSpeed : (chunk.isTag ? tagSpeed : (chunk.isPunch ? max(speed * Punch.speedFactor, 0.5) : speed))
                    chunkSamples = try await synthesizeChunk(chunk.words, pipeline: pipeline, styles: styles, speed: chunkSpeed, label: "chunk \(chunkIndex + 1)/\(wordChunks.count)\(chunk.isDialogue ? " dialogue" : (chunk.isTag ? " tag" : ""))\(tag)", buckets: &buckets)
                    releaseRenderLock()
                    // A chunk that comes back silent or far too short would be stored as a gap in the narration (a
                    // sentence "skipped over"), so it is rendered again, up to twice.
                    if let samples = chunkSamples, emptyRetries < 2, Self.isSilentOrTooShort(samples, chunk: chunk.words) {
                        emptyRetries += 1
                        print("[FamilyRoadShow/KokoroCoreML] chunk \(chunkIndex + 1)/\(wordChunks.count) came back empty (\(samples.count) samples); rendering it again (\(emptyRetries) of 2)")
                        chunkSamples = nil
                        continue
                    }
                    break
                } catch {
                    releaseRenderLock()
                    // The screen locked while this chunk was on the GPU: Core
                    // ML reports that as a failed prediction. Not a real
                    // error -- wait for the app to be active and redo it.
                    if !Self.appIsActive, !(error is CancellationError), !isCancelled() { continue }
                    throw error
                }
            }

            if let samples = chunkSamples {
                // Silence after the chunk (longer at a paragraph break or
                // sentence end); the last chunk gets at least the
                // end-of-fragment pause.
                let isLast = chunkIndex == wordChunks.count - 1
                let pause = isLast ? max(chunk.pauseAfter, Pause.fragmentEnd) : chunk.pauseAfter
                let shaped = chunk.isTag ? Self.shapeTag(samples)
                    : (chunk.isQuestion ? Self.liftQuestionEnd(samples)
                    : (chunk.isTrailOff ? Self.trailOffEnd(samples)
                    : (chunk.isPunch ? samples.map { max(min($0 * Punch.volume, 1), -1) } : samples)))
                chunkAudio.append(shaped + Self.silence(seconds: pause))
            }
        }
        guard !chunkAudio.isEmpty else {
            throw NSError(domain: "KokoroCoreMLNarrationEngine", code: 12, userInfo: [NSLocalizedDescriptionKey: "No phoneme tokens to synthesize for this segment."])
        }
        let audio = chunkAudio.count == 1 ? chunkAudio[0] : chunkAudio.flatMap { $0 }
        MemoryMetricsLogger.log(event: "generation_done", engine: metricsEngine, durationSeconds: Date().timeIntervalSince(generateStartTime))

        let destination = Self.destinationURL(segment, voice: voice, speed: speed)
        try Self.writeAudioFile(samples: audio, sampleRate: Self.sampleRate, to: destination)
        fileSizeOnDiskKB = Self.fileSizeKB(at: destination)
        let seconds = max(Date().timeIntervalSince(renderStart) - waitedSeconds, 0)
        if AppConfig.logAudioTimings {
            let audioSeconds = Double(audio.count) / Self.sampleRate
            audioTimingLog("fragment rendered\(tag): \(spokenWords.count) word(s), \(wordChunks.count) chunk(s), \(String(format: "%.1f", audioSeconds)) s audio in \(String(format: "%.1f", seconds)) s of rendering (\(String(format: "%.2f", audioSeconds > 0 ? seconds / audioSeconds : 0)) s per audio s), waited \(String(format: "%.1f", waitedSeconds)) s for the render lock")
        }
        return RenderedFragment(url: destination, seconds: seconds, buckets: buckets, didRender: true)
    }

    // MARK: - Voice Lab (test only, `AppConfig.voiceLabEnabled`)

    /// Extra voice packs the Voice Lab can use besides the shipped ones: `voices_extra.safetensors`, looked for in the
    /// bundled `Kokoro-82M` folder and in the app's Documents folder. Made by `other/voice_lab_add_voices.py`. Nothing
    /// else in the app reads them. Loaded once.
    private var cachedLabExtraPacks: [String: MLXArray]?

    private func labExtraPacks() -> [String: MLXArray] {
        if let cachedLabExtraPacks { return cachedLabExtraPacks }
        var urls: [URL] = []
        if let bundleDirectory = Bundle.main.url(forResource: "Kokoro-82M", withExtension: nil) {
            urls.append(bundleDirectory.appendingPathComponent("voices_extra.safetensors"))
        }
        if let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
            urls.append(documents.appendingPathComponent("voices_extra.safetensors"))
        }
        var merged: [String: MLXArray] = [:]
        for url in urls where FileManager.default.fileExists(atPath: url.path) {
            if let arrays = try? MLX.loadArrays(url: url) {
                merged.merge(arrays) { _, new in new }
            }
        }
        cachedLabExtraPacks = merged
        return merged
    }

    /// Every voice name the Voice Lab can use: the 28 shipped English voices plus any in `voices_extra.safetensors`.
    func labVoiceNames() async throws -> [String] {
        let (packs, _) = try await loadVoicePacksIfNeeded()
        return Set(packs.keys).union(labExtraPacks().keys).sorted()
    }

    private func labStyleRows(named name: String, packs: [String: MLXArray]) throws -> VoiceStyleRows {
        if let cached = cachedStyleRows[name] { return cached }
        guard let pack = packs[name] ?? labExtraPacks()[name] else {
            throw NSError(domain: "KokoroCoreMLNarrationEngine", code: 30, userInfo: [NSLocalizedDescriptionKey: "Voice '\(name)' is not in voices.safetensors or voices_extra.safetensors."])
        }
        let styles = VoiceStyleRows(flat: pack.asArray(Float.self), rowCount: max(pack.shape[0], 1))
        cachedStyleRows[name] = styles
        return styles
    }

    /// Renders `text` once with `voiceA`, or with a blend of the two voices when `voiceB` is given: every number of
    /// the style is `A * (1 - mixB) + B * mixB`. Returns the audio file (a temporary file; the caller deletes it) and
    /// the render time. Uses the same phonemizer, chunking and Core ML pipeline as the story narration, but none of
    /// the dialogue, tag or question shaping, and nothing is cached. Foreground only, like any render.
    func renderLabSample(text: String, voiceA: String, voiceB: String?, mixB: Float, speed: Float) async throws -> (url: URL, seconds: Double) {
        let started = Date()
        let pipeline = try await loadPipelineIfNeeded()
        let (packs, _) = try await loadVoicePacksIfNeeded()
        let stylesA = try labStyleRows(named: voiceA, packs: packs)
        var styles = stylesA
        if let voiceB, mixB > 0 {
            let stylesB = try labStyleRows(named: voiceB, packs: packs)
            guard stylesA.flat.count == stylesB.flat.count, stylesA.rowCount == stylesB.rowCount else {
                throw NSError(domain: "KokoroCoreMLNarrationEngine", code: 31, userInfo: [NSLocalizedDescriptionKey: "Voices '\(voiceA)' and '\(voiceB)' have different shapes and cannot be blended."])
            }
            let mix = min(max(mixB, 0), 1)
            var mixed = [Float](repeating: 0, count: stylesA.flat.count)
            for index in 0..<mixed.count {
                mixed[index] = stylesA.flat[index] * (1 - mix) + stylesB.flat[index] * mix
            }
            styles = VoiceStyleRows(flat: mixed, rowCount: stylesA.rowCount)
        }

        let words = KokoroG2P.phonemize(text)
        let chunks = Self.chunkWords(words, tokenBudget: Self.wordChunkTokenBudget(speed: speed))
        guard !chunks.isEmpty else {
            throw NSError(domain: "KokoroCoreMLNarrationEngine", code: 32, userInfo: [NSLocalizedDescriptionKey: "No phoneme tokens to synthesize for this text."])
        }
        var audio: [Float] = []
        var buckets: [Int] = []
        for (index, chunk) in chunks.enumerated() {
            try await acquireRenderLockWhenActive(highPriority: true, isCancelled: { false })
            do {
                let samples = try await synthesizeChunk(chunk.words, pipeline: pipeline, styles: styles, speed: speed, label: "lab \(index + 1)/\(chunks.count)", buckets: &buckets)
                releaseRenderLock()
                if let samples {
                    audio += samples
                    audio += Self.silence(seconds: chunk.pauseAfter)
                }
            } catch {
                releaseRenderLock()
                throw error
            }
        }
        guard !audio.isEmpty else {
            throw NSError(domain: "KokoroCoreMLNarrationEngine", code: 33, userInfo: [NSLocalizedDescriptionKey: "The voice produced no audio."])
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("voicelab-\(UUID().uuidString).caf")
        try Self.writeAudioFile(samples: audio, sampleRate: Self.sampleRate, to: url)
        return (url, Date().timeIntervalSince(started))
    }

    // MARK: - Background work: pre-warm and pre-render

    func cancelBackgroundRendering() {
        prewarmGeneration += 1
        prerenderGeneration += 1
        isPrewarming = false
    }

    /// Audio length (seconds) each warm-up render aims for, chosen to land
    /// one render in each generator time bucket (3 / 7 / 10 / 15 / 30 s)
    /// and, through the token counts they imply, in the matching duration
    /// -model sizes. The first use of each costs ~2-3 s per launch.
    private static let prewarmTargetSeconds = [2.0, 4.5, 8.0, 12.5, 24.0]
    /// Neutral throwaway text for the warm-up renders. Never cached or
    /// played. Long enough for the largest chunk (~380 tokens).
    private static let prewarmPassage = "The morning light spilled across the quiet harbor, and the old fisherman checked his nets one more time. Gulls circled overhead, calling to each other across the water. He had wandered these docks for forty years, and every plank held a story. Today, however, something felt different. A small wooden boat drifted in from the fog, with no one aboard and a lantern still burning at its bow. He stepped closer, curious and a little afraid, and reached out to steady the rope as the tide pulled gently at the hull. Somewhere beyond the breakwater, a bell began to ring."

    /// The shortest prefix of the warm-up passage with at least
    /// `approxTokens` phoneme tokens.
    private static func prewarmWords(approxTokens: Int) -> [KokoroG2P.Word] {
        let all = KokoroG2P.phonemize(prewarmPassage)
        for count in 1...max(all.count, 1) {
            let prefix = Array(all.prefix(count))
            if KokoroPhonemeTable.tokenIds(forWords: prefix).count >= approxTokens { return prefix }
        }
        return all
    }

    func prewarm() {
        guard !didPrewarm, !isPrewarming else { return }
        isPrewarming = true
        let token = prewarmGeneration
        let voice = KokoroCoreMLVoicePreference.selected
        let speed = KokoroCoreMLSpeedPreference.selected
        Task { [weak self] in
            await self?.runPrewarm(token: token, voice: voice, speed: speed)
        }
    }

    private func runPrewarm(token: Int, voice: Voice, speed: Float) async {
        let start = Date()
        // Token counts that hit each target audio length at this speed
        // (~0.0665 s of audio per token at 1.0x), never above what a real
        // chunk could contain.
        let cap = Self.wordChunkTokenBudget(speed: speed)
        var tokenTargets: [Int] = []
        for seconds in Self.prewarmTargetSeconds {
            let tokens = min(max(Int((seconds * Double(speed) / KokoroCoreMLTimeEstimator.audioSecondsPerToken).rounded()), 12), cap)
            if !tokenTargets.contains(tokens) { tokenTargets.append(tokens) }
        }

        var warmed: [Int] = []
        for target in tokenTargets {
            guard token == prewarmGeneration else { return }
            // Background priority, one step at a time: live narration that
            // arrives mid-warm-up goes first.
            do {
                try await acquireRenderLockWhenActive(highPriority: false, isCancelled: { token != self.prewarmGeneration })
            } catch {
                return  // cancelled while waiting
            }
            var stepBuckets: [Int] = []
            var failure: Error?
            if token == prewarmGeneration {
                do {
                    let (pipeline, styles) = try await loadEngineResources(voice: voice)
                    _ = try await synthesizeChunk(Self.prewarmWords(approxTokens: target), pipeline: pipeline, styles: styles, speed: speed, label: "prewarm ~\(target) tokens", buckets: &stepBuckets)
                } catch {
                    failure = error
                }
            }
            releaseRenderLock()
            // Counts as warm for the countdown estimator right away, even
            // if a chapter starts before the rest finishes.
            timeEstimator.markWarm(buckets: stepBuckets)
            warmed.append(contentsOf: stepBuckets)
            if let failure {
                print("KokoroCoreMLNarrationEngine: pre-warm stopped: \(failure)")
                if token == prewarmGeneration { isPrewarming = false }
                return
            }
        }
        guard token == prewarmGeneration else { return }
        didPrewarm = true
        isPrewarming = false
        MemoryMetricsLogger.log(event: "prewarm_done", engine: "kokoroCoreML_bg", durationSeconds: Date().timeIntervalSince(start))
        Self.debugLog("pre-warm finished in \(String(format: "%.1f", Date().timeIntervalSince(start)))s (time buckets warmed: \(Array(Set(warmed)).sorted()))")
        audioTimingLog("pre-warm finished in \(String(format: "%.1f", Date().timeIntervalSince(start))) s")
    }

    func prerender(_ segments: [String]) {
        prerenderGeneration += 1
        let token = prerenderGeneration
        let voice = KokoroCoreMLVoicePreference.selected
        let speed = KokoroCoreMLSpeedPreference.selected

        var seen = Set<String>()
        let pending = segments
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
            .filter { Self.cachedURL($0, voice: voice, speed: speed) == nil }
        guard !pending.isEmpty else { return }

        Task { [weak self] in
            let start = Date()
            var renderedCount = 0
            for segment in pending {
                guard let self, token == self.prerenderGeneration else { return }
                do {
                    let rendered = try await self.renderFragment(
                        segment, voice: voice, speed: speed,
                        highPriority: false,
                        isCancelled: { token != self.prerenderGeneration }
                    )
                    if rendered.didRender {
                        renderedCount += 1
                        self.timeEstimator.markWarm(buckets: rendered.buckets)
                    }
                } catch is CancellationError {
                    // Replaced/cancelled -> stop. Otherwise the live path
                    // took this very text over: carry on with the next.
                    if token != self.prerenderGeneration { return }
                } catch {
                    print("KokoroCoreMLNarrationEngine: pre-render failed for a prompt: \(error)")
                }
            }
            Self.debugLog("pre-rendered \(renderedCount) of \(pending.count) prompt(s) in \(String(format: "%.1f", Date().timeIntervalSince(start)))s")
            audioTimingLog("background pre-render: \(renderedCount) of \(pending.count) prompt(s) in \(String(format: "%.1f", Date().timeIntervalSince(start))) s")
        }
    }

    /// Synthesizes one word chunk. Returns nil if it has no tokens. If the
    /// pipeline rejects the chunk because its audio would exceed the
    /// flexible generator's 30 s limit, splits the words in half and
    /// synthesizes each half (recursively) instead of failing the whole
    /// fragment. Halves are joined at a word boundary, same as chunks.
    private func synthesizeChunk(_ chunkWords: [KokoroG2P.Word], pipeline: KokoroPipeline, styles: VoiceStyleRows, speed: Float, label: String, buckets: inout [Int]) async throws -> [Float]? {
        // Nothing to say (only punctuation / unknown symbols): skip it.
        guard chunkWords.contains(where: { $0.kind == .word && !$0.phonemes.isEmpty }) else { return nil }
        let rawIds = KokoroPhonemeTable.tokenIds(forWords: chunkWords)
        guard !rawIds.isEmpty else { return nil }

        // Real hexgrad/Kokoro convention (confirmed from
        // `kokoro/pipeline.py`'s own "<bos>, token, <eos>" comment --
        // see this file's header) -- boundary token `0` at both ends,
        // then pad with that SAME token id out to the smallest
        // available duration bucket that fits.
        let boundaryIds = [0] + rawIds + [0]
        guard let bucket = PipelineConstants.durationTokenSizes.sorted().first(where: { $0 >= boundaryIds.count }) else {
            throw NSError(domain: "KokoroCoreMLNarrationEngine", code: 11, userInfo: [NSLocalizedDescriptionKey: "A chunk of \(boundaryIds.count) tokens (incl. boundary tokens) is longer than the largest available duration bucket (\(PipelineConstants.durationTokenSizes.max() ?? 0)) -- this shouldn't happen given wordChunkTokenBudget, but the chunk's exact word boundaries can occasionally land oddly; this is a real limit, not a bug to silently paper over."])
        }
        let paddingCount = bucket - boundaryIds.count
        let inputIds = (boundaryIds + Array(repeating: 0, count: paddingCount)).map { Int32($0) }
        let attentionMask = (Array(repeating: Int32(1), count: boundaryIds.count) + Array(repeating: Int32(0), count: paddingCount))

        // StyleTTS2-lineage row-index convention, indexed by the
        // padded-with-boundary-tokens count.
        let refS = styles.row(boundaryIds.count - 1)

        Self.debugLog("\(label): about to run duration bucket t\(bucket) (\(boundaryIds.count) tokens incl. boundaries)")
        let box = UncheckedSendableBox(value: (pipeline, inputIds, attentionMask, refS, speed))
        do {
            let result = try await Task.detached(priority: .userInitiated) { () -> UncheckedSendableBox<SynthesisResult> in
                let (pipeline, inputIds, attentionMask, refS, speed) = box.value
                let synthesized = try pipeline.synthesize(inputIds: inputIds, attentionMask: attentionMask, refS: refS, speed: speed)
                return UncheckedSendableBox(value: synthesized)
            }.value.value
            Self.debugLog("\(label): \(rawIds.count) phoneme token(s) -> bucket \(result.bucketSeconds)s -> \(result.audio.count) sample(s) = \(String(format: "%.1f", Double(result.audio.count) / Self.sampleRate))s audio (\(String(format: "%.2f", result.wallTimeSeconds))s wall time)")
            if AppConfig.logAudioTimings {
                let audioSeconds = Double(result.audio.count) / Self.sampleRate
                let t = result.timings
                let other = max(result.wallTimeSeconds - t.total, 0)
                let durationUnits = PipelineConstants.cpuOnlyDurationTokenLengths.contains(result.durationTokenLength) ? "CPU" : "GPU"
                func f(_ x: Double) -> String { String(format: "%.2f", x) }
                let newGeneratorLength = seenGeneratorLengths.insert(result.xPreExpectedTime).inserted
                timingTotals.add(result, newGeneratorLength: newGeneratorLength)
                audioTimingLog("\(label): \(boundaryIds.count) tokens, \(String(format: "%.1f", audioSeconds)) s audio in \(f(result.wallTimeSeconds)) s (\(f(audioSeconds > 0 ? result.wallTimeSeconds / audioSeconds : 0)) s per audio s): duration model t\(result.durationTokenLength) on \(durationUnits) \(f(t.durationCoreML)), f0 \(f(t.f0ntrainCoreML)) [opening models \(f(t.modelOpen)), prediction \(f(t.f0Predict))], decoder \(f(t.decoderPre)) [prediction \(f(t.decoderPrePredict))], harmonic source in Swift \(f(t.hnsfSwift)) (overlapped with decoder \(f(t.decoderPreHnsfOverlap))), generator \(f(t.generatorCoreML)) [input prep in Swift \(f(t.generatorPrep)), prediction \(f(t.generatorPredict))], alignment \(f(t.alignment)), matrix \(f(t.matrixOps)), padding \(f(t.padding)), trim \(f(t.trim)), unaccounted \(f(other)); generator length \(result.xPreExpectedTime) frames, \(newGeneratorLength ? "NEW this launch" : "seen before"); time bucket \(result.bucketSeconds) s")
            }
            buckets.append(result.bucketSeconds)
            return result.audio
        } catch PipelineError.modelContractMismatch(let message) where message.contains("exceed the flexible program") && chunkWords.count > 1 {
            let mid = Self.retrySplitPoint(chunkWords)
            print("[FamilyRoadShow/KokoroCoreML] \(label): \(message) -- splitting \(chunkWords.count) words into \(mid) + \(chunkWords.count - mid) and retrying")
            let first = try await synthesizeChunk(Array(chunkWords[..<mid]), pipeline: pipeline, styles: styles, speed: speed, label: label + "a", buckets: &buckets)
            let second = try await synthesizeChunk(Array(chunkWords[mid...]), pipeline: pipeline, styles: styles, speed: speed, label: label + "b", buckets: &buckets)
            return (first ?? []) + Self.silence(seconds: Self.pause(after: Array(chunkWords[..<mid]))) + (second ?? [])
        }
    }

    /// True when a rendered chunk holds no audible speech, or is much shorter than its words could be said in
    /// (under 0.06 s per spoken word): the model sometimes returns nothing without raising an error.
    private static func isSilentOrTooShort(_ samples: [Float], chunk: [KokoroG2P.Word]) -> Bool {
        let spoken = chunk.filter { $0.kind == .word && !$0.phonemes.isEmpty }.count
        guard spoken > 0 else { return false }
        let peak = samples.reduce(Float(0)) { max($0, abs($1)) }
        if peak < 0.005 { return true }
        return Double(samples.count) / sampleRate < Double(spoken) * 0.06
    }

    /// Where to cut a chunk that overflowed the 30 s limit: at the
    /// sentence end or comma nearest the middle (searching the middle
    /// half), else exactly the middle. Always leaves both halves non-empty.
    private static func retrySplitPoint(_ items: [KokoroG2P.Word]) -> Int {
        let middle = items.count / 2
        let lower = max(items.count / 4, 1)
        let upper = max(min(items.count * 3 / 4, items.count - 1), lower)
        for enders in [strongEnders, weakEnders] {
            var best: Int?
            for index in lower...upper where isPunctuation(items[index - 1], in: enders) {
                if best == nil || abs(index - middle) < abs(best! - middle) { best = index }
            }
            if let best { return best }
        }
        return max(min(middle, items.count - 1), 1)
    }

    private static func fileSizeKB(at url: URL) -> Double? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let bytes = attributes[.size] as? UInt64 else { return nil }
        return Double(bytes) / 1024
    }

    /// The tiny, fixed `SourceModuleHnNSF.l_linear` weights (9 floats +
    /// bias) the harmonic-source stage needs -- extracted once from the
    /// real PyTorch checkpoint by mattmireles/kokoro-coreml's own export
    /// tooling and bundled as plain JSON (not re-derived or hand-typed
    /// here) so its provenance stays traceable back to that exact file.
    private struct HnsfWeights: Decodable {
        let linearWeights: [Float]
        let linearBias: Float
        enum CodingKeys: String, CodingKey {
            case linearWeights = "linear_weights"
            case linearBias = "linear_bias"
        }
    }

    /// Discovers the bundled Core ML packages and compiles the
    /// multifunction ones (real work -- see this type's own doc comment),
    /// caching the result after the first success. `compiledModelCache`
    /// points at a durable Application Support subdirectory specifically
    /// so that compile cost is paid once across the app's lifetime, not
    /// once per launch -- see `KokoroPipeline.init`'s own doc comment on
    /// why this matters.
    private func loadPipelineIfNeeded() async throws -> KokoroPipeline {
        if let cachedPipeline { return cachedPipeline }

        guard let modelsDirectory = Bundle.main.url(forResource: "KokoroCoreML", withExtension: nil) else {
            throw NSError(domain: "KokoroCoreMLNarrationEngine", code: 1, userInfo: [NSLocalizedDescriptionKey: "KokoroCoreML isn't bundled into this build — check project.yml's KokoroCoreML `type: folder` resource entry and that FamilyRoadShow/Resources/NarrationModel/KokoroCoreML actually exists on disk before building."])
        }
        let hnsfURL = modelsDirectory.appendingPathComponent("hnsf_weights.json")
        guard let hnsfData = try? Data(contentsOf: hnsfURL) else {
            throw NSError(domain: "KokoroCoreMLNarrationEngine", code: 2, userInfo: [NSLocalizedDescriptionKey: "hnsf_weights.json is missing from Resources/NarrationModel/KokoroCoreML."])
        }
        let hnsf = try JSONDecoder().decode(HnsfWeights.self, from: hnsfData)

        let supportDirectory = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        let compiledModelCache = supportDirectory.appendingPathComponent("KokoroCoreMLCompiled", isDirectory: true)
        try? FileManager.default.createDirectory(at: compiledModelCache, withIntermediateDirectories: true)

        let box = UncheckedSendableBox(value: (modelsDirectory, hnsf.linearWeights, hnsf.linearBias, compiledModelCache))
        let pipeline = try await Task.detached(priority: .userInitiated) { () -> UncheckedSendableBox<KokoroPipeline> in
            let (modelsDirectory, weights, bias, cache) = box.value
            let built = try KokoroPipeline(
                modelsDirectory: modelsDirectory,
                linearWeights: weights,
                linearBias: bias,
                compiledModelCache: cache
            )
            return UncheckedSendableBox(value: built)
        }.value.value

        cachedPipeline = pipeline
        return pipeline
    }

    /// Loads the bundled `voices.safetensors` (see this file's
    /// header) -- `MLX.loadArrays(url:)` only, no MLX
    /// compute. Callers should always pass the real selected voice (see
    /// `renderFragment`, which passes `KokoroCoreMLVoicePreference
    /// .selected.rawValue`); `nil` is only a defensive fallback for a
    /// bundle somehow missing that exact key, and prefers `af_heart`
    /// (the real default, see `Voice`) over whatever name sorts first.
    private func loadVoicePacksIfNeeded(voiceName: String? = nil) async throws -> (packs: [String: MLXArray], name: String) {
        if let cachedVoicePacks, let cachedDefaultVoiceName {
            return (cachedVoicePacks, voiceName ?? cachedDefaultVoiceName)
        }
        guard let bundleDirectory = Bundle.main.url(forResource: "Kokoro-82M", withExtension: nil) else {
            throw NSError(domain: "KokoroCoreMLNarrationEngine", code: 3, userInfo: [NSLocalizedDescriptionKey: "Kokoro-82M isn't bundled into this build — voices.safetensors lives in Resources/NarrationModel/Kokoro-82M."])
        }
        let voicesURL = bundleDirectory.appendingPathComponent("voices.safetensors")
        guard FileManager.default.fileExists(atPath: voicesURL.path) else {
            throw NSError(domain: "KokoroCoreMLNarrationEngine", code: 4, userInfo: [NSLocalizedDescriptionKey: "voices.safetensors is missing from Resources/NarrationModel/Kokoro-82M."])
        }
        let voicePacks = try MLX.loadArrays(url: voicesURL)
        let preferredDefault: String? = voicePacks[Voice.afHeart.rawValue] != nil ? Voice.afHeart.rawValue : voicePacks.keys.sorted().first
        guard let defaultVoiceName = preferredDefault else {
            throw NSError(domain: "KokoroCoreMLNarrationEngine", code: 5, userInfo: [NSLocalizedDescriptionKey: "voices.safetensors has no voices in it."])
        }
        cachedVoicePacks = voicePacks
        cachedDefaultVoiceName = defaultVoiceName
        return (voicePacks, voiceName ?? defaultVoiceName)
    }

    /// Writes plain `[Float]` samples (what `SynthesisResult.audio`
    /// already is) to an audio file at `url`.
    private static func writeAudioFile(samples: [Float], sampleRate: Double, to url: URL) throws {
        guard let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: sampleRate, channels: 1, interleaved: false) else {
            throw NSError(domain: "KokoroCoreMLNarrationEngine", code: 20, userInfo: [NSLocalizedDescriptionKey: "Could not create an audio format for the generated samples."])
        }
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)) else {
            throw NSError(domain: "KokoroCoreMLNarrationEngine", code: 21, userInfo: [NSLocalizedDescriptionKey: "Could not allocate a buffer for the generated samples."])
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
            print("KokoroCoreMLNarrationEngine: playback failed: \(error)")
            playQueue = []
            playingFragmentIndex = nil
            playingFragmentTotal = nil
            let finished = onSpeechFinished
            onSpeechFinished = nil
            finished?()
        }
    }

    func stopSpeaking() {
        generation += 1
        onSpeechFinished = nil
        playQueue = []
        segmentDurations = []
        player?.stop()
        player = nil
        isSpeaking = false
        isPaused = false
        isPreparing = false
        preparingEstimatedFinish = nil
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

extension KokoroCoreMLNarrationEngine: AVAudioPlayerDelegate {
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            guard self.player === player else { return }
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
