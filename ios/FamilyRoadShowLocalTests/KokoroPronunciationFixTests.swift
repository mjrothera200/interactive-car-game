import XCTest
@testable import FamilyRoadShow

/// Words found by the Pronunciation Scan (Settings > Advanced) that were read from a spelling guess and sounded wrong,
/// and then fixed in `KokoroPronunciationOverrides`. One row per fix: the sentence it was found in (from the scan's
/// CSV), the word, and the sounds it must now have. Add a row each time a word is fixed.
final class KokoroPronunciationFixTests: XCTestCase {
    private struct Fix {
        let sentence: String
        let word: String
        /// The ARPAbet sounds the word must get, space separated (stress digits included).
        let sounds: String
    }

    private let fixes: [Fix] = [
        Fix(sentence: "Matt\u{2019}s eyes crinkled.", word: "crinkled", sounds: "K R IH1 NG K AH0 L D"),
        Fix(sentence: "The paper crinkles in her hand.", word: "crinkles", sounds: "K R IH1 NG K AH0 L Z"),
        Fix(sentence: "She rubbed the thread with beeswax.", word: "beeswax", sounds: "B IY1 Z W AE2 K S"),
        Fix(sentence: "He tied his bootlace in a double knot.", word: "bootlace", sounds: "B UW1 T L EY2 S"),
        Fix(sentence: "A crinkling sound came from the bag.", word: "crinkling", sounds: "K R IH1 NG K AH0 L IH0 NG"),
    ]

    func testFixedWordsHaveTheirSoundsAndAreNoLongerGuesses() {
        for fix in fixes {
            let words = KokoroG2P.phonemize(fix.sentence)
            guard let found = words.first(where: { $0.kind == .word && $0.text.lowercased() == fix.word }) else {
                XCTFail("\"\(fix.word)\" not found in: \(fix.sentence)")
                continue
            }
            XCTAssertEqual(found.phonemes.joined(separator: " "), fix.sounds, fix.word)
            XCTAssertTrue(found.fromDictionary, "\(fix.word) is still a spelling guess")
        }
    }

    func testFixedSentencesNoLongerShowUpInTheScan() {
        let source = PronunciationScan.Source(
            title: "Fixes", id: "00000000-0000-0000-0000-000000000000", parts: fixes.map(\.sentence)
        )
        let listed = Set(PronunciationScan.run([source]).findings.map(\.word))
        for fix in fixes {
            XCTAssertFalse(listed.contains(fix.word), "\(fix.word) is still listed by the scan")
        }
    }

    // MARK: Compounds of two dictionary words (words found in the sample stories)

    private let lexicon = KokoroLexicon.shared

    /// The sounds a two-piece compound must get: the first piece as it is, the second with its main stress lowered.
    private func joined(_ first: String, _ second: String) -> [String]? {
        guard let a = lexicon.phonemes(for: first), let b = lexicon.phonemes(for: second) else { return nil }
        return a + b.map { $0.hasSuffix("1") ? String($0.dropLast()) + "2" : $0 }
    }

    func testWordsMadeOfTwoDictionaryWordsAreSplitAtTheBestPlace() {
        let compounds: [(word: String, first: String, second: String)] = [
            ("woodsmoke", "wood", "smoke"),      // not woods + moke
            ("firepit", "fire", "pit"),
            ("windowsill", "window", "sill"),    // not windows + ill
            ("lamplight", "lamp", "light"),      // not lam + plight
            ("doorstop", "door", "stop"),        // not doors + top
            ("hatband", "hat", "band"),
            ("mapmaker", "map", "maker"),
            ("barstools", "bar", "stools"),
            ("hoofprints", "hoof", "prints"),
            ("whisperwood", "whisper", "wood"),
        ]
        for item in compounds {
            XCTAssertEqual(lexicon.phonemes(for: item.word), joined(item.first, item.second), item.word)
        }
    }

    func testAReWordIsReSpokenPlusTheRest() {
        guard let rest = lexicon.phonemes(for: "imagined") else { return XCTFail("imagined missing") }
        XCTAssertEqual(lexicon.phonemes(for: "reimagined"), ["R", "IY2"] + rest)
    }

    func testTwoShortPiecesAreNotSplitAndNamesAreLeftAlone() {
        XCTAssertNil(lexicon.phonemes(for: "floury"))   // flo + ury
        XCTAssertNil(lexicon.phonemes(for: "yeasty"))   // yea + sty
        // Short names and odd words are never split, even when capitalised.
        XCTAssertNil(lexicon.phonemes(for: "gorlon", capitalized: true))
        XCTAssertNil(lexicon.phonemes(for: "imani", capitalized: true))
        XCTAssertNil(lexicon.phonemes(for: "granary", capitalized: true))   // gran + ary: a 4-letter and a 3-letter piece
    }

    func testACapitalisedCompoundIsSplitToo() {
        XCTAssertEqual(lexicon.phonemes(for: "dockmaster", capitalized: true), joined("dock", "master"))
        XCTAssertEqual(lexicon.phonemes(for: "silverstream", capitalized: true), joined("silver", "stream"))
        XCTAssertEqual(lexicon.phonemes(for: "oakhaven", capitalized: true), joined("oak", "haven"))
        XCTAssertEqual(lexicon.phonemes(for: "dockmaster"), joined("dock", "master"))
    }

    func testTheScanReportsASplitAsACompoundWithItsPieces() {
        let source = PronunciationScan.Source(
            title: "Camp", id: "00000000-0000-0000-0000-000000000000", parts: ["The woodsmoke drifted over the camp."]
        )
        let finding = PronunciationScan.run([source]).findings.first { $0.word == "woodsmoke" }
        XCTAssertEqual(finding?.how, "compound")
        XCTAssertEqual(finding?.detail, "wood + smoke")
    }

    // MARK: Words ending in -ful

    func testAMeasureEndingInFulIsTheWordPlusFul() {
        for base in ["fork", "arm", "cup", "bucket", "shovel", "lap", "bowl"] {
            guard let baseSounds = lexicon.phonemes(for: base) else { XCTFail("\(base) missing"); continue }
            XCTAssertEqual(lexicon.phonemes(for: base + "ful"), baseSounds + ["F", "AH0", "L"], base + "ful")
        }
        guard let fork = lexicon.phonemes(for: "fork") else { return XCTFail("fork missing") }
        XCTAssertEqual(lexicon.phonemes(for: "forkfuls")?.prefix(fork.count + 3).map { $0 }, fork + ["F", "AH0", "L"])
        XCTAssertEqual(lexicon.phonemes(for: "forkfuls")?.last, "Z")
    }

    func testFulWordsInTheDictionaryAreUnchanged() {
        XCTAssertEqual(lexicon.phonemes(for: "handful"), ["HH", "AE1", "N", "D", "F", "UH2", "L"])
        XCTAssertEqual(lexicon.phonemes(for: "spoonful"), ["S", "P", "UW1", "N", "F", "UH2", "L"])
    }

    func testAForkfulIsAFindingForTheScanOnlyAsADerivedWord() {
        let source = PronunciationScan.Source(
            title: "Dinner", id: "00000000-0000-0000-0000-000000000000", parts: ["He took a forkful of pie."]
        )
        let finding = PronunciationScan.run([source]).findings.first { $0.word == "forkful" }
        XCTAssertEqual(finding?.how, "derived")
        XCTAssertEqual(finding?.detail, "fork + -ful")
    }

    // MARK: British spellings

    func testBritishDoubledLWordsAreTheBaseWordPlusTheEnding() {
        // None of these spellings is in the dictionary.
        for base in ["pencil", "dial", "model", "tunnel", "quarrel", "shovel", "equal"] {
            guard let sounds = lexicon.phonemes(for: base) else { XCTFail("\(base) missing"); continue }
            XCTAssertEqual(lexicon.phonemes(for: base + "led"), sounds + ["D"], base + "led")
        }
        for base in ["dial", "label", "level"] {
            guard let sounds = lexicon.phonemes(for: base) else { XCTFail("\(base) missing"); continue }
            XCTAssertEqual(lexicon.phonemes(for: base + "ling"), sounds + ["IH0", "NG"], base + "ling")
        }
    }

    func testRealDoubleLWordsAreStillFoundByTheirOwnBase() {
        XCTAssertEqual(lexicon.phonemes(for: "killed"), lexicon.phonemes(for: "kill").map { $0 + ["D"] })
    }

    func testBritishSpellingsTakeTheAmericanSound() {
        XCTAssertEqual(lexicon.phonemes(for: "flavour"), lexicon.phonemes(for: "flavor"))
        XCTAssertEqual(lexicon.phonemes(for: "organised"), lexicon.phonemes(for: "organized"))
        XCTAssertEqual(lexicon.phonemes(for: "analysing"), lexicon.phonemes(for: "analyzing"))
        XCTAssertEqual(lexicon.phonemes(for: "civilisation"), lexicon.phonemes(for: "civilization"))
        XCTAssertEqual(lexicon.phonemes(for: "civilisations"), lexicon.phonemes(for: "civilizations"))
        XCTAssertEqual(lexicon.phonemes(for: "civilised"), lexicon.phonemes(for: "civilized"))
        XCTAssertEqual(lexicon.phonemes(for: "civilising"), lexicon.phonemes(for: "civilizing"))
        XCTAssertEqual(lexicon.phonemes(for: "litre"), lexicon.phonemes(for: "liter"))
        XCTAssertEqual(lexicon.phonemes(for: "jewellery"), lexicon.phonemes(for: "jewelry"))
        XCTAssertEqual(lexicon.phonemes(for: "fulfilment"), lexicon.phonemes(for: "fulfillment"))
    }

    func testNamesAndOrdinaryWordsAreNotRewritten() {
        XCTAssertNil(lexicon.phonemes(for: "zxqvise", capitalized: true))
        XCTAssertNil(lexicon.phonemes(for: "zxqvour"))
    }

    // MARK: Possessives of words built from pieces

    func testAPossessiveOfACompoundUsesTheCompoundsSounds() {
        // "the Heartstone's vibrations": the base was a spelling guess, while "Heartstones" (plural) was split right.
        guard let base = lexicon.phonemes(for: "heartstone", capitalized: true) else { return XCTFail("heartstone not split") }
        XCTAssertEqual(lexicon.phonemes(for: "heartstone's", capitalized: true), base + ["Z"])
        XCTAssertEqual(lexicon.phonemes(for: "heartstones", capitalized: true)?.prefix(base.count).map { $0 }, base)
        guard let smoke = lexicon.phonemes(for: "woodsmoke") else { return XCTFail("woodsmoke not split") }
        XCTAssertEqual(lexicon.phonemes(for: "woodsmoke's"), smoke + ["Z"])
    }

    func testThePossessiveInASentenceWithCurlyQuotes() {
        let text = "the \u{2018}Heartstones\u{2019} \u{2013} and the Heartstone\u{2019}s vibrations"
        let words = KokoroG2P.phonemize(text).filter { $0.kind == .word }
        let plural = words.first { $0.text == "Heartstones" }
        let possessive = words.first { $0.text == "Heartstone's" }
        XCTAssertNotNil(plural)
        XCTAssertNotNil(possessive)
        // Same sounds up to the ending: the possessive is the plural's sounds (both end in "z").
        XCTAssertEqual(possessive?.phonemes, plural?.phonemes)
    }

    // MARK: Nouns in -ation

    func testANounInAtionIsTheVerbPlusAyShun() {
        // "laminate" (L AE1 M AH0 N AH0 T) is in the dictionary, "lamination" is not.
        XCTAssertEqual(lexicon.phonemes(for: "lamination"), ["L", "AE2", "M", "AH0", "N", "EY1", "SH", "AH0", "N"])
        XCTAssertEqual(lexicon.phonemes(for: "laminations"), ["L", "AE2", "M", "AH0", "N", "EY1", "SH", "AH0", "N", "Z"])
    }

    func testAtionWordsInTheDictionaryAreUnchanged() {
        XCTAssertEqual(lexicon.phonemes(for: "calibration"), ["K", "AE2", "L", "AH0", "B", "R", "EY1", "SH", "AH0", "N"])
    }

    // MARK: "minute": tiny or the unit of time

    private func minuteSounds(in sentence: String) -> String? {
        KokoroG2P.phonemize(sentence).first { $0.kind == .word && $0.text.lowercased() == "minute" }?.phonemes.joined(separator: " ")
    }

    func testMinuteMeaningTinyIsMyNoot() {
        let tiny = "M AY0 N UW1 T"
        XCTAssertEqual(minuteSounds(in: "He could sense minute fluctuations in the ambient energy flow."), tiny)
        XCTAssertEqual(minuteSounds(in: "She described it in minute detail."), tiny)
        XCTAssertEqual(minuteSounds(in: "The cracks were so minute that nobody saw them."), tiny)
        XCTAssertEqual(minuteSounds(in: "He noticed minute marks on the glass."), tiny)
        XCTAssertEqual(minuteSounds(in: "A minute fragment of bone remained."), tiny)
    }

    func testMinuteMeaningTimeIsMinIt() {
        let time = "M IH1 N AH0 T"
        XCTAssertEqual(minuteSounds(in: "Wait a minute, please."), time)
        XCTAssertEqual(minuteSounds(in: "He waited one minute."), time)
        XCTAssertEqual(minuteSounds(in: "Every minute counts."), time)
        XCTAssertEqual(minuteSounds(in: "The minute passes slowly."), time)
        XCTAssertEqual(minuteSounds(in: "She left at the last minute."), time)
        XCTAssertEqual(minuteSounds(in: "The minute hand moved."), time)
        XCTAssertEqual(minuteSounds(in: "A minute later the lights went out."), time)
    }

    // MARK: "-ed" read from the spelling

    func testASpellingGuessedPastTenseEdIsADNotAnExtraSyllable() {
        // Words the dictionary does not have, so the spelling rules read them.
        let invented = ["zorbled": "D", "plomped": "T", "bwayed": "D"]
        for (word, ending) in invented {
            let sounds = KokoroLetterToSoundRules.phonemize(word)
            XCTAssertEqual(sounds.last, ending, word)
            XCTAssertFalse(sounds.contains("EH"), "\(word) still has a separate \"eh\" for the e")
        }
        XCTAssertEqual(KokoroLetterToSoundRules.phonemize("zorbited").suffix(2).map { $0 }, ["IH0", "D"])
    }

    func testSplayedIsOneSyllableForTheEnding() {
        XCTAssertEqual(lexicon.phonemes(for: "splayed"), ["S", "P", "L", "EY1", "D"])
        XCTAssertEqual(lexicon.phonemes(for: "splays"), ["S", "P", "L", "EY1", "Z"])
    }

    func testMeringueIsMuhRang() {
        XCTAssertEqual(lexicon.phonemes(for: "meringue"), ["M", "ER0", "AE1", "NG"])
        XCTAssertEqual(lexicon.phonemes(for: "meringues"), ["M", "ER0", "AE1", "NG", "Z"])
    }

    func testDetourIsDeeTour() {
        XCTAssertEqual(lexicon.phonemes(for: "detour"), ["D", "IY1", "T", "UH2", "R"])
        XCTAssertEqual(lexicon.phonemes(for: "detours"), ["D", "IY1", "T", "UH2", "R", "Z"])
        XCTAssertEqual(lexicon.phonemes(for: "detoured"), ["D", "IY1", "T", "UH2", "R", "D"])
        XCTAssertEqual(lexicon.phonemes(for: "detouring")?.prefix(2).map { $0 }, ["D", "IY1"])
    }

    // MARK: "up-" words

    private func soundsOf(_ word: String, in sentence: String) -> [String]? {
        KokoroG2P.phonemize(sentence).first { $0.kind == .word && $0.text.lowercased() == word }?.phonemes
    }

    func testUpInUprootedHasItsOwnStress() {
        // The dictionary has AH0 P R UW1 T IH0 D: "up" is a weak schwa. It is now the full vowel with a light stress.
        XCTAssertEqual(soundsOf("uprooted", in: "The weed was uprooted by the wind."), ["AH2", "P", "R", "UW1", "T", "IH0", "D"])
        XCTAssertEqual(soundsOf("uproot", in: "They will uproot it.")?.first, "AH2")
        XCTAssertEqual(soundsOf("uprising", in: "An uprising began.")?.first, "AH2")
    }

    func testUponAndUpholsteryKeepTheirWeakFirstSyllable() {
        XCTAssertEqual(soundsOf("upon", in: "She sat upon the wall.")?.first, "AH0")
        XCTAssertEqual(soundsOf("upholstery", in: "The upholstery was torn.")?.first, "AH0")
    }

    func testTheUpCheckDoesNotAddRowsToTheScan() {
        let source = PronunciationScan.Source(
            title: "Garden", id: "00000000-0000-0000-0000-000000000000", parts: ["The weed was uprooted by the wind."]
        )
        XCTAssertTrue(PronunciationScan.run([source]).findings.isEmpty)
    }
}
