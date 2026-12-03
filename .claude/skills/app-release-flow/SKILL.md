---
name: "app-release-flow"
description: "Use when committing, pushing or releasing the user's xtool iPhone apps: branch first, merge to main only after checks, confirm the GitHub build and the release download, report the IPA name."
---

# Releasing the user's iPhone apps

Every push to `main` builds an IPA on GitHub Actions and replaces the public `latest` release that testers download. So `main` must only get finished, checked work.

## Before coding (from superpowers: brainstorming + writing-plans)
- For anything bigger than a one-line fix: state the goal, list the files to change and the steps in a short numbered plan, and get the user's OK. Batch all agreed fixes into one branch build.
- For a bug: find the root cause first (see "When a build or fix fails"), then plan the fix.

## Flow
1. **Work on a branch** (e.g. `v2-work`). Commit there as you go and push it, so nothing is lost and the stop hook is satisfied, without touching the release. If the local remote-tracking ref is missing, add a fetch refspec for the branch.
2. **Before merging:** JS syntax check, mock tests, fresh-eyes review, README/RELEASE_NOTES/Help text updated to match.
3. **Merge:** `git checkout main && git merge --ff-only <branch> && git push`. Retry a push that fails with a 5xx.
4. **Watch the build** with the REST API (GraphQL is blocked in this environment): poll `repos/<owner>/<repo>/actions/runs?per_page=1` until the head SHA's run is `completed`, then check `conclusion`. On failure, read the job's steps and the `::error::` annotations, then follow "When a build or fix fails" below.
5. **Check the release:** `repos/<owner>/<repo>/releases?per_page=1` must show `draft=false` with the IPA attached. Sessions can't edit releases directly; if one is stuck as a draft, re-run the workflow (`POST .../actions/runs/<id>/rerun`). The workflow ends with `gh release edit latest --draft=false` as a guard.
6. **Report** in plain words: what changed, the direct .ipa download link in a code block, the IPA file name, and what still needs checking on the phone.

## When a build or fix fails (from superpowers: systematic-debugging)
1. Read the full error, not just the last line. Note the exact file, line and message.
2. Find what changed: compare against the last green commit (`git diff <last-green-sha>`).
3. Form ONE hypothesis, make the smallest change that tests it, push, check. No piles of guesses in one build.
4. If a phone-side glitch: get a screen recording and use screen-recording-debugging before guessing.
5. After 3 failed fixes for the same problem, stop and tell the user: what was tried, what was learned, and a rethink of the approach.

## Done means verified (from superpowers: verification-before-completion)
Never say "fixed", "done" or "working" until you have seen, in this session: the main run `conclusion=success` for the pushed SHA, the release `draft=false` with the IPA attached, and the direct .ipa link answering. Quote the evidence briefly. Anything only checkable on the phone gets listed as "still to check", not claimed.

## Versions
- The version lives in `CFBundleShortVersionString` / `CFBundleVersion` in the Info.plist named by `infoPath`; the workflow reads it for the Help label ("Version 2.0"), the release title ("Soulection Radio 2.0") and the IPA name (`SoulectionRadio-2.0.ipa`). Release notes come from `RELEASE_NOTES.md`.
- Change the version only when the user says so. Builds of the same version share a file name; don't remind the user to delete old IPAs.

## Commits
- End messages with the session's attribution lines. Never commit tokens or secrets.