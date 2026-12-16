import XCTest
@testable import FamilyRoadShow

/// "Washington, D.C." was read with a stop after every letter ("dee. see."). Initialisms written with full stops now
/// become spaced letters, which the voice reads as letter names.
final class KokoroInitialismTests: XCTestCase {
    private func normalized(_ text: String) -> String { KokoroTextNormalizer.normalize(text) }

    func testDCIsTwoLetterNamesWithNoStopInTheMiddle() {
        XCTAssertEqual(normalized("They flew to Washington, D.C. on Monday."), "They flew to Washington, D C on Monday.")
        XCTAssertEqual(normalized("He lives in Washington, D.C."), "He lives in Washington, D C.")
        XCTAssertEqual(normalized("He lives in Washington, D.C"), "He lives in Washington, D C")
    }

    func testTheFullStopIsKeptWhenTheSentenceReallyEnds() {
        XCTAssertEqual(normalized("She moved to D.C. The next day it rained."), "She moved to D C. The next day it rained.")
        XCTAssertEqual(normalized("It was in D.C.\n\nThen it ended."), "It was in D C.\n\nThen it ended.")
    }

    func testAnInitialismBeforeANameKeepsRunningOn() {
        XCTAssertEqual(normalized("the U.S. Army"), "the U S Army")
        XCTAssertEqual(normalized("the U.S.A. team"), "the U S A team")
        XCTAssertEqual(normalized("by J.R.R. Tolkien"), "by J R R Tolkien")
    }

    func testTheLetterAIsSpokenAsAy() {
        XCTAssertEqual(normalized("the A.I. lab"), "the ay I lab")
    }

    func testAmAndPm() {
        XCTAssertEqual(normalized("at 7 a.m. sharp"), "at seven ay M sharp")
        XCTAssertEqual(normalized("at 7:30 p.m. Matt left"), "at seven thirty P M. Matt left")
        XCTAssertEqual(normalized("It ended at 9 P.M."), "It ended at nine P M.")
    }

    func testThingsThatAreNotInitialismsAreLeftAlone() {
        XCTAssertEqual(normalized("by J. K. Rowling"), "by J. K. Rowling")
        XCTAssertEqual(normalized("Mr. Finch said so"), "Mister Finch said so")
        XCTAssertEqual(normalized("for example, e.g. this"), "for example, for example this")
        XCTAssertEqual(normalized("I am here."), "I am here.")
    }

    func testTheVoiceNowGetsTwoLetterNamesForDC() {
        let words = KokoroG2P.phonemize("in Washington, D.C. today").filter { $0.kind == .word }.map(\.text)
        XCTAssertEqual(words, ["in", "Washington", "D", "C", "today"])
    }
}
