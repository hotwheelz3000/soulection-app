---
name: app-theme
description: Use when giving an iPhone or Android app a visual style - picking a look (from ui-ux-pro-max or a site's own brand) and turning it into real app code - a Theme.swift for SwiftUI, Android colors/themes, and matching CSS injected into web-wrapper pages so native parts and the website look like one app.
---

# App theme: from a style to app code

ui-ux-pro-max picks the style; design-tokens only writes web CSS. This skill writes the theme the app actually uses, in one place per platform, and keeps the native UI and any wrapped website in step.

## 1. Pick the style
- Wrapping a site: start from the site's own colors and fonts (read its CSS variables / screenshot), then push it toward a style.
- New look: from `.claude/skills/ui-ux-pro-max`, run
  `python3 scripts/search.py "<app type> <mood>" --design-system -p "<App>"`
  and pick one. Styles it lacks (Dark Luxury, Minimal Serif, Cozy) and the native Liquid Glass code are in `references/styles.md`.
- Write down: background, surface, text, muted text, accent, accent-on (text on accent), border, corner radius, spacing unit, font design, motion level. Dark-first unless the user says otherwise.
- Contrast: text 4.5:1 against its background, large text and icons 3:1. Check every pair before writing code.

## 2. iOS: one `Theme.swift`
Put it at `Sources/<App>/Theme.swift`. Every view uses `Theme.*`, never a hard-coded color or number.

```swift
import SwiftUI

enum Theme {
    // Colors
    static let background = Color(hex: 0x0B0B0D)
    static let surface = Color(hex: 0x17171B)
    static let text = Color(hex: 0xF5F3EE)
    static let muted = Color(hex: 0xA19F99)
    static let accent = Color(hex: 0xE8B45A)
    static let onAccent = Color(hex: 0x0B0B0D)
    static let border = Color.white.opacity(0.08)

    // Shape and space
    static let radius: CGFloat = 16
    static let spacing: CGFloat = 8          // use multiples: spacing * 2, * 3

    // Type: system font in the style's design, so Dynamic Type still works
    static let design: Font.Design = .default // .serif, .rounded, .monospaced

    static func font(_ style: Font.TextStyle, _ weight: Font.Weight = .regular) -> Font {
        .system(style, design: design, weight: weight)
    }

    // Web: same values for CSS injected into the web view (see section 4)
    static let css = """
    :root {
      --app-bg: #0B0B0D; --app-surface: #17171B; --app-text: #F5F3EE;
      --app-muted: #A19F99; --app-accent: #E8B45A; --app-on-accent: #0B0B0D;
      --app-radius: 16px;
    }
    """
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}

struct CardStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(Theme.spacing * 2)
            .background(Theme.surface, in: .rect(cornerRadius: Theme.radius))
            .overlay(RoundedRectangle(cornerRadius: Theme.radius).stroke(Theme.border))
    }
}

extension View {
    func card() -> some View { modifier(CardStyle()) }
}
```
- App-wide: `.tint(Theme.accent)`, `.preferredColorScheme(.dark)` for a dark-only style, `.background(Theme.background)` on the root.
- Fonts: prefer system designs (`.serif` = New York, `.rounded`, `.monospaced`). Bundling a font needs the file in Resources plus `UIAppFonts` in the Info.plist; only do it if the style depends on it, and keep `relativeTo:` so Dynamic Type scales it.
- Motion: read `@Environment(\.accessibilityReduceMotion)`; when on, replace movement with fades or nothing.

## 3. Android: theme resources + Kotlin
- `app/src/main/res/values/colors.xml`: the same named colors (`app_bg`, `app_surface`, `app_text`, `app_accent`, ...).
- `values/themes.xml`: `android:windowBackground`, `android:statusBarColor`/`navigationBarColor` = `@color/app_bg` (stops a white flash before the WebView loads), light/dark bar icons to match.
- Native Kotlin views (offline screen, bottom bar): read `R.color.*`, `ContextCompat.getColor`. Same radius in dp as iOS points.

## 4. Web-wrapper pages: inject the same theme
The wrapped site gets the theme as CSS custom properties plus overrides of the site's own classes. Inject at document start so there's no flash of the old look.

iOS (WKUserScript):
```swift
let js = """
(function () {
  var s = document.createElement('style');
  s.textContent = `\(Theme.css)
    html, body { background: var(--app-bg) !important; color: var(--app-text) !important; }
    a { color: var(--app-accent); }
  `;
  (document.head || document.documentElement).appendChild(s);
})();
"""
config.userContentController.addUserScript(
    WKUserScript(source: js, injectionTime: .atDocumentStart, forMainFrameOnly: true))
```
Android: put the same CSS (copied from the iOS `Theme.css`, or kept in `assets/theme.css`) into `inject.js`, and also run it from `onPageCommitVisible`.
- Find the site's real selectors first (classes change: prefer stable ids, `data-` attributes, element structure).
- The build's JS check runs on Swift multi-line strings: keep the injected script valid JavaScript.
- Set the web view's own background to `Theme.background` (iOS `isOpaque = false` + `backgroundColor`; Android `setBackgroundColor`) so loading never shows white.

## 5. Check
- Screens to compare: launch, main list, player/detail, offline, empty, error. Native parts and web parts must share background, accent, radius and type.
- Large text (Dynamic Type XXL / Android font 200%), Reduce Motion, dark status bar icons on dark backgrounds.
- Keep the theme in one file per platform; changing a color later is one edit.
