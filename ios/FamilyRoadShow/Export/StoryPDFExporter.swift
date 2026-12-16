import UIKit

/// Renders a story to a paginated PDF for "Export PDF"/"Print" in
/// `ShareExportSheet`.
///
/// Page 1 is a cover — the story's art (if any) and its title, unnumbered.
/// Every page after that is real story text, numbered starting at 1. The
/// text flows continuously: fragment boundaries are a reading-navigation
/// convenience and have no bearing on where a PDF page breaks — a chapter's
/// fragments are simply concatenated and laid out as one continuous body,
/// wrapping onto as many pages as it needs. The one place a page break is
/// forced rather than following naturally from the text is a new chapter,
/// which always starts on a fresh page (with a heading, and a raised first
/// letter echoing the Reading Pane's chapter-opening treatment) even if
/// there was room left on the previous chapter's last page.
enum StoryPDFExporter {
    private static let pageWidth: CGFloat = 612   // US Letter @ 72pt/in
    private static let pageHeight: CGFloat = 792
    private static let marginTop: CGFloat = 72
    private static let marginBottom: CGFloat = 64
    private static let marginLeft: CGFloat = 64
    private static let marginRight: CGFloat = 64
    private static let contentWidth: CGFloat = pageWidth - marginLeft - marginRight
    private static let contentBottom: CGFloat = pageHeight - marginBottom

    /// Belt-and-suspenders against a runaway loop if some future change
    /// ever produces a text container too small to fit even one line —
    /// TextKit would otherwise keep handing back empty ranges forever.
    private static let maxPagesPerChapter = 500

    static func makePDF(for story: RoadGame) -> Data? {
        let bounds = CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight)
        let renderer = UIGraphicsPDFRenderer(bounds: bounds)

        return renderer.pdfData { context in
            context.beginPage()
            drawCoverPage(story: story)

            var pageNumber = 0
            for (chapterIndex, chapter) in story.chapters.enumerated() {
                pageNumber = drawChapter(chapter, chapterIndex: chapterIndex, startingAt: pageNumber, in: context)
            }
        }
    }

    // MARK: - Cover page

    private static func drawCoverPage(story: RoadGame) {
        let artWidth: CGFloat = min(260, contentWidth)
        let artHeight = artWidth * (216.0 / 168.0) // same aspect ratio as CoverArtView's frame
        let artRect = CGRect(x: (pageWidth - artWidth) / 2, y: 130, width: artWidth, height: artHeight)

        if let data = story.coverImageData, let image = UIImage(data: data) {
            drawImageAspectFill(image, in: artRect, cornerRadius: 10)
        } else if let name = story.coverImageName, let image = UIImage(named: name) {
            drawImageAspectFill(image, in: artRect, cornerRadius: 10)
        } else {
            drawGradientPlaceholder(palette: story.coverPalette, in: artRect, cornerRadius: 10)
        }

        let titleFont = serifFont(size: 27, weight: .semibold)
        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: titleFont,
            .foregroundColor: WPPDFColor.ink,
            .paragraphStyle: paragraphStyle(alignment: .center, lineSpacing: 4)
        ]
        let titleRect = CGRect(x: marginLeft, y: artRect.maxY + 40, width: contentWidth, height: 140)
        (story.title as NSString).draw(with: titleRect, options: [.usesLineFragmentOrigin], attributes: titleAttrs, context: nil)
    }

    // MARK: - Chapter body

    /// Draws one chapter starting on a brand-new page, continuing onto as
    /// many further pages as its (continuous, fragment-boundary-free) text
    /// needs. Returns the running page number after the last page drawn for
    /// this chapter, so the next chapter's numbering picks up correctly.
    @discardableResult
    private static func drawChapter(_ chapter: Chapter, chapterIndex: Int, startingAt startPageNumber: Int, in context: UIGraphicsPDFRendererContext) -> Int {
        let bodyText = chapter.fragments.map(\.text).joined(separator: "\n\n")
        let storage = NSTextStorage(attributedString: chapterAttributedString(bodyText))
        let layoutManager = NSLayoutManager()
        storage.addLayoutManager(layoutManager)
        let totalGlyphs = layoutManager.numberOfGlyphs

        var pageNumber = startPageNumber
        var isFirstPageOfChapter = true
        var consumedGlyphs = 0
        var pagesDrawnForChapter = 0

        repeat {
            context.beginPage()
            pageNumber += 1
            pagesDrawnForChapter += 1

            let contentTop: CGFloat
            if isFirstPageOfChapter {
                contentTop = drawChapterHeading(chapterIndex: chapterIndex, title: chapter.title)
            } else {
                contentTop = marginTop
            }

            let containerSize = CGSize(width: contentWidth, height: max(0, contentBottom - contentTop))
            let container = NSTextContainer(size: containerSize)
            container.lineFragmentPadding = 0
            layoutManager.addTextContainer(container)

            let glyphRange = layoutManager.glyphRange(for: container)
            layoutManager.drawBackground(forGlyphRange: glyphRange, at: CGPoint(x: marginLeft, y: contentTop))
            layoutManager.drawGlyphs(forGlyphRange: glyphRange, at: CGPoint(x: marginLeft, y: contentTop))

            drawFooter(pageNumber: pageNumber)

            consumedGlyphs = NSMaxRange(glyphRange)
            isFirstPageOfChapter = false

            if glyphRange.length == 0 { break } // nothing more fit — avoid spinning forever
        } while consumedGlyphs < totalGlyphs && pagesDrawnForChapter < maxPagesPerChapter

        return pageNumber
    }

    /// Draws the "Chapter N" eyebrow and title at the top of a chapter's
    /// first page, matching `StoryReadingView.chapterOpening`'s treatment,
    /// and returns the y-coordinate where the body text should start.
    private static func drawChapterHeading(chapterIndex: Int, title: String) -> CGFloat {
        let eyebrowFont = sansFont(size: 12, weight: .bold)
        let eyebrowAttrs: [NSAttributedString.Key: Any] = [
            .font: eyebrowFont,
            .foregroundColor: WPPDFColor.amberDeep,
            .kern: 1.4
        ]
        let eyebrowText = "CHAPTER \(chapterIndex + 1)"
        let eyebrowRect = CGRect(x: marginLeft, y: marginTop, width: contentWidth, height: 16)
        (eyebrowText as NSString).draw(in: eyebrowRect, withAttributes: eyebrowAttrs)

        let titleFont = serifFont(size: 22, weight: .semibold)
        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: titleFont,
            .foregroundColor: WPPDFColor.ink,
            .paragraphStyle: paragraphStyle(alignment: .left, lineSpacing: 3)
        ]
        let titleTop = eyebrowRect.maxY + 8
        let titleBoundingRect = (title as NSString).boundingRect(
            with: CGSize(width: contentWidth, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin],
            attributes: titleAttrs,
            context: nil
        )
        let titleRect = CGRect(x: marginLeft, y: titleTop, width: contentWidth, height: ceil(titleBoundingRect.height))
        (title as NSString).draw(with: titleRect, options: [.usesLineFragmentOrigin], attributes: titleAttrs, context: nil)

        return titleRect.maxY + 28
    }

    /// Builds one chapter's continuous body text as a single attributed
    /// string, with its very first character enlarged and tinted — a
    /// "raised initial" echoing (not pixel-matching — CoreText/TextKit
    /// can't wrap body text around a multi-line drop cap the way the
    /// Reading Pane's `HStack`-based approach fakes it) the oversized
    /// amber first letter `StoryReadingView.fragmentBody` shows at the
    /// start of a chapter.
    private static func chapterAttributedString(_ text: String) -> NSAttributedString {
        let bodyFont = serifFont(size: 12.5)
        let style = paragraphStyle(alignment: .left, lineSpacing: 6, paragraphSpacing: 12)

        let attributed = NSMutableAttributedString(string: text, attributes: [
            .font: bodyFont,
            .foregroundColor: WPPDFColor.ink,
            .paragraphStyle: style
        ])

        if let first = text.first {
            let capLength = (String(first) as NSString).length
            let capFont = serifFont(size: bodyFont.pointSize * 2.7, weight: .bold)
            attributed.addAttributes([
                .font: capFont,
                .foregroundColor: WPPDFColor.amberDeep
            ], range: NSRange(location: 0, length: capLength))
        }

        return attributed
    }

    private static func drawFooter(pageNumber: Int) {
        let font = sansFont(size: 9.5, weight: .medium)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: WPPDFColor.inkFaint,
            .paragraphStyle: paragraphStyle(alignment: .center)
        ]
        let rect = CGRect(x: marginLeft, y: pageHeight - marginBottom + 24, width: contentWidth, height: 18)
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

    private static func paragraphStyle(alignment: NSTextAlignment, lineSpacing: CGFloat = 0, paragraphSpacing: CGFloat = 0) -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.alignment = alignment
        style.lineSpacing = lineSpacing
        style.paragraphSpacing = paragraphSpacing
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
