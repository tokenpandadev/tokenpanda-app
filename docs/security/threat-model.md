# tokenpanda threat model

Version 1, 19.12.2026, written on branch quality-0121 at 76a49f8 (0.1.21, unreleased). NIST SSDF PW.1.

## How this was made

- Method: the assets, who could attack them, the trust boundaries, then each threat with its control or its gap.
- Read: Sources, hook/statusline.sh, scripts/build-app.sh, scripts/notarise.sh, scripts/release-upload.sh, Casks/tokenpanda.rb, Resources/PrivacyInfo.xcprivacy, docs/spec.html, docs/privacy.html, docs/writes-tested.md, README.md, SECURITY.md, docs/proof.
- The last audit: the release audit of 05.12.2026 at 404d020 (0.1.20), published on tokenpanda.dev/audit (docs/audit.html). Its findings are named by id below.
- Line numbers are those at 76a49f8.

## 1. Assets

| ID | Asset | Where | Access |
|---|---|---|---|
| A1 | Claude Code transcripts: line type, time, ids, model, working folder name, token counts | `~/.claude/projects` and each other settings folder (Sources/Transcripts/Locator.swift) | read only; the text of prompts, answers and tool output is not kept (README, Privacy rule 2) |
| A2 | The status line feed: plan windows, open sessions, context use | the JSON Claude Code hands the status line script, copied to `sessions/<id>.json` in the data folder (hook/statusline.sh:8-14) | written by the script, read by the app |
| A3 | Claude Code's own session files (session id, folder, name) | `~/.claude/sessions/<process id>.json` (README, Privacy) | read only, 64 KB cap (Sources/Feed/Launch.swift:106) |
| A4 | The user's `settings.json`, its `statusLine` key | `~/.claude` and each other settings folder | written only on Install and Remove (docs/writes-tested.md, `33cbf38d5cbb` to `8bcaf8076c5b`) |
| A5 | The app's data folder: limits.json, weeks.json, restore.json, hook.sh, remove.sh, statusline-before.json, sessions/, reopen/ | `~/Library/Application Support/dev.tokenpanda.app` (Casks/tokenpanda.rb trash list) | read and written by the app |
| A6 | restore.json: open sessions with id, folder, settings folder, transcript path, name, start options | data folder, mode 0600 (Sources/Feed/Restore.swift:128) | only with Reopen on (README, Privacy) |
| A7 | Start scripts for Reopen | `reopen/tokenpanda-reopen-<uuid>/<id>.command`, folders 0700, scripts 0600 then 0700 (Sources/Feed/Launch.swift:462-473) | written on a Reopen click, run by Terminal, iTerm or Ghostty |
| A8 | Preferences | defaults domain dev.tokenpanda.app (docs/writes-tested.md) | app only |
| A9 | Process list and process start options | libproc and sysctl KERN_PROCARGS2 (Sources/Feed/Launch.swift:184-213; docs/spec.html:74) | read only |
| A10 | The app bundle users run | GitHub release zip, its `.sha256`, the Homebrew tap cask | built and signed on the maintainer's Mac (.github/workflows/release.yml:3-8) |
| A11 | The privacy promise: no network, no telemetry | README Privacy, docs/privacy.html, docs/spec.html:60 | |

The full write list, with the test for each write, is docs/writes-tested.md (from scripts/write-places.txt).

## 2. Who could attack

- T1 Malware already running as the user. It can do what the user can. Named where tokenpanda gives it a place to persist or a script to swap.
- T2 A crafted transcript or feed file: text that reaches a transcript from web pages or tool output, or a file planted in the sessions folder.
- T3 A tampered update: a swapped zip on the releases page or a changed cask in the tap.
- T4 A supply chain dependency: a Swift package, a build tool, a GitHub Action.
- T5 Someone with the Mac in hand. FileVault is the control; tokenpanda adds none.

## 3. Trust boundaries

- B1 The app process and its data folder.
- B2 Claude Code's folders (`~/.claude` and the other settings folders): another program's data, partly filled from the web.
- B3 The status line script: run by Claude Code on every status line, writes into B1.
- B4 Child processes: the terminal app that runs a Reopen script, and the `claude --resume` it starts.
- B5 The release path: the maintainer's Mac, GitHub Releases, the Homebrew tap.

There is no network boundary. The app has no network code (docs/privacy.html; docs/spec.html:60). The only network related call reads the state of the Mac's interfaces with getifaddrs and opens no connection (Sources/App/ControllerRestore.swift:55-68).

## 4. Threats and controls

| ID | Attacker | Threat | Control today | Status |
|---|---|---|---|---|
| S1 | T2 | A huge or broken feed file or settings.json stalls or crashes the app | JSON files read only when a regular file of at most 1 MB (Sources/Feed/SafeFile.swift:10, 15, 22-24); settings.json over 1 MB refused (Sources/Feed/Hook.swift:154); Claude Code session files capped at 64 KB (Sources/Feed/Launch.swift:106) | met |
| S2 | T2 | A huge transcript line fills memory | Lines over 10 MB skipped, also across reads (Sources/Transcripts/Store.swift:77, 81, 194) | met |
| S3 | T2 | Out of range numbers in a transcript give wrong totals | A count no message can have is skipped, not summed (Sources/Transcripts/Parser.swift:70); numbers out of range in the feed ignored (CHANGELOG.md:108) | met |
| S4 | T2 | A crafted session id in the feed names a path outside the sessions folder | The script keeps only hex digits and dashes from session_id (hook/statusline.sh:8) | met |
| S5 | T2 | A session id with a line break is accepted by the app's id check | The id must be exactly 36 bytes and match the UUID pattern, so nothing may follow it (Sources/Feed/Restore.swift:157-158, spec 25.65, finding F-116 fixed in 0.1.21) | met |
| S6 | T2 | Prompt text or tool output is kept by the app | Only type, time, ids, model, folder name and token counts are kept (README, Privacy rule 2); memory/ and tool-results/ never named (Sources/Transcripts/Locator.swift:24) | met |
| S7 | T2 | A link or a special file in a transcript folder makes the app read elsewhere | Only regular files are read, so a device, pipe or socket is skipped (Sources/Transcripts/Locator.swift:82); no recursive walk (Locator.swift:23-24). But the check uses stat(), which follows links: a .jsonl link under ~/.claude/projects, or a linked project or subagents folder, is read wherever it points (Locator.swift:51-71, 81-82). It is read only, never written, and only its usage lines are kept (S6) | partly: links are followed, open |
| S8 | T1 | hook.sh in the data folder runs on every status line of every Claude Code session; a process running as the user could replace it and persist | hook.sh is written 0755 (Sources/Feed/Hook.swift:243, 275); no hash check before it runs | open: no decision on file accepts this; same-user malware (T1) can also change settings.json directly |
| S9 | T1 | A planted start script runs on Reopen | Reopen folders 0700 under the data folder, one new folder per Reopen, scripts made 0600 then 0700 (Sources/Feed/Launch.swift:462-473); old folders deleted (docs/writes-tested.md `7f6c6123f085`, `6a2bd5a1a8de`) | met |
| S10 | T2 | A session name or start option becomes shell code in a Reopen script | Every value single quoted (Sources/Feed/Restore.swift:155-161); inline JSON values of --settings and --mcp-config never kept (Restore.swift:71) | met |
| S11 | T2 | A session started without permission checks runs that way again on Reopen | Kept on purpose and said in the notifications (README, What it shows) | accepted in the design (README) |
| S12 | (any) | Install or Remove damages settings.json or another key | Only the statusLine key; written only when the file is unchanged since read (Sources/Feed/Hook.swift:239, 312, 327); new file made with the old mode, 0600 by default (Hook.swift:712-719); each write proved in place (docs/writes-tested.md) | met; F-100, F-101, F-102, F-103, F-108, F-109 accepted edge cases of the zap and Remove; F-110 fixed in 0.1.21 (spec 25.78) |
| S13 | T5 | Usage figures and restore.json readable by someone with the Mac | restore.json 0600 (Restore.swift:128); no encryption by the app | accepted by design: FileVault is the user's |
| S14 | T3 | A swapped zip runs on users' Macs | Developer ID signing with the hardened runtime and a secure timestamp, no entitlements (scripts/build-app.sh:71-72); notarised and stapled, Gatekeeper must report "Notarized Developer ID" (scripts/notarise.sh:24-26, 55-59); upload refuses a zip that is not stapled, not accepted by Gatekeeper or whose SHA-256 does not match (scripts/release-upload.sh:19, 42-44); users check the zip with `shasum -a 256 -c` (README, Install); pentest of 404d020: signing developer-id, verdict PASS (docs/proof/pentest-2026-12-05-404d020.md) | met |
| S15 | T3 | A changed cask points at another zip | The cask pins sha256 (Casks/tokenpanda.rb:8); release-upload.sh compares the cask's sha256 with the zip (scripts/release-upload.sh:20, 30-33) | met; the tap cask itself lives in a second repo and is checked by the release gate (public-places-current) |
| S16 | T3 | An update channel inside the app is hijacked | The app has no update mechanism (docs/spec.html:506) | not applicable |
| S17 | T4 | A third party package carries malicious code | No third party Swift package: Package.swift names only the app's own targets and Apple frameworks; the SBOM lists AppKit, IOKit, ServiceManagement and UserNotifications (docs/proof/2026-12-07-dd686a9.cdx.json); scripts/sbom.sh records every package of Package.resolved, none today | met |
| S18 | T4 | A GitHub Action is swapped | Actions pinned by commit; the build job runs without write rights; the release is not built on GitHub (.github/workflows/release.yml:1-10) | met |
| S19 | (any) | The app sends data off the Mac | No network code (docs/privacy.html); privacy manifest: no tracking, no tracking domains, no collected data (Resources/PrivacyInfo.xcprivacy:8-10) | met |
| S20 | T1 | Another app injects code into tokenpanda | Hardened runtime with no entitlements (scripts/build-app.sh:69-72) | met |

## 5. Sandbox

The app is not sandboxed. The transcript reader needs `~/.claude`, the process list needs libproc, and the status line script lives in Application Support (docs/spec.html:74). The pentest lists app-sandbox off, not required for this product (docs/proof/pentest-2026-12-05-404d020.md). It runs with the user's rights, so the controls in section 4 carry the weight a sandbox would.

## 6. What stays open

- S7: a .jsonl file or a project or subagents folder under a transcript root that is a link is followed and read wherever it points (stat() in Sources/Transcripts/Locator.swift:82). Read only, never written; no change before 0.1.21.
- S8: hook.sh can be swapped by a process running as the user; no hash check and no written acceptance.
- Open findings of the last audit with no user impact: CR-2, F-80, F-82, F-113, F-114, F-120, F-121, F-130, CR3-2, CR3-3.
- Accepted findings of the last audit: F-78, F-83, F-85, F-100, F-101, F-102, F-103, F-108, F-109, F-122, F-124, F-125, F-129, NF-4, RC-1, CR5-2.
- The SBOM of the latest gate run (docs/proof/2026-12-07-dd686a9.cdx.json) names version 0.1.16 in its metadata for commit dd686a9. Not explained by any file read.
- No release audit of 0.1.21 yet. This model is to be read again at that audit.
