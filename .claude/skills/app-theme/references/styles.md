# Style recipes not in ui-ux-pro-max (plus native Liquid Glass)

Values are starting points: adjust to the app's content and check contrast.

## Dark Luxury
Deep near-black, warm gold accent, lots of space, thin lines, slow motion.
- Colors: bg #0B0B0D, surface #17171B, text #F5F3EE, muted #A19F99, accent #C9A45C (gold), on-accent #0B0B0D, border white 8%.
- Type: titles `.serif` (New York) light/regular with wide tracking (`.tracking(1.5)` on small caps labels); body system default.
- Shape: radius 4-8, hairline borders (0.5 pt), no heavy shadows.
- Motion: slow fades 0.4-0.6 s ease-out; no bounce.
- CSS: `letter-spacing: .08em; text-transform: uppercase;` for labels; `border: 1px solid rgba(255,255,255,.08)`.

## Minimal Serif
Editorial calm: off-white paper, ink text, one muted accent, serif headings.
- Colors: bg #FAF8F4, surface #FFFFFF, text #1C1B19, muted #6B675F, accent #8A3B2E (oxblood), on-accent #FFFFFF, border #E7E2D9.
- Dark variant: bg #141311, surface #1D1C1A, text #EDE9E1, accent #D08A6E.
- Type: headings `.serif` semibold, generous line spacing (`.lineSpacing(4)`), body default or serif for reading screens.
- Shape: radius 0-6, dividers instead of cards, wide margins (spacing * 3).
- Motion: minimal; crossfades only.

## Cozy
Warm, soft and friendly: cream and cocoa, rounded everything, gentle bounce.
- Colors: bg #FBF3E8, surface #FFF9F1, text #3B2A20, muted #8A7262, accent #E07A4F (terracotta), second accent #7FA37A (sage), on-accent #FFFFFF, border #EADBC8.
- Dark variant: bg #221A15, surface #2D231D, text #F4E6D6, accent #F09A6E.
- Type: `.rounded` for everything, medium weight titles.
- Shape: radius 20-28, soft shadows (`.shadow(color: .black.opacity(0.08), radius: 12, y: 6)`), pill buttons.
- Motion: springs (`.spring(response: 0.4, dampingFraction: 0.75)`) on taps; off with Reduce Motion.

## Liquid Glass (native iOS 26+)
Use the system material instead of faking glass with blur. The template targets iOS 17, so always gate it:

```swift
extension View {
    @ViewBuilder
    func glassCard(cornerRadius: CGFloat = Theme.radius) -> some View {
        if #available(iOS 26, *) {
            self.glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
        } else {
            self.background(.ultraThinMaterial, in: .rect(cornerRadius: cornerRadius))
        }
    }
}
```
- Buttons: `if #available(iOS 26, *) { .buttonStyle(.glass) }`, else `.borderedProminent`.
- Group nearby glass pieces in `GlassEffectContainer` (iOS 26) so they blend.
- Needs the iOS 26 SDK (the Actions runner's Xcode 26+); older SDKs fail to compile `glassEffect`.
- Glass goes on controls floating over content (tab bar, player controls, toolbars), not on every card. System tab bars and toolbars get it automatically on iOS 26.
- Text on glass: keep it bold enough and test over light and dark content.
- Android/web equivalent: `backdrop-filter: blur(20px) saturate(160%); background: rgba(255,255,255,.08);` (CSS), and avoid stacking many blurred layers (slow on WebView).
