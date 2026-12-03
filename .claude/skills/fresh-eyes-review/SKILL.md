---
name: "fresh-eyes-review"
description: "Use as the final check before committing, pushing, merging or saying work is done on the user's apps, addons or sites: re-read every changed file for security, logic, edge-case and performance bugs, fix them, then report."
---

# Fresh-eyes review

Adapted from 2389-research/fresh-eyes-review (copied earlier into soulection-app, gif-maker-app, spelunkr-app). Rule: no push to main without a fresh-eyes pass first. Tests passing and a green build don't mean it's correct.

Fits into app-release-flow / android-release-flow: run it right before the merge to main, after any test checks (ios-app-testing, node --check).

## 1. Announce
Say one line: "Fresh-eyes review of N files." Then re-read every changed file top to bottom (`git diff main...HEAD` plus the full changed functions), as if someone else wrote it.

## 2. Security
| Check | Look for |
|---|---|
| Injected JS / web views | Page content inserted with innerHTML or eval; untrusted strings built into JS passed to evaluateJavaScript (use callAsyncJavaScript with arguments) |
| URLs and navigation | Links from a page opening anything without a host/scheme check; file:// or custom schemes |
| Files and paths | Downloaded file names used as paths without stripping `../`; overwriting existing files |
| Shell / workflows | Untrusted input (PR titles, branch names, issue text) inside `run:` steps; over-broad `permissions:` |
| Secrets | Tokens, keys or passwords in code, logs, README or committed files |
| Addons / servers | User input in queries or upstream URLs without encoding |

## 3. Logic
| Check | Look for |
|---|---|
| Off-by-one | Indexes, loop bounds, paging, trimming/time ranges |
| Concurrency | Main-thread UI updates, Swift 6 actor/Sendable issues, tasks not cancelled, two timers racing |
| Nil / missing | Force unwraps, `!`, optional chains in JS that can throw, empty feeds/JSON |
| State | Settings or saved data changed by accident, values not reset when leaving a screen |
| Swallowed errors | Empty catch, `try?` hiding real failures the user should see |
| Lifecycle | App backgrounded / foregrounded, screen locked, phone rotated, keyboard up |

## 4. Behavior and edge cases
- Does it do exactly what the user asked, nothing extra?
- Empty input, one item, very long text, no network, first launch, slow network.
- Messages and labels: clear, short, no leftover debug text.
- Defaults sensible; version/IPA naming rules still followed.
- README / RELEASE_NOTES / Help text still match (run documentation-audit if docs changed or features moved).

## 5. Performance
- Work in loops that should be batched (network, disk, JS calls).
- Timers/observers/listeners removed; no retain cycles (`[weak self]` in long-lived closures).
- Unbounded lists, big images held in memory, polling too often, heavy work on the main thread.
- IPA/APK size jump from new assets or packages.

## 6. Fix
Fix what you find before declaring done: make the change, re-run the checks you have (JS syntax, mock tests, clang/node checks), keep it in the same batched build.
If a finding is bigger than the task (a redesign, a risky change), don't fix it silently: tell the user and get an OK.

## 7. Report
Always, even with zero findings:
```
Fresh-eyes complete. N issues found and fixed:
- <file>: <issue> -> <fix>
```

## Don't accept these excuses
"Build is green", "it's a tiny change", "I'm sure it's right", "the user is waiting". Those are exactly when bugs slip through. Keep it to 2–5 minutes and only the changed code.