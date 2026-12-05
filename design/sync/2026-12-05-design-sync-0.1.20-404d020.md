# Design sync: tokenpanda 0.1.20, 2026-12-05, at 404d020

Built screens at commit 404d020 next to the approved drawings. Version: 0.1.20. Reviewer: an independent checker that did not write the UI code.

Built: a git clone at 404d020 in a tart VM (macOS 26.6.2, 25G83, Command Line Tools 26.6, Swift 6.3.3), `swift build` (debug) into a folder outside the clone, then `tokenpanda --snapshot <folder>` with the VM set to Dark and `tokenpanda --snapshot <folder> --snapshot-light` for light. Sample data from Sources/UI/Fixtures.swift. Each run wrote 27 PNGs.

Since the last sync (design/sync/2026-12-04-design-sync-0.1.20-e5c9b24.md) the code changed in one commit, 404d020: `git diff e5c9b24 404d020 -- Sources` touches Sources/App/Controller.swift (one line: the panel's key handler now calls LineView.handleKey with the key's repeat flag) and Sources/UI/LineView.swift (handleKey: a held Space, Return or Enter presses once, its repeats do nothing). It changes nothing a render draws. The release gate counts both files as UI code, so the sync is made again at this commit.

All 54 renders of this commit (27 dark, 27 light) are byte for byte the 54 renders of the e5c9b24 sync, and the six reduced images made from them are byte for byte the six JPEGs of that sync (2026-12-05/built-*-404d020.jpg against 2026-12-04/built-*-e5c9b24.jpg). Their sources are claude-overpace.png, mac.png and settings.png.

Against the committed references in Tests/tokenpandaTests/Snapshots (pixels that differ by more than 24 in a channel, full size 760 px wide): Claude light 119 of 1,006,240, Claude dark 7,955 of 1,006,240, Mac light 439, Mac dark 270, Settings light 135 of 787,360, Settings dark 259. The same six counts as the last three syncs (the renders are the same bytes); the references were recorded on macOS 27, this VM runs 26.6.

Drawings: the same approved drawings as the last seven syncs (design/sync/2026-11-13): the renders shown when the maintainer approved the 0.1.19 colours on 2026-11-11 and the approved Claude tab drawing with the open sessions changes of 2026-11-11. No drawing was approved after them.

All images are reduced copies, 380 px wide, JPEG, made with sips from the full renders. Similarity is the release gate's own measure (checks/design.py image_similarity, edge correlation on a 96 cell grid), run on these files after sips turned them into PNG, as the gate does; the gate's limit is 0.42. Control: the Claude tab drawing against the built Mac tab scores 0.226.

| screen | Approved drawing | Built | similarity | differences |
|---|---|---|---|---|
| Claude tab, dark | ![drawing](2026-11-13/drawing-claude-dark.jpg) | ![built](2026-12-05/built-claude-dark-404d020.jpg) | 0.988 | notes 1, 2 and 4 |
| Claude tab, light | ![drawing](2026-11-13/drawing-claude-light.jpg) | ![built](2026-12-05/built-claude-light-404d020.jpg) | 0.986 | notes 1, 2 and 3 |
| Mac tab, dark | ![drawing](2026-11-13/drawing-mac-dark.jpg) | ![built](2026-12-05/built-mac-dark-404d020.jpg) | 0.998 | note 1 |
| Mac tab, light | ![drawing](2026-11-13/drawing-mac-light.jpg) | ![built](2026-12-05/built-mac-light-404d020.jpg) | 0.994 | notes 1 and 3 |

Result: 4 pairs compared, 4 passed (0.986 to 0.998, limit 0.42), 0 failed. Tone similarity 0.990 to 0.998 (the gate's light against dark test needs 0.3 or more).

Compared with the last sync (0.988, 0.986, 0.998, 0.994): the same four. New built against the built images of the last sync (2026-12-04/built-*-e5c9b24.jpg): the same bytes for all six.

## Notes on the pairs

1. Colour profiles: the approval renders are in the Generic RGB profile, the snapshot PNGs in sRGB, so the same token reads as another hex in the two files. Sources/Text/Tokens.swift did not change since the last sync.
2. The chips: the drawing reads "[list price equivalent  USD 1,140]" and "[44% by subagents]"; the build reads "[list price equivalent  7 days  USD 1,140]" and "[44% by subagents  7 days]", the wording approved on 2026-11-24 ("B"). No drawing shows it.
3. Light pairs: the approval render is the 0.1.19 proposal, whose track option 2 took back; the build draws the 0.1.18 light track. The approved change, not a defect.
4. The 1 px dim line under the header rule in the approval renders is not drawn by the build, as in the last seven syncs.

## The approved Claude tab drawing (open sessions, 2026-11-11)

Not pixel compared, as before: 760 x 1516 against the build's 760 x 1324, so the gate's shape test does not hold. By eye the differences of the last sync stand unchanged.

![approved drawing, Claude tab](2026-11-13/drawing-claude-open-sessions.jpg)

## Screens without an approved drawing

The Settings tab, the menu bar item and the hidden icon window have no approved drawing, so there is no pair. Built at this commit: 2026-12-05/built-settings-dark-404d020.jpg and 2026-12-05/built-settings-light-404d020.jpg; the item renders are byte for byte those of the last sync. The hidden icon window was seen in the VM with the notarised build of 404d020 at 640 x 480 on macOS 26: the same title, text and two buttons, Open Menu Bar Settings drawn as the default button. On macOS 14 it has OK alone (the app run's report).

## The release build in a real window

The notarised 0.1.20 build of 404d020, installed with Homebrew in the same VM, was looked at in a real window in light and dark at 1024 x 768 points and at 640 x 480 for the hidden icon window: the same layout, rows and chips as the built images, nothing cut (the app run's report, kept with the product's private records). The change of this commit was seen there: after a click, a Space or Return held for 3 s brought the ring back and pressed nothing (its repeats did nothing), and a Space or Return held on a checkbox with the ring shown flipped it once.

## Not checked here

A new drawing for the chips (none exists). The white stage renders (`--snapshot-stage white`) were not made. The snapshot tests and the clip probe ran in the same VM inside the regression pass (docs/proof/regression-2026-12-05-404d020.txt), all passing: the pixel compare skips there, since the references were recorded on macOS 27.
