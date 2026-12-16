import Foundation

/// English grapheme-to-phoneme (G2P) conversion for the Core ML
/// `KokoroCoreMLNarrationEngine` (hexgrad/Kokoro-82M). Kokoro's own
/// reference implementation leans on `misaki`, a separate Python G2P
/// library; the two Swift ports of it we evaluated (`MisakiSwift`,
/// `kokoro-ios`) both hard-pin `mlx-swift exact: "0.30.2"`, which
/// conflicts with this project's own `mlx-swift from: 0.30.6"`
/// (required by `MLXAudioSwift`/`SopranoNarrationEngine`) — see
/// `project.yml`'s own comment on that floor. Rather than fork a
/// third-party package against an unverified mlx-swift delta, this is
/// an independent, English-only G2P: every story this app narrates is
/// English, and Matt said phoneme-level control isn't a requirement,
/// so a dictionary lookup plus a rule-based fallback — no neural
/// network, no new package dependency, no mlx-swift version exposure
/// at all — covers the real need. If real narration ever turns up
/// systematically poor pronunciations this tier can't fix, the
/// documented fallback is forking `MisakiSwift` directly (see the
/// G2P discussion that led here), not rewriting this file from
/// scratch again.
///
/// Output is ARPAbet (the CMU Pronouncing Dictionary's own phoneme
/// alphabet — see `KokoroLexicon` below) with stress digits on vowels
/// (0 = unstressed, 1 = primary, 2 = secondary). `KokoroPhonemeTable`
/// is the separate step that turns that into the IPA-flavored symbols
/// and integer ids Kokoro's model actually expects, using the real,
/// complete 178-entry vocab table from Kokoro's own `config.json`.
enum KokoroG2P {
    /// One item of narrated text, in reading order: a pronounced word, a
    /// punctuation mark, or a paragraph break. Punctuation used to be
    /// thrown away entirely, which is why sentences ran into each other:
    /// Kokoro was trained with its punctuation tokens (`, . ! ? ; : — …`
    /// and quotes/parentheses) and uses them to place pauses and shape
    /// intonation, so they have to reach the model.
    struct Word {
        enum Kind {
            /// A spoken word; `phonemes` holds its ARPAbet.
            case word
            /// A mark the model has a token for; `text` IS the vocab
            /// symbol (`,` `.` `!` `?` `;` `:` `—` `…` `(` `)` `“` `”`).
            case punctuation
            /// A blank line in the source text. Not a token: the engine
            /// ends the current audio chunk here and inserts silence.
            case paragraphBreak
        }

        let text: String
        let phonemes: [String]
        /// True if this came from the bundled dictionary; false if it
        /// had to go through the letter-to-sound fallback rules. Not
        /// used by playback today, but cheap to carry through and
        /// useful if we ever want to log how often the fallback fires
        /// on real story text -- the one number that would tell us if
        /// the rule set needs more work.
        let fromDictionary: Bool
        var kind: Kind = .word
        /// Whether whitespace separated this item from the one before it
        /// in the source text. Reference Kokoro (misaki) keeps source
        /// spacing, so `jacket.` stays glued and `jacket. Coolidge`
        /// gets a space -- `KokoroPhonemeTable.tokenIds(forWords:)`
        /// reproduces that exactly. Pieces of a split hyphenated word
        /// ("worn-out") are glued together (false).
        var spaceBefore: Bool = true
        /// True for everything from an opening quote mark through its closing quote mark (the marks included): spoken
        /// dialogue. `KokoroCoreMLNarrationEngine` renders it as separate chunks, with a pause either side, in the
        /// dialogue voice and speed. A paragraph break ends it (a quote left open at the end of a paragraph is
        /// normally reopened by the next one).
        var inQuote: Bool = false
        /// True for a dialogue tag ("Johnson said,") straight after a quote, with the mark that ends it. The engine
        /// renders it as its own chunk, quieter, faster and slightly lower (see `softenDialogueTags`).
        var inTag: Bool = false
        /// True for a short punchy fragment of narration ("The orchard.", "Gone.") straight after another sentence, with
        /// its end mark. The engine renders it as its own chunk, a little slower and louder, after a longer pause (see
        /// `markPunchFragments`).
        var inPunch: Bool = false
    }

    /// Normalizes the text (digits -> words, "&" -> "and"; see
    /// `KokoroTextNormalizer`), then breaks it into `Word` items:
    /// phonemized words plus the punctuation and paragraph breaks
    /// between them. Quotes are turned into the opening/closing curly
    /// forms the vocab has; `--`, en dashes and spaced hyphens become
    /// the vocab's em dash; `...` becomes the ellipsis; stray single
    /// quotes (not apostrophes inside a word) are dropped. Every
    /// paragraph, and the text as a whole, ends with a full stop if it
    /// doesn't already end with punctuation -- chapter titles in
    /// particular have none, and without one they run straight into
    /// the next sentence.
    static func phonemize(_ text: String) -> [Word] {
        var scanner = PhonemeScanner()
        scanner.run(Array(KokoroTextNormalizer.normalize(text)))
        return markPunchFragments(softenDialogueTags(markDialogue(reduceFunctionWords(softenStrandedTo(softenSubjectPronouns(chooseContextSounds(chooseNounVerbSounds(chooseHeteronyms(restressUnPrefix(insertClauseBreaks(scanner.items)))))))))))
    }

    /// Conjunctions that start a new idea with its own subject ("...lay in two wagons while townspeople crowded a narrow
    /// gate."). A reader takes a small breath before them even when the writer left out the comma; Kokoro only pauses at
    /// punctuation, so the two ideas ran together. `insertClauseBreaks` puts a comma in front of them in the spoken text
    /// (the story text itself is never changed).
    private static let clauseBreakWords: Set<String> = ["while", "whereas", "although", "though"]
    /// How many words must have gone by since the last punctuation mark: a short clause ("He waited while she spoke.")
    /// is left to run on.
    private static let clauseBreakMinimumRun = 6
    /// The word before must not make the conjunction part of a phrase ("a while", "as though", "even though", "and while"),
    /// and must not be an -ing word (see `insertClauseBreaks`).
    private static let clauseBreakBlockers: Set<String> = [
        "a", "an", "the", "this", "that", "short", "little", "long", "good", "great", "once", "worth", "every", "each",
        "quite", "whole", "same", "next", "such", "and", "but", "or", "nor", "so", "yet", "as", "even", "just", "only",
        "especially", "all", "now", "then", "what", "how",
    ]

    private static func insertClauseBreaks(_ items: [Word]) -> [Word] {
        var result: [Word] = []
        result.reserveCapacity(items.count + 4)
        var run = 0   // words since the last punctuation mark or paragraph break
        for item in items {
            switch item.kind {
            case .word:
                if run >= clauseBreakMinimumRun, item.spaceBefore, clauseBreakWords.contains(item.text.lowercased()),
                   !(item.text.count > 1 && item.text == item.text.uppercased()),
                   let previous = result.last, previous.kind == .word, !clauseBreakBlockers.contains(previous.text.lowercased()),
                   // "remained standing while shots splintered the sign": after an -ing word the "while" belongs to the
                   // continuing action or state, with no breath before it (unlike "lay in two wagons while ...").
                   !(previous.text.count >= 5 && previous.text.lowercased().hasSuffix("ing")) {
                    result.append(Word(text: ",", phonemes: [], fromDictionary: false, kind: .punctuation, spaceBefore: false))
                    run = 0
                }
                run += 1
            case .punctuation, .paragraphBreak:
                run = 0
            }
            result.append(item)
        }
        return result
    }

    /// The negative prefix "un-" (unsteady, uneasy, unsure, unknown ...). The dictionary writes it as an unstressed schwa
    /// (AH0 N), which Kokoro turns into a vague "en"/"un" that sounds wrong at the start of a word. Spoken, it is the full
    /// "uh" vowel of "up" with a light secondary stress (AH2: "ˌʌnˈstɛdi"). Applied only when what follows "un" is itself
    /// a dictionary word (so "unsteady" = un + steady, "unless", "until" and "unto" are left alone).
    private static let unPrefixExceptions: Set<String> = ["unless", "until", "unto", "unison", "unix"]

    /// The same for "up-" (uproot, uprooted, uprising, upright, uphold, upstairs, update, upgrade ...): the dictionary has
    /// AH0 P, an unstressed schwa, so "up" was barely heard in "uprooted" ("up-ROOT-ed" is said with a clear "up"). It gets
    /// AH2 too, when what follows "up" is itself a word of 4+ letters. "upon" and "upholster" really do have a weak first
    /// syllable and are left alone; the many "up-" words the dictionary already stresses (upper, upcoming, uplift,
    /// upward) are not touched.
    private static let upPrefixExceptions: Set<String> = ["upon", "upholster", "upholsters", "upholstered", "upholstery", "upholsterer"]

    private static func restressUnPrefix(_ items: [Word]) -> [Word] {
        var result = items
        for index in items.indices {
            let item = items[index]
            let lower = item.text.lowercased()
            guard item.kind == .word, item.fromDictionary, item.phonemes.count > 2, item.phonemes[0] == "AH0" else { continue }
            let isUn = lower.count >= 5 && lower.hasPrefix("un") && item.phonemes[1] == "N" && !unPrefixExceptions.contains(lower)
            let isUp = lower.count >= 6 && lower.hasPrefix("up") && item.phonemes[1] == "P" && !upPrefixExceptions.contains(lower)
            guard isUn || isUp else { continue }
            let rest = String(lower.dropFirst(2))
            // A quiet lookup: the scan must not list "rooted" just because "uprooted" was checked.
            guard rest.allSatisfy({ $0.isLetter }), rest.count >= 4,
                  KokoroFallbackLog.quietly({ KokoroLexicon.shared.phonemes(for: rest, capitalized: true) }) != nil else { continue }
            var phonemes = item.phonemes
            phonemes[0] = "AH2"
            result[index] = Word(text: item.text, phonemes: phonemes, fromDictionary: true, kind: item.kind, spaceBefore: item.spaceBefore)
        }
        return result
    }

    /// Words spelt the same but said two ways. The dictionary lookup keeps only the first sound (read = "red",
    /// lead = "led" the metal, live = "l-eye-v"), which is wrong after a word that calls for the other one: "didn't
    /// read" is "reed", "to lead" is "leed", "to live" is "liv". The other sound is used when the word before it (or
    /// before "not", "even", ...) is a helper such as to / will / can / did / didn't, for "live" also after I / you /
    /// we / they, and for a "Read" that opens a sentence (an instruction: "Read this."). Everything else keeps the
    /// dictionary's sound. Add more words to `heteronymSounds` the same way.
    private static let heteronymSounds: [String: [String]] = [
        "read": ["R", "IY1", "D"],
        "lead": ["L", "IY1", "D"],
        "live": ["L", "IH1", "V"],
    ]
    private static let heteronymHelpers: Set<String> = [
        "to", "will", "would", "shall", "should", "can", "could", "may", "might", "must", "cannot",
        "do", "does", "did", "dont", "doesnt", "didnt", "wont", "wouldnt", "cant", "couldnt", "shouldnt",
        "don't", "doesn't", "didn't", "won't", "wouldn't", "can't", "couldn't", "shouldn't", "let", "please",
    ]
    private static let heteronymLeadIns: Set<String> = ["not", "never", "also", "even", "ever", "really", "actually", "still"]
    private static let heteronymPronouns: Set<String> = ["i", "you", "we", "they"]

    private static func chooseHeteronyms(_ items: [Word]) -> [Word] {
        var result = items
        for index in items.indices {
            let item = items[index]
            guard item.kind == .word, item.fromDictionary, let other = heteronymSounds[item.text.lowercased()] else { continue }
            let key = item.text.lowercased()
            func previousWord(_ position: Int) -> String? {
                guard position >= 0, items[position].kind == .word else { return nil }
                return items[position].text.lowercased().replacingOccurrences(of: "\u{2019}", with: "'")
            }
            var useOther = false
            if let before = previousWord(index - 1) {
                if heteronymHelpers.contains(before) {
                    useOther = true
                } else if heteronymLeadIns.contains(before), let earlier = previousWord(index - 2), heteronymHelpers.contains(earlier) {
                    useOther = true
                } else if key == "live", heteronymPronouns.contains(before) {
                    useOther = true
                }
            } else if key == "read", item.text.first?.isUppercase == true {
                // "Read this." -- an instruction, when it opens a sentence or a quote.
                let opens = index == 0 || (items[index - 1].kind == .punctuation && [".", "!", "?", "\u{2026}", "\u{201C}", "\u{2014}"].contains(items[index - 1].text))
                if opens { useOther = true }
            }
            guard useOther else { continue }
            result[index] = Word(text: item.text, phonemes: other, fromDictionary: true, kind: item.kind, spaceBefore: item.spaceBefore)
        }
        return result
    }

    /// Nouns and verbs said differently ("the RECords" / "to reCORD"); the dictionary keeps one sound only, and for
    /// record(s) it is the verb's ("ree-cords"). The noun sound is the default; the verb sound is used after to / will /
    /// can / did / didn't ... and after I, you, we, they, he, she, it, who, and for the -s forms when a determiner follows
    /// and the word before is not one ("Matt records the call"). A word right after the, a, his, of, in, ... is always the
    /// noun. Add pairs the same way; the sounds are from the CMU dictionary's alternate entries.
    private static let nounVerbSounds: [String: (noun: [String], verb: [String])] = [
        "lives": (noun: ["L", "AY1", "V", "Z"], verb: ["L", "IH1", "V", "Z"]),
        "record": (noun: ["R", "EH1", "K", "ER0", "D"], verb: ["R", "IH0", "K", "AO1", "R", "D"]),
        "records": (noun: ["R", "EH1", "K", "ER0", "D", "Z"], verb: ["R", "IH0", "K", "AO1", "R", "D", "Z"]),
        "object": (noun: ["AA1", "B", "JH", "EH0", "K", "T"], verb: ["AH0", "B", "JH", "EH1", "K", "T"]),
        "objects": (noun: ["AA1", "B", "JH", "EH0", "K", "T", "S"], verb: ["AH0", "B", "JH", "EH1", "K", "T", "S"]),
        "project": (noun: ["P", "R", "AA1", "JH", "EH0", "K", "T"], verb: ["P", "R", "AH0", "JH", "EH1", "K", "T"]),
        "projects": (noun: ["P", "R", "AA1", "JH", "EH0", "K", "T", "S"], verb: ["P", "R", "AH0", "JH", "EH1", "K", "T", "S"]),
        "permit": (noun: ["P", "ER1", "M", "IH2", "T"], verb: ["P", "ER0", "M", "IH1", "T"]),
        "permits": (noun: ["P", "ER1", "M", "IH2", "T", "S"], verb: ["P", "ER0", "M", "IH1", "T", "S"]),
        "subject": (noun: ["S", "AH1", "B", "JH", "IH0", "K", "T"], verb: ["S", "AH0", "B", "JH", "EH1", "K", "T"]),
        "subjects": (noun: ["S", "AH1", "B", "JH", "IH0", "K", "T", "S"], verb: ["S", "AH0", "B", "JH", "EH1", "K", "T", "S"]),
        "survey": (noun: ["S", "ER1", "V", "EY2"], verb: ["S", "ER0", "V", "EY1"]),
        "surveys": (noun: ["S", "ER1", "V", "EY2", "Z"], verb: ["S", "ER0", "V", "EY1", "Z"]),
        "suspect": (noun: ["S", "AH1", "S", "P", "EH2", "K", "T"], verb: ["S", "AH0", "S", "P", "EH1", "K", "T"]),
        "suspects": (noun: ["S", "AH1", "S", "P", "EH2", "K", "T", "S"], verb: ["S", "AH0", "S", "P", "EH1", "K", "T", "S"]),
        "produce": (noun: ["P", "R", "OW1", "D", "UW0", "S"], verb: ["P", "R", "AH0", "D", "UW1", "S"]),
        "increase": (noun: ["IH1", "N", "K", "R", "IY2", "S"], verb: ["IH0", "N", "K", "R", "IY1", "S"]),
        "decrease": (noun: ["D", "IY1", "K", "R", "IY2", "S"], verb: ["D", "IH0", "K", "R", "IY1", "S"]),
        "convert": (noun: ["K", "AA1", "N", "V", "ER0", "T"], verb: ["K", "AH0", "N", "V", "ER1", "T"]),
        "contract": (noun: ["K", "AA1", "N", "T", "R", "AE2", "K", "T"], verb: ["K", "AH0", "N", "T", "R", "AE1", "K", "T"]),
        "protest": (noun: ["P", "R", "OW1", "T", "EH2", "S", "T"], verb: ["P", "R", "AH0", "T", "EH1", "S", "T"]),
        "protests": (noun: ["P", "R", "OW1", "T", "EH2", "S", "T", "S"], verb: ["P", "R", "AH0", "T", "EH1", "S", "T", "S"]),
        "rebel": (noun: ["R", "EH1", "B", "AH0", "L"], verb: ["R", "IH0", "B", "EH1", "L"]),
        "insult": (noun: ["IH1", "N", "S", "AH2", "L", "T"], verb: ["IH0", "N", "S", "AH1", "L", "T"]),
        "insults": (noun: ["IH1", "N", "S", "AH2", "L", "T", "S"], verb: ["IH0", "N", "S", "AH1", "L", "T", "S"]),
        "desert": (noun: ["D", "EH1", "Z", "ER0", "T"], verb: ["D", "IH0", "Z", "ER1", "T"]),
        "present": (noun: ["P", "R", "EH1", "Z", "AH0", "N", "T"], verb: ["P", "R", "IY0", "Z", "EH1", "N", "T"]),
        "presents": (noun: ["P", "R", "EH1", "Z", "AH0", "N", "T", "S"], verb: ["P", "R", "IY0", "Z", "EH1", "N", "T", "S"]),
    ]
    private static let nounDeterminers: Set<String> = [
        "the", "a", "an", "his", "her", "their", "my", "our", "its", "your", "this", "that", "these", "those", "every",
        "some", "any", "no", "all", "many", "several", "two", "three", "of", "in", "for", "from", "with", "on", "by",
        "about", "into", "among", "through", "and", "or",
    ]
    private static let livesPlaceWords: Set<String> = [
        "in", "at", "on", "near", "with", "alone", "nearby", "here", "there", "above", "below", "beside", "inside", "outside",
    ]
    private static let verbSubjects: Set<String> = ["i", "you", "we", "they", "he", "she", "it", "who"]
    private static let followingDeterminers: Set<String> = [
        "the", "a", "an", "his", "her", "their", "my", "our", "its", "your", "this", "that", "these", "those",
    ]

    private static func chooseNounVerbSounds(_ items: [Word]) -> [Word] {
        var result = items
        for index in items.indices {
            let item = items[index]
            guard item.kind == .word, item.fromDictionary, let sounds = nounVerbSounds[item.text.lowercased()] else { continue }
            func word(at position: Int) -> String? {
                guard position >= 0, position < items.count, items[position].kind == .word else { return nil }
                return items[position].text.lowercased().replacingOccurrences(of: "\u{2019}", with: "'")
            }
            var isVerb = false
            let before = word(at: index - 1)
            if let before, nounDeterminers.contains(before) {
                isVerb = false
            } else if let before, heteronymHelpers.contains(before) || verbSubjects.contains(before) {
                isVerb = true
            } else if let before, heteronymLeadIns.contains(before), let earlier = word(at: index - 2), heteronymHelpers.contains(earlier) {
                isVerb = true
            } else if item.text.lowercased().hasSuffix("s"), let next = word(at: index + 1), followingDeterminers.contains(next) {
                isVerb = true
            } else if item.text.lowercased() == "lives", let next = word(at: index + 1), livesPlaceWords.contains(next) {
                // "Matt lives in the north." (a name or noun before it, a place word after it)
                isVerb = true
            }
            result[index] = Word(text: item.text, phonemes: isVerb ? sounds.verb : sounds.noun, fromDictionary: true, kind: item.kind, spaceBefore: item.spaceBefore)
        }
        return result
    }

    // MARK: Words whose common sense is not the dictionary's first sound
    //
    // wind (the weather, not "to wind"), close (near, or "to close"), use (verb, or the noun), tear(s) (crying, or rip),
    // wound (injury, or past of wind), excuse ("excuse me"), perfect (adjective), separate (adjective, or the verb).
    // Each word has a default for the usual reading and a rule, from the words just before and after it, for the other.
    // A guess from neighbouring words: it will sometimes be wrong; add the sentence to the rules when it is.

    private static let crying: Set<String> = [
        "a", "an", "the", "one", "single", "lone", "his", "her", "their", "my", "our", "your", "its", "each", "every",
        "hot", "silent", "bitter", "happy", "sad", "last", "first", "another", "no", "without", "salty",
    ]
    private static let useNounBefore: Set<String> = [
        "the", "a", "an", "his", "her", "their", "my", "our", "its", "your", "this", "that", "no", "any", "some", "every",
        "of", "in", "for", "by", "make", "makes", "made", "making", "little", "much", "more", "great", "good", "full",
        "best", "limited", "practical", "common", "constant", "regular", "ready",
    ]
    private static let objectWords: Set<String> = ["it", "them", "him", "her", "us", "me", "you"]
    /// Words that, right before "it" / "you", make that pronoun the subject of "close" ("when it close...", "let it close"),
    /// so the verb sound stays. Anything else before it ("keep", "hold", "pulled") makes "it" an object: "close" is the adjective.
    private static let closeSubjectLeaders: Set<String> = [
        "and", "but", "or", "so", "then", "when", "whenever", "while", "as", "if", "that", "because", "before", "after", "until",
        "once", "since", "unless", "though", "although", "whether", "who", "which", "where", "what", "how", "why", "now", "soon",
        "let", "lets", "make", "makes", "made", "watch", "watched", "saw", "see", "help", "helped", "heard", "hear",
    ]
    private static let possessives: Set<String> = ["his", "her", "their", "my", "your", "our", "its"]
    private static let birdAdjectives: Set<String> = [
        "white", "grey", "gray", "mourning", "lone", "little", "small", "black", "pale", "silver", "stone", "wounded", "dead",
    ]
    private static let diveWords: Set<String> = [
        "behind", "into", "under", "for", "through", "off", "in", "out", "to", "down", "toward", "towards", "across", "over",
        "headfirst", "beneath", "after", "below", "between", "aside", "away", "at", "from", "onto", "past", "low",
    ]
    private static let bowWeaponWords: Set<String> = [
        "string", "strings", "tie", "ties", "shot", "hunter", "hunters", "hand", "arm", "drawn", "maker", "wood", "quiver",
        "arrow", "arrows",
    ]
    private static let bowBendWords: Set<String> = [
        "of", "to", "toward", "towards", "before", "down", "slightly", "deeply", "low", "politely", "gracefully",
        "respectfully", "stiffly", "again", "once",
    ]
    private static let bowObjectWords: Set<String> = ["his", "her", "their", "my", "your", "our", "the", "a", "an", "head", "heads"]
    private static let bassNextWords: Set<String> = [
        "drum", "drums", "guitar", "note", "notes", "line", "voice", "boom", "thrum", "hum", "beat", "beats", "speaker",
        "speakers", "pulse", "tone", "tones", "rumble", "singer", "clef", "player", "register", "vibration", "vibrations",
        "growl", "throb", "rhythm", "sound", "thrummed", "throbbed", "rumbled", "pounded", "boomed", "hummed", "shook",
        "vibrated", "rattled", "echoed", "thudded",
    ]
    private static let bassBeforeWords: Set<String> = [
        "deep", "low", "heavy", "thumping", "thudding", "booming", "pounding", "rich", "throbbing", "distant", "steady",
        "slow", "rolling",
    ]

    /// "minute": the unit of time ("MIN-it", the default) or tiny ("my-NOOT"). Tiny when a thing that is small by nature follows
    /// ("minute fluctuations", "in minute detail"), after "so/very/extremely...", or before another plural noun when nothing
    /// about time comes before it ("sense minute changes", but not "the minute passes", "every minute counts", "a minute later").
    private static let minuteSmallThings: Set<String> = [
        "detail", "details", "fluctuation", "fluctuations", "change", "changes", "difference", "differences", "amount", "amounts",
        "quantity", "quantities", "particle", "particles", "trace", "traces", "adjustment", "adjustments", "variation", "variations",
        "movement", "movements", "vibration", "vibrations", "flaw", "flaws", "crack", "cracks", "speck", "specks", "fragment",
        "fragments", "imperfection", "imperfections", "error", "errors", "gesture", "gestures", "shift", "shifts", "flicker",
        "flickers", "tremor", "tremors", "nuance", "nuances", "distinction", "distinctions", "grain", "grains", "organism",
        "organisms", "creature", "creatures", "crystal", "crystals", "ripple", "ripples", "tweak", "tweaks", "irregularity",
        "irregularities", "inconsistency", "inconsistencies", "increment", "increments", "fraction", "fractions", "portion",
        "portions", "scratch", "scratches", "bit", "bits", "element", "elements", "dose", "doses", "sliver", "slivers",
    ]
    private static let minuteIntensifiers: Set<String> = [
        "so", "very", "extremely", "incredibly", "almost", "quite", "too", "most", "more", "less", "utterly", "remarkably",
        "exceedingly", "truly", "impossibly", "comparatively", "relatively", "unimaginably", "infinitely",
    ]
    /// Before "minute" these make it the unit of time ("a minute", "every minute", "the minute he left").
    private static let minuteTimeBefore: Set<String> = [
        "a", "an", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve", "fifteen",
        "twenty", "thirty", "forty", "sixty", "each", "every", "this", "that", "last", "next", "per", "another", "the", "any",
        "no", "first", "second", "half", "quarter", "final", "same", "single", "whole", "entire", "every", "by",
    ]
    /// After "minute" these keep it the unit of time even when they end in "s".
    private static let minuteTimeAfter: Set<String> = [
        "hands", "books", "steaks", "men", "waltz", "is", "was", "has", "as", "this", "his", "its", "us", "does", "goes", "yes",
        "less", "across", "perhaps", "always", "sometimes",
    ]

    private static func chooseContextSounds(_ items: [Word]) -> [Word] {
        var result = items
        func word(at position: Int) -> String? {
            guard position >= 0, position < items.count, items[position].kind == .word else { return nil }
            return items[position].text.lowercased().replacingOccurrences(of: "\u{2019}", with: "'")
        }
        func sounds(_ text: String) -> [String] { text.split(separator: " ").map(String.init) }

        for index in items.indices {
            let item = items[index]
            guard item.kind == .word, item.fromDictionary else { continue }
            let key = item.text.lowercased()
            let before = word(at: index - 1)
            let next = word(at: index + 1)
            let afterHelper: Bool = {
                guard let before else { return false }
                if heteronymHelpers.contains(before) { return true }
                if heteronymLeadIns.contains(before), let earlier = word(at: index - 2), heteronymHelpers.contains(earlier) { return true }
                return false
            }()
            let afterSubject = before.map { verbSubjects.contains($0) } ?? false
            let afterDeterminer = before.map { nounDeterminers.contains($0) && $0 != "and" && $0 != "or" } ?? false
            let nextIsObject = next.map { followingDeterminers.contains($0) || objectWords.contains($0) } ?? false
            var chosen: [String]?

            switch key {
            case "wind":
                // The weather unless a helper or "they/we/I ..." makes it the verb ("to wind", "will wind").
                chosen = sounds((afterHelper || afterSubject) && !afterDeterminer ? "W AY1 N D" : "W IH1 N D")
            case "close":
                // Near, unless "to close", "they close" or "close the door" (an object follows, nothing like "the" before).
                // "Keep it close." / "Hold you close.": "it" and "you" there are the object of the verb before them, so
                // "close" is the adjective (klohs), not the verb of a subject ("It will close", "They close").
                let objectBeforeClose: Bool = {
                    guard let before, before == "it" || before == "you", let earlier = word(at: index - 2) else { return false }
                    return !closeSubjectLeaders.contains(earlier)
                }()
                let verb = !objectBeforeClose && !afterDeterminer && (afterHelper || afterSubject || nextIsObject || next == "up")
                chosen = sounds(verb ? "K L OW1 Z" : "K L OW1 S")
            case "use", "uses":
                // The verb unless "the use", "no use", "in use", "make use of", "use of".
                let isNoun = (before.map { useNounBefore.contains($0) } ?? false) || next == "of"
                let plural = key == "uses"
                chosen = sounds(isNoun ? (plural ? "Y UW1 S AH0 Z" : "Y UW1 S") : (plural ? "Y UW1 Z AH0 Z" : "Y UW1 Z"))
            case "tear":
                if (afterHelper || afterSubject) && !afterDeterminer {
                    chosen = sounds("T EH1 R")
                } else if let before, crying.contains(before) {
                    // "a tear in the hull" is a rip; "a tear in her eye" and "a tear ran down" are crying.
                    let eyeFollows = next == "in" && ["eye", "eyes"].contains(word(at: index + 3) ?? "")
                    let ripFollows = ["in", "through", "across", "along", "between", "from"].contains(next ?? "")
                    chosen = sounds(ripFollows && !eyeFollows ? "T EH1 R" : "T IH1 R")
                } else {
                    chosen = sounds("T EH1 R")
                }
            case "tears":
                let afterCrying = before.map { crying.contains($0) } ?? false
                let nextIsDeterminer = next.map { followingDeterminers.contains($0) } ?? false
                if before == "to" {
                    chosen = sounds("T IH1 R Z")
                } else if afterSubject {
                    chosen = sounds("T EH1 R Z")
                } else if !afterDeterminer && !afterCrying && nextIsDeterminer {
                    chosen = sounds("T EH1 R Z")   // "Matt tears the cloth"
                } else {
                    chosen = sounds("T IH1 R Z")
                }
            case "wound":
                // An injury, unless "he wound", "had wound", or "wound around/up/through" with no "the/a" before it.
                let afterCrying = before.map { crying.contains($0) } ?? false
                let afterAux = ["had", "has", "have", "was", "were", "been", "tightly"].contains(before ?? "")
                let windingNext = ["around", "up", "through", "along", "tightly"].contains(next ?? "")
                let pastOfWind = afterSubject || afterAux || (!afterDeterminer && !afterCrying && windingNext)
                chosen = sounds(pastOfWind ? "W AW1 N D" : "W UW1 N D")
            case "excuse":
                // The noun unless "excuse me", "to excuse", "I excuse".
                let verb = !afterDeterminer && (afterHelper || afterSubject || ["me", "us", "him", "them", "myself", "ourselves", "my", "our"].contains(next ?? ""))
                chosen = sounds(verb ? "IH0 K S K Y UW1 Z" : "IH0 K S K Y UW1 S")
            case "perfect":
                // The adjective unless "to perfect" / "will perfect".
                chosen = sounds(afterHelper && !afterDeterminer ? "P ER0 F EH1 K T" : "P ER1 F IH0 K T")
            case "separate":
                // The adjective ("separate rooms") unless "to separate", "they separate", "separate the pieces".
                let verb = !afterDeterminer && (afterHelper || afterSubject || nextIsObject)
                chosen = sounds(verb ? "S EH1 P ER0 EY2 T" : "S EH1 P R AH0 T")
            case "dove":
                // The bird unless "he dove" or "dove behind/into/under ..." with no "the/a" or bird colour before it.
                let afterBirdAdjective = before.map { birdAdjectives.contains($0) } ?? false
                let diveNext = next.map { diveWords.contains($0) } ?? false
                let pastOfDive = afterSubject || (!afterDeterminer && !afterBirdAdjective && diveNext)
                chosen = sounds(pastOfDive ? "D OW1 V" : "D AH1 V")
            case "bow", "bows":
                // The weapon / ribbon ("boh") unless it is bending ("took a bow", "they bow", "the bow of the ship", "bows to her").
                let possessive = before.map { possessives.contains($0) } ?? false
                let weaponNext = next.map { bowWeaponWords.contains($0) } ?? false
                let andArrow = next == "and" && ["arrow", "arrows"].contains(word(at: index + 2) ?? "")
                let tookBow = [word(at: index - 1), word(at: index - 2)].contains { ["took", "take", "takes", "taking"].contains($0 ?? "") }
                let bendNext = next.map { bowBendWords.contains($0) } ?? false
                let headNext = next.map { bowObjectWords.contains($0) } ?? false
                var bend = false
                if weaponNext || andArrow {
                    bend = false
                } else if afterHelper || afterSubject || tookBow {
                    bend = true
                } else if bendNext {
                    bend = !possessive || ["to", "toward", "towards"].contains(next ?? "")
                } else if headNext && !afterDeterminer && !possessive {
                    bend = true   // "Matt bows his head"
                }
                chosen = sounds(key == "bow" ? (bend ? "B AW1" : "B OW1") : (bend ? "B AW1 Z" : "B OW1 Z"))
            case "minute":
                // Tiny ("my-NOOT") or the unit of time (the default sound, left as it is).
                let smallNext = next.map { minuteSmallThings.contains($0) } ?? false
                let intensified = before.map { minuteIntensifiers.contains($0) } ?? false
                var otherPlural = false
                if let next, next.count >= 5, next.hasSuffix("s"), !next.hasSuffix("ss"), !minuteTimeAfter.contains(next),
                   !(before.map { minuteTimeBefore.contains($0) } ?? true) {
                    otherPlural = true
                }
                chosen = (smallNext || intensified || otherPlural) ? sounds("M AY0 N UW1 T") : nil
            case "bass":
                // The fish unless it is the low sound ("bass drum", "a deep bass", "the bass thrummed").
                let music = (next.map { bassNextWords.contains($0) } ?? false) || (before.map { bassBeforeWords.contains($0) } ?? false)
                chosen = sounds(music ? "B EY1 S" : "B AE1 S")
            case "polish":
                // "Polish" (the language, a capital in mid-sentence) versus to polish. At the start of a sentence it is
                // the verb when an object follows ("Polish the brass.").
                let capitalized = item.text.first?.isUppercase == true
                var sentenceStart = index == 0
                if index > 0 {
                    let previous = items[index - 1]
                    if previous.kind == .paragraphBreak { sentenceStart = true }
                    if previous.kind == .punctuation, [".", "!", "?", "\u{2026}", "\u{201C}", "\u{201D}", "\u{2014}"].contains(previous.text) { sentenceStart = true }
                }
                var language = capitalized && !sentenceStart
                if capitalized && sentenceStart, let next, !nextIsObject, !["up", "off", "away", "out"].contains(next) { language = true }
                chosen = sounds(language ? "P OW1 L IH0 SH" : "P AA1 L IH0 SH")
            default:
                continue
            }
            if let chosen {
                result[index] = Word(text: item.text, phonemes: chosen, fromDictionary: true, kind: item.kind, spaceBefore: item.spaceBefore)
            }
        }
        return result
    }

    /// Verbs that mark "Matt said" after a quote that ends in ? or !, where the capital letter on the name would otherwise
    /// make the words look like a new sentence.
    private static let speechVerbs: Set<String> = [
        "said", "says", "asked", "asks", "replied", "answered", "whispered", "shouted", "called", "cried", "murmured",
        "muttered", "added", "continued", "demanded", "wondered", "exclaimed", "snapped", "sighed", "laughed", "urged",
        "suggested", "offered", "warned", "insisted", "breathed", "growled", "snarled", "yelled", "responded", "inquired",
        "queried", "pressed", "begged", "pleaded", "teased", "declared", "announced", "remarked", "retorted", "stammered",
    ]

    /// Marks and plays down the "he said" after a quote: in `"Come with me," Johnson said.` the words after the closing
    /// quote belong to the sentence the quote started, but Kokoro renders them as a chunk of their own and so gave
    /// "Johnson" the high, stressed start of a new sentence. Every stress mark on the tag's words is removed (vowels
    /// that change sound without stress, AH and ER, keep a secondary mark instead), the words and the mark that ends
    /// the tag get `inTag`, and the engine then renders the tag quieter, faster and a little lower
    /// (`KokoroCoreMLNarrationEngine.DialogueTag`). A tag is the (at most 16) words straight after a closing quote that ends in a comma, or in
    /// ? / ! with a lowercase word after it (`"Why?" she asked.`) or a name followed by a speech verb (`"Why?" Matt said.`; a
    /// stray comma after the quote, `"Why?", Matt said.`, is dropped and counts as a tag too), up to the next punctuation mark. A quote that ends
    /// in a full stop starts a new sentence (`"Come with me." Johnson turned away.`) and is left alone.
    private static func softenDialogueTags(_ rawItems: [Word]) -> [Word] {
        // `"What about me?", Matt said.`: a comma after a closing quote that already ends in ? or ! adds nothing and
        // would be read as a lone chunk (or a pause) between the quote and its tag, so it is dropped.
        var strayCommaFlags = [Bool](repeating: false, count: rawItems.count)
        for index in 2..<max(rawItems.count, 2) where rawItems[index].kind == .punctuation && rawItems[index].text == ","
            && rawItems[index - 1].kind == .punctuation && rawItems[index - 1].text == "\u{201D}" && rawItems[index - 1].inQuote
            && rawItems[index - 2].kind == .punctuation && ["?", "!"].contains(rawItems[index - 2].text) {
            strayCommaFlags[index] = true
        }
        let hadStrayComma = strayCommaFlags.contains(true)
        let items = hadStrayComma ? rawItems.enumerated().filter { !strayCommaFlags[$0.offset] }.map { $0.element } : rawItems
        // Where a stray comma was dropped, the quote is treated as if it had been followed by a tag even when the
        // name after it is capitalised (the comma shows it is one).
        var droppedAfter = Set<Int>()
        if hadStrayComma {
            var kept = 0
            for offset in rawItems.indices {
                if strayCommaFlags[offset] { droppedAfter.insert(kept - 1) } else { kept += 1 }
            }
        }
        var result = items
        for index in 1..<max(items.count, 1) where items[index].kind == .punctuation && items[index].text == "\u{201D}" && items[index].inQuote {
            let before = items[index - 1]
            guard before.kind == .punctuation else { continue }
            var tagIndexes: [Int] = []
            var cursor = index + 1
            while cursor < items.count, items[cursor].kind == .word, !items[cursor].inQuote, tagIndexes.count < 16 {
                tagIndexes.append(cursor)
                cursor += 1
            }
            guard let first = tagIndexes.first else { continue }
            // A run that was cut off by the word limit while the sentence goes on (`," then stared at the sentence until
            // the ink dried.` with a limit of 8 stopped after "ink") is not a tag: marking only part of the sentence put
            // a chunk break and a pause in the middle of it ("ink" ... "dried"). Leave such a sentence as narration.
            if cursor < items.count, items[cursor].kind == .word, !items[cursor].inQuote { continue }
            let isTag: Bool
            switch before.text {
            case ",": isTag = true
            case "?", "!":
                // `"Why?" she asked.` (lowercase word), or a name with a speech verb right after it: `"What about me?" Matt said.`
                // (also when a stray comma followed the quote: `"What about me?", Matt said.`).
                if items[first].text.first?.isLowercase == true {
                    isTag = true
                } else {
                    let tagWords = tagIndexes.map { items[$0].text.lowercased() }
                    isTag = droppedAfter.contains(index) || (tagWords.count <= 5 && tagWords.prefix(3).contains(where: { speechVerbs.contains($0) }))
                }
            default: isTag = false
            }
            guard isTag else { continue }
            func softenedTagWord(_ item: Word) -> Word {
                let softened = item.phonemes.map { phoneme -> String in
                    guard let digit = phoneme.last, digit == "1" || digit == "2" else { return phoneme }
                    let base = String(phoneme.dropLast())
                    return base + ((base == "AH" || base == "ER") ? "2" : "0")
                }
                var word = Word(text: item.text, phonemes: softened, fromDictionary: item.fromDictionary, kind: item.kind, spaceBefore: item.spaceBefore)
                word.inQuote = item.inQuote
                word.inTag = true
                return word
            }
            for tagIndex in tagIndexes {
                result[tagIndex] = softenedTagWord(items[tagIndex])
            }
            // The mark that ends the tag belongs to it (not an opening quote mark).
            if let last = tagIndexes.last, last + 1 < items.count, items[last + 1].kind == .punctuation,
               [",", ".", "!", "?", ";", ":", "\u{2014}", "\u{2026}"].contains(items[last + 1].text) {
                result[last + 1].inTag = true
            }

            // An action beat that continues the tag and ends where the same speaker's next quote opens:
            // `"Founders' reserve," Vey said, her copper beads muffled in her fist. "Enough ..."`.
            // Same delivery as the tag (quiet, quick, low). Only when the tag ended in a comma, the beat is 16 words or
            // fewer and ends at a full stop / ! / ? / ... (or a comma) with an opening quote straight after; a longer
            // sentence, or one with no quote after it, is ordinary narration and is left alone.
            if let last = tagIndexes.last, last + 1 < items.count, items[last + 1].kind == .punctuation, items[last + 1].text == "," {
                func isOpeningQuote(_ position: Int) -> Bool {
                    position < items.count && items[position].kind == .punctuation && items[position].text == "\u{201C}"
                }
                var beat: [Int] = []
                var beatWords = 0
                var beatEnds = false
                var position = last + 2
                scan: while position < items.count {
                    let item = items[position]
                    switch item.kind {
                    case .paragraphBreak:
                        break scan
                    case .word:
                        if item.inQuote { break scan }
                        beatWords += 1
                        if beatWords > 16 { break scan }
                        beat.append(position)
                    case .punctuation:
                        if item.text == "\u{201C}" || item.text == "\u{201D}" { break scan }
                        beat.append(position)
                        let endsSentence = [".", "!", "?", "\u{2026}"].contains(item.text) || item.text == ","
                        if endsSentence {
                            beatEnds = isOpeningQuote(position + 1)
                            if beatEnds || item.text != "," { break scan }
                        }
                    }
                    position += 1
                }
                if beatEnds, beatWords > 0 {
                    for beatIndex in beat {
                        result[beatIndex] = softenedTagWord(items[beatIndex])
                    }
                }
            }
        }
        return result
    }

    /// Short fragments writers use for emphasis -- `away--not the broadcast, Matt understood. The orchard.` -- came out
    /// as flat as any other sentence. A sentence of narration (not in a quote or a tag) that follows another sentence
    /// and is either one word ("Gone.", "Silence.": not a pronoun or a yes/no/oh type word) or two words starting with
    /// an article, possessive or "not/no/only/just" and not ending in -ed ("The orchard.", "Not yet.", "No way.") is
    /// marked `inPunch`, with its end mark. Pronoun + verb beats ("She nodded.") are left alone. See
    /// `KokoroCoreMLNarrationEngine.Punch`.
    private static let punchLeadWords: Set<String> = [
        "the", "a", "an", "his", "her", "their", "its", "my", "our", "your", "this", "that", "these", "those",
        "not", "no", "only", "just", "every", "each", "one", "two", "three", "another",
    ]
    private static let punchSingleSkip: Set<String> = [
        "i", "you", "he", "she", "it", "we", "they", "me", "him", "us", "them", "yes", "no", "yeah", "okay", "ok", "oh",
        "well", "hm", "hmm", "ah", "right", "sure", "please", "thanks", "sorry", "hello", "hi", "goodbye", "bye", "maybe",
        "perhaps", "alright", "fine", "oops", "huh", "um", "uh", "why", "what", "who", "how", "where", "when", "and", "but",
        "so", "then", "now", "still", "again", "too", "also", "indeed",
    ]
    private static let punchSecondSkip: Set<String> = [
        "is", "was", "are", "were", "am", "has", "had", "did", "does", "do", "will", "would", "can", "could", "may", "might",
        "must", "shall", "should", "ran", "came", "went", "said", "sat", "stood", "fell", "rose", "grew", "knew", "saw",
    ]

    private static func markPunchFragments(_ items: [Word]) -> [Word] {
        var result = items
        let enders: Set<String> = [".", "!", "?", "\u{2026}"]
        var start = 0
        var sawSentence = false   // an earlier sentence in this paragraph
        var index = 0
        while index < items.count {
            let item = items[index]
            if item.kind == .paragraphBreak {
                start = index + 1
                sawSentence = false
                index += 1
                continue
            }
            guard item.kind == .punctuation, enders.contains(item.text) else { index += 1; continue }
            // `start ..< index` is the sentence, `index` its end mark.
            let span = Array(start..<index)
            let words = span.filter { items[$0].kind == .word }
            let endsWithStop = item.text == "." || item.text == "!"
            let wordCountFits = words.count >= 1 && words.count <= 2
            let plainNarration = span.allSatisfy { !items[$0].inQuote && !items[$0].inTag } && !item.inQuote && !item.inTag
            var followsSentence = false
            if start > 0, items[start - 1].kind == .punctuation, enders.contains(items[start - 1].text) { followsSentence = true }
            let eligible = sawSentence && endsWithStop && wordCountFits && plainNarration && followsSentence
            if eligible {
                let texts = words.map { items[$0].text.lowercased() }
                var isFragment = false
                if texts.count == 1 {
                    isFragment = !punchSingleSkip.contains(texts[0])
                } else if punchLeadWords.contains(texts[0]), !texts[1].hasSuffix("ed"), !punchSecondSkip.contains(texts[1]) {
                    isFragment = true
                }
                if isFragment {
                    for position in span { result[position].inPunch = true }
                    result[index].inPunch = true
                }
            }
            sawSentence = true
            start = index + 1
            index += 1
        }
        return result
    }

    /// Words that introduce speech: a quote straight after one of these ("She said “yes”") is dialogue, not a quoted word.
    private static let speechIntroWords: Set<String> = [
        "said", "says", "say", "asked", "asks", "ask", "replied", "replies", "answered", "answers", "shouted", "yelled",
        "cried", "whispered", "muttered", "murmured", "added", "snapped", "barked", "growled", "hissed", "breathed",
        "sighed", "announced", "declared", "exclaimed", "remarked", "responded", "continued", "began", "offered",
        "suggested", "warned", "demanded", "urged", "ordered", "insisted", "laughed", "sang", "told", "thought",
    ]

    /// A quoted word or short phrase inside a sentence ("the word “finished” remained faintly beneath his thumb", "a
    /// sign marked “Closed” hung ...") is not speech: it is read in the narrator's voice, in the flow of the sentence,
    /// not as a separate piece of dialogue. A quote counts as one when it opens straight after a word (no comma, colon
    /// or full stop before it), that word does not introduce speech, it holds at most 4 words and has no "!" or "?" in it.
    /// `open` is the index of the opening quote mark.
    private static func isQuotedMention(_ items: [Word], open: Int) -> Bool {
        guard open > 0, items[open - 1].kind == .word,
              !speechIntroWords.contains(items[open - 1].text.lowercased()) else { return false }
        var words = 0
        var cursor = open + 1
        while cursor < items.count {
            let item = items[cursor]
            if item.kind == .paragraphBreak { return false }
            if item.kind == .punctuation {
                if item.text == "\u{201D}" { return words > 0 && words <= 4 }
                if item.text == "!" || item.text == "?" || item.text == "\u{201C}" { return false }
            } else {
                words += 1
                if words > 4 { return false }
            }
            cursor += 1
        }
        return false
    }

    /// Sets `inQuote` on every item between an opening curly quote and its closing one (see `Word.inQuote`).
    private static func markDialogue(_ items: [Word]) -> [Word] {
        var result = items
        var inside = false
        var skippingMention = false   // inside a quoted word that is read as narration
        for index in result.indices {
            let item = result[index]
            if item.kind == .paragraphBreak {
                inside = false
                skippingMention = false
                continue
            }
            if skippingMention {
                if item.kind == .punctuation, item.text == "\u{201D}" { skippingMention = false }
                continue
            }
            if item.kind == .punctuation, item.text == "\u{201C}", !inside, isQuotedMention(items, open: index) {
                skippingMention = true
                continue
            }
            if item.kind == .punctuation, item.text == "\u{201C}" { inside = true }
            result[index].inQuote = inside
            if item.kind == .punctuation, item.text == "\u{201D}" { inside = false }
        }
        return result
    }

    /// Relaxed ("weak") pronunciations of small function words, from the same CMU dictionary's own alternate entries
    /// (to(3) T AH0, for(2) F ER0, was(2) W AH0 Z, ...). `KokoroLexicon` keeps only the FIRST entry of each word, and
    /// for these words that is the careful, stressed citation form (to = T UW1, for = F AO1 R, of = AH1 V). Kokoro
    /// turns a stress mark into emphasis, so "had to say" came out as "had TOO say" and "come in for days" as "come in
    /// FOR days". People swallow these words in running speech.
    private static let weakForms: [String: [String]] = [
        "to": ["T", "AH0"], "for": ["F", "ER0"], "of": ["AH0", "V"], "from": ["F", "R", "AH0", "M"],
        "at": ["AH0", "T"], "as": ["AH0", "Z"], "than": ["DH", "AH0", "N"], "but": ["B", "AH0", "T"],
        "with": ["W", "IH0", "DH"], "was": ["W", "AH0", "Z"], "were": ["W", "ER0"], "are": ["ER0"], "or": ["ER0"],
        "her": ["HH", "ER0"], "him": ["IH0", "M"], "his": ["HH", "IH0", "Z"], "them": ["DH", "AH0", "M"],
        "you": ["Y", "UW0"],
        // "your" (dictionary first entry Y AO1 R, stressed) leading into its noun: "the start of your story", "in your
        // hands". The alternate entry is Y ER0. A sentence-opening "Your ..." keeps its stress (a word must come before it).
        "your": ["Y", "ER0"],
    ]

    /// Swaps in the weak form of a function word, but only in the middle of running speech: the word before it must be
    /// a word (not the start of a sentence, a clause after a comma, or a quote), the word after it must follow
    /// directly (no punctuation, so "what he was waiting for." keeps a stressed "for"), both must be separated by a
    /// real space (pieces of a hyphenated word are left alone), and a word typed in capitals (shouted) is left stressed.
    /// "to" before a vowel sound is "tu" (to every), otherwise "tuh" (to say).
    private static func reduceFunctionWords(_ items: [Word]) -> [Word] {
        guard items.count > 2 else { return items }
        var result = items
        for index in 1..<(items.count - 1) {
            let item = items[index]
            guard item.kind == .word, item.fromDictionary, item.spaceBefore,
                  var weak = weakForms[item.text.lowercased()] else { continue }
            if item.text.count > 1, item.text == item.text.uppercased() { continue }
            let previous = items[index - 1]
            let next = items[index + 1]
            guard previous.kind == .word, next.kind == .word, next.spaceBefore else { continue }
            if item.text.lowercased() == "to", let first = next.phonemes.first, first.last?.isNumber == true {
                weak = ["T", "UW0"]
            }
            result[index] = Word(text: item.text, phonemes: weak, fromDictionary: true, kind: item.kind, spaceBefore: item.spaceBefore)
        }
        return result
    }

    /// Unstressed forms of the subject pronouns they / he / she / we (and "It" opening a sentence), and of the article "an" and the words "if" and "its". The dictionary gives
    /// them a primary stress, which Kokoro turns into emphasis, so "They descended into the cistern." opened with a
    /// heavily accented "THEY" (worst for "they", whose vowel is a long glide). A subject pronoun is almost never the
    /// stressed word, so the stress mark is dropped, anywhere in a sentence, when a word follows directly (no comma or
    /// full stop, so "it was she." and "We," she said keep their stress). A word typed in capitals is left stressed.
    private static let anywhereWeakForms: [String: [String]] = [
        "they": ["DH", "EY0"], "he": ["HH", "IY0"], "she": ["SH", "IY0"], "we": ["W", "IY0"],
        // The article "an" (dictionary: AE1 N, stressed; its alternate is AH0 N) and "if" / "its" always lead into the next
        // word, so they are unstressed even at the start of a sentence ("An officer caught his shoulder").
        "an": ["AH0", "N"], "if": ["IH0", "F"], "its": ["IH0", "T", "S"],
        // "it" leading straight into the next word ("finished it with blueberries", "put it down") is said lightly, not with
        // the stress of the dictionary's first entry. Before a comma or a full stop ("found it.") it keeps its stress.
        "it": ["IH0", "T"],
        // "so" (dictionary: S OW1, stressed) leading into the next word ("so many", "so much", "so tired") is said lightly and
        // rolls into it; the full vowel is kept, only the stress mark goes. Before a comma or full stop ("I think so.") it
        // keeps its stress.
        "so": ["S", "OW0"],
    ]

    /// A "to" that ends a clause or sentence ("a farmers market to look forward to.", "something to hold on to,") comes
    /// out of the dictionary stressed (T UW1) and Kokoro turns that into emphasis. In speech it is a light "too" that
    /// rolls out of the word before it, so the stress mark is dropped (T UW0). Needs a word before it and punctuation
    /// (full stop, comma, question mark ... or a closing quote) after it; a word typed in capitals stays stressed.
    ///
    /// The same goes for "it" and "you" at the end of a clause ("I need to explain it.", "she had seen it, and heard it,",
    /// "searching everywhere for you,"): the dictionary's stressed forms (IH1 T, Y UW1) came out over-emphasised, so they
    /// get the full vowel without the stress mark (IH0 T, Y UW0). This replaces the earlier rule that a clause-final
    /// "it" ("found it.") kept its stress.
    private static let strandedWeakForms: [String: [String]] = [
        "to": ["T", "UW0"], "it": ["IH0", "T"], "you": ["Y", "UW0"],
    ]

    private static func softenStrandedTo(_ items: [Word]) -> [Word] {
        var result = items
        for index in 1..<max(items.count, 1) where index < items.count {
            let item = items[index]
            guard item.kind == .word, item.fromDictionary, let weak = strandedWeakForms[item.text.lowercased()],
                  item.spaceBefore, items[index - 1].kind == .word,
                  index + 1 >= items.count || items[index + 1].kind == .punctuation else { continue }
            if item.text.count > 1, item.text == item.text.uppercased() { continue }
            result[index] = Word(text: item.text, phonemes: weak, fromDictionary: true, kind: item.kind, spaceBefore: item.spaceBefore)
        }
        return result
    }

    private static func softenSubjectPronouns(_ items: [Word]) -> [Word] {
        var result = items
        for index in items.indices {
            let item = items[index]
            guard item.kind == .word, item.fromDictionary else { continue }
            let key = item.text.lowercased()
            var weak = anywhereWeakForms[key]
            if key == "it", item.text.first?.isUppercase == true, index == 0 || items[index - 1].kind != .word {
                weak = ["IH0", "T"]   // "It was ..." at the start of a sentence, not "found it"
            }
            guard let weak else { continue }
            if item.text.count > 1, item.text == item.text.uppercased() { continue }
            guard index + 1 < items.count, items[index + 1].kind == .word, items[index + 1].spaceBefore else { continue }
            result[index] = Word(text: item.text, phonemes: weak, fromDictionary: true, kind: item.kind, spaceBefore: item.spaceBefore)
        }
        return result
    }

    private struct PhonemeScanner {
        private(set) var items: [Word] = []
        private var buffer = ""
        /// Whether whitespace (or the start of the text) precedes the next
        /// item to be emitted.
        private var spaceBefore = true
        private var newlineCount = 0

        mutating func run(_ chars: [Character]) {
            var index = 0
            while index < chars.count {
                let ch = chars[index]
                let previous: Character? = index > 0 ? chars[index - 1] : nil
                let next: Character? = index + 1 < chars.count ? chars[index + 1] : nil

                if ch.isLetter {
                    buffer.append(ch)
                } else if ch == "'" || ch == "\u{2019}", !buffer.isEmpty, next?.isLetter == true {
                    // Apostrophe inside a word: don't, it's.
                    buffer.append("'")
                } else if ch == "-", !buffer.isEmpty, next?.isLetter == true {
                    // Hyphen inside a word: mother-in-law.
                    buffer.append("-")
                } else {
                    flushWord()
                    index = handleSeparator(ch, previous: previous, next: next, chars: chars, index: index)
                }
                index += 1
            }
            flushWord()
            closeSentenceIfNeeded()
        }

        /// Handles one non-word character; returns the index of the last
        /// character it consumed (runs of dots/hyphens are consumed whole).
        private mutating func handleSeparator(_ ch: Character, previous: Character?, next: Character?, chars: [Character], index: Int) -> Int {
            var last = index
            switch ch {
            case "\n", "\r\n":
                newlineCount += 1
                spaceBefore = true
            case " ", "\t", "\r", "\u{00A0}":
                spaceBefore = true
            case ".":
                var runEnd = index
                while runEnd + 1 < chars.count, chars[runEnd + 1] == "." { runEnd += 1 }
                appendPunctuation(runEnd > index ? "\u{2026}" : ".")
                last = runEnd
            case "\u{2026}":
                appendPunctuation("\u{2026}")
            case ",", ";", ":", "!", "?":
                appendPunctuation(String(ch))
            case "\u{2014}", "\u{2013}", "\u{2015}":
                appendPunctuation("\u{2014}")
            case "-":
                var runEnd = index
                while runEnd + 1 < chars.count, chars[runEnd + 1] == "-" { runEnd += 1 }
                let spaced = (previous == nil || previous?.isWhitespace == true) && (next == nil || next?.isWhitespace == true)
                if runEnd > index || spaced {
                    appendPunctuation("\u{2014}")
                } else {
                    spaceBefore = true
                }
                last = runEnd
            case "(", "[", "{":
                appendPunctuation("(")
            case ")", "]", "}":
                appendPunctuation(")")
            case "\u{201C}":
                appendPunctuation("\u{201C}")
            case "\u{201D}":
                appendPunctuation("\u{201D}")
            case "\"":
                let opens: Bool
                if let previous {
                    opens = previous.isWhitespace || "([{\u{201C}\u{2014}-".contains(previous)
                } else {
                    opens = true
                }
                appendPunctuation(opens ? "\u{201C}" : "\u{201D}")
            case "'", "\u{2018}", "\u{2019}":
                break // stray single quote or trailing possessive apostrophe: silent
            default:
                spaceBefore = true // digits left over, symbols, etc.: just a word separator
            }
            return last
        }

        private mutating func flushWord() {
            guard !buffer.isEmpty else { return }
            let token = buffer
            buffer = ""
            let lower = token.lowercased()
            let capitalized = token.first?.isUppercase == true
            if let dictionary = KokoroLexicon.shared.phonemes(for: lower, capitalized: capitalized) {
                append(Word(text: token, phonemes: dictionary, fromDictionary: true, spaceBefore: spaceBefore))
                return
            }
            if lower.contains("-") {
                // Unknown hyphenated compound: say each part with its own
                // dictionary lookup, glued together, instead of running
                // the whole thing through the letter-to-sound rules.
                let parts = lower.split(separator: "-").map(String.init)
                for (offset, part) in parts.enumerated() {
                    let dictionary = KokoroLexicon.shared.phonemes(for: part, capitalized: token.first?.isUppercase == true)
                    if dictionary == nil { KokoroFallbackLog.note(part, how: KokoroFallbackLog.spellingGuess) }
                    append(Word(
                        text: part,
                        phonemes: dictionary ?? KokoroLetterToSoundRules.phonemize(part),
                        fromDictionary: dictionary != nil,
                        spaceBefore: offset == 0 ? spaceBefore : false
                    ))
                }
                return
            }
            if lower.hasSuffix("'s"), lower.count >= 4, lower.dropLast(2).allSatisfy({ $0.isLetter }) {
                // An unknown name or word with 's: guess the spelling of the base only, then add the possessive sound.
                let base = String(lower.dropLast(2))
                KokoroFallbackLog.note(base, how: KokoroFallbackLog.spellingGuess)
                let stem = KokoroLetterToSoundRules.phonemize(base)
                append(Word(text: token, phonemes: KokoroLexicon.shared.addingPossessiveSound(to: stem), fromDictionary: false, spaceBefore: spaceBefore))
                return
            }
            KokoroFallbackLog.note(lower, how: KokoroFallbackLog.spellingGuess)
            append(Word(text: token, phonemes: KokoroLetterToSoundRules.phonemize(lower), fromDictionary: false, spaceBefore: spaceBefore))
        }

        private mutating func appendPunctuation(_ symbol: String) {
            let isOpener = symbol == "(" || symbol == "\u{201C}"
            // Nothing to attach a closing mark or a pause to yet.
            if !isOpener && items.isEmpty { return }
            // ",," / "??" / ".." collapse to one.
            if !isOpener, let last = items.last, last.kind == .punctuation, last.text == symbol { return }
            // Marks that close a phrase hug the word before them, however
            // the source was spaced ("word ." -> "word."); dashes and
            // openers keep the source spacing.
            let hugsLeft = [",", ".", ";", ":", "!", "?", "\u{2026}", ")", "\u{201D}"].contains(symbol)
            append(Word(text: symbol, phonemes: [], fromDictionary: false, kind: .punctuation, spaceBefore: hugsLeft ? false : spaceBefore))
        }

        private mutating func append(_ item: Word) {
            var item = item
            if newlineCount >= 2, !items.isEmpty, items.last?.kind != .paragraphBreak {
                closeSentenceIfNeeded()
                items.append(Word(text: "\n\n", phonemes: [], fromDictionary: false, kind: .paragraphBreak, spaceBefore: true))
                item.spaceBefore = false
            }
            newlineCount = 0
            if let last = items.last, last.kind == .punctuation, last.text == "(" || last.text == "\u{201C}" {
                item.spaceBefore = false // nothing between an opening mark and what it opens
            }
            items.append(item)
            spaceBefore = false
        }

        /// If the last thing so far is a bare word, end the sentence.
        private mutating func closeSentenceIfNeeded() {
            guard let last = items.last, last.kind == .word else { return }
            items.append(Word(text: ".", phonemes: [], fromDictionary: false, kind: .punctuation, spaceBefore: false))
        }
    }
}

/// Loads `cmudict.txt` (the CMUSphinx-format CMU Pronouncing
/// Dictionary — Carnegie Mellon University, freely redistributable
/// including commercially under a short BSD-style notice; see
/// `Resources/NarrationModel/LICENSE`, confirmed directly) once,
/// lazily, and serves O(1) word lookups out of an in-memory
/// dictionary for the lifetime of the process. The real bundled file
/// is 135,166 lines / ~3.6MB and parses down to ~126,000 unique
/// entries (verified against the actual file, not assumed) — trivial
/// next to the neural model itself.
///
/// Bundled as "cmudict.txt", NOT the original ".dict" extension the
/// upstream project ships it as — Xcode's own file-type inference maps
/// ".dict" to `text.plist` (it collides with Apple's Dictionary
/// Services XML format), which made the build fail trying to parse
/// this plain-text file as a property list. Content-wise this is the
/// CMUSphinx `cmudict.dict` variant specifically, NOT the classic
/// `cmudict.0.7a` format some older tooling expects — confirmed
/// by inspecting the real bundled file directly rather than assuming:
/// keys are lowercase ("hello", not "HELLO"), word and phonemes are
/// separated by a SINGLE space (not the classic format's two spaces),
/// alternate pronunciations are "word(2)"/"word(3)" suffixes on the
/// same lowercase key, and a small number of entries carry a trailing
/// inline "# comment" (e.g. "aalborg(2) AA1 L B AO0 R G # place,
/// danish") rather than the classic format's leading ";;;" comment
/// lines (the bundled file has none of those at all).
final class KokoroLexicon {
    static let shared = KokoroLexicon()

    /// Word -> its FIRST listed pronunciation's ARPAbet tokens.
    /// Alternate pronunciations ("word(2)", "word(3)", ...) are folded
    /// into the SAME key and only the first one encountered (always
    /// the bare, unparenthesized entry, since it's listed first in the
    /// file) is kept — the standard "just give me a reasonable
    /// pronunciation" convention most cmudict consumers use. Story
    /// narration doesn't need to disambiguate e.g. "read" (present) vs
    /// "read" (past) by context -- that's a real limitation shared
    /// with the dictionary-lookup tier of every G2P system that
    /// doesn't do part-of-speech tagging, misaki's own included for
    /// its non-neural path.
    private var entries: [String: [String]] = [:]
    private var isLoaded = false
    private let lock = NSLock()

    private init() {}

    /// Returns ARPAbet tokens for `word` (lowercased internally,
    /// matching the dictionary's own key format), or nil if it's not
    /// in the dictionary and should fall through to
    /// `KokoroLetterToSoundRules`.
    ///
    /// Order: hand-written override, dictionary, possessive, a dictionary word plus an ending (`inflected`), a word + "-ful"
    /// (`fulSuffixed`), a noun in "-ation" from a verb in "-ate" (`ationSuffixed`), "un-" + a
    /// word (`unPrefixed`), "re-" + a word (`rePrefixed`), a compound of known pieces (`compound`), else nil (the caller
    /// then uses the spelling guess). `capitalized` is true when the word started with a capital letter in the text; the
    /// "re-" rule is skipped then, since it is probably a name, and the compound rules are stricter (see `compound`).
    func phonemes(for word: String, capitalized: Bool = false) -> [String]? {
        loadIfNeeded()
        let key = word.lowercased()
        if let direct = baseEntry(key) { return direct }
        if let owned = possessive(key, capitalized: capitalized) { return owned }
        if let withEnding = inflected(key) { return withEnding }
        if let filled = fulSuffixed(key) { return filled }
        if let noun = ationSuffixed(key) { return noun }
        if let prefixed = unPrefixed(key) { return prefixed }
        if !capitalized, let again = rePrefixed(key) { return again }
        if let american = americanSpelling(key, capitalized: capitalized) { return american }
        return compound(key, capitalized: capitalized)
    }

    /// "unbothered", "unhurried", "unflinching": the dictionary has the word after "un-" but not the whole word, so the
    /// spelling guess used to read it ("unbothered" came out wrong). The prefix is spoken as `restressUnPrefix` does for
    /// dictionary words (AH2 N: the full "uh" of "up" with a light secondary stress), then the sounds of the rest of the word
    /// (or of the rest with an ending, as `inflected` builds it). 7+ letters, the rest 4+ letters.
    private func unPrefixed(_ word: String) -> [String]? {
        guard word.count >= 7, word.hasPrefix("un"), word.allSatisfy({ $0.isLetter }) else { return nil }
        let rest = String(word.dropFirst(2))
        guard rest.count >= 4, let restSounds = baseEntry(rest) ?? inflected(rest) else { return nil }
        KokoroFallbackLog.note(word, how: "un- + \(rest)")
        return ["AH2", "N"] + restSounds
    }

    /// "lamination", "fumigation", "ululation": a noun in "-ation" whose verb in "-ate" the dictionary has ("laminate").
    /// The spelling guess read "-ation" as "a-tee-on". The noun is the verb without its final "-ate" sounds (a vowel and
    /// T) plus "ay-shun" (EY1 SH AH0 N); the verb's main stress drops to secondary, as in the dictionary's "calibrate" /
    /// "calibration". A trailing "s" ("laminations") is added by the plural rule. 8+ letters. Only reached for a word the
    /// dictionary does not know.
    private func ationSuffixed(_ word: String) -> [String]? {
        var core = word
        var plural = false
        if core.hasSuffix("ations") { core = String(core.dropLast()); plural = true }
        guard core.count >= 8, core.hasSuffix("ation"), core.allSatisfy({ $0.isLetter }) else { return nil }
        let verb = String(core.dropLast(3)) + "e"   // lamination -> laminate
        guard var sounds = baseEntry(verb), sounds.count >= 3, sounds.last == "T" else { return nil }
        let vowel = sounds[sounds.count - 2].filter { !$0.isNumber }
        guard ["AH", "EY", "IH"].contains(vowel) else { return nil }
        sounds.removeLast(2)
        KokoroFallbackLog.note(word, how: "derived from \(verb) + -ion")
        let whole = Self.secondaryStress(sounds) + ["EY1", "SH", "AH0", "N"]
        return plural ? Self.attach(.s, to: whole) : whole
    }

    /// "forkful", "armful", "cupful", "bucketful", "shovelful": the dictionary has some of the "-ful" measures (spoonful,
    /// handful) but not the rest, so the spelling guess read the first half wrong ("forkful" came out with a bad "fork").
    /// A dictionary word + "-ful" is the word's sounds + "fuhl" (F AH0 L), unstressed as in the dictionary's "fistful"; a
    /// trailing "s" ("forkfuls") is added by the plural rule. A base ending in "i" is also tried with "y" ("plentiful").
    /// 6+ letters, base 3+ letters. Only reached for a word the dictionary does not know.
    private func fulSuffixed(_ word: String) -> [String]? {
        var core = word
        var plural = false
        if core.hasSuffix("fuls") { core = String(core.dropLast()); plural = true }
        guard core.count >= 6, core.hasSuffix("ful"), core.allSatisfy({ $0.isLetter }) else { return nil }
        let base = String(core.dropLast(3))
        var candidates = [base]
        if base.hasSuffix("i") { candidates.append(String(base.dropLast()) + "y") }
        for candidate in candidates {
            guard let sounds = baseEntry(candidate) else { continue }
            KokoroFallbackLog.note(word, how: "derived from \(candidate) + -ful")
            let whole = sounds + ["F", "AH0", "L"]
            return plural ? Self.attach(.s, to: whole) : whole
        }
        return nil
    }

    /// British spellings the dictionary lacks, whose American spelling it has (same sound). Plural and "-ed" forms are found
    /// from the base by the usual ending rules.
    private static let britishWords: [String: String] = [
        "jewellery": "jewelry", "fulfilment": "fulfillment", "instalment": "installment", "enrolment": "enrollment",
        "pyjamas": "pajamas", "pyjama": "pajama", "smoulder": "smolder", "smoulders": "smolders",
        "smouldering": "smoldering", "smouldered": "smoldered",
        "skilful": "skillful", "skilfully": "skillfully", "wilful": "willful", "wilfully": "willfully",
    ]

    /// "flavour", "organised", "analysing", "litre", "calibre", "savoury": British spellings of words the dictionary has
    /// in their American spelling. The word is rewritten (-our -> -or, -ise -> -ize, -yse -> -yze, -tre -> -ter, -bre ->
    /// -ber, each with the usual endings) and used only if the dictionary knows the result, so a name such as "Louise" or a
    /// word such as "tourist" never changes. 6+ letters; the generic rewrites are skipped for a capitalised word (a name).
    private func americanSpelling(_ word: String, capitalized: Bool) -> [String]? {
        guard word.count >= 6, word.allSatisfy({ $0.isLetter }) else { return nil }
        if let american = Self.britishWords[word], let sounds = baseEntry(american) ?? inflected(american, logUse: false) {
            KokoroFallbackLog.note(word, how: "american spelling: \(american)")
            return sounds
        }
        guard !capitalized else { return nil }
        var candidates: [String] = []
        func rewrite(_ british: String, _ american: String, endings: [String]) {
            for ending in endings where word.hasSuffix(british + ending) {
                let stem = word.dropLast(british.count + ending.count)
                if stem.count >= 3 { candidates.append(String(stem) + american + ending) }
            }
        }
        // The "e" of -ise / -yse is dropped before -ing and -ation: organising, civilisation (not "organiseing").
        rewrite("ise", "ize", endings: ["", "s", "d", "r", "rs"])
        rewrite("is", "iz", endings: ["ing", "ation", "ations", "ational"])
        rewrite("yse", "yze", endings: ["", "s", "d", "r", "rs"])
        rewrite("ys", "yz", endings: ["ing"])
        rewrite("our", "or", endings: ["", "s", "ed", "ing", "ite", "ites", "able", "ably", "less", "ful", "fully", "y", "ies", "er", "ers", "hood"])
        rewrite("tre", "ter", endings: ["", "s"])
        rewrite("bre", "ber", endings: ["", "s"])
        for candidate in candidates {
            if let sounds = baseEntry(candidate) ?? inflected(candidate, logUse: false) {
                KokoroFallbackLog.note(word, how: "american spelling: \(candidate)")
                return sounds
            }
        }
        return nil
    }

    /// "reimagined", "reopened", "rewoven": the dictionary has the word after "re-" but not the whole word. The prefix is
    /// spoken "ree" with a light secondary stress, then the sounds of the rest (or of the rest with an ending, as
    /// `inflected` builds it). 7+ letters, the rest 4+ letters. Only reached for a word the dictionary does not know, so
    /// real words such as "reason" or "return" never come here.
    private func rePrefixed(_ word: String) -> [String]? {
        guard word.count >= 7, word.hasPrefix("re"), word.allSatisfy({ $0.isLetter }) else { return nil }
        let rest = String(word.dropFirst(2))
        guard rest.count >= 4, let restSounds = baseEntry(rest) ?? inflected(rest) else { return nil }
        KokoroFallbackLog.note(word, how: "re- + \(rest)")
        return ["R", "IY2"] + restSounds
    }

    /// "orchard's", "Matt's": the dictionary has only a few possessives, so the rest used to fall to the spelling guess,
    /// which got the word itself wrong ("orchard's" came out as "archard's"). A word ending in 's whose base word the
    /// dictionary knows is the base's sounds plus the possessive "s" ("z" / "s" / "iz", the same rule as a plural).
    /// The base is looked up the full way (`phonemes(for:)`: dictionary, an ending, "un-", "re-", a British spelling, a
    /// compound of known words), so "Heartstone's" is "heart" + "stone" + "z" rather than a spelling guess of the base.
    private func possessive(_ word: String, capitalized: Bool = false) -> [String]? {
        guard word.hasSuffix("'s"), word.count >= 4 else { return nil }
        let base = String(word.dropLast(2))
        guard base.allSatisfy({ $0.isLetter }), let stem = phonemes(for: base, capitalized: capitalized) else { return nil }
        KokoroFallbackLog.note(word, how: "possessive of \(base)")
        return Self.attach(.s, to: stem)
    }

    /// The sounds of a possessive 's added to a base word's sounds (for a base the dictionary does not know).
    func addingPossessiveSound(to stem: [String]) -> [String] {
        Self.attach(.s, to: stem)
    }

    /// Combining forms with hand-written sounds (secondary stress on the first vowel), longest first.
    private static let combiningFormTable: [(String, String)] = [
        ("bio", "B AY2 OW0"), ("micro", "M AY2 K R OW0"), ("hydro", "HH AY2 D R OW0"),
        ("electro", "IH0 L EH2 K T R OW0"), ("thermo", "TH ER2 M OW0"), ("astro", "AE2 S T R OW0"),
        ("geo", "JH IY2 OW0"), ("photo", "F OW2 T OW0"), ("psycho", "S AY2 K OW0"), ("neuro", "N UH2 R OW0"),
        ("aero", "EH2 R OW0"), ("nano", "N AE2 N OW0"), ("techno", "T EH2 K N OW0"), ("hyper", "HH AY2 P ER0"),
        ("mega", "M EH2 G AH0"), ("cryo", "K R AY2 OW0"), ("pyro", "P AY2 R OW0"), ("ultra", "AH2 L T R AH0"),
        ("cyber", "S AY2 B ER0"),
    ]

    /// Common second halves of compound words (4+ letters, longest first), for rule 3 of `compound`.
    private static let compoundTails: [String] = [
        "ground", "water", "stone", "light", "house", "field", "board", "storm", "shell", "print", "point",
        "wood", "line", "side", "work", "ship", "land", "fall", "wind", "bird", "fish", "time", "book",
        "door", "yard", "hole", "mark", "path", "port", "rock", "room", "sand", "shop", "town", "tree", "wall",
    ]

    private static let combiningForms: [(form: String, sounds: [String])] = {
        let parsed = combiningFormTable.map { entry in
            (form: entry.0, sounds: entry.1.split(separator: " ").map { String($0) })
        }
        return parsed.sorted { $0.form.count > $1.form.count }
    }()

    /// For a word that is not in the dictionary but is built from known pieces. Tried in this order; the first to work wins:
    /// 1. (8+ letters) a combining form from the table above plus a dictionary word (or a dictionary word with an ending),
    ///    4+ letters left over; allowed for any word, capitalised or not;
    /// 2. (8+ letters) a dictionary word of 4+ letters plus a common short second half (`compoundTails`: water, line,
    ///    light, ...), same stress rule and name rule as 3;
    /// 3. (6+ letters) any two dictionary pieces (`bestTwoWordSplit`): every split point is tried, a split counts only
    ///    when BOTH pieces are in the dictionary, and the best one wins. The first piece keeps its main stress and the
    ///    second drops to secondary, as in English compounds.
    /// A capitalised word (a name, or a title such as "Dockmaster") skips rule 2 and is held to a stricter rule 3: 8+
    /// letters, and the pieces 4+ letters each (or one 3-letter piece beside one of 5+): "Dockmaster", "Silverstream",
    /// "Oakhaven" split; short names ("Gorlon", "Imani", "Yusuf") never do. On the sample stories every capitalised unknown
    /// word that split was a real compound except two foreign or odd ones.
    /// Each use is noted in `KokoroFallbackLog`; add the word to `KokoroPronunciationOverrides` if it sounds wrong.
    private func compound(_ word: String, capitalized: Bool) -> [String]? {
        guard word.count >= 6, word.allSatisfy({ $0.isLetter }) else { return nil }
        if word.count >= 8 {
            for (form, sounds) in Self.combiningForms where word.hasPrefix(form) && word.count >= form.count + 4 {
                let rest = String(word.dropFirst(form.count))
                if let restSounds = baseEntry(rest) ?? inflected(rest) {
                    KokoroFallbackLog.note(word, how: "compound: \(form)- + \(rest)")
                    return sounds + restSounds
                }
            }
            // A dictionary word + a common short second half ("waterline" = water + line).
            if !capitalized {
                for tail in Self.compoundTails where word.hasSuffix(tail) && word.count - tail.count >= 4 {
                    let head = String(word.dropLast(tail.count))
                    guard let headSounds = baseEntry(head), let tailSounds = baseEntry(tail) else { continue }
                    KokoroFallbackLog.note(word, how: "compound: \(head) + \(tail)")
                    return headSounds + Self.secondaryStress(tailSounds)
                }
            }
        }
        if capitalized && word.count < 8 { return nil }
        return bestTwoWordSplit(word, capitalized: capitalized)
    }

    /// Dictionary fragments that are not words on their own ("ing", "ers", "ion"): never accepted as a piece.
    private static let notRealPieces: Set<String> = ["ing", "ings", "ers", "ion", "ines", "inger", "ton", "tal", "ness"]

    /// "woodsmoke" = wood + smoke, "firepit" = fire + pit, "windowsill" = window + sill. Every split point from 3 letters in
    /// to 3 letters from the end is tried. A split counts only when BOTH pieces are in the dictionary (a piece may be a
    /// dictionary word with an ending, as in "stonemasons"; `notRealPieces` are refused), and not when both pieces are only
    /// 3 letters ("flo" + "ury", "yea" + "sty"). Of the splits that count, the best is chosen by, in order: a first piece
    /// that does not end in "s" ("wood" + "smoke", not "woods" + "moke"; "door" + "stop", not "doors" + "top"), the longest
    /// shortest piece ("lamp" + "light", not "lam" + "plight"), then the longer first piece. Tested on the stories in
    /// sample-stories (see other/pronunciation-scan-as-built-v1.md): about 62 of 66 splits were right.
    private func bestTwoWordSplit(_ word: String, capitalized: Bool) -> [String]? {
        let letters = Array(word)
        guard letters.count >= 6 else { return nil }
        var best: (key: [Int], first: String, second: String, firstSounds: [String], secondSounds: [String])?
        for split in 3...(letters.count - 3) {
            let first = String(letters[..<split])
            let second = String(letters[split...])
            guard max(first.count, second.count) >= 4 else { continue }
            // A capitalised word may be a name: two 4+ letter pieces, or a 3-letter piece beside one of 5+.
            if capitalized, min(first.count, second.count) < 4, max(first.count, second.count) < 5 { continue }
            guard !Self.notRealPieces.contains(first), !Self.notRealPieces.contains(second) else { continue }
            guard let firstSounds = pieceSounds(first), let secondSounds = pieceSounds(second) else { continue }
            let key = [first.hasSuffix("s") ? 1 : 0, -min(first.count, second.count), -first.count]
            if best == nil || key.lexicographicallyPrecedes(best!.key) {
                best = (key, first, second, firstSounds, secondSounds)
            }
        }
        guard let found = best else { return nil }
        KokoroFallbackLog.note(word, how: "compound: \(found.first) + \(found.second)")
        return found.firstSounds + Self.secondaryStress(found.secondSounds)
    }

    /// The sounds of a piece of a compound: a dictionary word, or a dictionary word with an ending. Writes nothing to the
    /// log (the pieces tried and not chosen are not "used").
    private func pieceSounds(_ piece: String) -> [String]? {
        baseEntry(piece) ?? inflected(piece, logUse: false)
    }

    /// The second half of a compound drops its main stress to secondary.
    private static func secondaryStress(_ sounds: [String]) -> [String] {
        sounds.map { $0.hasSuffix("1") ? String($0.dropLast()) + "2" : $0 }
    }

    /// A hand-written override (`KokoroPronunciationOverrides`) wins over the dictionary.
    private func baseEntry(_ key: String) -> [String]? {
        KokoroPronunciationOverrides.parsed[key] ?? entries[key]
    }

    private enum Ending { case ed, s, ing, ly }

    /// For a word the dictionary lacks (it has "hum" but not "hummed", "comm" but not "comms"): finds the base word
    /// and adds the ending by the usual sound rules, instead of letting the spelling guess read "-ed" as a syllable.
    /// Only whole-letter words of 5+ letters with a base of 3+ letters are tried; anything else returns nil.
    private func inflected(_ word: String, logUse: Bool = true) -> [String]? {
        guard word.count >= 5, word.allSatisfy({ $0.isLetter }) else { return nil }
        let endings: [(String, Ending)] = [("ing", .ing), ("ed", .ed), ("ly", .ly), ("es", .s), ("s", .s)]
        for (suffix, ending) in endings where word.hasSuffix(suffix) {
            let base = String(word.dropLast(suffix.count))
            guard base.count >= 3 else { continue }
            for stem in stemCandidates(for: base) {
                guard let stemPhonemes = baseEntry(stem) else { continue }
                if logUse { KokoroFallbackLog.note(word, how: "derived from \(stem) + -\(suffix)") }
                return Self.attach(ending, to: stemPhonemes)
            }
        }
        return nil
    }

    /// Spellings of the base word, most likely first: humm -> hum (doubled consonant), carri -> carry, mov -> move
    /// (vowel + one consonant), then the text as it stands (walk), then with an e added (rustl -> rustle). The first one the dictionary knows is used.
    private func stemCandidates(for base: String) -> [String] {
        let chars = Array(base)
        guard let last = chars.last else { return [] }
        let vowels: Set<Character> = ["a", "e", "i", "o", "u"]
        var out: [String] = []
        if chars.count >= 3, last == chars[chars.count - 2], !vowels.contains(last), !"lsfz".contains(last) {
            out.append(String(base.dropLast()))
        }
        if last == "i" { out.append(String(base.dropLast()) + "y") }
        if chars.count >= 2, !vowels.contains(last), !"wxy".contains(last), vowels.contains(chars[chars.count - 2]) {
            out.append(base + "e")
        }
        out.append(base)
        // British doubled L: pencilled / dialled / labelling -> pencil, dial, label (after the base itself, so "killed" and
        // "called" still find "kill" and "call").
        if base.hasSuffix("ll"), base.count >= 4 { out.append(String(base.dropLast())) }
        // Last resort, for consonant clusters before a silent e (rustl -> rustle, tangl -> tangle).
        if !vowels.contains(last), !"wxy".contains(last) { out.append(base + "e") }
        return out
    }

    private static let voicelessEnd: Set<String> = ["P", "T", "K", "F", "TH", "S", "SH", "CH", "HH"]
    private static let sibilantEnd: Set<String> = ["S", "Z", "SH", "ZH", "CH", "JH"]

    /// Adds an ending to a base word's ARPAbet: -ed is "id" after T/D, "t" after other unvoiced sounds, else "d";
    /// -s is "iz" after S/Z/SH/ZH/CH/JH, "s" after P/T/K/F/TH, else "z"; -ing is "ih-ng"; -ly is "lee".
    private static func attach(_ ending: Ending, to stem: [String]) -> [String] {
        let last = stem.last.map { phoneme in phoneme.filter { !$0.isNumber } } ?? ""
        switch ending {
        case .ing:
            return stem + ["IH0", "NG"]
        case .ly:
            return stem + ["L", "IY0"]
        case .ed:
            if last == "T" || last == "D" { return stem + ["IH0", "D"] }
            return stem + [voicelessEnd.contains(last) ? "T" : "D"]
        case .s:
            if sibilantEnd.contains(last) { return stem + ["IH0", "Z"] }
            return stem + [["P", "T", "K", "F", "TH"].contains(last) ? "S" : "Z"]
        }
    }

    private func loadIfNeeded() {
        lock.lock()
        defer { lock.unlock() }
        guard !isLoaded else { return }
        isLoaded = true

        guard let url = Bundle.main.url(forResource: "cmudict", withExtension: "txt") else {
            // Not bundled yet -- see `other/kokoro_model_setup.md`.
            // Every lookup falls through to the letter-to-sound rules
            // until this file is added, which is safe (lower average
            // quality, never a crash) rather than silent, since this
            // print is impossible to miss in a console/device log.
            print("[FamilyRoadShow/Kokoro] cmudict.txt not found in bundle -- every word will use the letter-to-sound fallback. See other/kokoro_model_setup.md.")
            return
        }

        guard let data = try? String(contentsOf: url, encoding: .utf8) else {
            print("[FamilyRoadShow/Kokoro] cmudict.txt found but unreadable at \(url.path)")
            return
        }

        var parsed: [String: [String]] = [:]
        parsed.reserveCapacity(130_000)
        data.enumerateLines { line, _ in
            guard !line.isEmpty, !line.hasPrefix(";;;") else { return }
            // Strip a trailing inline "# comment", if present, BEFORE
            // splitting into word/phonemes -- a handful of entries in
            // the bundled file have these (see this class's own doc
            // comment).
            var content = Substring(line)
            if let hashIndex = content.firstIndex(of: "#") {
                content = content[content.startIndex..<hashIndex]
            }
            guard let firstSpace = content.firstIndex(of: " ") else { return }
            var key = String(content[content.startIndex..<firstSpace])
            // Alternate-pronunciation entries look like "read(2)" --
            // strip the "(n)" suffix so they fold into the SAME key
            // as the bare word, then keep only whichever one (bare or
            // alternate) is parsed FIRST for that key, which in this
            // file's own sort order is always the bare entry.
            if let parenIndex = key.firstIndex(of: "(") {
                key = String(key[key.startIndex..<parenIndex])
            }
            guard parsed[key] == nil else { return }
            let phonemesPart = content[content.index(after: firstSpace)...]
            let tokens = phonemesPart.split(separator: " ").map(String.init)
            guard !tokens.isEmpty else { return }
            parsed[key] = tokens
        }
        entries = parsed
        if AppConfig.logKokoroCoreMLDebug {
            print("[FamilyRoadShow/Kokoro] cmudict loaded: \(entries.count) words")
        }
    }
}

/// Fallback pronunciation rules for words `KokoroLexicon` doesn't
/// have -- invented names, neologisms, typos, anything a reader typed
/// into a custom story prompt that isn't in a dictionary. This is
/// deliberately a simple, ORIGINAL rule set (common English
/// digraph/vowel-team patterns plus a per-letter default), not a port
/// of any existing G2P engine's algorithm -- approximate by design.
/// For ordinary narrated prose the dictionary above covers the
/// overwhelming majority of real words (~126,000 entries), so this
/// tier firing often on real story text would itself be a signal
/// something's off (e.g. the bundled dictionary failed to load)
/// rather than expected behavior.
enum KokoroLetterToSoundRules {
    /// Ordered, longest-match-first spelling patterns, each mapped to
    /// the ARPAbet phonemes they most commonly represent in English.
    /// Stress is always marked "1" (primary) on the first vowel
    /// phoneme produced and "0" (unstressed) on every vowel after it
    /// -- a crude but reasonable default for the short, often
    /// single-or-two-syllable invented words this tier actually sees.
    private static let patterns: [(String, [String])] = [
        // Common consonant digraphs/trigraphs.
        ("tch", ["CH"]), ("dge", ["JH"]),
        ("sh", ["SH"]), ("ch", ["CH"]), ("th", ["TH"]), ("ph", ["F"]),
        ("wh", ["W"]), ("ck", ["K"]), ("ng", ["NG"]), ("qu", ["K", "W"]),
        ("gh", []), // usually silent (e.g. "night", "though")
        // Vowel teams / common vowel spellings, longest first.
        ("igh", ["AY", "1"]), ("eigh", ["EY", "1"]),
        ("ough", ["AH", "1", "F"]),
        ("ee", ["IY", "1"]), ("ea", ["IY", "1"]), ("oo", ["UW", "1"]),
        ("ai", ["EY", "1"]), ("ay", ["EY", "1"]),
        ("oa", ["OW", "1"]), ("ow", ["OW", "1"]), ("ou", ["AW", "1"]),
        ("oi", ["OY", "1"]), ("oy", ["OY", "1"]),
        ("au", ["AO", "1"]), ("aw", ["AO", "1"]),
        ("ie", ["IY", "1"]), ("ue", ["UW", "1"]),
    ]

    /// Single-letter default mapping, used once none of `patterns`
    /// matches at the current position.
    private static let singleLetter: [Character: [String]] = [
        "a": ["AE"], "b": ["B"], "c": ["K"], "d": ["D"], "e": ["EH"],
        "f": ["F"], "g": ["G"], "h": ["HH"], "i": ["IH"], "j": ["JH"],
        "k": ["K"], "l": ["L"], "m": ["M"], "n": ["N"], "o": ["AA"],
        "p": ["P"], "q": ["K"], "r": ["R"], "s": ["S"], "t": ["T"],
        "u": ["AH"], "v": ["V"], "w": ["W"], "x": ["K", "S"], "y": ["Y"],
        "z": ["Z"],
    ]

    private static let vowelLetters: Set<Character> = ["a", "e", "i", "o", "u", "y"]

    /// Sounds that are made without the voice: a past-tense "-ed" after one of them is "t" (walked, plomped).
    private static let voicelessEnd: Set<String> = ["P", "T", "K", "F", "TH", "S", "SH", "CH", "HH"]

    static func phonemize(_ word: String) -> [String] {
        let chars = Array(word.lowercased())
        // A past-tense "-ed" is a silent "e" and a "d": "splayed" is "splay" + "d", not "splay-ehd". After "t" or "d" it is
        // the syllable "id" (waited). Only for plain letters, 5+ letters, a stem of 3+ letters that does not end in a vowel
        // letter other than "y" ("-eed", "-ied", "-ued" words are left to the rules below).
        if chars.count >= 5, chars.suffix(2) == ["e", "d"], chars.allSatisfy({ $0.isLetter }) {
            let stem = Array(chars.dropLast(2))
            if let last = stem.last, !"aeiou".contains(last) {
                var stemSounds = phonemize(String(stem))
                if last == "t" || last == "d" {
                    stemSounds += ["IH0", "D"]
                } else {
                    let lastSound = stemSounds.last { !["0", "1", "2"].contains($0) }?.filter { !$0.isNumber } ?? ""
                    stemSounds.append(voicelessEnd.contains(lastSound) ? "T" : "D")
                }
                return stemSounds
            }
        }
        var phonemes: [String] = []
        var index = 0
        while index < chars.count {
            if chars[index] == "'" || chars[index] == "-" {
                index += 1
                continue
            }
            if let match = longestPatternMatch(chars, at: index) {
                phonemes.append(contentsOf: match.phonemes)
                index += match.length
                continue
            }
            if let mapped = singleLetter[chars[index]] {
                phonemes.append(contentsOf: mapped)
            }
            index += 1
        }
        // Silent trailing "e" after a consonant (e.g. "home", "make")
        // -- drop a final bare "EH"/"AH" produced by the single-letter
        // default for a terminal "e", which the simple per-character
        // walk above has no other way to suppress.
        if chars.last == "e", chars.count > 2, !vowelLetters.contains(chars[chars.count - 2]),
           let last = phonemes.last, last == "EH" || last == "AH" {
            phonemes.removeLast()
        }
        return applyDefaultStress(phonemes)
    }

    private static func longestPatternMatch(_ chars: [Character], at index: Int) -> (phonemes: [String], length: Int)? {
        for (pattern, phonemes) in patterns where index + pattern.count <= chars.count {
            if String(chars[index..<(index + pattern.count)]) == pattern {
                return (phonemes, pattern.count)
            }
        }
        return nil
    }

    /// Marks the first vowel phoneme primary-stressed ("1") and every
    /// later one unstressed ("0"); consonants are left bare, matching
    /// the dictionary's own convention of only marking stress on
    /// vowels.
    private static func applyDefaultStress(_ phonemes: [String]) -> [String] {
        var sawFirstVowel = false
        return phonemes.map { phoneme in
            guard KokoroPhonemeTable.isVowel(phoneme) else { return phoneme }
            defer { sawFirstVowel = true }
            return phoneme + (sawFirstVowel ? "0" : "1")
        }
    }
}

/// Hand-written pronunciations that win over the dictionary and the spelling guess. One line per word: the word in
/// lowercase, and its sounds in ARPAbet (the CMU Pronouncing Dictionary alphabet) separated by spaces, with a stress
/// digit on each vowel (1 = stressed, 0 = unstressed, 2 = secondary). Use it for invented names, jargon, or an
/// ordinary word the dictionary says wrongly. An entry for a base word also feeds the "-ed/-s/-ing/-ly" rule, so
/// "comm" here would also fix "comms".
///
/// Sounds: vowels AA (odd) AE (at) AH (hut; AH0 = the unstressed "uh") AO (ought) AW (cow) AY (hide) EH (Ed)
/// ER (hurt) EY (ate) IH (it) IY (eat) OW (oat) OY (toy) UH (hood) UW (two); consonants B CH D DH (this) F G HH JH
/// (gee) K L M N NG (sing) P R S SH T TH (thin) V W Y Z ZH (vision).
///
/// Examples (remove the slashes to use):
///     "kaelis": "K EY1 L IH0 S",
///     "tarn": "T AA1 R N",
enum KokoroPronunciationOverrides {
    static let words: [String: String] = [
        // Not in the dictionary: "bio" (B AY2 OW0) + "luminescent" (L UW2 M AH0 N EH1 S AH0 N T).
        "bioluminescent": "B AY2 OW0 L UW2 M AH0 N EH1 S AH0 N T",
        "bioluminescence": "B AY2 OW0 L UW2 M AH0 N EH1 S AH0 N S",
        // Not in the dictionary (the spelling guess said "pol-LIN-ator"): pollinate is P AA1 L AH0 N EY2 T.
        "pollinator": "P AA1 L AH0 N EY2 T ER0",
        // Not in the dictionary (the spelling guess said "dow-drop"): "dew" (D UW1) + "drop" (D R AA1 P).
        "dewdrop": "D UW1 D R AA2 P",
        "dewdrops": "D UW1 D R AA2 P S",
        // Not in the dictionary (the spelling guess said "sidd-eh-long"): "side" (S AY1 D) + "long" (L AO1 NG).
        "sidelong": "S AY1 D L AO2 NG",
        // Not in the dictionary (the spelling guess said "crink-led", with a hard L): the same sounds as "wrinkle" and
        // "tinkle" with a K at the front, "crink-uhl".
        "crinkle": "K R IH1 NG K AH0 L",
        "crinkles": "K R IH1 NG K AH0 L Z",
        "crinkled": "K R IH1 NG K AH0 L D",
        "crinkling": "K R IH1 NG K AH0 L IH0 NG",
        "crinkly": "K R IH1 NG K L IY0",
        // Not in the dictionary (the spelling guess said "splay-ehd" for splayed).
        "splay": "S P L EY1",
        "splays": "S P L EY1 Z",
        "splayed": "S P L EY1 D",
        "splaying": "S P L EY1 IH0 NG",
        // Accented words spelled by sound in `KokoroTextNormalizer.accentedSpecials` (and "déjà", which loses its accents to
        // "deja", "dee-juh" in the dictionary, but is "day-zhah vu").
        "rezumay": "R EH1 Z AH0 M EY2",
        "rezumays": "R EH1 Z AH0 M EY2 Z",
        "pinyata": "P IH0 N Y AA1 T AH0",
        "pinyatas": "P IH0 N Y AA1 T AH0 Z",
        "manyana": "M AA0 N Y AA1 N AH0",
        "deja": "D EY2 ZH AA1",
        // Not in the dictionary; the spelling guess read the "gue" as "g-you". It is "muh-RANG" (a French word, like "tongue" its
        // "ue" is silent).
        "meringue": "M ER0 AE1 NG",
        "meringues": "M ER0 AE1 NG Z",
        // The dictionary lists "duh-TOUR" first and "DEE-tour" second (detour(2)); the first is what was used. "DEE-tour" is
        // how it is said in the US, so the second is now the only one. Its "tour" keeps a secondary stress (UH2): with the
        // dictionary's unstressed UH0 it came out as "dee-ter".
        "detour": "D IY1 T UH2 R",
        "detours": "D IY1 T UH2 R Z",
        "detoured": "D IY1 T UH2 R D",
        "detouring": "D IY1 T UH2 R IH0 NG",
        // Not in the dictionary, and too short for the compound rule (7 and 8 letters; "wax" and "lace" are short pieces):
        // "bees" (B IY1 Z) + "wax" (W AE1 K S), "boot" (B UW1 T) + "lace" (L EY1 S), second piece at secondary stress.
        "beeswax": "B IY1 Z W AE2 K S",
        "bootlace": "B UW1 T L EY2 S",
        "bootlaces": "B UW1 T L EY2 S IH0 Z",
        // In the dictionary as ZH AA1 N R AH0 ("zhon-ruh"), but heard with a hard G at the start. A "j" sound (JH, "jon-ruh")
        // is what the model renders cleanly and what the reader expects to hear.
        "genre": "JH AA1 N R AH0",
        "genres": "JH AA1 N R AH0 Z",
        "subgenre": "S AH1 B JH AA2 N R AH0",
        "subgenres": "S AH1 B JH AA2 N R AH0 Z",
    ]

    static let parsed: [String: [String]] = words.reduce(into: [:]) { result, entry in
        let sounds = entry.value.split(separator: " ").map { String($0).uppercased() }
        if !sounds.isEmpty { result[entry.key.lowercased()] = sounds }
    }
}

/// Log (when `AppConfig.logKokoroUnknownWords` or `logKokoroCoreMLDebug` is true) of every word the narration could not take
/// straight from the dictionary, printed once per word per launch: words read from a guess at their spelling (the
/// likeliest to sound wrong: add them to `KokoroPronunciationOverrides`), and words built from a base word plus an
/// ending (worth a listen to check the rule).
enum KokoroFallbackLog {
    static let spellingGuess = "SPELLING GUESS (add to KokoroPronunciationOverrides if it sounds wrong)"
    private static let lock = NSLock()
    private static var seen = Set<String>()
    /// The thread a Library scan (`collect`) is running on, and what it has gathered so far. Only that thread's notes are
    /// gathered, so narration being rendered in the background at the same time cannot add words from other text.
    private static var collectingThread: ObjectIdentifier?
    private static var collected: [(word: String, how: String)] = []
    /// The thread inside `quietly`, whose lookups are checks, not uses, and are not logged or collected.
    private static var quietThread: ObjectIdentifier?

    /// Runs `body`, a lookup made only to check whether a word is known, without it being noted as a word the voice used.
    static func quietly<T>(_ body: () -> T) -> T {
        lock.lock()
        let previous = quietThread
        quietThread = ObjectIdentifier(Thread.current)
        lock.unlock()
        defer {
            lock.lock()
            quietThread = previous
            lock.unlock()
        }
        return body()
    }

    static func note(_ word: String, how: String) {
        lock.lock()
        defer { lock.unlock() }
        if let quietThread, quietThread == ObjectIdentifier(Thread.current) { return }
        // The Library scan (Settings > Advanced) wants every use, so it is gathered before the once-per-launch check.
        if let collectingThread, collectingThread == ObjectIdentifier(Thread.current) {
            collected.append((word: word, how: how))
        }
        guard AppConfig.logKokoroUnknownWords || AppConfig.logKokoroCoreMLDebug else { return }
        guard seen.insert(word).inserted else { return }
        print("[FamilyRoadShow/Kokoro] \(word): \(how)")
    }

    /// Runs `body` (which must do its phonemizing on this same thread, without awaiting) and returns every word it had to
    /// guess or build from pieces, in order, repeats included. Used by `PronunciationScan`.
    static func collect(_ body: () -> Void) -> [(word: String, how: String)] {
        lock.lock()
        collectingThread = ObjectIdentifier(Thread.current)
        collected = []
        lock.unlock()
        body()
        lock.lock()
        defer { lock.unlock() }
        let result = collected
        collected = []
        collectingThread = nil
        return result
    }
}
