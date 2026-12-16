import Foundation

/// Bridges `KokoroG2P`'s ARPAbet output (CMU Pronouncing Dictionary's
/// own phoneme alphabet -- stress digits on vowels, no IPA) to the
/// IPA-flavored phoneme vocabulary Kokoro-82M's model was actually
/// trained on (misaki's own espeak-ng-derived symbol set). `vocab`
/// below is the real, complete 178-entry table from hexgrad/Kokoro-82M's
/// `config.json`, pasted directly by Matt rather than fetched -- HF's
/// page view truncated the JSON before the object closed on two
/// separate WebFetch attempts, so this is the verified, exact table,
/// not a reconstruction.
///
/// `arpabetToIPA`/`ipaUnit(forBase:stressDigit:)` is the still-soft
/// part: it maps CMUdict's ARPAbet phonemes onto specific vocab
/// symbols by cross-referencing each one against standard ARPAbet/IPA
/// correspondence and what's actually present in the real table
/// (which settled several real ambiguities -- see inline comments,
/// e.g. "R" has no plain "r" entry at all, only "ɹ"; "CH"/"JH" are
/// single ligature glyphs "ʧ"/"ʤ", not two-character "tʃ"/"dʒ"; "G"
/// is IPA "ɡ", not ASCII "g", which isn't in the table). The one
/// GENUINE remaining guess is `useCompactDiphthongForms` below --
/// see its own doc comment. Everything else here is either copied
/// directly from the real vocab or standard, well-established
/// phonetic correspondence, not a guess.
enum KokoroPhonemeTable {
    private static let vowelBases: Set<String> = [
        "AA", "AE", "AH", "AO", "AW", "AY", "EH", "ER", "EY",
        "IH", "IY", "OW", "OY", "UH", "UW",
    ]

    static func isVowel(_ phoneme: String) -> Bool {
        vowelBases.contains(base(of: phoneme))
    }

    private static func base(of phoneme: String) -> String {
        guard let last = phoneme.last, last.isNumber else { return phoneme }
        return String(phoneme.dropLast())
    }

    /// Direct, unambiguous ARPAbet -> vocab-symbol mappings -- every
    /// one of these is a single phoneme with no stress- or dialect-
    /// dependent variant, confirmed present in the real `vocab` table
    /// below.
    private static let arpabetToIPA: [String: String] = [
        "AA": "ɑ", "AE": "æ", "AO": "ɔ", "EH": "ɛ", "IH": "ɪ", "IY": "i",
        "UH": "ʊ", "UW": "u",
        "B": "b", "CH": "ʧ", "D": "d", "DH": "ð", "F": "f", "G": "ɡ",
        "HH": "h", "JH": "ʤ", "K": "k", "L": "l", "M": "m", "N": "n",
        "NG": "ŋ", "P": "p", "R": "ɹ", "S": "s", "SH": "ʃ", "T": "t",
        "TH": "θ", "V": "v", "W": "w", "Y": "j", "Z": "z", "ZH": "ʒ",
    ]

    /// !!! THE ONE REMAINING GUESS IN THIS FILE. The real vocab has
    /// single uppercase-letter entries -- "A":24, "I":25, "O":31,
    /// "W":39, "Y":41 -- alongside the expected lowercase IPA vowels.
    /// Based on how Kokoro/misaki's English phoneme set is generally
    /// described, these are almost certainly compact one-token forms
    /// for the five US-English diphthongs: A=/eɪ/ (face), I=/aɪ/
    /// (price), O=/oʊ/ (goat), W=/aʊ/ (mouth), Y=/ɔɪ/ (choice) --
    /// rather than the model ever seeing those as two separate
    /// adjacent vowel tokens. That's a real, not-certain inference,
    /// not something read off the config file itself (nothing in
    /// `config.json` says what these five letters mean). `true` uses
    /// those compact forms; `false` falls back to the fully decomposed
    /// two-symbol IPA ("eɪ", "aɪ", "oʊ", "aʊ", "ɔɪ") built from vowels
    /// definitely in the table. Flip this and listen to a few words
    /// with each of these five sounds once real narration is running
    /// -- whichever is correct should be audibly obviously better, and
    /// it's a one-line change either way. (Three more uppercase
    /// entries -- "Q":33, "S":35, "T":36 -- are in the real vocab too
    /// but have no ARPAbet phoneme that obviously maps to them, so
    /// they're simply never emitted here; if narration quality points
    /// at a specific gap later, that's the place to look.)
    static var useCompactDiphthongForms = true

    private static let primaryStressSymbol = "ˈ"
    private static let secondaryStressSymbol = "ˌ"

    /// One ARPAbet phoneme (base + optional stress digit) -> the
    /// vocab symbol(s) it should produce. Pulled out of
    /// `arpabetToIPA` for the phonemes whose correct symbol depends on
    /// stress or is a diphthong: "AH0" (unstressed, the schwa in e.g.
    /// "sofa") is a genuinely different vowel than stressed "AH1"/
    /// "AH2" ("ə" vs "ʌ"), confirmed by both symbols being present in
    /// the real vocab; likewise "ER0" (the reduced "-er" in
    /// "teacher") is the single rhotic-schwa symbol "ɚ", while
    /// stressed "ER1"/"ER2" (as in "bird") has no single precomposed
    /// symbol in this vocab, so it's built from "ɜ" + "ɹ".
    private static func ipaUnit(forBase base: String, stressDigit: Character?) -> String? {
        switch base {
        case "AH": return stressDigit == "0" ? "ə" : "ʌ"
        case "ER": return stressDigit == "0" ? "ɚ" : "ɜɹ"
        case "AW": return useCompactDiphthongForms ? "W" : "aʊ"
        case "AY": return useCompactDiphthongForms ? "I" : "aɪ"
        case "EY": return useCompactDiphthongForms ? "A" : "eɪ"
        case "OW": return useCompactDiphthongForms ? "O" : "oʊ"
        case "OY": return useCompactDiphthongForms ? "Y" : "ɔɪ"
        default: return arpabetToIPA[base]
        }
    }

    /// Converts one word's ARPAbet phoneme list into an IPA string,
    /// stress markers placed immediately before the syllable they mark.
    static func ipaString(for phonemes: [String]) -> String {
        var result = ""
        for (index, phoneme) in phonemes.enumerated() {
            let digit = phoneme.last?.isNumber == true ? phoneme.last : nil
            if flapT, isFlap(at: index, in: phonemes) {
                result += "\u{027E}"   // "ɾ", the American tap: wa-DER, not wa-TER
                continue
            }
            guard let ipa = ipaUnit(forBase: base(of: phoneme), stressDigit: digit) else { continue }
            if digit == "1" {
                result += primaryStressSymbol
            } else if digit == "2" {
                result += secondaryStressSymbol
            }
            result += ipa
        }
        return result
    }

    /// American "t" between a vowel (or vowel + r) and an unstressed vowel is a quick tap, "ɾ": water -> "wɔɾɚ", city,
    /// better, little, waiting. The dictionary has a plain T there, so the voice said "wa-ter" with a crisp t. Not for a
    /// "t" that starts a word, follows another consonant (winter, after, doctor) or precedes a stressed vowel (attack,
    /// hotel) or is followed by a final "-n" (Martin, button, cotton, kitten). Kokoro's vocabulary has "ɾ" for exactly
    /// this (US only). Set false to go back to a plain "t".
    static let flapT = true

    private static func isFlap(at index: Int, in phonemes: [String]) -> Bool {
        guard phonemes[index] == "T", index >= 1, index + 1 < phonemes.count else { return false }
        func isVowel(_ phoneme: String) -> Bool { phoneme.last?.isNumber == true }
        let next = phonemes[index + 1]
        guard isVowel(next) else { return false }
        let nextBase = base(of: next)
        let unstressedNext = next.hasSuffix("0") || (next.hasSuffix("2") && (nextBase == "AH" || nextBase == "ER"))
        guard unstressedNext else { return false }
        // Not before a final "-n" (Martin, button, cotton, written, kitten, certain, Burton): there the "t" is said
        // crisply (or held back), never tapped: "Mar-tin", not "Mar-din".
        if (next == "AH0" || next == "IH0"), index + 2 < phonemes.count, phonemes[index + 2] == "N" { return false }
        let previous = phonemes[index - 1]
        if isVowel(previous) { return true }
        return previous == "R" && index >= 2 && isVowel(phonemes[index - 2])
    }

    /// Builds the token ids for a run of `KokoroG2P.Word` items: each
    /// word's IPA, and each punctuation mark as its own vocab symbol
    /// (`, . ! ? ; : — … ( ) “ ”`), with the vocab's word-boundary symbol
    /// (plain space, id 16) wherever the SOURCE text had whitespace --
    /// the same spacing the reference implementation (misaki) produces,
    /// e.g. `jacket. Coolidge` -> `...t. k...` (mark glued to the word
    /// before it, then a space). The whole string is tokenized in one pass.
    /// Paragraph breaks aren't tokens; the engine splits chunks there
    /// before calling this, so any that remain are skipped.
    static func tokenIds(forWords words: [KokoroG2P.Word]) -> [Int] {
        var ipa = ""
        var afterBreak = false
        for word in words {
            let piece: String
            switch word.kind {
            case .word: piece = ipaString(for: word.phonemes)
            case .punctuation: piece = word.text
            case .paragraphBreak:
                afterBreak = true
                continue
            }
            guard !piece.isEmpty else { continue }
            if !ipa.isEmpty && (word.spaceBefore || afterBreak) { ipa += " " }
            afterBreak = false
            // A question mark on its own barely lifts the voice at the end, so a question sounds like a statement.
            // Put Kokoro's rising-pitch symbol right before it, glued to the last word ("compressor↗?").
            if word.kind == .punctuation, word.text == "?", !questionMarker.isEmpty, let last = ipa.last, last != " " {
                ipa += questionMarker
            }
            ipa += piece
        }
        return tokenIds(forIPA: ipa)
    }

    /// Off by default: Matt tried rising and falling and neither made a question sound like one (see `QuestionRise` in the engine for what does). The symbol put before every "?" (see `tokenIds(forWords:)`). Kokoro's vocabulary has "\u{2197}" (rising),
    /// "\u{2198}" (falling) and "\u{2192}" (level) intonation symbols. Empty = no symbol. It is `var` only so the
    /// device test can try the alternatives by ear; the app always uses the default. It is part of the narration
    /// cache key (`KokoroCoreMLNarrationEngine.cacheKey`), so changing it re-renders questions.
    nonisolated(unsafe) static var questionMarker = ""

    /// Symbol -> integer id, straight from Kokoro-82M's `config.json`
    /// `vocab` object, pasted directly by Matt (see this file's header).
    static let vocab: [String: Int] = [
        ";": 1, ":": 2, ",": 3, ".": 4, "!": 5, "?": 6,
        "—": 9, "…": 10, "\"": 11, "(": 12, ")": 13, "\u{201C}": 14, "\u{201D}": 15,
        " ": 16, "\u{0303}": 17,
        "ʣ": 18, "ʥ": 19, "ʦ": 20, "ʨ": 21, "ᵝ": 22, "\u{AB67}": 23,
        "A": 24, "I": 25, "O": 31, "Q": 33, "S": 35, "T": 36, "W": 39, "Y": 41,
        "ᵊ": 42,
        "a": 43, "b": 44, "c": 45, "d": 46, "e": 47, "f": 48, "h": 50,
        "i": 51, "j": 52, "k": 53, "l": 54, "m": 55, "n": 56, "o": 57,
        "p": 58, "q": 59, "r": 60, "s": 61, "t": 62, "u": 63, "v": 64,
        "w": 65, "x": 66, "y": 67, "z": 68,
        "ɑ": 69, "ɐ": 70, "ɒ": 71, "æ": 72, "β": 75, "ɔ": 76, "ɕ": 77,
        "ç": 78, "ɖ": 80, "ð": 81, "ʤ": 82, "ə": 83, "ɚ": 85, "ɛ": 86,
        "ɜ": 87, "ɟ": 90, "ɡ": 92, "ɥ": 99, "ɨ": 101, "ɪ": 102, "ʝ": 103,
        "ɯ": 110, "ɰ": 111, "ŋ": 112, "ɳ": 113, "ɲ": 114, "ɴ": 115,
        "ø": 116, "ɸ": 118, "θ": 119, "œ": 120, "ɹ": 123, "ɾ": 125,
        "ɻ": 126, "ʁ": 128, "ɽ": 129, "ʂ": 130, "ʃ": 131, "ʈ": 132,
        "ʧ": 133, "ʊ": 135, "ʋ": 136, "ʌ": 138, "ɣ": 139, "ɤ": 140,
        "χ": 142, "ʎ": 143, "ʒ": 147, "ʔ": 148,
        "ˈ": 156, "ˌ": 157, "ː": 158, "ʰ": 162, "ʲ": 164,
        "↓": 169, "→": 171, "↗": 172, "↘": 173, "ᵻ": 177,
    ]

    /// Longest-match tokenizer over `vocab`'s keys -- handles the
    /// multi-character sequences this table can still produce (e.g.
    /// decomposed "aʊ"/"eɪ" when `useCompactDiphthongForms` is false,
    /// or the always-decomposed stressed "ɜɹ") the same way it handles
    /// single-character symbols, by always preferring the longest key
    /// actually present at each position.
    static func tokenIds(forIPA ipa: String) -> [Int] {
        let longestKeyLength = vocab.keys.map(\.count).max() ?? 1
        let chars = Array(ipa)
        var ids: [Int] = []
        var index = 0
        while index < chars.count {
            var matched = false
            let maxLength = min(longestKeyLength, chars.count - index)
            if maxLength > 0 {
                for length in stride(from: maxLength, through: 1, by: -1) {
                    let candidate = String(chars[index..<(index + length)])
                    if let id = vocab[candidate] {
                        ids.append(id)
                        index += length
                        matched = true
                        break
                    }
                }
            }
            if !matched {
                print("[FamilyRoadShow/Kokoro] No vocab entry for symbol '\(chars[index])' -- skipped.")
                index += 1
            }
        }
        return ids
    }
}
