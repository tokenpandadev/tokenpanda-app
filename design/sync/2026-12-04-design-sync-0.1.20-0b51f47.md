# Design sync: tokenpanda 0.1.20, 2026-12-04, at 0b51f47

Built screens at commit 0b51f47 next to the approved drawings. Version: 0.1.20. Reviewer: an independent checker that did not write the UI code.

Built: a git clone at 0b51f47 in a tart VM (macOS 26.6.2, 25G83, Command Line Tools 26.6, Swift 6.3.3), `swift build` (debug) into a folder outside the clone, then `tokenpanda --snapshot <folder>` with the VM set to Dark and `tokenpanda --snapshot <folder> --snapshot-light` for light. Sample data from Sources/UI/Fixtures.swift. Each run wrote 27 PNGs.

Since the last sync (design/sync/2026-12-03-design-sync-0.1.20-3f1d43d.md) the code changed in three commits, 941a6f9, 7eaae92 and 0b51f47 (4ea5a01 between them): `git diff 3f1d43d 0b51f47 -- Sources` touches Sources/UI/LineView.swift (once the keyboard moved last, a live feed does not give the resting pointer its row or tooltip back; a keyboard move clears the pointer's row; Space or Return after a click brings the focus ring back; a tooltip the keyboard opened stays when the pointer leaves) and Sources/UI/KeyAlert.swift (Esc closes the hidden icon notice when it has one button, macOS 14 and 15). Neither changes what a render draws without a pointer or keyboard. The release gate counts both files as UI code, so the sync is made again at this commit.

The six reduced images of this commit are pixel for pixel the six of the 3f1d43d sync (0 pixels differ by more than 24 in a channel in each of the six, Claude, Mac and Settings, dark and light; their sources are claude-overpace.png, mac.png and settings.png). The item renders closed.png and item-warning.png are byte for byte 2026-12-03/built-item.png and 2026-12-03/built-item-warning.png.

Against the committed references in Tests/tokenpandaTests/Snapshots (pixels that differ by more than 24 in a channel, full size 760 px wide): Claude light 119 of 1,006,240, Claude dark 7,955 of 1,006,240, Mac light 439, Mac dark 270, Settings light 135 of 787,360, Settings dark 259. The same six counts as the last sync; the references were recorded on macOS 27, this VM runs 26.6.

Drawings: the same approved drawings as the last five syncs (design/sync/2026-11-13): the renders shown when the maintainer approved the 0.1.19 colours on 2026-11-11 and the approved Claude tab drawing with the open sessions changes of 2026-11-11. No drawing was approved after them.

All images are reduced copies, 380 px wide, JPEG, made with sips from the full renders. Similarity is the release gate's own measure (checks/design.py image_similarity, edge correlation on a 96 cell grid), run on these files after sips turned them into PNG, as the gate does; the gate's limit is 0.42. Control: the Claude tab drawing against the built Mac tab scores 0.226.

| screen | Approved drawing | Built | similarity | differences |
|---|---|---|---|---|
| Claude tab, dark | ![drawing](2026-11-13/drawing-claude-dark.jpg) | ![built](2026-12-04/built-claude-dark-0b51f47.jpg) | 0.988 | notes 1, 2 and 4 |
| Claude tab, light | ![drawing](2026-11-13/drawing-claude-light.jpg) | ![built](2026-12-04/built-claude-light-0b51f47.jpg) | 0.986 | notes 1, 2 and 3 |
| Mac tab, dark | ![drawing](2026-11-13/drawing-mac-dark.jpg) | ![built](2026-12-04/built-mac-dark-0b51f47.jpg) | 0.998 | note 1 |
| Mac tab, light | ![drawing](2026-11-13/drawing-mac-light.jpg) | ![built](2026-12-04/built-mac-light-0b51f47.jpg) | 0.994 | notes 1 and 3 |

Result: 4 pairs compared, 4 passed (0.986 to 0.998, limit 0.42), 0 failed. Tone similarity 0.990 to 0.998 (the gate's light against dark test needs 0.3 or more).

Compared with the last sync (0.988, 0.986, 0.998, 0.994): the same four. New built against the built images of the last sync: 1.000 for all six (Claude, Mac and Settings, dark and light).

## Notes on the pairs

1. Colour profiles: the approval renders are in the Generic RGB profile, the snapshot PNGs in sRGB, so the same token reads as another hex in the two files. Sources/Text/Tokens.swift did not change since the last sync.
2. The chips: the drawing reads "[list price equivalent  USD 1,140]" and "[44% by subagents]"; the build reads "[list price equivalent  7 days  USD 1,140]" and "[44% by subagents  7 days]", the wording approved on 2026-11-24 ("B"). No drawing shows it.
3. Light pairs: the approval render is the 0.1.19 proposal, whose track option 2 took back; the build draws the 0.1.18 light track. The approved change, not a defect.
4. The 1 px dim line under the header rule in the approval renders is not drawn by the build, as in the last five syncs.

## The approved Claude tab drawing (open sessions, 2026-11-11)

Not pixel compared, as before: 760 x 1516 against the build's 760 x 1324, so the gate's shape test does not hold. By eye the differences of the last sync stand unchanged.

![approved drawing, Claude tab](2026-11-13/drawing-claude-open-sessions.jpg)

## Screens without an approved drawing

The Settings tab, the menu bar item and the hidden icon window have no approved drawing, so there is no pair. Built at this commit: 2026-12-04/built-settings-dark-0b51f47.jpg and 2026-12-04/built-settings-light-0b51f47.jpg; the item renders are byte for byte those of the last sync. The hidden icon window was seen in the VM with the notarised build of 0b51f47 at 640 x 480 on macOS 26: the same title, text and two buttons, Open Menu Bar Settings drawn as the default button. On macOS 14 it has OK alone (the app run's report).

## The release build in a real window

The notarised 0.1.20 build of 0b51f47, installed with Homebrew in the same VM, was looked at in a real window in light and dark at 1024 x 768 points, in dark at 1280 x 960 and 800 x 600 points, over a plain white and a plain black desktop picture, and at 640 x 480 for the hidden icon window: the same layout, rows and chips as the built images, nothing cut (the app run's report, kept with the product's private records). The changes of this commit were seen there: the pointer's row and tooltip give way to the keyboard and stay away through live feeds until the pointer moves; a tooltip the keyboard opened stays when the pointer leaves.

## Not checked here

A new drawing for the chips (none exists). The white stage renders (`--snapshot-stage white`) were not made. The snapshot tests and the clip probe ran in the same VM inside the regression pass (docs/proof/regression-2026-12-04-0b51f47.txt), all passing: the pixel compare skips there, since the references were recorded on macOS 27.
