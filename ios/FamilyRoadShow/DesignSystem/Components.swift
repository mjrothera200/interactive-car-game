import SwiftUI
import UIKit

// MARK: - Buttons

struct PrimaryPillButton: View {
    var title: String
    var systemImage: String?
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let systemImage {
                    Image(systemName: systemImage)
                }
                Text(title).fontWeight(.bold)
            }
            .font(.wpSans(15.5, weight: .bold))
            .foregroundStyle(WPColor.onAccent)
            .frame(maxWidth: .infinity)
            .padding(.vertical, WPMetrics.pillPadding)
            .background(WPColor.amberDeep, in: Capsule())
            .shadow(color: WPColor.amberDeep.opacity(0.4), radius: 14, y: 8)
        }
        .buttonStyle(.plain)
    }
}

struct SecondaryPillButton: View {
    var title: String
    var systemImage: String?
    var tint: Color = WPColor.tealDeep
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let systemImage {
                    Image(systemName: systemImage).foregroundStyle(tint)
                }
                Text(title).fontWeight(.bold)
            }
            .font(.wpSans(15, weight: .bold))
            .foregroundStyle(WPColor.ink)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(
                Capsule()
                    .fill(WPColor.paper)
                    .overlay(Capsule().stroke(WPColor.line, lineWidth: 1.5))
            )
        }
        .buttonStyle(.plain)
    }
}

struct TextLinkButton: View {
    var title: String
    var color: Color = WPColor.inkSoft
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.wpSans(13, weight: .bold))
                .foregroundStyle(color)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Text labels

struct SectionLabel: View {
    var text: String
    var body: some View {
        Text(text.uppercased())
            .font(.wpSans(12, weight: .bold))
            .tracking(1.1)
            .foregroundStyle(WPColor.inkFaint)
    }
}

// MARK: - Pills / chips

struct TonePill: View {
    var title: String
    var isSelected: Bool
    /// Defaults are the standard pill; the Microfiction tone picker passes
    /// smaller values so its two rows fit across a phone without scrolling.
    var horizontalPadding: CGFloat = 16
    var fontSize: CGFloat = 13

    var body: some View {
        Text(title)
            .font(.wpSans(fontSize, weight: .bold))
            .foregroundStyle(isSelected ? WPColor.onAccent : WPColor.inkSoft)
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, 8)
            .background(
                Capsule().fill(isSelected ? WPColor.teal : WPColor.paper)
            )
            .overlay(
                Capsule().stroke(isSelected ? .clear : WPColor.line, lineWidth: 1.5)
            )
    }
}

/// A tappable suggestion pulled from the AI — a "what happens next" idea,
/// a conclusion, a title. Fixed to a set width and up to 3 lines so a long,
/// descriptive suggestion (the story ones especially can run to a full
/// sentence) can actually be read in place, rather than rendering as one
/// very wide line that only reads by scrolling the row sideways one chip
/// at a time. A short suggestion (title ideas are always brief) just sits
/// on its one line as before — this only changes how a long one behaves.
/// Uses a rounded rectangle rather than a full capsule specifically
/// because a capsule's ends get more exaggerated the taller the shape
/// gets, and a 3-line capsule reads as an odd stretched pill rather than a
/// chip/card.
struct SuggestionChip: View {
    var title: String
    /// True for the choice the reader has tapped (shown with a heavier teal outline).
    var isSelected: Bool = false
    /// True for a vertical list of choices (each chip fills the width and shows all of its text); false for the
    /// fixed-width chips of a horizontal row.
    var fillsWidth: Bool = false
    var body: some View {
        Text(title)
            .font(.wpSans(13, weight: .bold))
            .foregroundStyle(WPColor.inkSoft)
            .multilineTextAlignment(.leading)
            .lineLimit(fillsWidth ? nil : 3)
            .fixedSize(horizontal: false, vertical: true)
            .frame(width: fillsWidth ? nil : 210, alignment: .leading)
            .frame(maxWidth: fillsWidth ? .infinity : nil, alignment: .leading)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(WPColor.paper))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(isSelected ? WPColor.tealDeep : WPColor.line, lineWidth: isSelected ? 2.5 : 1.5))
    }
}

// MARK: - Sheet chrome

struct SheetGrabber: View {
    var body: some View {
        Capsule()
            .fill(WPColor.line)
            .frame(width: 40, height: 4)
            .padding(.top, 10)
            .padding(.bottom, 8)
    }
}

// MARK: - Generated cover art

/// Renders a story's cover art alone — no title lettered over it anymore.
/// It used to be, but a long title either truncated illegibly or fought
/// with whatever the image itself showed, and every screen that shows a
/// cover already shows (or now shows) the title as its own separate text
/// nearby, which handles long titles far better than cramming them onto a
/// fixed-size image ever could. `title` is kept as a parameter purely for
/// the accessibility label, so VoiceOver still identifies the cover by its
/// story even though nothing is drawn on top of it.
///
/// Order of precedence: an AI-generated image (`coverImageData`, raw
/// PNG/JPEG bytes from the Cover Art editor) if there is one; otherwise the
/// theme's default illustrated art (from Assets.xcassets, generated by
/// other/generate_cover_art.py) when `coverImageName` is set; otherwise the
/// procedural gradient scene — a small "sun" and a layered horizon —
/// described in the original mockups (used for any story that predates
/// both of the above).
struct CoverArtView: View {
    var palette: CoverPalette
    var coverImageName: String? = nil
    var coverImageData: Data? = nil
    var title: String
    var cornerRadius: CGFloat = 14

    var body: some View {
        GeometryReader { geo in
            Group {
                if let coverImageData, let uiImage = UIImage(data: coverImageData) {
                    Image(uiImage: uiImage)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                } else if let coverImageName {
                    Image(coverImageName)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                } else {
                    proceduralScene(width: geo.size.width, height: geo.size.height)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .accessibilityLabel(Text("\(title) cover art"))
    }

    // Prime Time cover palettes. The case names are stored in saved stories, so they stay as Wander Story named
    // them: duskBlue = spotlight gold, emberOrange = tangerine, mossGreen = studio teal, plumViolet = studio night.
    private var gradientColors: [Color] {
        switch palette {
        case .duskBlue: return [Color(hex: "#A87412"), Color(hex: "#2E2006")]
        case .emberOrange: return [Color(hex: "#B03B18"), Color(hex: "#2E0E05")]
        case .mossGreen: return [Color(hex: "#16716F"), Color(hex: "#082221")]
        case .plumViolet: return [Color(hex: "#2F4A47"), Color(hex: "#0E1413")]
        }
    }

    private var horizonColor: Color {
        switch palette {
        case .duskBlue: return Color(hex: "#4D360A")
        case .emberOrange: return Color(hex: "#4A1A0A")
        case .mossGreen: return Color(hex: "#0F3735")
        case .plumViolet: return Color(hex: "#1A2826")
        }
    }

    /// The original procedural cover: a gradient sky, a small "sun", and a
    /// layered horizon silhouette. Used whenever there's no illustrated
    /// asset to show — after "Regenerate from Story", or for a story that
    /// predates `coverImageName`.
    @ViewBuilder
    private func proceduralScene(width w: CGFloat, height h: CGFloat) -> some View {
        ZStack {
            LinearGradient(colors: gradientColors, startPoint: .top, endPoint: .bottom)

            Circle()
                .fill(Color(hex: "#F7DDA8"))
                .frame(width: w * 0.22, height: w * 0.22)
                .position(x: w * 0.73, y: h * 0.22)

            Path { p in
                p.move(to: CGPoint(x: 0, y: h * 0.72))
                p.addLine(to: CGPoint(x: w * 0.18, y: h * 0.58))
                p.addLine(to: CGPoint(x: w * 0.34, y: h * 0.67))
                p.addLine(to: CGPoint(x: w * 0.52, y: h * 0.50))
                p.addLine(to: CGPoint(x: w * 0.71, y: h * 0.64))
                p.addLine(to: CGPoint(x: w, y: h * 0.48))
                p.addLine(to: CGPoint(x: w, y: h))
                p.addLine(to: CGPoint(x: 0, y: h))
                p.closeSubpath()
            }
            .fill(horizonColor.opacity(0.85))
        }
        .frame(width: w, height: h)
    }
}

/// A line of progress text that changes every `interval` seconds while it is on screen, so a long wait (the opening of a
/// new Mini Story takes the longest) still shows that work is going on. It starts at the first message when the view
/// appears, moves down the list, and once it has shown them all it cycles through every message after the first.
struct CyclingProgressText: View {
    let messages: [String]
    var interval: TimeInterval = 10
    var font: Font = .wpSans(12, weight: .semibold)
    var color: Color = WPColor.inkFaint

    @State private var start = Date()

    private func index(at elapsed: TimeInterval) -> Int {
        guard messages.count > 1 else { return 0 }
        let step = max(0, Int(elapsed / interval))
        if step < messages.count { return step }
        return 1 + (step - messages.count) % (messages.count - 1)
    }

    var body: some View {
        TimelineView(.periodic(from: start, by: 1)) { context in
            let text = messages.isEmpty ? "" : messages[index(at: context.date.timeIntervalSince(start))]
            Text(text)
                .font(font)
                .foregroundStyle(color)
                .multilineTextAlignment(.center)
                .animation(.easeInOut(duration: 0.4), value: text)
        }
    }
}
