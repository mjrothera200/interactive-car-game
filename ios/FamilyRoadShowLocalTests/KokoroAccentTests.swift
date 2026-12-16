import XCTest
@testable import FamilyRoadShow

/// "café" was read "caf": the letter-to-sound rules have no sound for "é" and dropped it. The accents are now taken off
/// before the word is looked up, so "cafe" ("ka-FAY") is found in the dictionary.
final class KokoroAccentTests: XCTestCase {
    private func normalized(_ text: String) -> String { KokoroTextNormalizer.normalize(text) }

    func testAccentsAreTakenOff() {
        XCTAssertEqual(normalized("a caf\u{00E9} near the sea"), "a cafe near the sea")
        XCTAssertEqual(normalized("her fianc\u{00E9}e, a na\u{00EF}ve prot\u{00E9}g\u{00E9}"), "her fiancee, a naive protege")
        XCTAssertEqual(normalized("Zo\u{00EB} and Ren\u{00E9}e ate saut\u{00E9}ed jalape\u{00F1}os"), "Zoe and Renee ate sauteed jalapenos")
        XCTAssertEqual(normalized("cr\u{00E8}me br\u{00FB}l\u{00E9}e at the ch\u{00E2}teau"), "creme brulee at the chateau")
    }

    func testAnAccentWrittenAsALetterPlusACombiningMarkIsTakenOffToo() {
        XCTAssertEqual(normalized("cafe\u{0301}"), "cafe")
    }

    func testWordsWhosePlainSpellingSoundsWrongAreSpelledBySound() {
        XCTAssertEqual(normalized("her r\u{00E9}sum\u{00E9}"), "her rezumay")
        XCTAssertEqual(normalized("R\u{00E9}sum\u{00E9}s were sent"), "Rezumays were sent")
        XCTAssertEqual(normalized("a pi\u{00F1}ata"), "a pinyata")
        XCTAssertEqual(normalized("until ma\u{00F1}ana"), "until manyana")
    }

    func testPlainTextAndCurlyQuotesAreUnchanged() {
        XCTAssertEqual(normalized("It\u{2019}s a \u{201C}nice\u{201D} place."), "It\u{2019}s a \u{201C}nice\u{201D} place.")
        XCTAssertEqual(normalized("We resume at noon."), "We resume at noon.")
    }

    func testTheVoiceGetsTheDictionarySoundsForCafe() {
        let cafe = KokoroG2P.phonemize("a caf\u{00E9} today").first { $0.kind == .word && $0.text == "cafe" }
        XCTAssertEqual(cafe?.phonemes, ["K", "AH0", "F", "EY1"])
        XCTAssertEqual(cafe?.fromDictionary, true)
    }

    func testDejaVuAndResumeHaveTheirOwnSounds() {
        let words = KokoroG2P.phonemize("a d\u{00E9}j\u{00E0} vu and a r\u{00E9}sum\u{00E9}").filter { $0.kind == .word }
        XCTAssertEqual(words.first { $0.text == "deja" }?.phonemes, ["D", "EY2", "ZH", "AA1"])
        XCTAssertEqual(words.first { $0.text == "rezumay" }?.phonemes.first, "R")
    }
}
