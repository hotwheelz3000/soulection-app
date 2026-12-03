---
name: "ios-app-testing"
description: "Use before pushing changes to the user's xtool iPhone apps (WKWebView wrappers with injected JS): syntax-check the injected JavaScript, run Playwright mock tests and accessibility checks."
---

# Testing the user's iPhone apps before a build

The apps (e.g. hotwheelz3000/soulection-app) are SwiftPM + xtool, built only on GitHub Actions; there is no simulator. Most behaviour lives in JavaScript held in Swift raw strings (`#"""…"""#`) and injected into a WKWebView. Test that JavaScript in headless Chromium before every push.

## Every change
1. **Extract and syntax-check the JS.** Find the raw string's closing line, take the lines between the opening and closing `"""#`, write them to a scratch `.js` file, run `node --check` on it.
2. **Swift changes can't be compiled locally** (no Swift toolchain in the cloud sandbox). Re-read Swift diffs carefully for Swift 6 strict concurrency (`@MainActor`, `MainActor.assumeIsolated` in KVO/observer closures, `_ = await` on async UIKit calls, escaped `\(` inside Python-generated strings). The GitHub build is the compiler: check the run's conclusion and read `::error::` annotations if it fails.

## Mock tests (Playwright, preinstalled)
- Keep test scripts in the scratchpad, not the repo. A mock page routes the real site's URLs (`page.route`) to HTML that copies the site's markup (rows `.col-span-full.grid` with button + timestamp + artist/song links, a sticky header with a search input, a fixed mini player).
- Mock the SoundCloud widget iframe with a page holding an `Audio` element; use a `BroadcastChannel` so only one mock player plays at a time (like iOS).
- Inject the scripts with `addInitScript` (NowPlaying first, then Favorites). Mock `window.webkit.messageHandlers.<name>.postMessage`.
- Drive touch with CDP `Input.dispatchTouchEvent`; use `devices['iPhone 13']` for mobile layout.
- Mock timing is flaky (random Mixtape picks, simulated page loads): wait for state with `waitForFunction` instead of fixed sleeps, and re-run before treating a failure as real. To tell flake from regression, run the same test against `git show HEAD:<file>`.
- Bisect a regression by applying the diff hunk by hunk (difflib opcodes) and re-running the test.

## Accessibility
- Run axe-core (scratchpad `axe/node_modules/axe-core`) on each new panel/note with WCAG 2.2 AA tags. The site's own header link contrast is the site's issue, not the app's.
- Check focus lands somewhere sensible when panels open and Escape closes the innermost thing first.

## Visual check
- Screenshot the changed area (clip to it) and look at it before reporting.

## Report
Say what was tested in the mock and what only the phone can confirm (real site markup, iOS file pickers, audio start, gestures).