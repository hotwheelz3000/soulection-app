---
name: "prbuddy"
description: "Use when a GitHub Actions build or check is failing, a branch/PR isn't green, there are PR or review comments to handle, or dependabot update PRs are piling up in the user's repos: diagnose, fix, prevent repeats."
---

# prbuddy (builds, PRs and reviews)

Adapted from 2389-research/prbuddy, prbuddy-ci and prbuddy-reviews (copied earlier into soulection-app and spelunkr-app), merged into one and fitted to this user's setup. Philosophy: fix the problem AND stop that kind of problem coming back.

## Setup notes for this environment
- Use `env -u GH_TOKEN gh api ...` (REST). GraphQL commands like `gh pr view`/`gh pr checks` may be blocked; use the REST equivalents below.
- A repo must be attached to the session (add_repo) before its API calls work.
- iOS app repos build only on pushes to main (and workflow_dispatch). Android repos build every branch.
- The user mostly merges branches straight to main, not through PRs. The PRs in his repos are usually dependabot ones.

## 1. Check status
```bash
env -u GH_TOKEN gh api "repos/OWNER/REPO/actions/runs?per_page=5" -q '.workflow_runs[] | "\(.id) \(.head_branch) \(.head_sha[0:7]) \(.status) \(.conclusion)"'
env -u GH_TOKEN gh api "repos/OWNER/REPO/pulls?state=open" -q '.[] | "#\(.number) \(.user.login) \(.title)"'
```
Check at these moments, not constantly: after a push, before merging, before saying done.

## 2. A build failed
1. Get the failed log: `env -u GH_TOKEN gh run view RUN_ID -R OWNER/REPO --log-failed | tail -120` (or the jobs/steps API and `::error::` annotations).
2. Name: which step, the exact error, the root cause, the files involved.
3. Flaky or real?
   - Flaky signs: same code passed before; network/timeout/runner errors; Homebrew or download hiccups. Re-run once: `POST repos/OWNER/REPO/actions/runs/RUN_ID/rerun-failed-jobs`. Fails again -> treat as real.
   - Real signs: error points at changed code, Swift/Kotlin compile errors, missing file or rename leftovers.
4. Fix the root cause (systematic-debugging rules in app-release-flow: one hypothesis per push, stop after 3 misses).
5. Prevent: if the same kind of failure could recur (a rename leftover, a missing check), propose one small guard: a lint step, a `node --check`, a grep in the workflow, a template fix. Get the user's OK before adding it; fixes every app needs go into the template only with his OK.

## 3. Dependabot / update PRs
- List them per repo. Read what each bumps (e.g. actions/checkout v5 -> v7) and its release notes for breaking changes.
- Don't merge on your own. Ask the user. Merging into an app's main starts a build and a new IPA/APK number.
- If he wants them: do the template first, confirm its build is green, then the apps one at a time, verifying each ("Done means verified").
- If not: close them, and optionally adjust `.github/dependabot.yml` so they stop piling up (with his OK).

## 4. Review comments on a PR
Read them via `repos/OWNER/REPO/pulls/N/comments` and `.../reviews`. Sort each:
- Critical (bug, security, broken build): fix now, then reply what changed.
- Valid but minor: list for the user, batch into the next build.
- Wrong or a matter of taste: say so plainly with the reason; don't make a change just to please a reviewer (superpowers receiving-code-review).
Replying or resolving on GitHub posts publicly: ask first.

## 5. Report
```
REPO: build <green/red> (run <id>)
Fixed: <what> (cause: <why>)
Prevention: <guard added / proposed>
PRs: <n> open -> <merged/closed/waiting on you>
```