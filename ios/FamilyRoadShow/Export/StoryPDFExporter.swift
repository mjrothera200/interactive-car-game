import UIKit

/// Renders a game to a PDF for "Export PDF" and "Print" in `ShareExportSheet`. Always free (the paid keepsakes are
/// separate pictures).
///
/// A game fits on one page: the cover art and title at the top, the story right under them. A longer text simply
/// continues onto more pages (numbered then). Paragraphs are separated by a little space, not blank lines. A game with
/// more than one chapter gets a small heading for each; a one-chapter game (every Silly Story) shows none.
enum StoryPDFExporter {
    private static let pageWidth: CGFloat = 612   // US Letter @ 72pt/in
    private static let pageHeight: CGFloat = 792
    private static let marginTop: CGFloat = 48
    private static let marginBottom: CGFloat = 54
    private static let marginLeft: CGFloat = 64
    private static let marginRight: CGFloat = 64
    private static let contentWidth: CGFloat = pageWidth - marginLeft - marginRight
    private static let contentBottom: CGFloat = pageHeight - marginBottom

    /// Belt-and-suspenders against a runaway loop if a text container is ever too small to fit even one line.
    private static let maxPages = 500

    static func makePDF(for story: RoadGame) -> Data? {
        let bounds = CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight)
        let renderer = UIGraphicsPDFRenderer(bounds: bounds)
        let storage = NSTextStorage(attributedString: bodyText(for: story))
        let layoutManager = NSLayoutManager()
        storage.addLayoutManager(layoutManager)
        let totalGlyphs = layoutManager.numberOfGlyphs

        // Lay the pages out first, so the page numbers are only drawn when there is more than one page.
        var containers: [(container: NSTextContainer, top: CGFloat)] = []
        var consumed = 0
        let firstTop = headerHeight(for: story)
        repeat {
            let top = containers.isEmpty ? firstTop : marginTop
            let container = NSTextContainer(size: CGSize(width: contentWidth, height: max(0, contentBottom - top)))
            container.lineFragmentPadding = 0
            layoutManager.addTextContainer(container)
            let range = layoutManager.glyphRange(for: container)
            containers.append((container, top))
            consumed = NSMaxRange(range)
            if range.length == 0 { break }
        } while consumed < totalGlyphs && containers.count < maxPages

        return renderer.pdfData { context in
            for (index, page) in containers.enumerated() {
                context.beginPage()
                if index == 0 { drawHeader(story: story) }
                let range = layoutManager.glyphRange(for: page.container)
                let origin = CGPoint(x: marginLeft, y: page.top)
                layoutManager.drawBackground(forGlyphRange: range, at: origin)
                layoutManager.drawGlyphs(forGlyphRange: range, at: origin)
                if containers.count > 1 { drawFooter(pageNumber: index + 1) }
            }
        }
    }

    // MARK: - Header (art and title)

    private static let artWidth: CGFloat = 130
    private static var artHeight: CGFloat { artWidth * (216.0 / 168.0) } // CoverArtView's aspect ratio
    private static var artRect: CGRect { CGRect(x: (pageWidth - artWidth) / 2, y: marginTop, width: artWidth, height: artHeight) }

    private static var titleAttributes: [NSAttributedString.Key: Any] {
        [.font: serifFont(size: 22, weight: .semibold),
         .foregroundColor: WPPDFColor.ink,
         .paragraphStyle: paragraphStyle(alignment: .center, lineSpacing: 3)]
    }

    private static func titleRect(for story: RoadGame) -> CGRect {
        let bounding = (story.title as NSString).boundingRect(
            with: CGSize(width: contentWidth, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin], attributes: titleAttributes, context: nil)
        return CGRect(x: marginLeft, y: artRect.maxY + 16, width: contentWidth, height: ceil(bounding.height))
    }

    /// Where the story starts on page 1.
    private static func headerHeight(for story: RoadGame) -> CGFloat { titleRect(for: story).maxY + 20 }

    private static func drawHeader(story: RoadGame) {
        if let data = story.coverImageData, let image = UIImage(data: data) {
            drawImageAspectFill(image, in: artRect, cornerRadius: 10)
        } else if let name = story.coverImageName, let image = UIImage(named: name) {
            drawImageAspectFill(image, in: artRect, cornerRadius: 10)
        } else {
            drawGradientPlaceholder(palette: story.coverPalette, in: artRect, cornerRadius: 10)
        }
        (story.title as NSString).draw(with: titleRect(for: story), options: [.usesLineFragmentOrigin],
                                       attributes: titleAttributes, context: nil)
    }

    // MARK: - Body

    /// The whole game as one attributed string: each paragraph once (blank lines dropped), a raised first letter, and
    /// chapter headings only when there is more than one chapter.
    private static func bodyText(for story: RoadGame) -> NSAttributedString {
        let bodyFont = serifFont(size: 12.5)
        let bodyAttrs: [NSAttributedString.Key: Any] = [
            .font: bodyFont,
            .foregroundColor: WPPDFColor.ink,
            .paragraphStyle: paragraphStyle(alignment: .left, lineSpacing: 3, paragraphSpacing: 7)
        ]
        let headingAttrs: [NSAttributedString.Key: Any] = [
            .font: serifFont(size: 16, weight: .semibold),
            .foregroundColor: WPPDFColor.amberDeep,
            .paragraphStyle: paragraphStyle(alignment: .left, paragraphSpacing: 6, paragraphSpacingBefore: 10)
        ]
        let showHeadings = story.chapters.count > 1
        let result = NSMutableAttributedString()
        for chapter in story.chapters {
            let paragraphs = chapter.fragments.map(\.text).joined(separator: "\n")
                .components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            guard !paragraphs.isEmpty else { continue }
            if result.length > 0 { result.append(NSAttributedString(string: "\n")) }
            if showHeadings, !chapter.title.trimmingCharacters(in: .whitespaces).isEmpty {
                result.append(NSAttributedString(string: chapter.title + "\n", attributes: headingAttrs))
            }
            result.append(NSAttributedString(string: paragraphs.joined(separator: "\n"), attributes: bodyAttrs))
        }
        // The raised first letter, echoing the reading view's opening.
        if let first = result.string.first, !showHeadings {
            let capLength = (String(first) as NSString).length
            result.addAttributes([.font: serifFont(size: bodyFont.pointSize * 2.4, weight: .bold),
                                  .foregroundColor: WPPDFColor.amberDeep],
                                 range: NSRange(location: 0, length: capLength))
        }
        return result
    }

    private static func drawFooter(pageNumber: Int) {
        let font = sansFont(size: 9.5, weight: .medium)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: WPPDFColor.inkFaint,
            .paragraphStyle: paragraphStyle(alignment: .center)
        ]
        let rect = CGRect(x: marginLeft, y: pageHeight - marginBottom + 20, width: contentWidth, height: 18)
        ("\(pageNumber)" as NSString).draw(with: rect, options: [.usesLineFragmentOrigin], attributes: attrs, context: nil)
    }

    // MARK: - Drawing helpers

    private static func drawImageAspectFill(_ image: UIImage, in rect: CGRect, cornerRadius: CGFloat) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        context.saveGState()
        UIBezierPath(roundedRect: rect, cornerRadius: cornerRadius).addClip()

        let imageSize = image.size
        guard imageSize.width > 0, imageSize.height > 0 else {
            context.restoreGState()
            return
        }
        let scale = max(rect.width / imageSize.width, rect.height / imageSize.height)
        let scaledSize = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        let origin = CGPoint(x: rect.midX - scaledSize.width / 2, y: rect.midY - scaledSize.height / 2)
        image.draw(in: CGRect(origin: origin, size: scaledSize))

        context.restoreGState()
    }

    private static func drawGradientPlaceholder(palette: CoverPalette, in rect: CGRect, cornerRadius: CGFloat) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        context.saveGState()
        UIBezierPath(roundedRect: rect, cornerRadius: cornerRadius).addClip()

        let colors = gradientColors(for: palette).map(\.cgColor) as CFArray
        if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
            context.drawLinearGradient(gradient, start: CGPoint(x: rect.midX, y: rect.minY), end: CGPoint(x: rect.midX, y: rect.maxY), options: [])
        }

        context.restoreGState()
    }

    /// Mirrors `CoverArtView.gradientColors` — kept in sync by hand since
    /// that one lives in SwiftUI `Color` and this needs `UIColor`.
    private static func gradientColors(for palette: CoverPalette) -> [UIColor] {
        switch palette {
        case .duskBlue: return [UIColor(wpHex: "#A87412"), UIColor(wpHex: "#2E2006")]
        case .emberOrange: return [UIColor(wpHex: "#B03B18"), UIColor(wpHex: "#2E0E05")]
        case .mossGreen: return [UIColor(wpHex: "#16716F"), UIColor(wpHex: "#082221")]
        case .plumViolet: return [UIColor(wpHex: "#2F4A47"), UIColor(wpHex: "#0E1413")]
        }
    }

    private static func paragraphStyle(alignment: NSTextAlignment, lineSpacing: CGFloat = 0, paragraphSpacing: CGFloat = 0,
                                       paragraphSpacingBefore: CGFloat = 0) -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.alignment = alignment
        style.lineSpacing = lineSpacing
        style.paragraphSpacing = paragraphSpacing
        style.paragraphSpacingBefore = paragraphSpacingBefore
        return style
    }

    private static func serifFont(size: CGFloat, weight: UIFont.Weight = .regular) -> UIFont {
        let base = UIFont.systemFont(ofSize: size, weight: weight)
        guard let descriptor = base.fontDescriptor.withDesign(.serif) else { return base }
        return UIFont(descriptor: descriptor, size: size)
    }

    private static func sansFont(size: CGFloat, weight: UIFont.Weight = .regular) -> UIFont {
        UIFont.systemFont(ofSize: size, weight: weight)
    }
}

/// Small standalone hex-color helpers for this file only — `Theme.swift`'s
/// `Color(hex:)` is for SwiftUI `Color`, and PDF drawing needs `UIColor`.
private enum WPPDFColor {
    static let ink = UIColor(wpHex: "#2B1B12")
    static let amberDeep = UIColor(wpHex: "#B03B18")
    static let inkFaint = UIColor(wpHex: "#75655A")
}

private extension UIColor {
    convenience init(wpHex hex: String) {
        let cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        let r = CGFloat((value & 0xFF0000) >> 16) / 255
        let g = CGFloat((value & 0x00FF00) >> 8) / 255
        let b = CGFloat(value & 0x0000FF) / 255
        self.init(red: r, green: g, blue: b, alpha: 1)
    }
}
