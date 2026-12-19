# Lint warnings kept, with their reason

The apple-native lint (`lint.py Sources`) warns on UI timed by a delay. These three delays wait for something outside
the app, so no state or task can drive them. The release gate reads this file: every kept warning is named here by
file and line, with the function, so a moved line is easy to find again.

- Sources/App/Controller.swift:122 (applicationDidFinishLaunching): the first launch checks once, 5 s after start, whether macOS shows the menu bar
  item (macOS 26 can keep a new item switched off, a full bar hides it behind the notch). The menu bar sends no event
  when an item is placed, so a later look is the only way.
- Sources/App/ControllerHiddenIcon.swift:19 (checkItemShows): the same check tries again every 30 s, at most 10 times, while the screen is
  locked or asleep or the menu bar hidden. macOS sends no event when the item becomes visible.
- Sources/App/ProblemReportSource.swift:33 (copyProblemReport): the VoiceOver announcement after "Copy a problem report" is posted
  0.25 s after the click, after the redraw. Posted at once, the rebuilt lines made VoiceOver read the button again and
  cut the announcement (heard on a real Mac, 09.11.2026).
