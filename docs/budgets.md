# View switch budgets

Every view the panel and the menu bar item can switch to has a budget, measured at realistic and at heavy data (planner lesson 2026-11-09: every view switch gets a measured budget at realistic and heavy data).

The budget is 100 ms for every view. Source: a response under 0.1 s feels instant, with no feedback needed beyond the change itself (Jakob Nielsen, Response Times: The 3 Important Limits, 1993, from Miller 1968 and Card, Robertson and Mackinlay 1991). The panel redraws on the main thread, so a switch over 100 ms is a pause the user sees. The figure is this project's choice from that source, not an Apple number.

| View | Budget ms | Realistic ms | Heavy ms |
| --- | --- | --- | --- |
| Claude tab | 100 | 3.87 | 5.34 |
| Claude tab, projects | 100 | 3.69 | 5.31 |
| Claude tab, sessions | 100 | 3.60 | 5.28 |
| Mac tab | 100 | 4.02 | 4.75 |
| Settings tab | 100 | 2.71 | 3.25 |
| Menu bar item | 100 | 0.10 | 0.10 |

The Claude tab rows are the tab and its two other token sections (projects, sessions). The Mac tab and the Settings tab are one view each.

## How it was measured

- Time: from the change of tab or section to the drawn bitmap. For the panel that is `ScreenBuilder.screen`, `Grammar.popover`, the `LineView` layout and its draw (`cacheDisplay`), the work `Controller.render` does on a change. For the menu bar item it is `ScreenBuilder.item`, `ItemImage.make` and drawing the image. Each figure is the median of 41 switches after 3 warm-up switches, each from another view.
- Realistic data: the sample (2 open sessions, 4 weeks, the sample token summary of the snapshot fixtures).
- Heavy data: the measured heavy month, 863 transcript files and 149,299 assistant lines (`scripts/transcript-load.py`, in a throwaway home under a temp folder), read through `TranscriptStore` and summed by `Aggregator`, with 22 open sessions and 52 weeks. Reading that month takes 10,951 ms in the benchmark; it runs off the main thread and is not a view switch.
- Build: release (`-c release`, optimised), with `-DDEBUG` set only so the test target compiles with its fixtures. No `#if DEBUG` code is in the timed path.
- Mac: this Mac (10 cores, macOS 27.3), measured 2026-12-21, load average 4.18 at the start.
- Raw log: `docs/proof/view-switch-budgets-2026-12-21.txt`, commit 3a47ca9 (holds the last code commit 383bc78, the signed 0.1.21 build), no uncommitted changes under Sources. The runs of 2026-12-05 (bf14ec4), 2026-12-03 (aa815c5) and 2026-11-13 (76f0c13) are `docs/proof/view-switch-budgets-2026-12-05.txt`, `docs/proof/view-switch-budgets-2026-12-03.txt` and `docs/proof/view-switch-budgets-2026-11-13.txt`. Run again with `scripts/budgets-measure.sh <log>`; the benchmark is `Tests/tokenpandaTests/ViewSwitchBenchTests.swift`, which asserts no time and runs only when `TP_BUDGET_LOG` is set.
