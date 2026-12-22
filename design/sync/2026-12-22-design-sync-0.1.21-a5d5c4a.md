# Design sync: tokenpanda 0.1.21, 2026-12-22, partial at a5d5c4a

Base: f1da2e6
Built and driven at a5d5c4a; Sources at f1da2e6 are byte-identical (git diff a5d5c4a..f1da2e6 -- Sources is empty).
Partial: Sources/App/AppSteps.swift, Sources/App/Notifier.swift, Sources/App/Seams.swift, Sources/App/Settings.swift, Sources/Text/Grammar.swift, Sources/UI/NotificationPermission.swift

Built screens of the signed and notarised 0.1.21 build of commit a5d5c4a next to the approved drawings. Version: 0.1.21. Reviewer: an independent checker that did not write the UI code. This is a partial rerun sized to the change: the full sync is design/sync/2026-12-22-design-sync-0.1.21-5036cdc.md, and since 5036cdc only the six files above changed (`git diff --stat 5036cdc a5d5c4a -- Sources`), for the notification question (spec section 9, 25.91 to 25.93). Sources at f1da2e6 are the same bytes as at a5d5c4a.

Built: the release build itself in a real window. build/tokenpanda-0.1.21.zip (SHA-256 32cca825..., binary 08857453...) was installed with ditto in a tart VM (macOS 26.6.2, 25G83, 1024 x 768 points at 2x) and fed by stand-in sessions (weekly 90%, 5h 30%, two open sessions, transcripts for three models). The panel was shot through the VNC bridge, cropped to the inside of the panel's rounded box and reduced to 380 px wide JPEG with sips.

Drawings: the same approved drawings as the last syncs (design/sync/2026-11-13). No drawing was approved after them.

Similarity is the release gate's own measure (checks/design.py image_similarity), limit 0.42. Controls: the Mac tab drawing against the built Claude tab scores 0.291 (light) and 0.279 (dark).

| screen | Approved drawing | Built | similarity | differences |
|---|---|---|---|---|
| Claude tab, dark | ![drawing](2026-11-13/drawing-claude-dark.jpg) | ![built](2026-12-22/built-claude-dark-a5d5c4a.jpg) | 0.671 | notes 1 to 3 |
| Claude tab, light | ![drawing](2026-11-13/drawing-claude-light.jpg) | ![built](2026-12-22/built-claude-light-a5d5c4a.jpg) | 0.672 | notes 1 to 3 |

Result: 2 pairs compared, 2 passed (0.671 and 0.672, limit 0.42), 0 failed. Tone similarity 0.687 and 0.680.

Compared with the sync at 5036cdc (0.608 dark, 0.607 light): a little higher. The layout is the same; this run's stand-in data has three models, not four (no Sonnet 4.5 transcript, so no "one model unpriced" line), so the built tab is one line shorter (380 x 598).

## Notes on the pairs

1. Data: the drawing shows the sample of Sources/UI/Fixtures.swift; the build shows the VM's stand-in data, so bar lengths, figures and rows differ.
2. The chips read "[list price equivalent  7 days  USD 0.34]" and "[0% by subagents  7 days]", as approved on 2026-11-24.
3. The real window uses the popover's translucent material; the drawing has a flat ground.

## The Settings tab, by state of the notification question

The Settings tab has no approved drawing, so there is no pair. What changed there is one dim line under Nudge and under Reopen sessions. Built at this commit, each looked at at full size:

- Never asked: 2026-12-22/built-settings-never-light-a5d5c4a.jpg. No note under Nudge, as at 5036cdc.
- Question open: 2026-12-22/built-settings-wait-light-a5d5c4a.jpg and built-settings-wait-dark-a5d5c4a.jpg. "Notifications wait for your answer" in the dim colour of the other second lines, under Nudge and under Reopen sessions, indented as they are, no link colour.
- Off: 2026-12-22/built-settings-off-light-a5d5c4a.jpg and built-settings-off-dark-a5d5c4a.jpg. "Notifications are off in System Settings" in the link colour under both rows, as at 5036cdc.
- Allowed: 2026-12-22/built-settings-allowed-light-a5d5c4a.jpg and built-settings-allowed-dark-a5d5c4a.jpg. After Allow on the macOS banner: no note under Nudge or under Reopen sessions, the pop-up right under Reopen, in light and dark.

All lines inside the panel in both modes; nothing cut or overlapping.

## Not checked here

Renders from source (the release binary has no snapshot mode). The Mac tab pair (the VM has no GPU or battery, as at 5036cdc).
