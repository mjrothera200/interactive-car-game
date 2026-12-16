import XCTest
@testable import FamilyRoadShow

/// Which words after a closing quote are marked as a dialogue tag (`Word.inTag`).
final class KokoroDialogueTagTests: XCTestCase {

    private func tagWords(_ text: String) -> [String] {
        KokoroG2P.phonemize(text).filter { $0.kind == .word && $0.inTag }.map { $0.text }
    }

    func testLowercasePronounAfterQuestionIsATag() {
        XCTAssertEqual(tagWords("\u{201C}Are you coming?\u{201D} she asked."), ["she", "asked"])
    }

    func testNameWithSpeechVerbAfterQuestionIsATag() {
        XCTAssertEqual(tagWords("\u{201C}What about me?\u{201D} Matt said."), ["Matt", "said"])
    }

    func testStrayCommaAfterQuestionIsDroppedAndTheNameIsATag() {
        let text = "\u{201C}What about me?\u{201D}, Matt said."
        XCTAssertEqual(tagWords(text), ["Matt", "said"])
        let marks = KokoroG2P.phonemize(text).filter { $0.kind == .punctuation }.map { $0.text }
        XCTAssertFalse(marks.contains(","), "the comma after ?\u{201D} should be dropped: \(marks)")
    }

    func testNameWithoutSpeechVerbAfterQuestionIsNarration() {
        XCTAssertEqual(tagWords("\u{201C}Why?\u{201D} Matt turned away."), [])
    }

    func testCommaQuoteTagStillWorks() {
        XCTAssertEqual(tagWords("\u{201C}Stay close,\u{201D} Jim said, and Jonas gladly did."), ["Jim", "said"])
    }
}
