# Design sync: tokenpanda 0.1.21, 2026-12-21, at 383bc78

Built screens of the signed and notarised 0.1.21 build of commit 383bc78 next to the approved drawings. Version: 0.1.21. Reviewer: an independent checker that did not write the UI code.

Built: the release build itself in a real window, not a render. build/tokenpanda-0.1.21.zip (SHA-256 59e49a71..., built from 383bc78, signed and notarised) was installed with ditto in a tart VM (macOS 26.6.2, 25G83, 1024 x 768 points at 2x) and fed by stand-in sessions (weekly 90%, 5h 30%, two open sessions, transcripts for four models). The panel was shot through the VNC bridge, cropped to the inside of the panel's rounded box (no arrow, no desktop) and reduced to 380 px wide JPEG with sips. The debug `--snapshot` renders of the last syncs are not made here: the release binary has no snapshot mode and no source went into the VM.

Since the last sync (design/sync/2026-12-05-design-sync-0.1.20-404d020.md) the code changed in 47 files under Sources (`git diff --stat 404d020 383bc78 -- Sources`), 22 commits touching Sources/UI or Sources/Text, the last UI one 29edd02. The release gate counts them as UI code, so the sync is made again at this commit.

Drawings: the same approved drawings as the last eight syncs (design/sync/2026-11-13). No drawing was approved after them.

Similarity is the release gate's own measure (checks/design.py image_similarity, edge correlation on a 96 cell grid), run on these files after sips turned them into PNG, as the gate does; the gate's limit is 0.42. Controls: the Mac tab drawing against the built Claude tab scores 0.191 (light) and 0.177 (dark).

| screen | Approved drawing | Built | similarity | differences |
|---|---|---|---|---|
| Claude tab, dark | ![drawing](2026-11-13/drawing-claude-dark.jpg) | ![built](2026-12-21/built-claude-dark-383bc78.jpg) | 0.606 | notes 1 to 4 |
| Claude tab, light | ![drawing](2026-11-13/drawing-claude-light.jpg) | ![built](2026-12-21/built-claude-light-383bc78.jpg) | 0.617 | notes 1 to 4 |

Result: 2 pairs compared, 2 passed (0.606 and 0.617, limit 0.42), 0 failed. Tone similarity 0.617 and 0.630 (the gate's light against dark test needs 0.3 or more).

Compared with the last sync (Claude 0.988 dark, 0.986 light, Mac 0.998 and 0.994): lower, because the built side is now a real window with other data, not a render of the drawing's own sample data. The layout is the same: header, tabs, Weekly, 5h window, Open sessions, Tokens by model with its section tabs and chips, Week over week, the key line, in the same places.

## Notes on the pairs

1. Data: the drawing shows the sample of Sources/UI/Fixtures.swift (61% weekly, a 1M context, four weeks of history, billions of tokens); the build shows the VM's stand-in data (90% weekly over pace, a 200k context, one week, thousands of tokens), so bar lengths, figures and the number of week rows differ.
2. The chips: the build reads "[list price equivalent  7 days  USD 0.34  one model unpriced]" over two lines (the wrap of 0.1.19, its second line one cell in) and "[0% by subagents  7 days]"; the drawing reads "[list price equivalent  USD 1,140]" and "[44% by subagents]". The 7 days wording was approved on 2026-11-24.
3. The panel's material: the real window is the popover's translucent material over the desktop, so its ground carries a little of the wallpaper; the drawing has a flat ground.
4. Height: at 1024 x 768 with these rows the Claude tab reaches the panel's largest height (644 points with the arrow); the key line sits on the bottom edge until the panel is scrolled, then shows with its margin (docs/visual-review/2026-12-21/claude-scrolled-to-end-light.jpg).

## The Mac tab

Not pixel compared this time. The drawing has a GPU block and a Battery block; the VM has neither (the app leaves them out when the Mac has none), so the built tab is 380 x 516 against the drawing's 380 x 662, and the gate's shape test does not hold. By eye: CPU, Memory with its grid, Free, Swap, Pressure and Processes by CPU in the drawing's order and places. Built: 2026-12-21/built-mac-light-383bc78.jpg and 2026-12-21/built-mac-dark-383bc78.jpg.

## Screens without an approved drawing

The Settings tab, the menu bar item and the hidden icon window have no approved drawing, so there is no pair. Built at this commit: 2026-12-21/built-settings-light-383bc78.jpg and 2026-12-21/built-settings-dark-383bc78.jpg. The menu bar item and the hidden icon window were seen in the same VM (the full look, docs/visual-review/2026-12-21-full-0.1.21-383bc78.md).

## Not checked here

Renders from source at 383bc78 (no snapshot mode in the release binary). The approved open sessions drawing (2026-11-13/drawing-claude-open-sessions.jpg, 760 x 1516) against the build, by pixels. A Mac with a GPU and a battery, so the Mac tab pair.
