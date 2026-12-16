import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Design tokens ported from the Family Road Show design canvas (oklch → sRGB hex,
/// computed offline since SwiftUI/UIKit don't support the oklch() color space
/// directly). Names mirror the CSS custom properties used in the mockups.
enum WPColor {

    // MARK: Phone palette: "Prime Time" (Dec 2026). Token names kept from Wander Story: `amber*` is the main
    // color (tangerine) and `teal*` is the second color (studio teal). CarPlay's `carAmber` is the spotlight gold.
    // Every token follows the phone's appearance setting. The dark values are the same warm family as the car palette
    // below, checked for contrast: ink on the backgrounds 11.5 to 15:1, inkSoft 6.7 to 8.2:1, inkFaint 4.2 to 5.2:1, amberDeep and
    // tealDeep text 4.9 to 6.5:1, and onAccent on the deep accent fills 5.3 to 6.5:1.
    static let cream = Color(light: "#F7EBD3", dark: "#18201F")          // screen background
    static let paper = Color(light: "#FCF4E4", dark: "#24302E")          // cards and fields
    static let ink = Color(light: "#2B1B12", dark: "#F7EBD3")
    static let inkSoft = Color(light: "#5E4E44", dark: "#BDB6A8")
    static let inkFaint = Color(light: "#75655A", dark: "#958F83")
    static let amber = Color(light: "#D0592A", dark: "#F59A6C")
    static let amberDeep = Color(light: "#B03B18", dark: "#F2834F")      // accent text, icons and button fills
    static let amberTint = Color(light: "#FADBC8", dark: "#4A2618")
    static let teal = Color(light: "#1F8C89", dark: "#4CC1BC")
    static let tealDeep = Color(light: "#16716F", dark: "#3FB3AE")
    static let line = Color(light: "#E2D3BA", dark: "#36423F")
    /// Errors and destructive actions: a deep cherry red, kept apart from the tangerine main color instead of the system red (5.8 to 7.2:1 on the backgrounds).
    static let error = Color(light: "#9E1B32", dark: "#F28A9A")
    /// Text and icons ON an accent fill (amber, amberDeep, teal, tealDeep and the like): light on the dark light-mode
    /// fills, dark on the lighter dark-mode fills. Use this, not `paper`, for a button label.
    static let onAccent = Color(light: "#FCF4E4", dark: "#18201F")
    /// Text over a photo or cover image (on a dark scrim): light in both modes.
    static let overImage = Color(hex: "#FCF4E4")

    // MARK: CarPlay / Audio Only Mode palette (dark)
    static let carBg = Color(hex: "#18201F")
    static let carBgDeep = Color(hex: "#0E1413")
    static let carSurface = Color(hex: "#24302E")
    static let carSurfaceHi = Color(hex: "#2F3D3A")
    static let carCream = Color(hex: "#F7EBD3")
    static let carInkSoft = Color(hex: "#B3ADA0")
    static let carInkFaint = Color(hex: "#8A857A")
    static let carAmber = Color(hex: "#F0B53C")
    static let carAmberDeep = Color(hex: "#C98E1E")
}

extension Color {
    /// A color with a light-mode and a dark-mode value; the system picks one from the current appearance (and
    /// switches live when the phone's setting changes).
    init(light: String, dark: String) {
        self.init(UIColor { traits in
            UIColor(Color(hex: traits.userInterfaceStyle == .dark ? dark : light))
        })
    }

    /// Convenience initializer for the hardcoded design-token hex values above.
    init(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        s.removeAll { $0 == "#" }
        var value: UInt64 = 0
        Scanner(string: s).scanHexInt64(&value)
        let r = Double((value >> 16) & 0xFF) / 255
        let g = Double((value >> 8) & 0xFF) / 255
        let b = Double(value & 0xFF) / 255
        self.init(red: r, green: g, blue: b)
    }
}

/// Font helpers. The mockups use Spectral (serif) + Karla (sans) from Google
/// Fonts; rather than bundle those font files, this prototype uses iOS's
/// built-in "New York" serif (via `.serif` design) as a stand-in for
/// Spectral, and the system sans (San Francisco) as a stand-in for Karla.
/// Swap in real bundled fonts later by replacing these two helpers.
extension Font {
    static func wpSerif(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }

    static func wpSerifItalic(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .serif).italic()
    }

    static func wpSans(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .default)
    }
}

/// Shared numeric tokens.
enum WPMetrics {
    static let cardRadius: CGFloat = 16
    static let sheetRadius: CGFloat = 28
    static let pillPadding: CGFloat = 15
}
