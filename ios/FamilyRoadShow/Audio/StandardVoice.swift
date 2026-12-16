import Foundation

// MARK: - Standard voice prompts
//
// Everything Audio Mode says that does NOT depend on the story ("What happens next? Select between the
// following options.", "Option one.", the Help text ...) is a *standard prompt*. Standard prompts are the same
// for every story, so their rendered audio is kept apart from the per-story narration cache, in one folder per
// voice with the voice named in both the folder and the file, so it is easy to find, compare and share:
//
//     <Caches>/standardvoice/heart/heart-what-happens-next.caf
//     <Caches>/standardvoice/heart/heart-what-happens-next.txt      (what the clip says, and how it was rendered)
//     <Caches>/standardvoice/heart/heart-option-one.caf
//     ...
//
// The `.txt` next to each clip holds the exact text and render settings the clip was made from. A clip is only
// used when that text matches what the app wants to say now, so rewording a prompt (or changing the speaking
// speed) quietly re-renders it instead of replaying out-of-date audio. When a clip is missing, the engine
// renders it and stores it back here; nothing else has to happen. Later these folders can be copied out of the
// app container and shipped as app resources: a clip shipped that way only needs to be looked up here first.

/// A fixed phrase of Audio Mode. `rawValue` is the name used in the file name ("what-happens-next" ->
/// "heart-what-happens-next.caf"). The text of each prompt lives here and only here, so what the screen
/// speaks is exactly what `all` pre-renders.
enum StandardVoicePrompt: String, CaseIterable {
    case whatHappensNext = "what-happens-next"
    case howToEnd = "how-to-end"
    case optionOne = "option-one"
    case optionTwo = "option-two"
    case optionThree = "option-three"
    case whichOption = "which-option"
    case didntCatch = "didnt-catch"
    case help = "help"
    case noOptions = "no-options"
    case generationFailed = "generation-failed"
    case generating = "generating"
    case generatingOpening = "generating-opening"
    case gettingEndings = "getting-endings"
    case leaveItHere = "leave-it-here"
    case storyComplete = "story-complete"
    // Spoken back right after a command is recognised ("OK, generating option one.", "Playing that again." ...).
    case generatingOptionOne = "generating-option-one"
    case generatingOptionTwo = "generating-option-two"
    case generatingOptionThree = "generating-option-three"
    case endingOptionOne = "ending-option-one"
    case endingOptionTwo = "ending-option-two"
    case endingOptionThree = "ending-option-three"
    case okOptionsAgain = "ok-options-again"
    case okHelp = "ok-help"
    case okPlayAgain = "ok-play-again"
    case okPlayChapter = "ok-play-chapter"
    case okPlayStory = "ok-play-story"
    case okPause = "ok-pause"
    case okEndStory = "ok-end-story"
    // The story-so-far recap (see `Story.latestRecap`): offered when an unfinished story is opened, and asked for by voice.
    case welcomeBack = "welcome-back"
    case okRecap = "ok-recap"
    // Said at once when a recap is asked for, while the recap itself is still being rendered.
    case okJustAMoment = "ok-just-a-moment"
    case noRecapYet = "no-recap-yet"
    case helpWithRecap = "help-with-recap"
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
        case .whatHappensNext: return "What happens next? Select between the following options."
        case .howToEnd: return "How do you want to end the story? Select between the following options."
        case .optionOne: return "Option one."
        case .optionTwo: return "Option two."
        case .optionThree: return "Option three."
        case .whichOption: return "Which option do you want? You can also say Help if you need more help."
        case .didntCatch: return "I didn't catch that. Which option do you want? You can say one, two or three, or say Help."
        case .help: return Self.helpText
        case .noOptions: return "Sorry, I don't have any options for the story right now. You can say Help, or say Pause it here to come back later."
        case .generationFailed: return "Sorry, I couldn't generate that part of the story just now."
        case .generating: return "Stand by. Generating the next part of your story."
        case .generatingOpening: return "Stand by. Generating the start of your story."
        case .gettingEndings: return "Stand by. Getting some suggested endings."
        case .leaveItHere: return "I'll leave it here for now. Tap the mic whenever you're ready, or say Pause it here to come back later."
        case .storyComplete: return "Your story is complete. Great job."
        case .generatingOptionOne: return "OK, generating option one. Stand by."
        case .generatingOptionTwo: return "OK, generating option two. Stand by."
        case .generatingOptionThree: return "OK, generating option three. Stand by."
        case .endingOptionOne: return "OK, ending the story with option one. Stand by."
        case .endingOptionTwo: return "OK, ending the story with option two. Stand by."
        case .endingOptionThree: return "OK, ending the story with option three. Stand by."
        case .okOptionsAgain: return "OK, here are the options again."
        case .okHelp: return "OK, here's what you can say."
        case .okPlayAgain: return "Playing that again."
        case .okPlayChapter: return "Playing the chapter from the beginning."
        case .okPlayStory: return "Playing the story from the beginning."
        case .okPause: return "OK, pausing here. Come back whenever you like."
        case .okEndStory: return "OK, ending the story."
        case .welcomeBack: return "Welcome back! Would you like a quick recap?"
        case .okRecap: return "OK, here's the story so far."
        case .okJustAMoment: return "OK, just a moment."
        case .noRecapYet: return "Sorry, I don't have a recap for this story yet."
        case .helpWithRecap: return Self.helpTextWithRecap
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

    /// "OK, generating option two. Stand by." (or, when the options are ways to end the story, "OK, ending the story with
    /// option two. Stand by.") -- spoken back when the reader picks an option by voice.
    static func choosing(option number: Int, isEnding: Bool) -> StandardVoicePrompt {
        switch (number, isEnding) {
        case (1, false): return .generatingOptionOne
        case (2, false): return .generatingOptionTwo
        case (_, false): return .generatingOptionThree
        case (1, true): return .endingOptionOne
        case (2, true): return .endingOptionTwo
        default: return .endingOptionThree
        }
    }

    /// "Option one." for 1 ... "Option three." for 3.
    static func option(_ number: Int) -> StandardVoicePrompt {
        switch number {
        case 1: return .optionOne
        case 2: return .optionTwo
        default: return .optionThree
        }
    }

    /// Spoken when the reader says "Help." Every command sits in its own paragraph (blank line between) so the
    /// narrator leaves a clear gap after each one -- `KokoroCoreMLNarrationEngine` treats a blank line as a
    /// paragraph break with a real pause, and Apple's synthesizer pauses at one too. The first command is
    /// hearing the options again; there is no "Change the Story" in Audio Mode.
    private static let helpText = """
    You can say: Listen to the Options Again, to hear your choices once more.

    Or say One, Two or Three, to pick an option.

    Play It Again, to hear that once more.

    Play the Chapter Again from the Beginning.

    Play the Whole Story from the Beginning.

    End the Story, when you're finished.

    Or Pause It Here and Come Back Later.

    Say Help anytime to hear this again.
    """

    /// The Help text with the recap command added, spoken instead of `helpText` only when the story has a recap.
    private static let helpTextWithRecap = helpText.replacingOccurrences(
        of: "End the Story, when you're finished.",
        with: "Say Recap, to hear the story so far.\n\nEnd the Story, when you're finished."
    )

    /// Every standard prompt's text, in the order they are most likely to be needed, so the background
    /// pre-render finishes the common ones first.
    static var allTexts: [String] {
        let ordered: [StandardVoicePrompt] = [
            .welcomeBack, .okRecap, .okJustAMoment, .whatHappensNext, .optionOne, .optionTwo, .optionThree, .whichOption, .generating, .generatingOpening, .standBy, .timeLeft30, .timeLeft60, .timeLeft90,
            .generatingOptionOne, .generatingOptionTwo, .generatingOptionThree, .okOptionsAgain, .okPlayAgain, .okPlayChapter, .okPlayStory,
            .okHelp, .okPause, .okEndStory, .theEnd,
            .help, .helpWithRecap, .noRecapYet, .didntCatch, .howToEnd, .gettingEndings, .generationFailed, .noOptions, .leaveItHere, .storyComplete,
            .endingOptionOne, .endingOptionTwo, .endingOptionThree,
            .timeLeft120, .timeLeft150, .timeLeft180, .timeLeft210, .timeLeft240, .timeLeft270, .timeLeft300
        ]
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
        /// "heart-what-happens-next"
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
