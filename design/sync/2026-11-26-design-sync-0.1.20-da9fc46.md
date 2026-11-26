# Design sync: tokenpanda 0.1.20, 2026-11-26, at da9fc46

Built screens at commit da9fc46 next to the approved drawings. Version: 0.1.20. Reviewer: an independent design checker that did not write the UI code.

Built: `swift build` (debug) at da9fc46 into a scratch folder outside the repo, then `tokenpanda --snapshot <folder> --snapshot-light` for light, sample data from Sources/UI/Fixtures.swift. Light renders are pixel for pixel equal to the committed light references in Tests/tokenpandaTests/Snapshots. Dark: `--snapshot` follows the Mac's appearance and the Mac was set to light, so the dark built images are the dark references in Tests/tokenpandaTests/Snapshots, recorded at 63417e5, the last commit that changed a UI file; `git diff 63417e5 da9fc46 -- Sources` touches only Sources/Feed/Hook.swift. Full detail in docs/visual-review/2026-11-26-full-0.1.20-da9fc46.md.

Drawings: the same approved drawings as the 0.1.19 sync (design/sync/2026-11-13): the renders shown when the maintainer approved the 0.1.19 colours on 2026-11-11 (the maintainer's "Ok" to option 2) and the approved Claude tab drawing with the open sessions changes of 2026-11-11 (the maintainer's "yes ok"). No drawing was approved after them. The approval records with sha256 stay with the product's private records.

Since the last sync, one visible change reached the UI: 63417e5, both chips say "7 days" in every section ("[list price equivalent  7 days  USD 1,140]", "[44% by subagents  7 days]"), on the maintainer's pick "B" of 2026-11-24. It was decided as wording, without a new drawing.

All images are reduced copies, 380 px wide, JPEG. Similarity is the release gate's own measure (checks/design.py image_similarity, edge correlation on a 96 cell grid), run on these files; the gate's limit is 0.42. Control: the Claude tab drawing against the built Mac tab scores 0.22.

| screen | Approved drawing | Built | similarity | differences |
|---|---|---|---|---|
| Claude tab, dark | ![drawing](2026-11-13/drawing-claude-dark.jpg) | ![built](2026-11-26/built-claude-dark.jpg) | 0.989 | notes 1, 2 and 4 |
| Claude tab, light | ![drawing](2026-11-13/drawing-claude-light.jpg) | ![built](2026-11-26/built-claude-light.jpg) | 0.986 | notes 1, 2 and 3 |
| Mac tab, dark | ![drawing](2026-11-13/drawing-mac-dark.jpg) | ![built](2026-11-26/built-mac-dark.jpg) | 0.998 | note 1 |
| Mac tab, light | ![drawing](2026-11-13/drawing-mac-light.jpg) | ![built](2026-11-26/built-mac-light.jpg) | 0.994 | notes 1 and 3 |

Result: 4 pairs compared, 4 passed (0.986 to 0.998, limit 0.42), 0 failed. Same layout, same rows and same figures in every pair; the one text difference is the approved "7 days" in the two chips.

Compared with the last sync (design/sync/2026-11-13-design-sync-0.1.19-3e942a8.md, 0.994 to 0.999): the Claude tab pairs dropped from 0.999 to 0.989 (dark) and 0.995 to 0.986 (light), from the chip text; the Mac tab pairs are unchanged (0.998 and 0.994). The 0.1.19 built Mac light image and the new one score 1.000; the built Claude images of 0.1.19 and 0.1.20 score 0.989 (dark) and 0.990 (light).

## Notes on the pairs

1. Colour profiles: the approval renders are saved in the Generic RGB profile, the snapshot PNGs in sRGB, so the same token reads as a different hex in the two files. Colours were checked against the code, as in the last sync: Sources/Text/Tokens.swift keeps the track at #505370 (dark) and #9ea4c8 (light), the values of option 2.
2. The chips: the drawing reads "[list price equivalent  USD 1,140]" and "[44% by subagents]"; the build reads "[list price equivalent  7 days  USD 1,140]" and "[44% by subagents  7 days]". Pixel compare of the dark Claude render at full size against its 0.1.19 reference: 2,753 of 1,006,240 pixels differ by more than 24 in a channel, all on the two chip lines (rows 928 to 1023 at 2x). Approved on 2026-11-24 as wording ("B"); no drawing shows it.
3. Light pairs: the approval render is the 0.1.19 proposal, whose track (#75799c in the render) option 2 took back; the build draws the 0.1.18 light track #9ea4c8. The approved change, not a defect.
4. The 1 px dim line under the header rule in the approval renders is not drawn by the build, as in the last sync.

## The approved Claude tab drawing (open sessions, 2026-11-11)

Not pixel compared: 760 x 1516 against the build's 760 x 1324 (line pitch 20 pt in the drawing, 16 pt in the build), so the gate's shape test does not hold. By eye against the built Claude tab above, the differences of the last sync stand unchanged: blank line between sessions and name and model on one line in the build (approved), the totals line (approved), line pitch, the flat stage against the drawing's glass, the pace marker and the square bar ends. New: the two chips with "7 days" (note 2).

![approved drawing, Claude tab](2026-11-13/drawing-claude-open-sessions.jpg)

## Screens without an approved drawing

The Settings tab and the menu bar item have no approved drawing (none is listed in the approval record), so there is no pair. They were judged on their own in the visual review: design/sync/2026-11-26/built-settings-dark.jpg, built-settings-light.jpg, built-item.png and built-item-warning.png. The two item PNGs are byte equal to the 0.1.19 ones; the Settings renders differ from 0.1.19 in 0 pixels.

## The release build

The notarised 0.1.20 build in a real window on macOS 27 (two screenshots by the maintainer, 2026-11-26, dark, Claude tab with Sessions and Settings tab) shows the same layout as the built images, with the "7 days" chips, and nothing cut. Kept out of this repo because they show real session names; described in docs/visual-review/2026-11-26-full-0.1.20-da9fc46.md.

Not checked here: a new drawing for the chips (none exists); the Mac tab and the menu bar item of the release build in a real window.
