---
name: webview-wrapper
description: Use when an app wraps a website (WKWebView on iOS, WebView on Android) and should feel like a real app - hide the site's own chrome, native tab bar with back/forward, fresh start at launch, offline screen, external links, background audio and lock-screen controls, no pull-to-refresh or zoom.
---

# Web-wrapper apps that feel native

Use with app-theme (colors/CSS) and swift-ios-for-xtool (Swift rules). Get the user's OK on which of these the app needs before building.

## Decide first (ask the user)
- Start page, and whether every launch starts fresh there (default: yes, logins kept).
- Native bottom bar: which of the site's own nav links become tabs (3-5), plus Back/Forward if wanted.
- Which site parts to hide (header, footer, cookie/app banners, "open in app" prompts).
- Audio/video in the background? Allowed hosts (everything else opens in Safari/the browser).

## iOS (WKWebView in SwiftUI)

```swift
import SwiftUI
import WebKit

@MainActor
final class WebModel: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate {
    static let start = URL(string: "https://example.com")!
    static let allowedHosts: Set<String> = ["example.com", "www.example.com"]

    let webView: WKWebView
    @Published var canGoBack = false
    @Published var canGoForward = false
    @Published var offline = false

    override init() {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.websiteDataStore = .default()               // keeps logins between launches
        config.userContentController.addUserScript(
            WKUserScript(source: WebModel.injectedJS, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        webView = WKWebView(frame: .zero, configuration: config)
        super.init()
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true  // edge swipe = back
        webView.isOpaque = false
        webView.backgroundColor = UIColor(Theme.background)
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.load(URLRequest(url: Self.start))           // fresh start every launch
    }

    func go(_ url: URL) { webView.load(URLRequest(url: url)) }
    func retry() { offline = false; webView.reload() }

    // Outside links -> Safari; custom schemes (stremio://, nuvio://) -> their apps.
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
        guard let url = action.request.url else { return decisionHandler(.cancel) }
        let isWeb = url.scheme == "https" || url.scheme == "http"
        if !isWeb || (action.navigationType == .linkActivated && !Self.allowedHosts.contains(url.host() ?? "")) {
            UIApplication.shared.open(url)
            return decisionHandler(.cancel)
        }
        decisionHandler(.allow)
    }

    // target="_blank" links open in the same view instead of nowhere.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if action.targetFrame == nil { webView.load(action.request) }
        return nil
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { update() }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        if (error as NSError).code == NSURLErrorNotConnectedToInternet { offline = true }
    }
    private func update() { canGoBack = webView.canGoBack; canGoForward = webView.canGoForward }

    static let injectedJS = """
    (function () {
      var css = `
        header.site-header, .cookie-banner, .app-banner { display: none !important; }
        * { -webkit-tap-highlight-color: transparent; }
        nav, button { -webkit-user-select: none; -webkit-touch-callout: none; }
      `;
      var s = document.createElement('style');
      s.textContent = css;
      (document.head || document.documentElement).appendChild(s);
      var v = document.querySelector('meta[name=viewport]') || document.createElement('meta');
      v.name = 'viewport';
      v.content = 'width=device-width, initial-scale=1, maximum-scale=1, viewport-fit=cover';
      (document.head || document.documentElement).appendChild(v);
    })();
    """
}

struct WebView: UIViewRepresentable {
    let webView: WKWebView
    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ view: WKWebView, context: Context) {}
}
```
Replace the CSS selectors with the site's real ones (inspect it first). Add the theme CSS from app-theme to the same script.

Native tab bar over one shared web view (tabs load URLs; switching doesn't rebuild the page):
```swift
struct ContentView: View {
    @StateObject private var web = WebModel()
    private let tabs: [(String, String, URL)] = [
        ("Home", "house", WebModel.start),
        ("Search", "magnifyingglass", URL(string: "https://example.com/search")!),
    ]
    var body: some View {
        WebView(webView: web.webView)
            .ignoresSafeArea(edges: .bottom)
            .overlay { if web.offline { OfflineView(retry: web.retry) } }
            .safeAreaInset(edge: .bottom) {
                HStack {
                    Button { web.webView.goBack() } label: { Image(systemName: "chevron.left") }
                        .disabled(!web.canGoBack)
                    ForEach(tabs, id: \.0) { tab in
                        Button { web.go(tab.2) } label: { Label(tab.0, systemImage: tab.1) }
                            .frame(maxWidth: .infinity)
                    }
                    Button { web.webView.goForward() } label: { Image(systemName: "chevron.right") }
                        .disabled(!web.canGoForward)
                }
                .labelStyle(.iconOnly)
                .padding()
                .background(Theme.surface)
            }
            .background(Theme.background)
    }
}
```
- Highlight the current tab from `webView.url` (observe `url` with KVO or update in `didFinish`).
- Background audio: Info.plist `UIBackgroundModes` = `[audio]`, and at launch `try? AVAudioSession.sharedInstance().setCategory(.playback)`. Lock-screen controls then come from the site's Media Session API through WebKit.
- No pull-to-refresh: don't add a `refreshControl`. Fresh start: never restore `interactionState`.
- Opening custom schemes needs no Info.plist entry; only `canOpenURL` checks need `LSApplicationQueriesSchemes`.

## Android (template's MainActivity)
- No pull-to-refresh: `refresh.isEnabled = false`, or drop SwipeRefreshLayout and add the WebView directly.
- Fresh start: don't call `webView.restoreState`; always `loadUrl(BuildConfig.START_URL)` in `onCreate`. Cookies persist via `CookieManager` (call `CookieManager.getInstance().flush()` in `onPause`).
- Outside links: in `shouldOverrideUrlLoading`, hosts not in the allowed list and non-http schemes -> `startActivity(Intent(Intent.ACTION_VIEW, uri))` (wrap in try/catch for schemes with no app).
- Offline: `onReceivedError` with `request.isForMainFrame` -> show a native offline view with Retry (`webView.reload()`).
- Hide site chrome / theme: same CSS in `inject.js`, run from `onPageCommitVisible` as well as `onPageFinished` to avoid a flash.
- Bottom bar: a horizontal `LinearLayout` of icon buttons under the WebView (no extra library), each `loadUrl(...)`; Back/Forward via `goBack()`/`goForward()`; system Back already goes back a page.
- Background audio from a WebView stops when the app is backgrounded; keeping it playing needs a foreground media service. Ask before adding it (bigger change).
- `webView.setBackgroundColor(getColor(R.color.app_bg))` and `settings.mediaPlaybackRequiresUserGesture = false` for players.

## Check before release
- Launch twice: starts on the start page both times, still logged in.
- Every tab, Back/Forward, edge swipe, an outside link, a custom-scheme link, airplane mode -> offline screen -> Retry.
- Audio keeps playing with the screen locked (iOS), lock-screen controls work.
- No white flash at launch or between pages; no pinch zoom; no pull-to-refresh bounce.
- Run the ios-app-testing checks (JS syntax, mock tests) before pushing.
