import XCTest
@testable import FamilyRoadShow

/// The checks on the model's fitted word (SillyStoryWordFitter): only the form may change, and only where the slot allows.
final class SillyStoryWordFitterTests: XCTestCase {
    private func slot(_ type: String) -> SillyStoryTemplate.WordSlot {
        SillyStoryTemplate.WordSlot(key: "thing", type: type, core: true, example: "llama", examples: nil,
                                    asks: SillyStoryTemplate.Asks(young: "A thing", middle: nil, older: nil))
    }

    private func check(_ candidate: String, _ word: String, _ type: String, article: Bool = false) -> String? {
        try? SillyStoryWordFitter.checked(candidate, word: word, slot: slot(type), withArticle: article).get()
    }

    func testPluralAdded() {
        XCTAssertEqual(check("washing machines", "washing machine", "plural noun"), "washing machines")
        XCTAssertEqual(check("berries", "berry", "plural noun"), "berries")
        XCTAssertEqual(check("mice", "mouse", "plural noun"), "mice")
    }

    func testSomeOnlyBeforeANounWithArticle() {
        XCTAssertEqual(check("some cheese", "cheese", "noun", article: true), "some cheese")
        XCTAssertEqual(check("a llama", "llama", "noun", article: true), "llama")
        XCTAssertNil(check("some cheese", "cheese", "noun", article: false))
        XCTAssertNil(check("some fuzzy", "fuzzy", "adjective", article: true))
    }

    func testVerbForms() {
        XCTAssertEqual(check("dancing", "dance", "verb-ing"), "dancing")
        XCTAssertEqual(check("running", "run", "verb-ing"), "running")
        XCTAssertEqual(check("dance", "dancing", "verb"), "dance")
    }

    func testOtherWordsRejected() {
        XCTAssertNil(check("car", "cat", "noun"))
        XCTAssertNil(check("big washing machines", "washing machine", "plural noun"))
        XCTAssertNil(check("owls", "owl", "adjective"))
        XCTAssertNil(check("happier", "happy", "adjective"))
    }

    func testUnchangedKeepsSpelling() {
        XCTAssertEqual(check("naughty owl", "Naughty owl", "noun"), "Naughty owl")
    }

    func testBlankStopsWhereTemplatePicksUp() {
        XCTAssertEqual(SillyStoryWordFitter.blank(from: " some cheese from the moon.", after: " from the moon."), "some cheese")
        XCTAssertEqual(SillyStoryWordFitter.blank(from: " washing machines.", after: "."), "washing machines")
        XCTAssertEqual(SillyStoryWordFitter.blank(from: " **chowder** for beans?", after: " for beans?"), "chowder")
    }
}
