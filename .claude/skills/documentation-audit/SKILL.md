---
name: "documentation-audit"
description: "Use to check that the user's README, RELEASE_NOTES, Help screens, in-app text and addon manifests match what the code actually does; before a release, after a refactor, or when asked to audit or clean up docs."
---

# Documentation audit

Adapted from 2389-research/documentation-audit (copied earlier into soulection-app, gif-maker-app, spelunkr-app). Principle: missing a wrong claim is worse than double-checking a right one.

## What to audit
User-facing text only: README.md, RELEASE_NOTES.md, in-app Help/About screens, Localizable.strings, settings labels, addon manifest descriptions, site copy. Skip plans and old audit notes.

## Pass 1: check each claim
List every factual claim, then verify it in the code:
| Claim type | Example | Check |
|---|---|---|
| Feature | "Tap Paste to insert the clipboard" | Code does it, button exists, label matches |
| Setting / default | "Defaults to 15 fps" | Default value in code |
| Version / name | "Version 2.0", IPA name | Info.plist / build.gradle / workflow naming |
| Link | download link, repo link | Points to the right repo/release, direct .ipa/.apk where expected |
| Requirement | "iOS 17+", "needs JIT" | Package.swift platforms, minSdk, real need |
| File / script | "run scripts/build.sh" | File exists and still works |
| Timing / behavior | "checks every 6 hours" | cron / timers in code |

Mark each TRUE, FALSE, or NEEDS PHONE CHECK (behavior only visible on device).

## Pass 2: look for the same mistake elsewhere
For each FALSE claim, search for the pattern across all docs (old version numbers, removed features, old repo name my-ios-app, release-page links, old fps/size limits). Then go the other way: list the app's real features/settings and flag any the docs don't mention.

## Report (in chat, not a file, unless asked)
```
Docs audit: <repo> @ <short sha>
Checked N claims: X true, Y false, Z need a phone check

Wrong:
- README line 12: says <claim>, code does <reality> -> fix: <new text>
Missing from docs:
- <feature>
Check on your phone:
- <claim>
```

## Fixing
Explain the planned doc changes and get an OK, then fix them in the same batch as any code changes (docs-only edits to an app still trigger a build on main, so batch them). Keep the user's labels like "Unofficial" in READMEs.