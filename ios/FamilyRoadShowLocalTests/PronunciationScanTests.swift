import XCTest
@testable import FamilyRoadShow

final class PronunciationScanTests: XCTestCase {
    private func scan(_ parts: [String], title: String = "Test Story") -> PronunciationScan.Result {
        PronunciationScan.run([PronunciationScan.Source(title: title, id: "ABCDEF12-0000-0000-0000-000000000000", parts: parts)])
    }

    func testSentencesKeepTheirPunctuationAndQuotes() {
        let sentences = PronunciationScan.sentences(in: "The door opened. \"Come in,\" she said.\n\nHe did.")
        XCTAssertEqual(sentences.first, "The door opened.")
        XCTAssertEqual(sentences.last, "He did.")
        XCTAssertTrue(sentences.contains { $0.contains("Come in") && $0.contains("she said") })
        XCTAssertFalse(sentences.contains { $0.hasPrefix(" ") || $0.hasSuffix("\n") })
    }

    func testAWordNotInTheDictionaryIsFoundWithItsSentenceAndPart() {
        let result = scan(["The lamp glowed.", "Then the Zxqvtorp rose over the hill. It was huge."])
        let finding = result.findings.first { $0.word == "zxqvtorp" }
        XCTAssertNotNil(finding)
        XCTAssertEqual(finding?.how, PronunciationScan.spellingGuessLabel)
        XCTAssertEqual(finding?.part, 2)
        XCTAssertEqual(finding?.sentence, "Then the Zxqvtorp rose over the hill.")
        XCTAssertEqual(finding?.story, "Test Story")
        XCTAssertEqual(finding?.storyID, "ABCDEF12")
    }

    func testCommonDictionaryWordsAreNotListed() {
        let result = scan(["The cat sat on the warm stone wall."])
        XCTAssertTrue(result.findings.isEmpty)
    }

    func testARepeatedWordIsOneRowWithTheFirstSentenceAndACount() {
        let result = scan(["Zxqvtorp came first. Later, the zxqvtorp left. Nobody saw the Zxqvtorp again."])
        let rows = result.findings.filter { $0.word == "zxqvtorp" }
        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(rows.first?.timesInStory, 3)
        XCTAssertEqual(rows.first?.sentence, "Zxqvtorp came first.")
    }

    func testTheSameWordInTwoStoriesGivesTwoRows() {
        let sources = [
            PronunciationScan.Source(title: "One", id: "11111111-0000-0000-0000-000000000000", parts: ["A zxqvtorp."]),
            PronunciationScan.Source(title: "Two", id: "22222222-0000-0000-0000-000000000000", parts: ["Another zxqvtorp."]),
        ]
        let result = PronunciationScan.run(sources)
        XCTAssertEqual(result.findings.filter { $0.word == "zxqvtorp" }.count, 2)
        XCTAssertEqual(result.stories, 2)
        XCTAssertEqual(result.uniqueWords, Set(result.findings.map(\.word)).count)
    }

    func testHowIsAFilterableCategoryAndTheDetailIsSeparate() {
        XCTAssertEqual(PronunciationScan.category(of: KokoroFallbackLog.spellingGuess).category, "spelling guess")
        XCTAssertEqual(PronunciationScan.category(of: KokoroFallbackLog.spellingGuess).detail, "")
        let possessive = PronunciationScan.category(of: "possessive of basket")
        XCTAssertEqual(possessive.category, "possessive")
        XCTAssertEqual(possessive.detail, "basket")
        let compound = PronunciationScan.category(of: "compound: water + line")
        XCTAssertEqual(compound.category, "compound")
        XCTAssertEqual(compound.detail, "water + line")
        let prefix = PronunciationScan.category(of: "un- + hurried")
        XCTAssertEqual(prefix.category, "un- prefix")
        XCTAssertEqual(prefix.detail, "hurried")
        let derived = PronunciationScan.category(of: "derived from walk + -ed")
        XCTAssertEqual(derived.category, "derived")
        XCTAssertEqual(derived.detail, "walk + -ed")
    }

    func testCSVQuotesCommasQuotesAndLineBreaks() {
        let finding = PronunciationFinding(
            word: "zxqvtorp", how: "spelling guess", detail: "", story: "Fox, the \"Brave\"", storyID: "ABCDEF12",
            part: 2, timesInStory: 1, sentence: "He said, \"zxqvtorp\"\nagain."
        )
        let csv = PronunciationScan.csv([finding])
        let lines = csv.split(separator: "\n").map(String.init)
        XCTAssertEqual(lines.count, 2)
        XCTAssertEqual(lines[0], PronunciationScan.csvHeader)
        XCTAssertEqual(
            lines[1],
            "\"zxqvtorp\",\"spelling guess\",\"\",\"Fox, the \"\"Brave\"\"\",\"ABCDEF12\",\"2\",\"1\",\"He said, \"\"zxqvtorp\"\" again.\""
        )
    }

    func testScanLeavesTheOncePerLaunchLogAlone() {
        // The collector only gathers on the scanning thread and stops afterwards.
        _ = scan(["A zxqvtorp."])
        let after = KokoroFallbackLog.collect { _ = KokoroG2P.phonemize("A cat.") }
        XCTAssertTrue(after.isEmpty)
    }
}
