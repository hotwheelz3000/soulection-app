import SwiftUI
import UIKit

/// The app's look in one place: colors, corners and type, read from radio.soulection.com,
/// with the text greys raised so all text reads at 4.5:1 or better on the dark background
/// (WCAG 2.2 AA). Used by the native screens (SwiftUI) and, as CSS values, by the scripts
/// injected into the page (FavoritesScript, EnhanceScript), so both always match.
enum Theme {
    // MARK: Colors (r, g, b)

    static let bgRGB = RGB(26, 26, 26)          // body, header, cards
    static let borderRGB = RGB(42, 42, 42)      // card and header borders
    static let textRGB = RGB(180, 180, 180)     // body text, song and artist (8.9:1)
    static let mutedRGB = RGB(150, 150, 150)    // labels, show lines (5.9:1)
    static let trackRGB = RGB(105, 105, 105)    // progress track (3.1:1 as a control)
    static let accentRGB = RGB(255, 255, 255)   // filled hearts and icons
    /// Progress color before a show's own colors are known (the site's orange).
    static let progressRGB = RGB(234, 88, 12)
    /// The site's blue (tracklist times). Too dark to read on its own (about 3.3:1), so the
    /// app always shows `readableLink(on:)` instead.
    static let siteLinkRGB = RGB(66, 100, 206)
    /// The blue for the times on the usual dark background.
    static let linkRGB = readableLink(on: bgRGB)

    /// The site's blue, lightened just enough to read at 4.5:1 on `background`.
    static func readableLink(on background: RGB) -> RGB {
        for step in 0...20 {
            let candidate = siteLinkRGB.lightened(Double(step) * 0.04)
            if candidate.contrast(with: background) >= 4.6 { return candidate }
        }
        return siteLinkRGB.lightened(0.8)
    }

    static let background = bgRGB.color
    static let border = borderRGB.color
    static let text = textRGB.color
    static let muted = mutedRGB.color

    // MARK: Shape and type

    /// Corner radius of the glass bars and players.
    static let glassRadius: CGFloat = 18
    /// The site's font. Native screens use the system font in the same weights.
    static let fontFamily = "\"Bai Jamjuree\", sans-serif"

    // MARK: CSS (for the injected scripts)

    enum CSS {
        static let bg = bgRGB.css
        static let border = borderRGB.css
        static let text = textRGB.css
        static let muted = mutedRGB.css
        static let track = trackRGB.css
        static let accent = accentRGB.css
        static let progress = progressRGB.css
        static let link = linkRGB.css
        /// The site's blue as computed styles report it, to find the times on the page.
        static let siteLink = siteLinkRGB.triplet
        static let glassRadius = "\(Int(Theme.glassRadius))px"
        static let font = Theme.fontFamily
    }

    struct RGB: Equatable, Sendable {
        let r: Int, g: Int, b: Int

        init(_ r: Int, _ g: Int, _ b: Int) {
            self.r = r
            self.g = g
            self.b = b
        }

        /// "rgb(26, 26, 26)"
        var css: String { "rgb(\(r), \(g), \(b))" }
        /// "26,26,26", for CSS variables used inside rgb()/rgba().
        var triplet: String { "\(r),\(g),\(b)" }
        var color: Color { Color(.sRGB, red: Double(r) / 255, green: Double(g) / 255, blue: Double(b) / 255) }
        var uiColor: UIColor { UIColor(red: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: 1) }

        /// WCAG relative luminance, 0 (black) to 1 (white).
        var luminance: Double {
            func channel(_ v: Int) -> Double {
                let c = Double(v) / 255
                return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b)
        }

        func contrast(with other: RGB) -> Double {
            let a = luminance, b = other.luminance
            return (max(a, b) + 0.05) / (min(a, b) + 0.05)
        }

        /// The same hue scaled by `factor` (below 1 darker, above 1 lighter, clamped).
        func scaled(_ factor: Double) -> RGB {
            func s(_ v: Int) -> Int { min(255, max(0, Int((Double(v) * factor).rounded()))) }
            return RGB(s(r), s(g), s(b))
        }

        /// Mixed toward white by `amount` (0...1).
        func lightened(_ amount: Double) -> RGB {
            func l(_ v: Int) -> Int { Int((Double(v) + (255 - Double(v)) * amount).rounded()) }
            return RGB(l(r), l(g), l(b))
        }

        /// The same hue, with its richness kept between 35% and 65%, darkened to a set level
        /// (luminance about 0.02, a deep tint that still shows) that keeps the muted text grey
        /// at 4.5:1 or better.
        func deepTint(luminance target: Double = 0.02) -> RGB {
            let hi = Double(max(r, g, b)), lo = Double(min(r, g, b))
            guard hi > 0 else { return Theme.bgRGB }
            let sat = min(0.65, max(0.35, (hi - lo) / hi))
            // Hue as the color's channel shape at full brightness, with saturation applied.
            func shaped(_ v: Int) -> Double {
                let unit = hi == lo ? 1 : (Double(v) - lo) / (hi - lo) // 0...1 within the color
                return 1 - sat * (1 - unit)
            }
            let shape = (shaped(r), shaped(g), shaped(b))
            // Find the brightness that gives the target luminance (luminance rises with it).
            var low = 0.0, high = 1.0
            for _ in 0..<20 {
                let mid = (low + high) / 2
                let c = RGB(Int((shape.0 * mid * 255).rounded()), Int((shape.1 * mid * 255).rounded()), Int((shape.2 * mid * 255).rounded()))
                if c.luminance < target { low = mid } else { high = mid }
            }
            let tint = RGB(Int((shape.0 * low * 255).rounded()), Int((shape.1 * low * 255).rounded()), Int((shape.2 * low * 255).rounded()))
            return tint.contrast(with: Theme.mutedRGB) >= 4.6 ? tint : Theme.bgRGB
        }

        /// 0 for greys, up to 1 for pure colors.
        var saturation: Double {
            let hi = Double(max(r, g, b)), lo = Double(min(r, g, b))
            return hi == 0 ? 0 : (hi - lo) / hi
        }
    }
}
