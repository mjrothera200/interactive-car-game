import XCTest
@testable import FamilyRoadShow

final class KokoroDecadeTests: XCTestCase {
    func testDecadesAreSpokenAsWords() {
        XCTAssertEqual(KokoroTextNormalizer.normalize("in the 1880s"), "in the eighteen eighties")
        XCTAssertEqual(KokoroTextNormalizer.normalize("in the 1880's"), "in the eighteen eighties")
        XCTAssertEqual(KokoroTextNormalizer.normalize("the 1990s"), "the nineteen nineties")
        XCTAssertEqual(KokoroTextNormalizer.normalize("the 1800s"), "the eighteen hundreds")
        XCTAssertEqual(KokoroTextNormalizer.normalize("the 1910s"), "the nineteen tens")
        XCTAssertEqual(KokoroTextNormalizer.normalize("the 2010s"), "the twenty tens")
        XCTAssertEqual(KokoroTextNormalizer.normalize("the 2000s"), "the two thousands")
    }

    func testShortDecades() {
        XCTAssertEqual(KokoroTextNormalizer.normalize("the 80s"), "the eighties")
        XCTAssertEqual(KokoroTextNormalizer.normalize("the '80s"), "the eighties")
        XCTAssertEqual(KokoroTextNormalizer.normalize("in her 40s"), "in her forties")
        XCTAssertEqual(KokoroTextNormalizer.normalize("the 20's"), "the twenties")
    }

    func testPlainYearsAndNumbersAreUnchanged() {
        XCTAssertEqual(KokoroTextNormalizer.normalize("in 1884"), "in eighteen eighty four")
        XCTAssertEqual(KokoroTextNormalizer.normalize("42 men"), "forty two men")
        XCTAssertEqual(KokoroTextNormalizer.normalize("3 miles"), "three miles")
    }
}
