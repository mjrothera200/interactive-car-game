import Foundation
import CryptoKit

/// On-disk cache of rendered narration audio, keyed by BOTH the exact text
/// spoken AND which engine rendered it — one subdirectory per
/// `NarrationEngineKind` (`Narration/soprano/`, `Narration/qwen/`, ...), each
/// keyed inside by a SHA256 of the text. Soprano/Qwen generation is fast
/// once warmed up but nowhere near the "starts before you'd notice" instant
/// of Apple's synthesizer, so replaying something already narrated once —
/// "Play It Again," replaying a chapter, re-entering Audio Mode on a
/// finished story — reads from here instead of paying that synthesis delay
/// a second time.
///
/// Partitioning by engine (rather than one shared directory keyed by text
/// alone, which is how this started) matters specifically because Matt can
/// switch narration engines from Settings mid-story to A/B them: with a
/// single shared cache, switching from Soprano to a new engine would have
/// silently kept replaying SOPRANO's already-cached audio for any fragment
/// narrated before the switch (same text -> same cache key -> a hit,
/// regardless of which engine is actually selected now) rather than ever
/// calling the newly-selected engine at all — exactly the kind of bug that
/// would make "compare two voices" impossible to trust. Per-engine
/// directories mean switching engines always produces that engine's own
/// audio, with no manual cache-clear required just to hear a different
/// voice; `clearAll()` (used by the "Reset Audio" control in Settings >
/// Advanced — see `AdvancedDetailView`) is for forcing a fresh render of
/// the SAME engine, or reclaiming disk space, not a prerequisite for
/// switching voices.
///
/// Lives in Caches, not Application Support like `StoryPersistence`: this is
/// regenerable derived data (the same text, on the same engine, always
/// renders the same audio), so it's fine for iOS to purge it under disk
/// pressure — worst case, the next narration of that text just re-
/// synthesizes and re-caches it.
enum NarrationCache {
    private static func directory(for engine: NarrationEngineKind) -> URL {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = base.appendingPathComponent("Narration", isDirectory: true)
            .appendingPathComponent(engine.rawValue, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// The pronunciation fixes and the spoken-text version, folded into every key, so a clip rendered before a fix ("starring" said as "staring",
    /// Dec 23) is never replayed after it: changing `KokoroPronunciationOverrides` makes every key new.
    private static let pronunciationSignature: String = KokoroPronunciationOverrides.words
        .sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: ";") + ";v\(KokoroTextNormalizer.spokenTextVersion)"

    private static func fileURL(for text: String, engine: NarrationEngineKind) -> URL {
        let digest = SHA256.hash(data: Data((text + "\u{1F}" + pronunciationSignature).utf8))
        let hex = digest.map { String(format: "%02x", $0) }.joined()
        return directory(for: engine).appendingPathComponent("\(hex).caf")
    }

    /// Returns the cached clip for `text` rendered by `engine`, if one has
    /// already been rendered.
    static func url(for text: String, engine: NarrationEngineKind) -> URL? {
        let url = fileURL(for: text, engine: engine)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    /// Where a freshly-rendered clip for `text` on `engine` should be
    /// written so a later call to `url(for:engine:)` finds it.
    static func destinationURL(for text: String, engine: NarrationEngineKind) -> URL {
        fileURL(for: text, engine: engine)
    }

    /// Deletes every cached clip, across every engine — the "Reset Audio"
    /// control in Settings > Advanced uses this so Matt can force a completely
    /// fresh render (of whichever engine is currently selected) rather
    /// than replaying whatever happens to already be on disk. Safe to
    /// call even if nothing's cached yet.
    static func clearAll() {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        try? FileManager.default.removeItem(at: base.appendingPathComponent("Narration", isDirectory: true))
    }
}
