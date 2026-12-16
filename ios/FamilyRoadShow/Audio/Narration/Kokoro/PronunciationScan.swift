import Foundation

/// One word the narration voice did not take straight from the dictionary, found in a story by `PronunciationScan`.
struct PronunciationFinding: Equatable {
    /// The word as the lookup saw it (lowercase).
    let word: String
    /// The kind of handling, as a short category to filter on: "spelling guess", "possessive", "un- prefix", "compound"
    /// or "derived" (see `PronunciationScan.category(of:)`).
    let how: String
    /// The pieces for the built-from-pieces kinds ("basket" for a possessive, "water + line" for a compound); empty for
    /// a spelling guess.
    let detail: String
    let story: String
    /// The first eight characters of the story's id, to tell two stories with the same title apart.
    let storyID: String
    /// The part's number in the story, counting from 1 across chapters.
    let part: Int
    /// How many times the word turns up in this story (one row per word per story).
    let timesInStory: Int
    /// The first sentence of the story that uses the word, as written.
    let sentence: String
}

/// Settings > Advanced > Pronunciation Scan (shown only while `AppConfig.showPronunciationScan` is on).
///
/// Runs the narration voice's word lookup (`KokoroG2P.phonemize`) over every story in the library, one sentence at a time,
/// and records each word that was not taken straight from the dictionary, so a mispronounced word can be found without
/// listening to every story. The result goes out as a CSV: `word, how, story, story_id, part, times_in_story, sentence`.
/// The sentence column is meant to be pasted into a test. Nothing is spoken, changed or sent anywhere.
enum PronunciationScan {
    /// A story reduced to what the scan needs (also what the tests build, since a full `Story` is heavy).
    struct Source {
        let title: String
        let id: String
        /// The text of each part, in order, across chapters.
        let parts: [String]
    }

    struct Result {
        var findings: [PronunciationFinding] = []
        var stories = 0
        var parts = 0
        var sentences = 0

        var uniqueWords: Int { Set(findings.map(\.word)).count }
        var spellingGuesses: Int { findings.filter { $0.how == PronunciationScan.spellingGuessLabel }.count }
        var builtFromPieces: Int { findings.count - spellingGuesses }

        /// One line for the Settings screen.
        var summary: String {
            "Scanned \(stories) \(stories == 1 ? "story" : "stories"), \(parts) \(parts == 1 ? "part" : "parts"), \(sentences) sentences. "
                + "\(uniqueWords) different \(uniqueWords == 1 ? "word" : "words") to check (\(spellingGuesses) spelling guesses, \(builtFromPieces) built from pieces, counted once per story)."
        }
    }

    /// What the "how" column says for a word read from its spelling.
    static let spellingGuessLabel = "spelling guess"

    /// Turns the lookup's own wording ("possessive of basket", "compound: water + line", "un- + hurried",
    /// "derived from walk + -ed", or the spelling-guess text) into a category to filter on, plus the leftover detail.
    static func category(of how: String) -> (category: String, detail: String) {
        if how == KokoroFallbackLog.spellingGuess { return (spellingGuessLabel, "") }
        let kinds: [(prefix: String, category: String)] = [
            ("possessive of ", "possessive"), ("un- + ", "un- prefix"), ("re- + ", "re- prefix"),
            ("compound: ", "compound"), ("derived from ", "derived"), ("american spelling: ", "british spelling"),
        ]
        for kind in kinds where how.hasPrefix(kind.prefix) {
            return (kind.category, String(how.dropFirst(kind.prefix.count)))
        }
        return ("other", how)
    }

    /// The library's stories (the ones on the shelf, not Recently Deleted) as scan sources.
    static func sources(from stories: [RoadGame]) -> [Source] {
        stories.map { story in
            Source(
                title: story.title,
                id: story.id.uuidString,
                parts: story.chapters.flatMap { $0.fragments.map(\.text) }
            )
        }
    }

    /// Scans every source. Synchronous and CPU-bound: call it off the main thread. `progress` gets (stories done, total).
    static func run(_ sources: [Source], progress: ((Int, Int) -> Void)? = nil) -> Result {
        var result = Result()
        for (index, source) in sources.enumerated() {
            let (found, partCount, sentenceCount) = scan(source)
            result.findings.append(contentsOf: found)
            result.stories += 1
            result.parts += partCount
            result.sentences += sentenceCount
            progress?(index + 1, sources.count)
        }
        result.findings.sort { ($0.word, $0.story, $0.part) < ($1.word, $1.story, $1.part) }
        if AppConfig.logKokoroUnknownWords {
            for finding in result.findings {
                print("[FamilyRoadShow/PronScan] \(finding.word) | \(finding.how) | \(finding.detail) | \(finding.story) part \(finding.part) | \(finding.sentence)")
            }
        }
        return result
    }

    /// One story: one finding per word, with the first sentence that used it and a count.
    private static func scan(_ source: Source) -> (findings: [PronunciationFinding], parts: Int, sentences: Int) {
        struct Entry { var how: String; var detail: String; var part: Int; var sentence: String; var times: Int }
        var entries: [String: Entry] = [:]
        var order: [String] = []
        var sentenceCount = 0
        for (partIndex, text) in source.parts.enumerated() {
            for sentence in sentences(in: text) {
                sentenceCount += 1
                let notes = KokoroFallbackLog.collect {
                    _ = KokoroG2P.phonemize(sentence)
                }
                // A word seen twice in one sentence counts twice; it is still one row.
                for note in notes {
                    let (how, detail) = category(of: note.how)
                    if var entry = entries[note.word] {
                        entry.times += 1
                        entries[note.word] = entry
                    } else {
                        entries[note.word] = Entry(how: how, detail: detail, part: partIndex + 1, sentence: sentence, times: 1)
                        order.append(note.word)
                    }
                }
            }
        }
        let shortID = String(source.id.prefix(8))
        let findings = order.compactMap { word -> PronunciationFinding? in
            guard let entry = entries[word] else { return nil }
            return PronunciationFinding(
                word: word, how: entry.how, detail: entry.detail, story: source.title, storyID: shortID,
                part: entry.part, timesInStory: entry.times, sentence: entry.sentence
            )
        }
        return (findings, source.parts.count, sentenceCount)
    }

    /// The sentences of a part, as written (quotes and punctuation kept), with the spaces and line breaks trimmed.
    static func sentences(in text: String) -> [String] {
        var result: [String] = []
        text.enumerateSubstrings(in: text.startIndex..<text.endIndex, options: .bySentences) { substring, _, _, _ in
            guard let substring else { return }
            let trimmed = substring.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { result.append(trimmed) }
        }
        return result
    }

    // MARK: CSV

    static let csvHeader = "word,how,detail,story,story_id,part,times_in_story,sentence"

    static func csv(_ findings: [PronunciationFinding]) -> String {
        var lines = [csvHeader]
        for finding in findings {
            let fields = [
                finding.word, finding.how, finding.detail, finding.story, finding.storyID,
                String(finding.part), String(finding.timesInStory), finding.sentence,
            ]
            lines.append(fields.map(csvField).joined(separator: ","))
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// Every field is quoted, so commas, quotes and line breaks in a sentence stay in their own column.
    static func csvField(_ value: String) -> String {
        let flattened = value.replacingOccurrences(of: "\r\n", with: " ").replacingOccurrences(of: "\n", with: " ")
        return "\"" + flattened.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    /// Writes the CSV (UTF-8 with a byte-order mark) to the temporary folder, named for sharing. Nil if it cannot be written.
    static func writeCSV(_ findings: [PronunciationFinding]) -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("FamilyRoadShow-pronunciation-scan.csv")
        try? FileManager.default.removeItem(at: url)
        do {
            // The byte-order mark tells Excel and Numbers the file is UTF-8; without it they read the curly quotes and
            // apostrophes as Mac Roman and show "‚Äú" and "‚Äô" instead.
            try ("\u{FEFF}" + csv(findings)).write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            return nil
        }
    }
}
