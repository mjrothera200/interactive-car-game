import XCTest
import UIKit
@testable import FamilyRoadShow

// MARK: - A counted cover that never reached the story must not lock the story out of a cover
//
// A cover-art generation is counted the moment the picture arrives, before it is saved to the story. Matt saw a Surprise Me
// Short Story with a selfie end up with no cover and "cover art used" in the editor. These tests cover the two rules that
// came out of it (plain functions, no library or network needed):
// 1. A story whose cap is used up but which has no picture it can show may generate one more.
// 2. A picture that cannot be drawn is recognised before it is counted or saved.

@MainActor
final class CoverArtRepairTests: XCTestCase {

    private func validPicture() -> Data {
        let size = CGSize(width: 40, height: 60)
        let image = UIGraphicsImageRenderer(size: size).image { context in
            UIColor.orange.setFill()
            context.fill(CGRect(origin: .zero, size: size))
        }
        return image.pngData()!
    }

    func test_RealPictureIsUsable() {
        XCTAssertTrue(AppState.hasUsablePicture(validPicture()))
    }

    func test_EmptyOrCorruptDataIsNotUsable() {
        XCTAssertFalse(AppState.hasUsablePicture(nil))
        XCTAssertFalse(AppState.hasUsablePicture(Data()))
        XCTAssertFalse(AppState.hasUsablePicture(Data([0x00, 0x01, 0x02, 0x03, 0x04])))
        XCTAssertFalse(AppState.hasUsablePicture(Data("not a picture".utf8)))
    }

    func test_NewStoryHasItsGenerationLeft() {
        XCTAssertEqual(AppState.generationsRemaining(counted: nil, cap: 1, picture: nil), 1)
        XCTAssertEqual(AppState.generationsRemaining(counted: 0, cap: 1, picture: nil), 1)
    }

    func test_UsedUpCapWithAPictureStaysUsedUp() {
        XCTAssertEqual(AppState.generationsRemaining(counted: 1, cap: 1, picture: validPicture()), 0)
    }

    func test_UsedUpCapWithNoPictureAllowsOneMore() {
        XCTAssertEqual(AppState.generationsRemaining(counted: 1, cap: 1, picture: nil), 1)
        XCTAssertEqual(AppState.generationsRemaining(counted: 1, cap: 1, picture: Data()), 1)
        XCTAssertEqual(AppState.generationsRemaining(counted: 1, cap: 1, picture: Data([0x01, 0x02])), 1)
    }

    func test_AfterTheRepairGenerationTheNextOneIsBlockedOnceThePictureIsSaved() {
        XCTAssertEqual(AppState.generationsRemaining(counted: 2, cap: 1, picture: validPicture()), 0)
    }

    func test_UnusablePictureErrorSaysItDidNotUseUpTheCover() {
        let text = CoverArtGenerationError.unusablePicture.errorDescription ?? ""
        XCTAssertTrue(text.contains("did not use up"))
    }

    // MARK: - The photo sent with a cover request is shrunk

    func test_ReferencePhotoIsSentAsASmallerJPEG() throws {
        let size = CGSize(width: 1800, height: 1200)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let busy = UIGraphicsImageRenderer(size: size, format: format).image { context in
            for i in 0..<600 {
                UIColor(hue: CGFloat(i % 20) / 20, saturation: 0.8, brightness: 0.9, alpha: 1).setFill()
                context.fill(CGRect(x: (i * 37) % 1700, y: (i * 53) % 1100, width: 120, height: 90))
            }
        }
        let png = try XCTUnwrap(busy.pngData())
        let prepared = ReferencePhotoCompressor.forUpload(png)
        XCTAssertEqual(prepared.mimeType, "image/jpeg")
        XCTAssertEqual(prepared.fileName, "reference.jpg")
        XCTAssertLessThan(prepared.data.count, png.count)
        let result = try XCTUnwrap(UIImage(data: prepared.data))
        XCTAssertLessThanOrEqual(max(result.size.width, result.size.height), ReferencePhotoCompressor.maxDimension)
    }

    func test_UnreadableReferencePhotoIsSentAsItIs() {
        let junk = Data([1, 2, 3, 4])
        let prepared = ReferencePhotoCompressor.forUpload(junk)
        XCTAssertEqual(prepared.data, junk)
        XCTAssertEqual(prepared.mimeType, "image/png")
    }
}
