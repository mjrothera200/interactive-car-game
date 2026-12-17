import Foundation

// MARK: - Standard voice prompts
//
// Fixed phrases Audio Mode says that do NOT depend on the game ("The End.", "Stand by. Warming up narration." ...) are
// *standard prompts*. Their rendered audio is kept apart from the per-game narration cache, in one folder per voice
// with the voice named in both the folder and the file:
//
//     <Caches>/standardvoice/heart/heart-the-end.caf
//     <Caches>/standardvoice/heart/heart-the-end.txt      (what the clip says, and how it was rendered)
//
// The `.txt` next to each clip holds the exact text and render settings the clip was made from. A clip is only
// used when that text matches what the app wants to say now, so rewording a prompt (or changing the speaking
// speed) quietly re-renders it instead of replaying out-of-date audio.

/// A fixed phrase of Audio Mode. `rawValue` is the name used in the file name ("the-end" -> "heart-the-end.caf").
/// The text of each prompt lives here and only here, so what is spoken is exactly what `allTexts` pre-renders.
enum StandardVoicePrompt: String, CaseIterable {
    // Spoken over the soft music when the story's last part has been narrated.
    case theEnd = "the-end"
    // Spoken while narration is being prepared (see `PreparationAnnouncer`).
    case standBy = "stand-by"
    case timeLeft30 = "time-left-30"
    case timeLeft60 = "time-left-60"
    case timeLeft90 = "time-left-90"
    case timeLeft120 = "time-left-120"
    case timeLeft150 = "time-left-150"
    case timeLeft180 = "time-left-180"
    case timeLeft210 = "time-left-210"
    case timeLeft240 = "time-left-240"
    case timeLeft270 = "time-left-270"
    case timeLeft300 = "time-left-300"

    var text: String {
        switch self {
        case .theEnd: return "The End."
        case .standBy: return "Stand by. Warming up narration."
        case .timeLeft30: return "Thirty seconds left."
        case .timeLeft60: return "One minute left."
        case .timeLeft90: return "One minute thirty seconds left."
        case .timeLeft120: return "Two minutes left."
        case .timeLeft150: return "Two minutes thirty seconds left."
        case .timeLeft180: return "Three minutes left."
        case .timeLeft210: return "Three minutes thirty seconds left."
        case .timeLeft240: return "Four minutes left."
        case .timeLeft270: return "Four minutes thirty seconds left."
        case .timeLeft300: return "Five minutes left."
        }
    }

    /// The announcement for `seconds` left (a multiple of 30 from 30 to 300), if there is one.
    static func timeLeft(seconds: Int) -> StandardVoicePrompt? {
        StandardVoicePrompt(rawValue: "time-left-\(seconds)")
    }

    /// Every standard prompt's text, in the order they are most likely to be needed, so the background
    /// pre-render finishes the common ones first.
    static var allTexts: [String] {
        let ordered: [StandardVoicePrompt] = [.standBy, .timeLeft30, .timeLeft60, .timeLeft90, .theEnd, .timeLeft120, .timeLeft150, .timeLeft180, .timeLeft210, .timeLeft240, .timeLeft270, .timeLeft300]
        return ordered.map { $0.text }
    }

    /// The standard prompt whose text is exactly `segment` (ignoring surrounding whitespace), if any.
    static func matching(_ segment: String) -> StandardVoicePrompt? {
        let trimmed = segment.trimmingCharacters(in: .whitespacesAndNewlines)
        return allCases.first { $0.text == trimmed }
    }
}

/// Where the standard prompts' audio lives, and the lookup/store logic for it.
enum StandardVoiceLibrary {
    /// The top-level folder name inside Caches.
    static let folderName = "standardvoice"

    /// One standard prompt rendered by one voice.
    struct Clip {
        /// Short lowercase voice name used in the folder and file names ("heart").
        let voice: String
        let prompt: StandardVoicePrompt

        var folder: URL { StandardVoiceLibrary.baseDirectory.appendingPathComponent(voice, isDirectory: true) }
        /// "heart-the-end"
        var baseName: String { "\(voice)-\(prompt.rawValue)" }
        var audioURL: URL { folder.appendingPathComponent(baseName + ".caf") }
        var infoURL: URL { folder.appendingPathComponent(baseName + ".txt") }
    }

    static var baseDirectory: URL {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent(folderName, isDirectory: true)
    }

    /// The clip a spoken `segment` stands for, when it is a standard prompt. `voice` is the engine's voice name
    /// ("heart"); it is lowercased and stripped to letters and digits so it is safe in a file name.
    static func clip(forSegment segment: String, voice: String) -> Clip? {
        guard let prompt = StandardVoicePrompt.matching(segment) else { return nil }
        let safe = voice.lowercased().filter { $0.isLetter || $0.isNumber || $0 == "-" }
        guard !safe.isEmpty else { return nil }
        return Clip(voice: safe, prompt: prompt)
    }

    /// The stored audio for `clip`, only if it was rendered from exactly `key` (the text plus the engine's render
    /// settings). A missing, stale or half-written clip gives nil, and the engine renders it again.
    static func existingURL(for clip: Clip, key: String) -> URL? {
        let fm = FileManager.default
        guard fm.fileExists(atPath: clip.audioURL.path),
              let info = try? String(contentsOf: clip.infoURL, encoding: .utf8), info == key else { return nil }
        return clip.audioURL
    }

    /// Where a freshly rendered clip is written. Clears any older audio first and records `key` beside it, so the
    /// audio file only counts as valid once the engine has finished writing it.
    static func destinationURL(for clip: Clip, key: String) -> URL {
        let fm = FileManager.default
        try? fm.createDirectory(at: clip.folder, withIntermediateDirectories: true)
        try? fm.removeItem(at: clip.audioURL)
        try? key.write(to: clip.infoURL, atomically: true, encoding: .utf8)
        return clip.audioURL
    }

    /// Deletes every stored standard clip, for every voice ("Reset Audio"). They are re-rendered on demand.
    static func clearAll() {
        try? FileManager.default.removeItem(at: baseDirectory)
    }
}
