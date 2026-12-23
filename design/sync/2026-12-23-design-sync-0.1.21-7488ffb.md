# Design sync: tokenpanda 0.1.21, 2026-12-23, partial at 7488ffb

Base: 3553c98
Built and driven at 7488ffb; HEAD 0e574c3 adds only a pentest record.
Partial: Sources/App/ControllerHiddenIcon.swift, Sources/Pace/Pace.swift

Built screens of the signed and notarised 0.1.21 build of commit 7488ffb next to the approved drawings. Version: 0.1.21. Reviewer: an independent checker that did not write the UI code. This is a partial rerun sized to the change. The last sync is design/sync/2026-12-23-design-sync-0.1.21-d2590e3.md (base f1da2e6). Since 3553c98 only the two files above changed the app (`git diff --stat 3553c98 7488ffb`): the hidden icon check looks twice before its window (spec 25.94), and the weekly nudge says the pace once (spec 25.95). Neither file draws the panel: the nudge is a macOS notification, and the hidden icon window is an AppKit alert with no drawing. The Claude tab was synced again because Pace.swift builds its projection lines, and the panel keeps "by reset at this rate".

Built: the release build itself in a real window. build/tokenpanda-0.1.21.zip (SHA-256 97834033..., binary b6fb6ead...) was installed with ditto in tart VMs (macOS 26, 1024 x 768 points at 2x) and fed by stand-in sessions (weekly 50%, 5h 30%, two open sessions, transcripts for three models). The panel was shot through the VNC bridge, cropped to the panel's rounded box as found by its fill colour (x 26 to 785, y 30 to 1221 of the 812 x 1248 panel window) and reduced to a 380 px wide JPEG. Light in VM tpd-a, dark in VM tpd-c, with the same feed values.

Drawings: the same approved drawings as the last syncs (design/sync/2026-11-13). No drawing was approved after them.

Similarity is the release gate's own measure (checks/design.py image_similarity), limit 0.42. Controls: the Mac tab drawing against the built Claude tab scores 0.239 (light) and 0.235 (dark).

| screen | Approved drawing | Built | similarity | differences |
|---|---|---|---|---|
| Claude tab, dark | ![drawing](2026-11-13/drawing-claude-dark.jpg) | ![built](2026-12-23/built-claude-dark-7488ffb.jpg) | 0.598 | notes 1 to 3 |
| Claude tab, light | ![drawing](2026-11-13/drawing-claude-light.jpg) | ![built](2026-12-23/built-claude-light-7488ffb.jpg) | 0.587 | notes 1 to 3 |

Result: 2 pairs compared, 2 passed (0.598 and 0.587, limit 0.42), 0 failed. Tone similarity 0.637 and 0.606.

Compared with the sync at d2590e3 (0.606 dark, 0.613 light): about the same. The layout is the same; the score moves with the crop and the data. The measure is sensitive to the crop. On the light shot, the box crop scores 0.587; 4 px further in on each side it scores 0.516, and 8 px further in 0.385. So the crop is the box found by its fill colour, the method the earlier syncs name.

## Notes on the pairs

1. Data: the drawing shows the sample of Sources/UI/Fixtures.swift; the build shows the VM's stand-in data, so bar lengths, figures and rows differ. Here both windows are ahead of pace, so the drawing's "Over pace  limit ..." line reads "Ahead  89% by reset at this rate" in the build.
2. The chips read "[list price equivalent  7 days  USD 0.34]" and "[0% by subagents  7 days]", as approved on 2026-11-24.
3. The real window uses the popover's translucent material; the drawing has a flat ground.

## The projection lines after 25.95

Pace.swift changed only the nudge body; the panel's projection keeps "at this rate". Built at this commit, at weekly 50% with 74 h left and 5h 30% with 3 h left: "Ahead  89% by reset at this rate" and "Ahead  75% by reset at this rate", in light and dark, each inside the panel. By hand: 50 + 50 / 94 x 74 = 89.4, and 30 + 15 x 3 = 75.

## Not checked here

Renders from source (the release binary has no snapshot mode). The Mac tab pair (the VM has no GPU or battery, as at d2590e3). The weekly nudge banner: drawn by macOS, and not driven in this run (no permission click).
