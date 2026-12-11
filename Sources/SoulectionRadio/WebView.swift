import SwiftUI
import UIKit
import WebKit

struct WebView: UIViewRepresentable {
    let url: URL
    let appearance: PageAppearance
    let enhance: Enhance

    func makeCoordinator() -> Coordinator {
        Coordinator(homeURL: url, appearance: appearance)
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        configuration.allowsAirPlayForMediaPlayback = true
        configuration.allowsPictureInPictureMediaPlayback = true
        configuration.websiteDataStore = .default()
        configuration.userContentController.addUserScript(
            WKUserScript(
                source: Self.viewportFitScript,
                injectionTime: .atDocumentStart,
                forMainFrameOnly: true
            )
        )
        configuration.userContentController.addUserScript(
            WKUserScript(
                source: Self.bottomBarInsetScript,
                injectionTime: .atDocumentEnd,
                forMainFrameOnly: true
            )
        )
        configuration.userContentController.addUserScript(
            WKUserScript(
                source: NowPlayingScript.source,
                injectionTime: .atDocumentStart,
                // Also the SoundCloud player iframe, which owns the audio.
                forMainFrameOnly: false
            )
        )
        configuration.userContentController.addUserScript(
            WKUserScript(
                source: FavoritesScript.source,
                injectionTime: .atDocumentStart,
                forMainFrameOnly: true
            )
        )
        configuration.userContentController.addUserScript(
            WKUserScript(
                source: EnhanceScript.source,
                injectionTime: .atDocumentStart,
                forMainFrameOnly: true
            )
        )
        configuration.userContentController.add(context.coordinator.favorites, name: FavoritesBridge.name)
        configuration.userContentController.add(enhance.bridge, name: EnhanceBridge.name)

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        webView.isOpaque = false
        context.coordinator.applyBackground(to: webView)
        // The web view fills the whole screen and the page applies the safe-area
        // insets itself, so the scroll view must not add its own.
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        // Pages only scroll up and down: no sideways bounce or drift.
        webView.scrollView.alwaysBounceHorizontal = false
        webView.scrollView.showsHorizontalScrollIndicator = false
        context.coordinator.lockHorizontal(webView.scrollView)
        context.coordinator.watchBack(webView)

        // No pull-to-refresh: reloading the page would stop the music and reset the player.
        // The top just bounces like a normal page.
        webView.scrollView.bounces = true

        context.coordinator.webView = webView
        context.coordinator.favorites.webView = webView
        enhance.webView = webView
        // Opened by tapping a new-show notification: start on that show.
        var start = url
        if let path = NewShows.shared.takePendingPath(), let show = URL(string: path, relativeTo: url)?.absoluteURL {
            start = show
        }
        webView.load(URLRequest(url: start))
        return webView
    }

    /// Ensures the page's viewport meta has viewport-fit=cover so that
    /// env(safe-area-inset-*) reports the real insets, as in a home-screen web app.
    /// Runs at document start, before <head> is parsed, so it patches viewport
    /// tags as they're added (or rewritten by client-side code), and adds one
    /// if the page has none by DOMContentLoaded.
    private static let viewportFitScript = #"""
        (function () {
          var COVER = /viewport-fit\s*=\s*cover/i;
          function isViewport(node) {
            return node.nodeName === 'META' &&
              (node.getAttribute('name') || '').toLowerCase() === 'viewport';
          }
          function patch(meta) {
            var content = meta.getAttribute('content') || '';
            if (COVER.test(content)) return;
            content = content.replace(/,?\s*viewport-fit\s*=\s*[^,]*/ig, '').replace(/^[\s,]+|[\s,]+$/g, '');
            meta.setAttribute('content', (content ? content + ', ' : '') + 'viewport-fit=cover');
          }
          new MutationObserver(function (mutations) {
            mutations.forEach(function (m) {
              if (m.type === 'attributes') {
                if (isViewport(m.target)) patch(m.target);
                return;
              }
              m.addedNodes.forEach(function (node) {
                if (isViewport(node)) patch(node);
                else if (node.querySelectorAll) node.querySelectorAll('meta[name="viewport"]').forEach(patch);
              });
            });
          }).observe(document, { childList: true, subtree: true, attributes: true, attributeFilter: ['content', 'name'] });
          document.addEventListener('DOMContentLoaded', function () {
            var metas = document.querySelectorAll('meta[name="viewport"]');
            if (metas.length) {
              metas.forEach(patch);
            } else if (document.head) {
              var meta = document.createElement('meta');
              meta.name = 'viewport';
              meta.content = 'width=device-width, initial-scale=1, viewport-fit=cover';
              document.head.appendChild(meta);
            }
          });
        })();
        """#

    /// Keeps fixed bars at the bottom of the page (the site's mini player) clear of
    /// the home indicator and the screen's rounded corners. With viewport-fit=cover
    /// the page runs to the screen edge, but the site doesn't pad its bottom bar with
    /// env(safe-area-inset-bottom), so the playback times got cut off in the corners.
    /// This finds fixed elements touching the bottom edge and adds half the inset to
    /// their own bottom padding.
    /// The same goes for the sticky top bar (back button and search): it sticks to
    /// the very top, under the status bar, so the full top inset is added to its top
    /// padding whenever it overlaps the status bar.
    private static let bottomBarInsetScript = #"""
        (function () {
          var MARK = 'data-sr-inset';
          function safeInset(side) {
            var probe = document.createElement('div');
            probe.style.cssText = 'position:fixed;visibility:hidden;pointer-events:none;padding-' + side + ':env(safe-area-inset-' + side + ')';
            document.documentElement.appendChild(probe);
            var px = parseFloat(getComputedStyle(probe)['padding' + side.charAt(0).toUpperCase() + side.slice(1)]) || 0;
            probe.remove();
            return px;
          }
          function bottomInset() { return safeInset('bottom'); }
          var TOP_MARK = 'data-sr-top-inset';
          function shiftBody(inset) {
            var body = document.body;
            if (!body || body.getAttribute(TOP_MARK) === String(inset)) return;
            var base = body.hasAttribute(TOP_MARK + '-base')
              ? parseFloat(body.getAttribute(TOP_MARK + '-base'))
              : (parseFloat(getComputedStyle(body).paddingTop) || 0);
            body.setAttribute(TOP_MARK + '-base', String(base));
            body.setAttribute(TOP_MARK, String(inset));
            body.style.setProperty('padding-top', Math.round(base + inset) + 'px', 'important');
          }
          function applyTop() {
            var inset = safeInset('top');
            if (!inset) return;
            var w = window.innerWidth, h = window.innerHeight;
            var stack = document.elementsFromPoint ? document.elementsFromPoint(w / 2, Math.max(1, inset / 2)) : [];
            for (var i = 0; i < stack.length; i++) {
              var bar = fixedAncestor(stack[i]);
              if (!bar) continue;
              if (bar.getAttribute(TOP_MARK) === String(inset)) return;
              var r = bar.getBoundingClientRect();
              // Only a bar that starts inside the status bar area, not a full-screen layer.
              if (r.top > inset - 1 || r.height > h / 3) continue;
              var base = bar.hasAttribute(TOP_MARK + '-base')
                ? parseFloat(bar.getAttribute(TOP_MARK + '-base'))
                : (parseFloat(getComputedStyle(bar).paddingTop) || 0);
              bar.setAttribute(TOP_MARK + '-base', String(base));
              bar.setAttribute(TOP_MARK, String(inset));
              bar.style.setProperty('padding-top', Math.round(base + inset) + 'px', 'important');
              // A fixed bar doesn't push the page down, and the page only leaves room
              // for the bar's original height, so the taller bar would hide the top of
              // the page. Shift the page content down by the same amount.
              if (getComputedStyle(bar).position === 'fixed') shiftBody(inset);
              return;
            }
          }
          function fixedAncestor(el) {
            for (; el && el !== document.body && el !== document.documentElement; el = el.parentElement) {
              var pos = getComputedStyle(el).position;
              if (pos === 'fixed' || pos === 'sticky') return el;
            }
            return null;
          }
          // The elapsed/total times under the progress bar ("9:16", "2:01:57") are a bit
          // small on a phone, so make them 20% larger.
          var TIME = /^\d{1,2}:\d{2}(:\d{2})?$/;
          var TIME_SCALE = 1.2;
          function enlargeTimes(bar) {
            var els = bar.querySelectorAll('*');
            for (var i = 0; i < els.length; i++) {
              var el = els[i];
              if (el.children.length || el.hasAttribute('data-sr-time')) continue;
              if (el.closest && el.closest('.sr-mini-over')) continue; // the app's own copies are sized already
              if (!TIME.test((el.textContent || '').trim())) continue;
              var size = parseFloat(getComputedStyle(el).fontSize) || 0;
              if (!size) continue;
              el.setAttribute('data-sr-time', '');
              el.style.setProperty('font-size', (size * TIME_SCALE).toFixed(1) + 'px', 'important');
            }
          }
          function apply() {
            applyTop();
            var inset = bottomInset();
            if (!inset) return;
            var w = window.innerWidth, h = window.innerHeight;
            [w / 2, 24, w - 24].forEach(function (x) {
              var stack = document.elementsFromPoint ? document.elementsFromPoint(x, h - 2) : [];
              for (var i = 0; i < stack.length; i++) {
                var bar = fixedAncestor(stack[i]);
                if (!bar) continue;
                // The app's own Favorites tab and sheet size themselves, and so do its mini
                // players (the welcome / resume card and its live card): they're drawn at full
                // size from the first frame, instead of growing when this runs a moment later.
                if (bar.closest('.sr-fav-root, .sr-note, .sr-ready')) continue;
                var r = bar.getBoundingClientRect();
                if (r.bottom < h - 2 || r.height > h / 2) continue;
                enlargeTimes(bar);
                if (bar.getAttribute(MARK) === String(inset)) return;
                var base = bar.hasAttribute(MARK + '-base')
                  ? parseFloat(bar.getAttribute(MARK + '-base'))
                  : (parseFloat(getComputedStyle(bar).paddingBottom) || 0);
                bar.setAttribute(MARK + '-base', String(base));
                bar.setAttribute(MARK, String(inset));
                // Half the inset is enough to lift the content above the rounded corners
                // without leaving a tall empty band under it.
                bar.style.setProperty('padding-bottom', Math.round(base + inset / 2) + 'px', 'important');
                return;
              }
            });
          }
          var pending = false;
          function schedule() {
            if (pending) return;
            pending = true;
            setTimeout(function () { pending = false; apply(); }, 300);
          }
          new MutationObserver(schedule).observe(document.documentElement, { childList: true, subtree: true });
          window.addEventListener('resize', schedule);
          // A sticky top bar only reaches the status bar once the page scrolls.
          window.addEventListener('scroll', schedule, { passive: true });
          window.addEventListener('orientationchange', schedule);
          apply();
        })();
        """#

    func updateUIView(_ webView: WKWebView, context: Context) {
        context.coordinator.applyBackground(to: webView)
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        let homeURL: URL
        let appearance: PageAppearance
        let favorites = FavoritesBridge()
        weak var webView: WKWebView?
        private var offsetWatch: NSKeyValueObservation?
        private var backWatch: NSKeyValueObservation?
        private var forwardWatch: NSKeyValueObservation?

        /// Tells the page whether there's a page to go back or forward to (the same history
        /// the edge swipes use), so the app's Back and Forward buttons are dimmed when they
        /// can't do anything.
        func watchBack(_ webView: WKWebView) {
            backWatch = webView.observe(\.canGoBack, options: [.initial, .new]) { [weak self] view, _ in
                MainActor.assumeIsolated { self?.sendCanGoBack(view) }
            }
            forwardWatch = webView.observe(\.canGoForward, options: [.new]) { [weak self] view, _ in
                MainActor.assumeIsolated { self?.sendCanGoBack(view) }
            }
        }
        func sendCanGoBack(_ webView: WKWebView) {
            webView.evaluateJavaScript(
                "window.__soulectionFavorites && window.__soulectionFavorites.canGoBack && window.__soulectionFavorites.canGoBack(\(webView.canGoBack), \(webView.canGoForward));",
                completionHandler: nil
            )
        }

        /// Keeps the page from sliding sideways: if anything nudges it left or right (while
        /// not zoomed in), it's put straight back.
        func lockHorizontal(_ scrollView: UIScrollView) {
            offsetWatch = scrollView.observe(\.contentOffset, options: [.new]) { view, _ in
                MainActor.assumeIsolated {
                    guard view.zoomScale <= view.minimumZoomScale + 0.01, view.contentOffset.x != 0 else { return }
                    view.contentOffset.x = 0
                }
            }
        }

        init(homeURL: URL, appearance: PageAppearance) {
            self.homeURL = homeURL
            self.appearance = appearance
            super.init()
            // A new-show notification tapped while the app is running: go to that show.
            NotificationCenter.default.addObserver(forName: NewShows.openEpisode, object: nil, queue: .main) { [weak self] note in
                let path = note.userInfo?["path"] as? String
                MainActor.assumeIsolated { self?.openEpisode(path) }
            }
        }

        /// Opens a show page: through the site's own router when it's loaded (smooth, keeps
        /// playing), otherwise by loading the page.
        func openEpisode(_ path: String?) {
            _ = NewShows.shared.takePendingPath()
            guard let path, path.hasPrefix("/episodes/"), let webView,
                  let url = URL(string: path, relativeTo: homeURL)?.absoluteURL
            else { return }
            guard let literal = try? JSONEncoder().encode(path).base64EncodedString() else { return }
            let js = "(function(p){p=atob(p);p=JSON.parse(p);if(window.next&&window.next.router&&window.next.router.push){window.next.router.push(p);return true;}return false;})('\(literal)')"
            webView.evaluateJavaScript(js) { result, _ in
                if (result as? Bool) != true { webView.load(URLRequest(url: url)) }
            }
        }

        /// Returns the page background as "r,g,b": the body's computed background,
        /// then the html element's, then the theme-color meta tag, then the first
        /// opaque background behind the top of the viewport. Transparent values are
        /// skipped. Returns null if nothing opaque is found.
        private static let backgroundColorScript = #"""
            (function () {
              function rgb(value) {
                if (!value) return null;
                var m = value.match(/rgba?\(([^)]+)\)/);
                if (!m) return null;
                var p = m[1].split(/[\s,\/]+/).filter(Boolean).map(parseFloat);
                if (p.length < 3 || p.slice(0, 3).some(isNaN)) return null;
                if (p.length > 3 && p[3] < 0.99) return null;
                return p.slice(0, 3).map(Math.round).join(',');
              }
              function bg(el) { return el ? rgb(getComputedStyle(el).backgroundColor) : null; }
              var found = bg(document.body) || bg(document.documentElement);
              if (!found) {
                var meta = document.querySelector('meta[name="theme-color"]');
                if (meta && meta.content && document.body) {
                  var probe = document.createElement('div');
                  probe.style.color = meta.content;
                  document.body.appendChild(probe);
                  found = rgb(getComputedStyle(probe).color);
                  probe.remove();
                }
              }
              for (var el = document.elementFromPoint(innerWidth / 2, 1); !found && el; el = el.parentElement) {
                found = bg(el);
              }
              return found;
            })();
            """#

        func applyBackground(to webView: WKWebView) {
            let color = appearance.backgroundColor
            guard webView.backgroundColor != color else { return }
            webView.backgroundColor = color
            webView.scrollView.backgroundColor = color
            webView.underPageBackgroundColor = color
        }

        private func sampleBackground(of webView: WKWebView) {
            webView.evaluateJavaScript(Self.backgroundColorScript) { [weak self] result, _ in
                let rgb = result as? String
                MainActor.assumeIsolated {
                    guard let self, let rgb else { return }
                    self.appearance.update(fromRGBString: rgb)
                    self.applyBackground(to: webView)
                }
            }
        }

        /// Soulection's own pages stay in the app; everything else opens in Safari.
        private func isInternal(_ url: URL) -> Bool {
            guard let host = url.host?.lowercased() else { return true }
            return host == "soulection.com" || host.hasSuffix(".soulection.com")
        }

        private func isWebScheme(_ url: URL) -> Bool {
            guard let scheme = url.scheme?.lowercased() else { return true }
            return ["http", "https", "about", "blob", "data", "javascript"].contains(scheme)
        }

        private func openExternally(_ url: URL) {
            UIApplication.shared.open(url)
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction
        ) async -> WKNavigationActionPolicy {
            guard let url = navigationAction.request.url else { return .allow }

            // mailto:, tel:, sms:, App Store links, etc.
            if !isWebScheme(url) {
                openExternally(url)
                return .cancel
            }

            // Embedded players and other subframes load normally.
            let isMainFrame = navigationAction.targetFrame?.isMainFrame ?? true
            guard isMainFrame else { return .allow }

            // target=_blank links, or links the user tapped that leave Soulection.
            if !isInternal(url)
                && (navigationAction.targetFrame == nil || navigationAction.navigationType == .linkActivated)
            {
                openExternally(url)
                return .cancel
            }
            return .allow
        }

        // window.open / target=_blank: keep Soulection pages in this web view.
        func webView(
            _ webView: WKWebView,
            createWebViewWith configuration: WKWebViewConfiguration,
            for navigationAction: WKNavigationAction,
            windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            if let url = navigationAction.request.url {
                if isInternal(url) && isWebScheme(url) {
                    webView.load(navigationAction.request)
                } else {
                    openExternally(url)
                }
            }
            return nil
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            loadRetries = 0
            sampleBackground(of: webView)
            sendCanGoBack(webView)
            // Client-rendered pages may restyle after load; sample once more.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self, weak webView] in
                MainActor.assumeIsolated {
                    guard let self, let webView else { return }
                    self.sampleBackground(of: webView)
                }
            }
        }

        /// With pull-to-refresh gone, a page that couldn't load at all (no connection when the
        /// app opened) tries again by itself: a few times, a few seconds apart.
        private var loadRetries = 0
        func webView(
            _ webView: WKWebView,
            didFailProvisionalNavigation navigation: WKNavigation!,
            withError error: Error
        ) {
            guard webView.url == nil || webView.backForwardList.currentItem == nil, loadRetries < 6 else { return }
            loadRetries += 1
            let home = homeURL
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak webView] in
                MainActor.assumeIsolated {
                    guard let webView, webView.backForwardList.currentItem == nil else { return }
                    webView.load(URLRequest(url: home))
                }
            }
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            webView.reload()
        }
    }
}
