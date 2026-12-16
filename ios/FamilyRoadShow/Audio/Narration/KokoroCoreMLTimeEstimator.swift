import Foundation

/// Predicts how long `KokoroCoreMLNarrationEngine` will take to render
/// text, so Audio Mode can show a "time left" countdown while a chapter
/// is being prepared (see `NarrationEngine.preparingEstimatedFinish`).
///
/// The constants come from the on-device run logs of 2026-10-04 (real
/// iPhone, 8 GB, voice `am_michael`, speed 1.0, chunk budget 382):
///
///  - ~6.2 phoneme tokens per word (1616 tokens / 260 words, 1807 / 287,
///    2434 / 392 -- all within 1%).
///  - Warm chunk wall time is linear in tokens: 168 tokens -> 1.41 s,
///    293 -> 2.18 s, ~380 -> 2.5-2.7 s, i.e. ~0.47 s per chunk plus
///    ~0.0056 s per token. That predicts the fully-warm 392-word
///    fragment to within ~0.3 s (17.2 s vs 17.47 s actual).
///  - The first time a process uses each time-bucket variant (3/7/10/15/
///    30 s) costs an extra ~3-4 s (30 s: +3.9 s; 7 s: +3.5 s; 10 s:
///    +3.5 s; 15 s: +2.9 s), once per app launch.
///  - ~0.3 s per fragment of non-chunk overhead (file write etc).
///  - ~0.0665 s of audio per token at speed 1.0, which decides which
///    bucket a chunk lands in.
///
/// RECALIBRATED Nov 14, 2026 from the `[FamilyRoadShow/AudioTiming]` log of a
/// real iPhone (8 GB, two fragments, 255 and 261 words, 209 s of audio,
/// 127 s of rendering). The Oct 4 constants above predicted 31 s for that
/// narration; it took 127 s, so the countdown ran out after a quarter of the
/// wait and "Almost done" sat on screen for about 100 s. Measured now:
///
///  - ~5.9 phoneme tokens per word (1491 tokens / 255 words, 1555 / 261).
///  - A chunk costs ~0.9 s plus ~0.030 s per token (generator-bound: the
///    generator is 75-90% of every chunk; the duration model is under 1%,
///    even on the CPU). That is about 0.6 s of rendering per second of audio.
///  - Chunks are far smaller than the 382-token budget: dialogue and tags
///    are their own chunks, so 255 words became 13 chunks of ~115 tokens
///    (`typicalChunkFill`), and each chunk pays the fixed cost.
///  - The first narration after launch pays about 10 s of one-off costs
///    (a few chunks with an extra 2-3 s, mostly in the f0 stage).
///  - ~1.5 s per fragment of non-chunk overhead.
///
/// RECALIBRATED Nov 16, 2026, after the narration moved to the fixed-length generators on the CPU
/// (`AppConfig.preferFixedLengthGenerators`; see other/narration-speed-investigation-v1.md). From the
/// `[FamilyRoadShow/AudioTiming]` log of a real iPhone 16 Pro (iOS 27.2.1, Debug build, so a shipped build can only be
/// faster): 5 fragments, 1846 words, 673 s of audio. The Nov 14 constants predicted 435 s; rendering took 61 s
/// (0.09 s per audio second, was about 0.6), and playback started 66.5 s after the request (5 s of that was the
/// intro music finishing). Measured now:
///
///  - ~5.55 phoneme tokens per word (10246 tokens / 1846 words; 5.4 to 5.7 per fragment).
///  - ~0.063 s of audio per token (601 s / 9612 tokens).
///  - Warm rendering is ~0.0045 s per token plus ~0.05 s per chunk, and almost nothing per fragment (0.0 to 0.1 s
///    in four of five fragments). The generator is still most of it, but on the CPU it is about 0.07 s per audio
///    second instead of 0.4 to 0.5.
///  - Chunks average ~158 tokens (65 chunks for 10246 tokens), 41% of the 382 budget (`typicalChunkFill`).
///  - The first narration after launch pays about 10.6 s of one-off model opening (5 time buckets, plus the
///    duration and f0 models for each size): 20.8 s for the first fragment against ~9.3 s warm.
///    `coldPipelineLoadSeconds` now carries that whole one-off cost, and `coldBucketPenalty` is only the small
///    remainder for a bucket first used later.
///  - Replaying the log through the estimator gives a start estimate of ~64 s (actual 61 s) and
///    ~44 / 30 / 19 / 10 s left after each fragment (actual 40 / 29 / 19 / 9 s).
///
/// WHICH CONSTANTS APPLY (Nov 16, evening): the fixed-length-on-CPU path exists only on iOS 27 and later
/// (`AppConfig.usesFixedLengthGenerators`), so the Nov 16 values above are used there. Earlier iOS keeps the 1.2
/// generator path (flexible, on the GPU) and so gets back the exact 1.2 values (the Nov 14 recalibration, which is what
/// shipped). Those were measured on a phone where the GPU path was slow (0.6 s per audio second); if the GPU path is fast
/// on earlier iOS the estimate runs long (the self-calibration can only halve it), which is the safe direction. Re-measure
/// on a phone with iOS 18 to 26 and fit `flexibleOnGPU` from its log.
///
/// `coldPipelineLoadSeconds` before Nov 16 was an assumption (building `KokoroPipeline` on first use after
/// launch happens before the logged `generation_start`). The estimator also self-calibrates: after each fragment it
/// compares actual to predicted time and scales the remaining estimate
/// (clamped), so a slower or faster device corrects itself after the
/// first fragment instead of needing different constants.
struct KokoroCoreMLTimeEstimator {
    // tokensPerWord and fullChunkFill were re-estimated (not re-measured)
    // when punctuation tokens and sentence-aligned chunk splits were added:
    // each mark adds ~1 token (~1 per 7 words), and chunks now end at
    // sentence boundaries, so they fill ~88% of the budget instead of ~99%.
    // The estimator's self-calibration absorbs any error; replace both from
    // the next on-device logs.
    //
    // Two sets of constants, because the cost of a chunk depends on how the generator runs:
    //  - `fixedLengthOnCPU`: the fixed-length generators on the CPU (iOS 27 and later, `AppConfig.usesFixedLengthGenerators`),
    //    measured Nov 16, 2026.
    //  - `flexibleOnGPU`: the flexible generator on the GPU, the 1.2 behavior (earlier iOS). These are EXACTLY the values
    //    that shipped in 1.2 (the Nov 14 recalibration), not re-measured.
    // `Constants.forThisDevice` picks the set once, when the estimator is created.
    struct Constants {
        var tokensPerWord: Double
        var audioSecondsPerToken: Double
        var secondsPerToken: Double
        var secondsPerChunk: Double
        var secondsPerFragment: Double
        var coldBucketPenalty: Double
        var coldPipelineLoadSeconds: Double
        /// Average chunk size as a share of the token budget, used to count chunks for the per-chunk cost. Much lower than
        /// `fullChunkFill` because dialogue, dialogue tags and short sentences are chunks of their own.
        var typicalChunkFill: Double

        /// Nov 16, 2026 log: 65 chunks of ~158 tokens for 1846 words.
        static let fixedLengthOnCPU = Constants(
            tokensPerWord: 5.6, audioSecondsPerToken: 0.063, secondsPerToken: 0.0045, secondsPerChunk: 0.05,
            secondsPerFragment: 0.3, coldBucketPenalty: 0.5, coldPipelineLoadSeconds: 10.0, typicalChunkFill: 0.41)

        /// Release 1.2 (Nov 14 recalibration, flexible generator on the GPU): 13 chunks of ~115 tokens for 255 words.
        static let flexibleOnGPU = Constants(
            tokensPerWord: 5.9, audioSecondsPerToken: 0.0665, secondsPerToken: 0.030, secondsPerChunk: 0.9,
            secondsPerFragment: 1.5, coldBucketPenalty: 3.0, coldPipelineLoadSeconds: 1.0, typicalChunkFill: 0.30)

        static var forThisDevice: Constants {
            AppConfig.usesFixedLengthGenerators ? fixedLengthOnCPU : flexibleOnGPU
        }
    }

    /// The set in use, chosen when the estimator is created.
    let constants = Constants.forThisDevice
    /// Used by the engine to size warm-up text; follows the same choice.
    static var audioSecondsPerToken: Double { Constants.forThisDevice.audioSecondsPerToken }

    static let timeBuckets = [3, 7, 10, 15, 30]
    /// Typical chunk size as a share of the token budget (see note above).
    static let fullChunkFill = 0.88

    /// Time-bucket variants already used in this process (warm).
    private(set) var seenBuckets: Set<Int> = []
    private(set) var pipelineLoaded = false
    /// Actual/predicted, smoothed. 1.0 = the constants above are right.
    private(set) var scale = 1.0

    /// Predicted seconds for each fragment, in order, given its word
    /// count, including the one-time cold costs the fragments will hit
    /// (simulated forward, so only the first fragment to use a bucket pays
    /// for it). Already multiplied by the current `scale`.
    func predict(wordCounts: [Int], speed: Float, chunkTokenBudget: Int) -> [Double] {
        var buckets = seenBuckets
        var loaded = pipelineLoaded
        return wordCounts.map { words in
            let raw = Self.rawSeconds(
                words: words,
                speed: Double(speed),
                chunkTokenBudget: chunkTokenBudget,
                constants: constants,
                seenBuckets: &buckets,
                pipelineLoaded: &loaded
            )
            return raw * scale
        }
    }

    /// Folds in a finished fragment: remembers which buckets are now warm,
    /// and nudges `scale` toward actual/predicted.
    mutating func record(actualSeconds: Double, predictedSeconds: Double, bucketsUsed: [Int]) {
        seenBuckets.formUnion(bucketsUsed)
        pipelineLoaded = true
        guard predictedSeconds > 0.5, actualSeconds > 0 else { return }
        // `predictedSeconds` already includes `scale`, so the unscaled
        // target is actual / (predicted / scale).
        let target = min(max(actualSeconds / predictedSeconds * scale, 0.5), 2.5)
        scale = 0.5 * scale + 0.5 * target
    }

    /// Folds in warm-up renders (`KokoroCoreMLNarrationEngine.prewarm()`):
    /// those buckets are now warm, so later predictions stop charging the
    /// cold-start penalty for them. Deliberately leaves `scale` alone --
    /// warm-up chunks are throwaway text, not representative of real
    /// fragments.
    mutating func markWarm(buckets: [Int]) {
        seenBuckets.formUnion(buckets)
        pipelineLoaded = true
    }

    private static func rawSeconds(
        words: Int,
        speed: Double,
        chunkTokenBudget: Int,
        constants c: Constants,
        seenBuckets: inout Set<Int>,
        pipelineLoaded: inout Bool
    ) -> Double {
        let safeSpeed = max(speed, 0.1)
        let tokens = max(Double(words) * c.tokensPerWord, 1)
        let fullChunkTokens = max(Double(chunkTokenBudget) * fullChunkFill, 1)
        let typicalChunkTokens = max(Double(chunkTokenBudget) * c.typicalChunkFill, 1)
        let chunkCount = max(Int((tokens / typicalChunkTokens).rounded(.up)), 1)
        // The time-bucket guess below still assumes full-size chunks.
        let fullChunkCount = max(Int((tokens / fullChunkTokens).rounded(.up)), 1)
        let tailTokens = max(tokens - Double(fullChunkCount - 1) * fullChunkTokens, 1)

        var seconds = c.secondsPerFragment
        if !pipelineLoaded {
            seconds += c.coldPipelineLoadSeconds
            pipelineLoaded = true
        }
        // Generator cost follows audio length, which follows 1/speed.
        seconds += Double(chunkCount) * c.secondsPerChunk + tokens * c.secondsPerToken / safeSpeed

        var usedBuckets: [Int] = []
        if fullChunkCount > 1 { usedBuckets.append(bucket(forTokens: fullChunkTokens, speed: safeSpeed, audioSecondsPerToken: c.audioSecondsPerToken)) }
        usedBuckets.append(bucket(forTokens: tailTokens, speed: safeSpeed, audioSecondsPerToken: c.audioSecondsPerToken))
        for bucket in Set(usedBuckets) where !seenBuckets.contains(bucket) {
            seconds += c.coldBucketPenalty
            seenBuckets.insert(bucket)
        }
        return seconds
    }

    private static func bucket(forTokens tokens: Double, speed: Double, audioSecondsPerToken: Double) -> Int {
        let audioSeconds = tokens * audioSecondsPerToken / speed
        return timeBuckets.first(where: { Double($0) >= audioSeconds }) ?? timeBuckets.last ?? 30
    }
}
