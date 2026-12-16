import XCTest
import AVFoundation
import UIKit
@testable import FamilyRoadShow

// MARK: - Narration passage test: paste a passage, hear it through the app's voice engine
//
// For checking pronunciation, pacing or odd behaviour in the narration without replaying a whole story.
//
// How to use:
//  1. Open `NarrationPassage.txt` (next to this file in FamilyRoadShowLocalTests) and paste your passage over
//     everything in it. Plain text, no quotes to escape. A blank line starts a new fragment, which is how the
//     app hands the voice a chapter (one story fragment at a time).
//  2. Choose the `FamilyRoadShowLocalTests` scheme and your iPhone as the destination. Run on the phone: the AI voice
//     needs its GPU, and you need to hear it. Keep the phone unlocked.
//  3. Open the Test Navigator and click the diamond next to `testPlayPassage` (or `testPlayPassageWithAppleVoice`).
//     The passage is played aloud and the test ends when it finishes.
//
// It uses the voice and speed you chose in Settings (the app's own settings, since the test runs inside the app), or
// the engine named in `engineOverride` below. The console shows `NARRATION TEST:` lines: the fragment count, "preparing
// fragment n of m", how many seconds passed before the first sound, and the total time.
//
// "Re-render": the app saves narration audio by its text, so replaying the same passage would not reflect pronunciation
// changes you just built. With `rerender = true` all saved narration (for every story on the phone) is deleted before
// each run, and it is made again the next time you listen. Set it to false to test how fast a replay starts.

@MainActor
final class NarrationPassageTests: XCTestCase {

    /// nil = whatever voice is selected in the app's Settings.
    private let engineOverride: NarrationEngineKind? = nil
    /// A blank line starts a new fragment. Set to false to play the whole passage as one fragment.
    private let splitOnBlankLines = true
    /// Delete saved narration before playing (see the note above).
    private let rerender = true
    /// The test fails if the passage has not finished by then.
    private let timeoutMinutes = 30.0
    /// Print the sounds (IPA) the voice is given for every word the dictionary did not know, i.e. words read from a
    /// spelling guess. A mispronounced word is usually in this list. Set `logAllWordSounds` for every word.
    private let logSpellingGuesses = true
    private let logAllWordSounds = false
    /// How the end of a question is lifted in the AI voice: pitch rise in semitones by the last instant of the question,
    /// spread over the last `questionRiseSeconds` of speech. 0 semitones = off (what you heard before). Typical
    /// questions rise about 3-6; try 3, 4, 6 and 0.25-0.4 s and tell me which sounds right.
    private var questionRiseSemitones = 4.0
    private var questionRiseSeconds = 0.40
    /// Curve of the rise (1 = straight ramp, 2-3 = flat then steep at the end) and a dip in semitones before the rise.
    private var questionRiseExponent = 1.0
    private var questionRiseDip = 0.0
    /// An intonation symbol before "?" (rising "\u{2197}", falling "\u{2198}", level "\u{2192}"). It had no audible effect; keep "".
    private let questionMarker = ""
    /// Dialogue tags: true = a quote that ends in a comma is spoken in one pass with its tag ("Stay close," Jim said) and
    /// with the quote that carries on after it; false = the tag is a separate, quieter, lower piece (the old way).
    private var joinDialogueTags = true

    func testPlayPassage() async throws {
        try await playPassage()
    }

    /// The same passage with Apple's built-in voice, for comparison with the AI voice.
    func testPlayPassageWithAppleVoice() async throws {
        try await playPassage(using: .apple)
    }

    /// Plays the same few questions in five rounds with different shapes of pitch lift at the end of each question (the
    /// console announces each round: "NARRATION TEST: ===="). Tell me which round sounds most like a question. This
    /// ignores NarrationPassage.txt.
    func testQuestionRiseVariants() async throws {
        let questions = [
            "Scrubber Four loses pressure at midday. Cause?",
            "\u{201C}And if you replace the compressor?\u{201D} she asked.",
            "Is the compressor broken?",
            "\u{201C}Are you coming with me?\u{201D}",
        ]
        // (name, semitones, seconds, curve exponent, dip)
        let rounds: [(String, Double, Double, Double, Double)] = [
            ("A: no lift", 0, 0.4, 1, 0),
            ("B: straight ramp +4 over 0.4 s (best so far)", 4, 0.4, 1, 0),
            ("C: late steep rise +6 over 0.5 s", 6, 0.5, 2, 0),
            ("D: late steep rise +6 over 0.5 s, dip 2 first", 6, 0.5, 2, 2),
            ("E: very late rise +9 over 0.6 s, dip 3 first", 9, 0.6, 3, 3),
        ]
        for (name, semitones, seconds, exponent, dip) in rounds {
            log("==== round \(name) ====")
            questionRiseSemitones = semitones
            questionRiseSeconds = seconds
            questionRiseExponent = exponent
            questionRiseDip = dip
            try await playPassage(segments: questions)
        }
    }

    /// Plays NarrationPassage.txt twice: first with the dialogue tags as separate pieces (the old way), then joined to
    /// their quotes (the new way). The console announces each round. Tell me which sounds right.
    func testDialogueTagFlowComparison() async throws {
        for (name, join) in [("A: tag as a separate piece (old)", false), ("B: tag joined to its quote (new)", true)] {
            log("==== round \(name) ====")
            joinDialogueTags = join
            try await playPassage()
        }
    }

    // MARK: -

    private func playPassage(using kind: NarrationEngineKind? = nil, segments givenSegments: [String]? = nil) async throws {
        let segments = try givenSegments ?? loadSegments()
        XCTAssertFalse(segments.isEmpty, "NarrationPassage.txt is empty. Paste a passage into it.")
        guard !segments.isEmpty else { return }

        // The engine is chosen when VoiceController is created, so set the selection first and put it back afterwards.
        let previousMarker = KokoroPhonemeTable.questionMarker
        KokoroPhonemeTable.questionMarker = questionMarker
        defer { KokoroPhonemeTable.questionMarker = previousMarker }
        typealias Rise = KokoroCoreMLNarrationEngine.QuestionRise
        let previousRise = (Rise.semitones, Rise.seconds, Rise.exponent, Rise.dip)
        (Rise.semitones, Rise.seconds, Rise.exponent, Rise.dip) = (questionRiseSemitones, questionRiseSeconds, questionRiseExponent, questionRiseDip)
        defer { (Rise.semitones, Rise.seconds, Rise.exponent, Rise.dip) = previousRise }
        let previousJoin = KokoroCoreMLNarrationEngine.DialogueFlow.joinTags
        KokoroCoreMLNarrationEngine.DialogueFlow.joinTags = joinDialogueTags
        defer { KokoroCoreMLNarrationEngine.DialogueFlow.joinTags = previousJoin }
        let previous = NarrationPreference.selected
        if let chosen = kind ?? engineOverride { NarrationPreference.selected = chosen }
        defer { NarrationPreference.selected = previous }
        let engineTitle = NarrationPreference.selected.title

        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .spokenAudio)
        try session.setActive(true)
        UIApplication.shared.isIdleTimerDisabled = true
        defer { UIApplication.shared.isIdleTimerDisabled = false }

        if rerender { NarrationCache.clearAll() }

        if logSpellingGuesses || logAllWordSounds {
            for segment in segments {
                for word in KokoroG2P.phonemize(segment) where word.kind == .word && (logAllWordSounds || !word.fromDictionary) {
                    let sounds = KokoroPhonemeTable.ipaString(for: word.phonemes)
                    log("sounds: \(word.text) -> \(sounds)\(word.fromDictionary ? "" : "   (spelling guess)")")
                }
            }
        }

        let voice = VoiceController()
        let characters = segments.reduce(0) { $0 + $1.count }
        log("voice: \(engineTitle), \(segments.count) fragment(s), \(characters) characters, re-render: \(rerender)")

        let finished = expectation(description: "narration finished")
        let start = Date()
        var firstSound: TimeInterval?
        var lastState = ""

        // Watches the engine's state and logs each change, since the engine reports it through the voice controller.
        let watcher = Task { @MainActor in
            while !Task.isCancelled {
                var state = "idle"
                if voice.isPreparing {
                    if let index = voice.preparingFragmentIndex, let total = voice.preparingFragmentTotal {
                        state = "preparing fragment \(index) of \(total)"
                    } else {
                        state = "preparing"
                    }
                } else if voice.isSpeaking {
                    if firstSound == nil { firstSound = Date().timeIntervalSince(start) }
                    if let index = voice.playingFragmentIndex, let total = voice.playingFragmentTotal {
                        state = "playing fragment \(index) of \(total)"
                    } else {
                        state = "playing"
                    }
                }
                if state != lastState {
                    lastState = state
                    log("\(String(format: "%6.1f", Date().timeIntervalSince(start))) s  \(state)")
                }
                try? await Task.sleep(nanoseconds: 200_000_000)
            }
        }

        voice.speak(segments) { finished.fulfill() }
        await fulfillment(of: [finished], timeout: timeoutMinutes * 60)
        watcher.cancel()
        voice.stopSpeaking()

        let total = Date().timeIntervalSince(start)
        let summary = """
        voice: \(engineTitle)
        fragments: \(segments.count), characters: \(characters)
        first sound after: \(firstSound.map { String(format: "%.1f s", $0) } ?? "never")
        total time: \(String(format: "%.1f s", total))
        """
        log("finished\n\(summary)")
        let attachment = XCTAttachment(string: summary)
        attachment.name = "narration-test-summary"
        attachment.lifetime = .keepAlways
        add(attachment)

        XCTAssertNotNil(firstSound, "The voice never started speaking.")
    }

    private func loadSegments() throws -> [String] {
        let bundle = Bundle(for: NarrationPassageTests.self)
        guard let url = bundle.url(forResource: "NarrationPassage", withExtension: "txt") else {
            throw XCTSkip("NarrationPassage.txt is not in the test bundle. Run xcodegen generate and build again.")
        }
        let text = try String(contentsOf: url, encoding: .utf8)
            .replacingOccurrences(of: "\r\n", with: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return [] }
        guard splitOnBlankLines else { return [text] }
        return text
            .components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private func log(_ message: String) {
        print("NARRATION TEST: \(message)")
    }
}
