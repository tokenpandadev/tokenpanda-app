# Design sync: tokenpanda 0.1.21, 2026-12-22, at 5036cdc

Base: 5036cdc

Built screens of the signed and notarised 0.1.21 build of commit 5036cdc next to the approved drawings. Version: 0.1.21. Reviewer: an independent checker that did not write the UI code.

Built: the release build itself in a real window, not a render. build/tokenpanda-0.1.21.zip (SHA-256 50c358b7..., built from 5036cdc, signed and notarised) was installed with ditto in a tart VM (macOS 26.6.2, 25G83, 1024 x 768 points at 2x) and fed by stand-in sessions (weekly 90%, 5h 30%, two open sessions, transcripts for four models). The panel was shot through the VNC bridge, cropped to the inside of the panel's rounded box (no arrow, no desktop) and reduced to 380 px wide JPEG with sips. As at 383bc78, no `--snapshot` render: the release binary has no snapshot mode and no source went into the VM.

Since the last sync (design/sync/2026-12-21-design-sync-0.1.21-383bc78.md) 13 files under Sources changed (`git diff --stat 383bc78 5036cdc -- Sources`: 655 insertions, 116 deletions). Six commits touch Sources/UI or Sources/Text: 8237c1a (context figures keep their decimal), 4a72377 (VoiceOver follows the first arrow after a reopen), f9ff600, c60f787 (notification prompt), 20443e1 and 056e748. The release gate counts them as UI code, so the sync is made again at this commit.

Drawings: the same approved drawings as the last nine syncs (design/sync/2026-11-13). No drawing was approved after them.

Similarity is the release gate's own measure (checks/design.py image_similarity, edge correlation on a 96 cell grid), run on these files after sips turned them into PNG, as the gate does. The gate's limit is 0.42. Controls: the Mac tab drawing against the built Claude tab scores 0.177 (light) and 0.177 (dark).

| screen | Approved drawing | Built | similarity | differences |
|---|---|---|---|---|
| Claude tab, dark | ![drawing](2026-11-13/drawing-claude-dark.jpg) | ![built](2026-12-22/built-claude-dark-5036cdc.jpg) | 0.608 | notes 1 to 4 |
| Claude tab, light | ![drawing](2026-11-13/drawing-claude-light.jpg) | ![built](2026-12-22/built-claude-light-5036cdc.jpg) | 0.607 | notes 1 to 4 |

Result: 2 pairs compared, 2 passed (0.608 and 0.607, limit 0.42), 0 failed. Tone similarity 0.655 and 0.637 (the gate's light against dark test needs 0.3 or more).

Compared with the sync at 383bc78 (0.606 dark, 0.617 light): about the same. That run had the same kind of built side (a real window with the VM's stand-in data), with three models in the token rows; this one has four (a Sonnet 4.5 transcript was added for the unpriced chip). The layout is the same: header, tabs, Weekly, 5h window, Open sessions, Tokens by model with its section tabs and chips, Week over week, the key line, in the same places.

## Notes on the pairs

1. Data: the drawing shows the sample of Sources/UI/Fixtures.swift (61% weekly, a 1M context, four weeks of history, billions of tokens). The build shows the VM's stand-in data (90% weekly over pace, a 200k context, one week, thousands of tokens). So bar lengths, figures and the number of week rows differ.
2. The chips: the build reads "[list price equivalent  7 days  USD 0.34  one model unpriced]" over two lines and "[0% by subagents  7 days]". The drawing reads "[list price equivalent  USD 1,140]" and "[44% by subagents]". The 7 days wording was approved on 2026-11-24.
3. The panel's material: the real window uses the popover's translucent material over the desktop, so its ground carries a little of the wallpaper. The drawing has a flat ground.
4. Context figures: the session rows now keep one decimal on a round thousand (8237c1a). In the light shot they read "180.5k of 200k" and "130.5k of 200k", and the percent column stays in place. The drawing's sample has no round thousand, so the pair does not show the change.

## The Mac tab

Not pixel compared, as at 383bc78. The drawing has a GPU block and a Battery block. The VM has neither, and the app leaves them out when the Mac has none, so the built tab is 380 x 517 against the drawing's 380 x 662 and the gate's shape test does not hold. Checked by eye: CPU, Memory with its grid, Free, Swap, Pressure and Processes by CPU, in the drawing's order and places. Built: 2026-12-22/built-mac-light-5036cdc.jpg and 2026-12-22/built-mac-dark-5036cdc.jpg.

## Screens without an approved drawing

The Settings tab, the menu bar item and the hidden icon window have no approved drawing, so there is no pair. Built at this commit: 2026-12-22/built-settings-light-5036cdc.jpg and 2026-12-22/built-settings-dark-5036cdc.jpg. The menu bar item and the hidden icon window were seen in the same VM (the full look, docs/visual-review/2026-12-22-full-0.1.21-5036cdc.md).

## Not checked here

Renders from source at 5036cdc (the release binary has no snapshot mode). The approved open sessions drawing (2026-11-13/drawing-claude-open-sessions.jpg) against the build, by pixels. A Mac with a GPU and a battery, so the Mac tab pair.
