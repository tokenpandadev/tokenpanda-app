# Design sync: tokenpanda 0.1.20, 2026-12-02, at ab68c74

Built screens at commit ab68c74 next to the approved drawings. Version: 0.1.20. Reviewer: an independent checker that did not write the UI code.

Built: a git clone at ab68c74 in a tart VM (macOS 26.6.2, 25G83, Command Line Tools 26.6, Swift 6.3.3), `swift build` (debug) into a folder outside the clone, then `tokenpanda --snapshot <folder> --snapshot-light` for light and `tokenpanda --snapshot <folder>` with the VM set to Dark in System Settings, Appearance, for dark. Sample data from Sources/UI/Fixtures.swift. Each run wrote 27 PNGs. Unlike the last sync, the dark images are rendered at this commit, not taken from the test references: the plain run followed the VM's Dark appearance (it differs from the light run).

Against the committed references in Tests/tokenpandaTests/Snapshots (pixels that differ by more than 24 in a channel, full size 760 px wide): Claude light 119 of 1,006,240, Claude dark 7,955 of 1,006,240, Mac light 439, Mac dark 270, Settings light 135 of 787,360, Settings dark 259. The differences are spread from the top rule to the key help line (rows 32 to 1,296), not in one place; the references were recorded on another macOS (27) than this VM's 26.6, so text edges come out a little different. Side by side at 380 px, the built Claude dark image and the one of the last sync show the same rows, figures and chips.

Drawings: the same approved drawings as the last two syncs (design/sync/2026-11-13): the renders shown when the maintainer approved the 0.1.19 colours on 2026-11-11 and the approved Claude tab drawing with the open sessions changes of 2026-11-11. No drawing was approved after them.

Since the last sync (da9fc46, 2026-11-26, 6 days ago) no UI file changed: `git diff da9fc46 ab68c74 -- Sources` touches Sources/App/Controller.swift, Sources/App/ControllerRestore.swift and four files in Sources/Feed; nothing in Sources/UI or Sources/Text. The release gate counts Sources/App/Controller.swift as UI code (it imports AppKit); its last changes, f532969 and fcece69 (2026-12-01, 1 day ago), are about settings.json being read again at each panel open and the restart notice's wait, not a drawn screen. The last commit that changed Sources/UI or Sources/Text is still 63417e5 (the "7 days" chips).

All images are reduced copies, 380 px wide, JPEG, made with sips from the full renders. Similarity is the release gate's own measure (checks/design.py image_similarity, edge correlation on a 96 cell grid), run on these files after sips turned them into PNG, as the gate does; the gate's limit is 0.42. Control: the Claude tab drawing against the built Mac tab scores 0.225.

| screen | Approved drawing | Built | similarity | differences |
|---|---|---|---|---|
| Claude tab, dark | ![drawing](2026-11-13/drawing-claude-dark.jpg) | ![built](2026-12-02/built-claude-dark.jpg) | 0.989 | notes 1, 2 and 4 |
| Claude tab, light | ![drawing](2026-11-13/drawing-claude-light.jpg) | ![built](2026-12-02/built-claude-light.jpg) | 0.986 | notes 1, 2 and 3 |
| Mac tab, dark | ![drawing](2026-11-13/drawing-mac-dark.jpg) | ![built](2026-12-02/built-mac-dark.jpg) | 0.998 | note 1 |
| Mac tab, light | ![drawing](2026-11-13/drawing-mac-light.jpg) | ![built](2026-12-02/built-mac-light.jpg) | 0.994 | notes 1 and 3 |

Result: 4 pairs compared, 4 passed (0.986 to 0.998, limit 0.42), 0 failed. Tone similarity 0.990 to 0.998 (the gate's light against dark test needs 0.3 or more).

Compared with the last sync (design/sync/2026-11-26-design-sync-0.1.20-da9fc46.md: 0.989, 0.986, 0.998, 0.994): the same four figures. New built against the built images of the last sync: Claude dark 0.999, Claude light 1.000, Mac dark 0.998, Mac light 1.000, Settings dark 0.999, Settings light 0.999.

## Notes on the pairs

1. Colour profiles: the approval renders are in the Generic RGB profile, the snapshot PNGs in sRGB, so the same token reads as another hex in the two files. Colours were not checked against the code again; Sources/Text/Tokens.swift did not change since the last sync.
2. The chips: the drawing reads "[list price equivalent  USD 1,140]" and "[44% by subagents]"; the build reads "[list price equivalent  7 days  USD 1,140]" and "[44% by subagents  7 days]", the wording approved on 2026-11-24 ("B"). No drawing shows it.
3. Light pairs: the approval render is the 0.1.19 proposal, whose track option 2 took back; the build draws the 0.1.18 light track. The approved change, not a defect.
4. The 1 px dim line under the header rule in the approval renders is not drawn by the build, as in the last two syncs.

## The approved Claude tab drawing (open sessions, 2026-11-11)

Not pixel compared, as before: 760 x 1516 against the build's 760 x 1324, so the gate's shape test does not hold. By eye the differences of the last sync stand unchanged.

![approved drawing, Claude tab](2026-11-13/drawing-claude-open-sessions.jpg)

## Screens without an approved drawing

The Settings tab and the menu bar item have no approved drawing, so there is no pair. Built at this commit: 2026-12-02/built-settings-dark.jpg, 2026-12-02/built-settings-light.jpg, 2026-12-02/built-item.png (the closed item, 162 x 48) and 2026-12-02/built-item-warning.png (186 x 48). Against the last sync's item PNGs 2 of 7,776 and 2 of 8,928 pixels differ by more than 24 (rows 26 and 27). The Settings render has no version line: the debug build has no bundle version (Grammar.swift draws it only when there is one), as in the last sync.

## The release build in a real window

The notarised 0.1.20 build, installed with Homebrew in the same VM, was looked at in a real window in light and dark at 1024 x 768 points, and in dark at 1344 x 1008 and 800 x 600 points: the same layout, rows and chips as the built images, nothing cut (the app run's report, kept with the product's private records). At 640 x 480 the menu bar had no room for the item and the app showed its "tokenpanda is running" window instead. At 800 x 600 the panel is capped and scrolls; Down reaches the last line.

## Not checked here

A new drawing for the chips (none exists). The clip probe (`swift test --filter PanelFitTests`) could not run in this VM: the test target does not build with its Command Line Tools (docs/proof/regression-2026-12-02-ab68c74.txt). The white stage renders (`--snapshot-stage white`) were not made.
