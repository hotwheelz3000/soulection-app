---
name: "pre-release-check"
description: "Use right before pushing to main, merging, releasing or saying work is done on the user's apps, addons or sites: fresh-eyes re-read of the changed code, then check README/notes/Help text match the code; fix and report."
---

# Pre-release check (fresh eyes + docs)

Adapted from 2389-research fresh-eyes-review and documentation-audit. Rule: nothing goes to main without this pass. A green build doesn't mean it's correct.

Where it fits: in app-release-flow / android-release-flow, right before the merge to main, after test checks (ios-app-testing, `node --check`). Keep it to the changed code: 2–5 minutes for part A.

## Part A: fresh-eyes code review
Say one line: "Fresh-eyes review of N files." Re-read every changed file (`git diff main...HEAD` plus the whole changed functions) as if someone else wrote it.

**Security**
- Injected JS / web views: page content via innerHTML or eval; untrusted strings built into evaluateJavaScript (use callAsyncJavaScript with arguments)
- Links/navigation opening anything without a host/scheme check; file:// or custom schemes
- Downloaded file names used as paths without stripping `../`; overwriting files
- Workflows: untrusted input (branch names, PR/issue text) in `run:` steps; over-broad `permissions:`
- Secrets in code, logs, README or commits
- Addons/servers: user input in queries or upstream URLs without encoding

**Logic**
- Off-by-one: indexes, loop bounds, paging, trim/time ranges
- Concurrency: UI updates off main thread, Swift 6 actor/Sendable issues, uncancelled tasks, racing timers
- Nil/missing: force unwraps, JS chains that can throw, empty feeds/JSON
- State changed by accident; values not reset when leaving a screen
- Swallowed errors: empty catch, `try?` hiding failures the user should see
- Lifecycle: backgrounded, locked screen, rotation, keyboard up

**Behavior and edge cases**
- Does exactly what the user asked, nothing extra
- Empty input, one item, very long text, no/slow network, first launch
- Labels clear, no leftover debug text; version/IPA naming rules still followed

**Performance**
- Network/disk/JS calls in loops that should be batched
- Timers/observers removed; `[weak self]` in long-lived closures
- Unbounded lists, big images in memory, polling too often, heavy main-thread work
- IPA/APK size jump from new assets or packages

## Part B: docs match the code
Run when docs, features, settings, versions or links changed (or when asked to audit docs).

Check user-facing text only: README.md, RELEASE_NOTES.md, Help/About screens, Localizable.strings, settings labels, addon manifest descriptions, site copy.

1. List each factual claim and verify it in code:
   - Feature ("Tap Paste to insert the clipboard") -> code does it, label matches
   - Default ("15 fps") -> default in code
   - Version/name -> Info.plist / build.gradle / workflow naming
   - Link -> right repo, direct .ipa/.apk where expected
   - Requirement ("iOS 17+") -> Package.swift platforms / minSdk
   - File/script mentioned -> exists and works
   - Timing ("checks every 6 hours") -> cron / timers
   Mark TRUE, FALSE, or NEEDS PHONE CHECK.
2. For each FALSE one, search all docs for the same mistake (old versions, removed features, old repo name my-ios-app, release-page links, old limits).
3. Reverse check: real features/settings the docs don't mention.
Keep the user's labels like "Unofficial" in READMEs.

## Fix
Fix findings before declaring done, in the same batched build, and re-run the checks you have. Anything bigger than the task (a redesign, risky change, doc rewrite) -> tell the user and get an OK first.

## Report (always, even with zero findings)
```
Pre-release check: N files, M doc claims
Fixed:
- <file>: <issue> -> <fix>
Docs: X true, Y fixed, Z to check on your phone
- <claim to check>
```

Don't skip it because "the build is green", "it's tiny" or "the user is waiting". That's when bugs slip through.