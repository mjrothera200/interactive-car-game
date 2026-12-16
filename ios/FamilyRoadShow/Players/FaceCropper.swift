import UIKit
import Vision

/// Finds faces in a photo from the library and cuts out a square portrait around each one, all on the phone (Apple's
/// Vision framework; nothing is uploaded). Used so a player's picture can come from family photos instead of a selfie.
enum FaceCropper {
    /// Square crops around each face, largest face first (at most `limit`). Empty when no face is found.
    static func faceCrops(from image: UIImage, limit: Int = 8) async -> [UIImage] {
        await Task.detached(priority: .userInitiated) {
            guard let upright = uprightCGImage(from: image) else { return [] }
            let request = VNDetectFaceRectanglesRequest()
            let handler = VNImageRequestHandler(cgImage: upright, orientation: .up, options: [:])
            do { try handler.perform([request]) } catch { return [] }
            let faces = (request.results ?? []).sorted {
                $0.boundingBox.width * $0.boundingBox.height > $1.boundingBox.width * $1.boundingBox.height
            }
            let width = CGFloat(upright.width), height = CGFloat(upright.height)
            return faces.prefix(limit).compactMap { face -> UIImage? in
                // Vision's box is normalized with the origin at the bottom left; flip it to image pixels.
                let box = face.boundingBox
                let faceRect = CGRect(x: box.minX * width, y: (1 - box.maxY) * height,
                                      width: box.width * width, height: box.height * height)
                // A head-and-shoulders square: about twice the face size, nudged up so the hair fits.
                let side = min(max(faceRect.width, faceRect.height) * 2.0, width, height)
                var crop = CGRect(x: faceRect.midX - side / 2, y: faceRect.midY - side * 0.45, width: side, height: side)
                crop.origin.x = min(max(0, crop.origin.x), width - side)
                crop.origin.y = min(max(0, crop.origin.y), height - side)
                guard let cut = upright.cropping(to: crop.integral) else { return nil }
                return UIImage(cgImage: cut)
            }
        }.value
    }

    /// A centered square crop, for a photo with no face found.
    static func centerSquare(of image: UIImage) -> UIImage? {
        guard let upright = uprightCGImage(from: image) else { return nil }
        let side = min(upright.width, upright.height)
        let rect = CGRect(x: (upright.width - side) / 2, y: (upright.height - side) / 2, width: side, height: side)
        return upright.cropping(to: rect).map { UIImage(cgImage: $0) }
    }

    /// The photo redrawn with its rotation applied (so pixel coordinates match what's on screen), capped at 2048 points.
    private static func uprightCGImage(from image: UIImage) -> CGImage? {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return nil }
        let scale = min(1, 2048 / max(size.width, size.height))
        let target = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let redrawn = UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        return redrawn.cgImage
    }
}
