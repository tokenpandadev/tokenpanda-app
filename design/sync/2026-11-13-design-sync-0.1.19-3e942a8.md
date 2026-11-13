# Design sync: tokenpanda 0.1.19, 2026-11-13 (redone at 3e942a8)

Built screens at commit 3e942a8 (HEAD) next to the approved drawings. Version: 0.1.19.

Built: `swift build` (debug), then `tokenpanda --snapshot <folder>` (dark) and `tokenpanda --snapshot <folder> --snapshot-light` (light), sample data from Sources/UI/Fixtures.swift. Since 620f3ac the UI code moved its colour and size values into the generated Sources/Text/DesignTokens.swift (67699b7). This report is a redo at 3e942a8: both runs were repeated into a scratch folder and compared with the built images below. The two menu bar item PNGs are byte equal to the new renders; the six reduced JPEGs match the new renders reduced the same way within JPEG noise (mean difference about 1 of 255 per channel, the same size as a plain re-encode of one JPEG), so the built images were kept as they are. Drawings: the renders shown when he approved the 0.1.19 colours on 2026-11-11 (his "Ok" to option 2: bar track back to the 0.1.18 values #505370 dark and #9ea4c8 light, the darker warning dot on the selected Mac tab and the separate stale fill stay), and the approved Claude tab drawing shown with the open sessions changes on 2026-11-11 (his "yes ok"). The approval records with sha256 are kept with the product's private records, not in this public repo.

All images here are reduced copies, 380 px wide, JPEG, to keep the repo small. Similarity is the release gate's own measure (checks/design.py image_similarity, edge correlation on a 96 cell grid), run on these files; the gate's limit is 0.42. As a control, the Claude tab drawing against the built Mac tab scores 0.23.

| screen | Approved drawing | Built | similarity | differences |
|---|---|---|---|---|
| Claude tab, dark | ![drawing](2026-11-13/drawing-claude-dark.jpg) | ![built](2026-11-13/built-claude-dark.jpg) | 0.999 | see notes 1 and 2 |
| Claude tab, light | ![drawing](2026-11-13/drawing-claude-light.jpg) | ![built](2026-11-13/built-claude-light.jpg) | 0.995 | see notes 1 and 3 |
| Mac tab, dark | ![drawing](2026-11-13/drawing-mac-dark.jpg) | ![built](2026-11-13/built-mac-dark.jpg) | 0.998 | see note 1 |
| Mac tab, light | ![drawing](2026-11-13/drawing-mac-light.jpg) | ![built](2026-11-13/built-mac-light.jpg) | 0.994 | see notes 1 and 3 |

Result: 4 pairs compared, 4 passed (0.994 to 0.999, limit 0.42), 0 failed. Same layout, same text and same rows in every pair.

## Notes on the pairs

1. The approval renders are saved in the Generic RGB profile, the snapshot PNGs in sRGB, so the same token reads as a different hex in the two files (the lavender fill reads #a2a8f7 in the render and #b1b9f9 in the build, the Fable bars #ae62c2 and #bd7bcd). Colours are therefore checked against the code, not by pixel: Sources/Text/Tokens.swift has the track at #505370 (dark) and #9ea4c8 (light), the values option 2 names. The approval renders also show a 1 px dim line under the header rule (at 2x) that the build does not draw.
2. Claude tab dark, at full size: about 8,500 of 1,006,240 pixels differ by more than 24 in a channel; all of them are the Fable bars (profile, note 1) and the line under the header rule.
3. Light pairs: the approval render is the 0.1.19 proposal, whose track (#75799c in the render) option 2 took back; the build draws the 0.1.18 light track #9ea4c8. This is the approved change, not a defect.

## The approved Claude tab drawing (open sessions, 2026-11-11)

This drawing cannot go through the pixel compare: it is 760 x 1516 against the build's 760 x 1324, because its line pitch is 20 pt and the build's is 16 pt, so the gate's shape test (within 10%) does not hold. Compared by eye against the built Claude tab above:

![approved drawing, Claude tab](2026-11-13/drawing-claude-open-sessions.jpg)

- Same sections in the same order: header, tabs, Weekly, 5h window, Open sessions, Tokens by model with Models, Projects and Sessions, Week over week, key help line. Same sample figures.
- Open sessions: the build puts a blank line between the two sessions and keeps name and model on one line; the drawing has no blank line. Both are what the 2026-11-11 approval asked for.
- Totals: the build shows "today 72.4M  7 days 2.10B  30 days 9.80B" under the token section; the drawing has no such line. Approved in the full pass answers of 2026-11-11 (his "3 yes").
- Line pitch: the drawing's lines are 20 pt apart, the build's 16 pt, so the drawing is taller.
- Ground: the drawing shows the glass over a textured desktop; the snapshot draws the flat stage colour.
- Pace marker: the drawing marks the pace point with a thin line and puts the orange over-pace part right after the fill; the build draws a light cell one cell wide with a gap, then the orange part. Bar ends: the drawing's bars end with a partial cell, the build's end square. These two are differences between drawing and build that no decision line names; the app's look was not changed.
