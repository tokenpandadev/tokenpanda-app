# Design sync: tokenpanda 0.1.21, 2026-12-23, partial at d2590e3

Base: f1da2e6
Built and driven at d2590e3; Sources at d2590e3 are those of 032788d (git diff 032788d d2590e3 -- Sources is empty).
Partial: Sources/App/Notifier.swift, Sources/UI/NotificationPermission.swift

Built screens of the signed and notarised 0.1.21 build of commit d2590e3 next to the approved drawings. Version: 0.1.21. Reviewer: an independent checker that did not write the UI code. This is a partial rerun sized to the change: the last sync is design/sync/2026-12-22-design-sync-0.1.21-a5d5c4a.md (base f1da2e6), and since f1da2e6 only the two files above changed (`git diff --stat f1da2e6 d2590e3 -- Sources`), for the named reply of the notification prompt (032788d). Neither file draws a screen; the Settings notes they feed were looked at again in every state.

Built: the release build itself in a real window. build/tokenpanda-0.1.21.zip (SHA-256 bf4a80b2..., binary 2b72f9d0...) was installed with ditto in tart VMs (macOS 26.6.2, 25G83, 1024 x 768 points at 2x) and fed by stand-in sessions (weekly 90%, 5h 30%, two open sessions, transcripts for three models). The panel was shot through the VNC bridge, cropped to the inside of the panel's rounded box (found by its fill colour) and reduced to 380 px wide JPEG.

Drawings: the same approved drawings as the last syncs (design/sync/2026-11-13). No drawing was approved after them.

Similarity is the release gate's own measure (checks/design.py image_similarity), limit 0.42. Controls: the Mac tab drawing against the built Claude tab scores 0.249 (light) and 0.242 (dark).

| screen | Approved drawing | Built | similarity | differences |
|---|---|---|---|---|
| Claude tab, dark | ![drawing](2026-11-13/drawing-claude-dark.jpg) | ![built](2026-12-23/built-claude-dark-d2590e3.jpg) | 0.606 | notes 1 to 3 |
| Claude tab, light | ![drawing](2026-11-13/drawing-claude-light.jpg) | ![built](2026-12-23/built-claude-light-d2590e3.jpg) | 0.613 | notes 1 to 3 |

Result: 2 pairs compared, 2 passed (0.606 and 0.613, limit 0.42), 0 failed. Tone similarity 0.648 and 0.649.

Compared with the sync at a5d5c4a (0.671 dark, 0.672 light) and at 5036cdc (0.608, 0.607): between the two. The layout is the same; the score moves with the crop. A first crop of these same shots that kept a strip of the desktop on each side scored 0.401 and 0.382, under the limit, so the crop is to the panel box only, as the earlier syncs say.

## Notes on the pairs

1. Data: the drawing shows the sample of Sources/UI/Fixtures.swift; the build shows the VM's stand-in data, so bar lengths, figures and rows differ.
2. The chips read "[list price equivalent  7 days  USD 0.34]" and "[0% by subagents  7 days]", as approved on 2026-11-24.
3. The real window uses the popover's translucent material; the drawing has a flat ground.

## The Settings tab, by state of the notification question

The Settings tab has no approved drawing, so there is no pair. Built at this commit, each looked at at full size:

- Never asked: 2026-12-23/built-settings-never-light-d2590e3.jpg. No note under Nudge, as at a5d5c4a. (Shot before the first feed, so the head line reads "Waiting for a Claude Code session" and the Install row shows.)
- Question open: 2026-12-23/built-settings-wait-light-d2590e3.jpg and built-settings-wait-dark-d2590e3.jpg. "Notifications wait for your answer" in the dim colour of the other second lines, under Nudge, and in the dark shot under Reopen sessions too, indented as they are, no link colour.
- Off: 2026-12-23/built-settings-off-light-d2590e3.jpg and built-settings-off-dark-d2590e3.jpg (after Don't Allow). "Notifications are off in System Settings" in the link colour under Nudge (Reopen was off in that VM).
- Allowed: 2026-12-23/built-settings-allowed-light-d2590e3.jpg and built-settings-allowed-dark-d2590e3.jpg. After Allow on the macOS banner: no note under Nudge or under Reopen sessions, the pop-up right under Reopen.
- Largest text size (AX5) and Large menu bar: 2026-12-23/built-claude-largetext-d2590e3.jpg and built-settings-largetext-d2590e3.jpg. The panel keeps its fixed font and grid; the off note sits under both Nudge and Reopen.

All lines inside the panel in both modes; nothing cut or overlapping.

## Not checked here

Renders from source (the release binary has no snapshot mode). The Mac tab pair (the VM has no GPU or battery, as at a5d5c4a).
