# Design sync: tokenpanda 0.1.20, 2026-12-03, at 99cdeff

Built screens at commit 99cdeff next to the approved drawings. Version: 0.1.20. Reviewer: an independent checker that did not write the UI code.

Built: a git clone at 99cdeff in a tart VM (macOS 26.6.2, 25G83, Command Line Tools 26.6, Swift 6.3.3), `swift build` (debug) into a folder outside the clone, then `tokenpanda --snapshot <folder> --snapshot-light` for light and `tokenpanda --snapshot <folder>` with the VM set to Dark in System Settings, Appearance, for dark. Sample data from Sources/UI/Fixtures.swift. Each run wrote 27 PNGs.

Since the last sync (design/sync/2026-12-02-design-sync-0.1.20-ab68c74.md, 1 day ago) the code changed in one commit, 99cdeff: `git diff ab68c74 99cdeff -- Sources` touches Sources/App/Controller.swift (one line: the hidden icon window is shown through KeyAlert) and adds Sources/UI/KeyAlert.swift (the hidden icon window takes the keyboard without a click). Neither draws the panel or the menu bar item; the hidden icon window is an AppKit alert with the same texts and buttons as before. The release gate counts both files as UI code, so the sync is made again at this commit.

Against the committed references in Tests/tokenpandaTests/Snapshots (pixels that differ by more than 24 in a channel, full size 760 px wide): Claude light 119 of 1,006,240, Claude dark 7,955 of 1,006,240, Mac light 439, Mac dark 270, Settings light 135 of 787,360, Settings dark 259. The same six counts as the last sync; the references were recorded on macOS 27, this VM runs 26.6.

Drawings: the same approved drawings as the last three syncs (design/sync/2026-11-13): the renders shown when the maintainer approved the 0.1.19 colours on 2026-11-11 and the approved Claude tab drawing with the open sessions changes of 2026-11-11. No drawing was approved after them.

All images are reduced copies, 380 px wide, JPEG, made with sips from the full renders. Similarity is the release gate's own measure (checks/design.py image_similarity, edge correlation on a 96 cell grid), run on these files after sips turned them into PNG, as the gate does; the gate's limit is 0.42. Control: the Claude tab drawing against the built Mac tab scores 0.226.

| screen | Approved drawing | Built | similarity | differences |
|---|---|---|---|---|
| Claude tab, dark | ![drawing](2026-11-13/drawing-claude-dark.jpg) | ![built](2026-12-03/built-claude-dark.jpg) | 0.988 | notes 1, 2 and 4 |
| Claude tab, light | ![drawing](2026-11-13/drawing-claude-light.jpg) | ![built](2026-12-03/built-claude-light.jpg) | 0.986 | notes 1, 2 and 3 |
| Mac tab, dark | ![drawing](2026-11-13/drawing-mac-dark.jpg) | ![built](2026-12-03/built-mac-dark.jpg) | 0.998 | note 1 |
| Mac tab, light | ![drawing](2026-11-13/drawing-mac-light.jpg) | ![built](2026-12-03/built-mac-light.jpg) | 0.994 | notes 1 and 3 |

Result: 4 pairs compared, 4 passed (0.986 to 0.998, limit 0.42), 0 failed. Tone similarity 0.990 to 0.998 (the gate's light against dark test needs 0.3 or more).

Compared with the last sync (0.989, 0.986, 0.998, 0.994): Claude dark 0.988 against 0.989, the other three the same. New built against the built images of the last sync: Claude dark 0.999, Claude light 0.999, Mac dark 0.999, Mac light 0.999, Settings dark 0.999, Settings light 0.999.

## Notes on the pairs

1. Colour profiles: the approval renders are in the Generic RGB profile, the snapshot PNGs in sRGB, so the same token reads as another hex in the two files. Sources/Text/Tokens.swift did not change since the last sync.
2. The chips: the drawing reads "[list price equivalent  USD 1,140]" and "[44% by subagents]"; the build reads "[list price equivalent  7 days  USD 1,140]" and "[44% by subagents  7 days]", the wording approved on 2026-11-24 ("B"). No drawing shows it.
3. Light pairs: the approval render is the 0.1.19 proposal, whose track option 2 took back; the build draws the 0.1.18 light track. The approved change, not a defect.
4. The 1 px dim line under the header rule in the approval renders is not drawn by the build, as in the last three syncs.

## The approved Claude tab drawing (open sessions, 2026-11-11)

Not pixel compared, as before: 760 x 1516 against the build's 760 x 1324, so the gate's shape test does not hold. By eye the differences of the last sync stand unchanged.

![approved drawing, Claude tab](2026-11-13/drawing-claude-open-sessions.jpg)

## Screens without an approved drawing

The Settings tab, the menu bar item and the hidden icon window have no approved drawing, so there is no pair. Built at this commit: 2026-12-03/built-settings-dark.jpg, 2026-12-03/built-settings-light.jpg, 2026-12-03/built-item.png (the closed item, 162 x 48) and 2026-12-03/built-item-warning.png (186 x 48); both item PNGs are byte for byte the ones of the last sync. The hidden icon window was seen in the VM at this commit (an ad hoc build of the working tree that became 99cdeff): the same title, text and two buttons, Open Menu Bar Settings drawn as the default button.

## The release build in a real window

The notarised 0.1.20 build of 99cdeff, installed with Homebrew in the same VM, was looked at in a real window in light and dark at 1024 x 768 points, in dark at 1280 x 960 and 800 x 600 points, and at 640 x 480 and 512 x 384 for the hidden icon window: the same layout, rows and chips as the built images, nothing cut (the app run's report, kept with the product's private records). At 800 x 600 the panel is capped and scrolls; Down reaches the last line.

## Not checked here

A new drawing for the chips (none exists). The white stage renders (`--snapshot-stage white`) were not made. The clip probe and the snapshot tests ran in this VM inside the regression pass (docs/proof/regression-2026-12-03-99cdeff.txt): the snapshot tests fail there against references recorded on macOS 27.
