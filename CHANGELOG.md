# Changelog

## 0.1.21, 2026-12-25

- VoiceOver keeps its place on the Mac tab while the process rows reorder by CPU: each row stays where it is and says the process now there.
- VoiceOver reads the grey line under Remove the status line entry as the button's help, not as a stop of its own.
- A click in the panel brings back the row under the pointer and its tooltip at once, also when the pointer did not move first.
- When the panel opens again, the first arrow key shows the keyboard's ring where it was, and the next one moves from there.
- The weekly and 5h nudges come once per window also when the reset time Claude Code reports moves by a few seconds or an hour.
- The window that says the icon is not visible in the menu bar closes the panel first, so Return there answers only the window.
- The window that says the icon is not visible in the menu bar no longer comes right after login while the icon is there: the app looks a second time 5 s later before it shows it.
- The weekly nudge says the pace once: "At this pace 98% by reset." instead of "At this pace 98% by reset at this rate."
- When settings.json is broken but still holds the status line entry, Settings offers Remove, not Install, and says why it cannot remove it yet before you click.
- When Remove cannot reach settings.json because a folder on the way is closed, Remove stays offered and the line under it names that folder.
- The zip holds no ._ files any more. Unzipped with unzip in Terminal, the app used to fail codesign --verify with "a sealed resource is missing or invalid".
- A session's context keeps its decimal on a round figure ("194.0k"), so the percent after it no longer shifts.
- VoiceOver follows the first arrow key after the panel opens again.
- While the notifications question is on screen and not answered, Settings says "Notifications wait for your answer" instead of "Notifications are off". If it goes away unanswered, the app asks once more on a later launch, when you open the panel, when a nudge or a session notice is due, or when you tick Nudge or Reopen sessions on. macOS 26 shows no second question there; it answers no at once, so Settings then says "Notifications are off" with its link to System Settings, where you turn them on. After you answered, it never asks again.
- brew uninstall --zap keeps your status line from before Install in statusline-before-tokenpanda.json beside settings.json when settings.json no longer holds tokenpanda's entry or is gone, also after the app has run since, instead of trashing it with the data folder; running the zap again makes no second copy.
- Remove the status line entry in Settings keeps your status line from before Install the same way, beside settings.json, when settings.json no longer holds tokenpanda's entry or is gone (Settings offers Remove there while another settings folder still has the entry); it used to delete it.
- Install keeps the status line saved by an earlier Install beside settings.json before it saves the one it now finds, when you changed the status line in between; it used to write over it.
- A start reads only the transcript lines added since the last run, from a small cache in the app's data folder, instead of the whole month again (about 0.25 s instead of 11 s of one core at 150,000 lines).

## 0.1.20, 2026-12-07

- Signed with an Apple Developer ID and notarised by Apple. macOS opens the download with one question (tested on macOS 26); Open Anyway in System Settings and the password are no longer needed. An update from 0.1.19 keeps Open at login, notifications and your settings.
- When Anthropic resets the weekly limit in the middle of a week, the figure now drops with it, also when the week's first reset came while tokenpanda was closed, and it is no longer pushed back up by idle sessions still showing the old number.
- Install and Remove no longer overwrite settings.json when Claude Code or an editor changed it after tokenpanda read it; they say so, and a second click goes through.
- brew uninstall --zap stops, and keeps tokenpanda's data, when it cannot take the status line entry out of settings.json, instead of leaving an entry that points at a deleted script (two rare cases are left, see the spec, 24.70). This holds once 0.1.20 has run; the message says what went wrong and the Homebrew note says what to do. On a full disk, 0.1.19's zap could leave settings.json empty or cut short; 0.1.20 never writes over the file in place: the edit goes into a new file beside it that then takes its place, so a stop or a full disk leaves the old file as it was. A settings.json with a \u0000 in a value no longer keeps the entry after the zap. A settings folder closed to writing now stops the zap with a message to make it writable and run the zap again; 0.1.19 wrote over the file in place there.
- Remove the status line entry in Settings says why when it cannot reach or read a settings.json.
- The list price and subagent share say "7 days" in every section, so under "Tokens by session  today" they no longer read as today's.
- Reopen no longer leaves out a session after a shutdown because a new process got the number its old one had.
- A session whose status line file was written while the clock ran ahead no longer stays in Open sessions until the clock catches up.
- Reopen: a split of an iTerm window that Reopen opened gets a shell, not a "no such file" error.
- Reopen's notices say when a session will run without permission checks again, as it was started.
- A change of time zone redraws the panel in the new zone.
- The Install line in the panel notices a settings.json made while tokenpanda runs, at the next open of the panel.
- The notice after a restart waits 30 s after launch instead of 15, so it shows as its own banner and no longer goes under macOS's "Login Item Added" banner at login.
- After an uninstall with Open at login on, macOS can keep a "tokenpanda" row in Login Items and show "Login Item Added" for it at the next login. It starts nothing; the README and the Homebrew note say the minus button removes it.
- The window that says the icon is not visible in the menu bar now takes the keyboard without a click first: Return answers it at once, and Esc closes it.
- A row's tooltip stays open while its session works: the panel's refresh every few seconds no longer closes it while the pointer rests on the row, nor the tooltip of a figure the keyboard is on; once the keyboard moves, the pointer's row and tooltip give way and come back only when the pointer moves or clicks.
- After a click in the panel, or when the panel opens again, the first Space or Return only brings the keyboard's ring back; the next one presses, and holding Space or Return does not press again. Before, it pressed the control the keyboard was on, unseen, so on Settings it could remove the status line entry (0.1.19 did the same).

## 0.1.19, 2026-11-11

- Old figures no longer show as live: when a session sits idle, its plan figures count as stale an hour after the last reply.
- Token figures are counted once: a linked ~/.config/claude, a second settings folder that links to the first, a backup copy such as ~/.claude-backup, or a resumed session no longer doubles them.
- Reopen brings back sessions from a second settings folder too. When a session cannot be opened (its folder is gone), a notification names how many did not reopen and why.
- Only the Reopen button starts sessions; a click on the notification opens the panel. If macOS covers the restart notice at login, it comes once more when you first open the panel.
- Install, Remove and uninstalling change only the statusLine entry in settings.json; the rest of the file keeps its bytes, line endings and layout. A file with a duplicate key is written whole, as before. If uninstalling cannot write the file, it says so.
- Start options that carry inline JSON (a --settings or --mcp-config value) are no longer saved. The Reopen scripts live in tokenpanda's own folder, so uninstalling removes them.
- The panel: long, Chinese, Japanese and emoji names fit and line up; big figures stay in their column; a blank line between open sessions; totals for today, 7 days and 30 days; "limit reached" at 100%; the price chip shows cents under USD 10; tooltips show on the whole row and never cover it; buttons act when you let go; the warning dot on the selected Mac tab is easy to see.
- A minor model release such as Opus 5.1 is no longer named and priced as Opus 5, and a renamed feed field now says the feed format changed.
- Less work in the background: fewer file writes and folder checks while sessions run.
- VoiceOver: moving with the arrow keys now reaches the list price, the subagent share and the totals, and the Open sessions in menu says which app is chosen. Copy a problem report has a copy mark.

## 0.1.18, 2026-11-11

- Lighter with a long Claude Code history: while the panel is open and sessions are working, each update of the weekly token figures takes about a quarter of the time it did. The figures are unchanged.
- The list price line wraps inside the panel instead of running past its edge.

## 0.1.17, 2026-11-10

- "Copy a problem report" in Settings puts a short plain text report on the clipboard to paste into an issue or a mail: the app and macOS versions, the Mac model, which switches are on, whether the status line entry is set up in each settings folder, when its data last came, how many sessions run, and the errors the app shows, as fixed phrases with their codes. It never holds prompts, usage figures, session names or ids, or project paths, and the app sends nothing.
- Reopen's temp folder follows TMPDIR when it is set, so a test run in a throwaway home no longer cleans up old Reopen folders in the real temp folder. A normal launch is unchanged.
- The Mac tab's battery line now says "health normal", the condition macOS itself reports, instead of "health n/a". The app reads it from Apple's system_profiler, at most once an hour while it runs, and only while the Mac tab shows, and keeps that one word.

## 0.1.16, 2026-11-05

- Far less CPU while many Claude Code sessions run: a burst of status line writes is read at once and once more a second later, a session file is parsed again only when it changed, and Claude Code's own session files the same way. With 22 sessions each writing about every 0.3 s, the app used 76.6% of one core in 0.1.15 and uses 2.2% now, at most 47 MB of memory where 0.1.15 took up to 50 MB. Every figure still follows a write in about a second (at most 1.03 s measured with 22 sessions).
- Reopen opens the sessions in Terminal, iTerm or Ghostty, picked under "Open sessions in" below the Reopen switch. An app that is not installed is shown but cannot be picked, and a pick whose app is gone opens in Terminal. Ghostty asks before it runs each session, and iTerm until you tick Suppress in its prompt; the row says so for both.
- The feed watch's handler was written as main thread code but ran on a background queue, so the Swift runtime's actor isolation check failed on every status line write and logged it, about 7,000 times a minute with 22 sessions open. The handler now runs as background code that only hands the event to the main thread, which does the work.
- Reopen cleans up after itself: the last session's script also deletes its folder, and a folder left over, for example after a cancelled Ghostty prompt, is deleted once it is ten minutes old, at the next Reopen or the next start of the app. A script that macOS could not open is noted in the macOS unified log.
- With iTerm picked and not running, Reopen starts iTerm first and opens the sessions once it has finished launching. An app Launch Services still finds in the Trash, or that is no longer on disk, counts as not installed.
- Deleting the app's sessions folder while it runs no longer slows the figures down until the next start of the app: the watch picks up the folder again once the status line makes it anew, and every write is followed in about a second again instead of at the next 5 s scan. While there is no folder, before Install or after Remove, the app looks for it less and less often, at most once a minute, instead of every second.
- A Claude Code session file left behind by a session that ended no longer counts as a running session when macOS gives its process number to another program: the app checks the start time Claude Code wrote into the file against the process's own.
- The notice that a session ended names iTerm when the window is in iTerm. Before, it said only "Its window is still open" for iTerm, whose shells run under a session server of its own.

## 0.1.15, 2026-11-04

- Install and Remove find the file a linked settings.json names the way macOS does, also when ~/.claude is itself a link into a dotfiles folder and the file is not made yet. From 0.1.11 such a relative link could name another file, which Install then wrote over with only the status line entry while Claude Code kept reading the missing one. A file written at the wrong place by those versions is left as it is.
- When settings.json is a link into a folder that does not exist, Install stops and says so ("it is a link into ~/…, a folder that does not exist"). Before, it made that folder, and Remove left it behind.
- The 7 day and 30 day token rows drop a record as soon as it is older than the window. Since 0.1.0 they kept counting it on a quiet day, until the next transcript line or midnight.
- The window that says tokenpanda is running when its icon is not visible names the notch only on a Mac that has one, and also names an app that hides menu bar icons, such as Bartender or Ice.
- With VoiceOver, a capped panel scrolls each line into view as VoiceOver reaches it, text lines as well as controls. Before, only controls scrolled.
- A nudge that comes due while notifications are off is kept: once they are on again it comes at the next check, while the window still calls for it. Before, it was spent and never came for that window.
- The first minutes of a window no longer project a limit from one reply: until 5% of the window has passed the row reads "too early to project" unless the pace is over. A limit time is named only when the pace is over; on pace the row says what share the reset is likely to find, at most 100%.
- The testing page has a step for turning notifications off and on while the app runs, and the order in which the app reads that setting is now tested.

## 0.1.14, 2026-11-04

- The token rows keep their figures after midnight. Since 0.1.0 they read "nothing in the last 7 days" from midnight until the next transcript change.
- Turning notifications on in System Settings counts at once: the note goes away the next time you open the panel, and nudges are posted. Before, the app kept the old answer until it was restarted. The note "Notifications are off in System Settings" now looks like the link it is, and VoiceOver says it once.
- The window that says tokenpanda is running when its icon is not visible fits your macOS: from macOS 26 it names both causes, switched off in System Settings, Menu Bar, or behind the notch on a full menu bar, with a button to the Menu Bar settings; on macOS 14 and 15, where an app's icon cannot be switched off there, it names the full menu bar and has no button. It waits while the screen is locked, another user is on the Mac or the display sleeps.
- The panel is never taller than your screen: on a small or zoomed screen it stops at the screen's height and scrolls, starting at the top each time, and the keyboard focus scrolls into view. VoiceOver reads every line; the outline of a line outside the visible part shows only once it is scrolled into view.
- Remove keeps a settings.json that is a link into a dotfiles folder as a link, also when Install had created the file it points at. Before, Remove deleted the link and left the status line entry in that file.
- The free cells of the memory grid are a little lighter, so they stay visible over a white desktop.
- tokenpanda runs on Macs with Apple silicon. Homebrew now says so and no longer installs it on an Intel Mac, where it could not start.
- The privacy page says that the app reads Claude Code's own small session files to show each session's name, and lists every preference it keeps.

## 0.1.13, 2026-11-03

- The status line script cleans up after itself: it deletes the session files that stopped changing over a minute ago, the same rule the app uses. Before, if the app went to the Bin without Remove, the script kept adding one file per session that nothing deleted. An entry installed by an earlier version gets the new script at the next launch, with your chained status line kept.
- VoiceOver reads the privacy sentence ("This app makes no network calls. Usage comes from Claude Code's own status feed on this Mac.") as one, not as two halves.

## 0.1.12, 2026-11-03

- If the menu bar icon is hidden a few seconds after the first launch (switched off under System Settings, Menu Bar, or behind the notch on a full bar), one window says that tokenpanda is running, with a button that opens the Menu Bar settings. It shows once.
- "Notifications are off in System Settings" under Nudge and Reopen is now a link that opens the Notifications settings.
- The Install button has one name everywhere: "Install the status line entry", on the Claude tab as in Settings.
- After a weekly reset with no session since, the new week's row says "no reply yet" instead of repeating the old week's figure.
- A settings.json that is not valid JSON now says so ("is not valid JSON"); "is not a JSON object" is kept for valid JSON that is not an object.

## 0.1.11, 2026-11-03

- Light mode: the panel follows your Mac. With a light appearance it turns light, with the same layout and the same frosted glass, and it switches as soon as you change the setting. Every text colour stays readable over a white or a black desktop.
- The Mac tab names Claude Code "Claude Code" in the process list. Claude Code's native install runs a file named after its version, so the list showed "2.1.317".
- Install and Remove keep a settings.json that is a link (into a dotfiles folder, for one) as a link and write the file it points at, with its permissions. Before, the link was replaced by a plain copy that others on the Mac could read, and Remove wrote into that copy. A settings.json the app creates is readable by you only.
- Dim text (reset lines, pace lines, captions, the header line) is a little lighter, so it stays readable over a bright desktop: at least 4.5 to 1 even over white.
- A broken or oversized file can no longer crash the app: numbers out of range in the feed or a transcript are ignored, status line files and settings.json over 1 MB are skipped, a transcript line over 10 MB is skipped, and the transcript check for Remote Control opens only a regular file.
- The hook script quotes the app's data folder so that no character in the path can change what it does. It takes effect at the next Install.
- If the app cannot write remove.sh, which brew uninstall --zap uses to put your status line back, Settings says so under the status line row. This and failed writes of the app's own records go to the macOS log.
- The app carries a privacy manifest: no tracking, no data collected.
- The app no longer ships a copy of the hook script it never used.

## 0.1.10, 2026-11-03

- Reopen after a restart starts each session as it was started: with its name and the options it was started with (extra folders, appended system prompt, model, permission mode and the rest), not as a plain `claude --resume`. A start prompt typed after the options is not sent again. If that start fails within 20 seconds, the same without Remote Control follows, then a plain resume. The app reads the options from the session's process and its name from Claude Code's own session file; without that file, sessions still reopen, with a plain resume.
- The restart notification names the sessions ("Backend, Docs, Website, Infra and 7 more") instead of their folder. A session without a name shows its folder, counted when several share it.
- A session that ends while its Terminal window stays open gets one notification with its name, the time and a Reopen button for it. A closed window or a shutdown gets none. Behind the same switch, Reopen sessions after a restart.
- Open sessions shows each session by its name (set with -n or /rename), its folder only when it has none, so several sessions in one folder are told apart.
- A reopened session's window keeps a shell when the session ends, as a window where you typed claude does.

## 0.1.9, 2026-11-03

- On a plan without a 5h window (Ultra), the nudge setting reads "Nudge at 80%" instead of "Nudge at 80% and before the 5h end".
- VoiceOver names the app on the menu bar item: "tokenpanda, Weekly 7% used, ahead, resets Sunday 17:00".
- VoiceOver can press every control. The tabs, the Models, Projects and Sessions switch, every setting, Install, Remove and Quit are buttons, tabs and checkboxes, each saying its state (selected, checked or not). A session figure's tooltip is read as its help, a setting's dim line too, once.
- VoiceOver reads figures in words instead of glyph names: each window section is one sentence ("Weekly, all models. 61% used. Resets Sunday 18:00, in 3 days 3 hours. Over pace, ..."), each week row one line ("Week of 28 September, 100%, hit the limit Thursday 16:10"), the memory grid one image with a description, and the CPU, GPU and battery bars their percent and detail. The rule under the header and the grid cells are skipped. Text that wraps over lines is read once, whole. VoiceOver's pointer lands on the element under it. Checked with VoiceOver speaking on 3 November, following docs/testing.html.
- The Down key also stops on the key figures, each said whole: Weekly, 5h and each week over week row on the Claude tab, CPU, GPU, memory and battery on the Mac tab.
- The keyboard reaches every control. Down and Up move through the tab, Left and Right along the tab strip and the section switch, Space or Return presses. A thin accent ring shows where you are. Tab still switches tabs and now puts the ring on the tab it opened.
- The key hints at the foot are readable: lifted from dark grey to light grey, at least 4.5 to 1 even over a white desktop.
- Several settings folders: Install and Remove now work on ~/.claude, a `CLAUDE_CONFIG_DIR` folder, and `~/.config/claude` or a `~/.claude-something` folder that holds a settings.json, each keeping its own previous status line, and those sessions feed the windows. A folder with transcripts only (a backup copy) is left alone; its transcripts are still counted. To include such a folder, put a settings.json in it.
- If Install fails, the Claude tab says why under the button, over as many lines as it needs. Errors in Settings are no longer cut at the edge either.
- `brew uninstall --zap` now puts your previous status line back before it deletes the app's data, on any Homebrew version: the zap runs a small remove script the app keeps in its data folder (sh and plutil), not the app itself, so it works also where Homebrew deletes the app first (before 7.0.10). The app writes that script whenever its entry is in place, at Install and at every launch, so an entry installed with an older version is covered once 0.1.9 has run once. `tokenpanda --remove-status-line` does the same from Terminal. And if the hook script is gone while settings.json still points at it, the app no longer says it is installed: it says the script is gone and offers Install again.
- Text no longer runs past the panel edge: the Settings line about settings.json, the notifications note and the session tooltip, which now breaks over two lines.
- After a Sunday evening reset, week over week labels the new week by its own Monday instead of showing the same date twice.
- During a session's first call both windows say "waiting for the first reply" instead of "open Claude Code once".
- The app no longer asks for notification permission at launch. It asks when the first nudge is due, or when you turn on Nudge or Reopen sessions.
- The line at the top of the panel says what it means: "Live from Claude Code" while a session feeds, "As of 13:05, last Claude Code session" between sessions, "Waiting for a Claude Code session" before the first one. "Usage live  Mac live" is gone; the Mac figures are always live.
- Settings shows the version, "tokenpanda 0.1.9", under the privacy lines.
- Files a cancelled hook run left behind in the sessions folder are cleaned up.
- Smaller: keep awake says a closed lid on battery still sleeps; the Reopen row says when notifications are off; VoiceOver says the weekday in full ("resets Sunday 18:00"); Remove deletes a settings.json that Install created instead of leaving an empty {}.
- README: what keeps a session from feeding (workspace trust, a project or managed statusLine, the IDE extensions, the desktop app, claude -p), several settings folders, and the zap.

Not changed: the popover stays SF Mono 12. macOS gives AppKit apps no text size to follow; Larger Text in Displays and Zoom enlarge it. The style guide says why.

## 0.1.8, 2026-10-31

- The weekly figure no longer jumps between the values each open session last saw. With several sessions open the app takes the highest figure for the current week, and keeps it when the busiest session closes. Week over week keeps the highest value of each week too.
- A window your plan no longer has goes away. When Claude Code stops sending the 5h window for an account, the row keeps its last figure without countdown or pace until that window's reset, then goes after the next reply that comes without it. Before, the old figure showed as live, or "no session since" stayed for good. The panda's eyes, the spoken label and the nudges stop using it at once. Max and Pro see no change.
- After switching accounts with /login, or with two accounts open at once, the windows show the newer account's figures at once instead of "unknown window".
- When your sessions run on an API key, Bedrock or Vertex after using a subscription, the old plan figures are no longer drawn as live: the panel says these sessions carry no plan limits.
- If your own status line refreshes less often than every 5 seconds, Install sets it to 5 so open sessions stay listed, and the Install text says so; Remove puts your own value back, also when the app's backup file is gone.
- With disableAllHooks on in settings.json, the panel says Claude Code runs no status line, instead of waiting for a feed that never comes.
- After /compact or a resume, a session reads "compacted or resumed  next reply updates it" instead of "waiting for the first reply", and the line fits the panel.
- If a Claude Code update renames the limit fields, the panel says the feed format changed instead of "no plan limits".
- After a window resets while sessions are open but waiting, the row says "new window on the next reply" instead of "no session since".

Known in 0.1.8: with CLAUDE_CONFIG_DIR or a settings folder other than ~/.claude, Install still writes ~/.claude/settings.json, so those sessions never feed the windows. Planned for the next version.

## 0.1.7, 2026-10-22

- Settings: Reopen sessions after a restart, off by default. After the Mac starts again, one notification says how many Claude Code sessions were open before. Reopen opens each in Terminal with `claude --resume`, and with Remote Control again for sessions that had it. It waits until the Mac has a network address, so Remote Control can connect, and skips sessions that are open already. Nothing starts without the click. The app keeps a small list of the open sessions while the switch is on and deletes it when you turn it off.

## 0.1.6, 2026-10-22

- Settings: Open at login, the first row, off by default. It uses the macOS login item service and stores nothing of its own, so the box always shows what macOS says, also after you remove the app in System Settings, General, Login Items. If macOS waits for your OK, the row says so and a click opens Login Items; if it refuses, the row says why.

## 0.1.5, 2026-10-21

- The panda's eyes show a used up window until it resets: x x for the weekly limit, - - for the 5h window, the weekly one when both are. The item's spoken label says which limit was reached.

## 0.1.4, 2026-10-21

- Settings: under Keep the Mac awake, a second switch, also while a session waits for you, off by default. With both on, any open Claude Code session holds the Mac awake, idle ones too, so it stays reachable through Remote Control from the phone. The row then says "awake" with the number of sessions open.

## 0.1.3, 2026-10-21

- Settings: Keep the Mac awake while Claude works, off by default. While a session's figures moved in the last ten minutes, the app holds one power assertion against idle sleep and the row says "awake" with the number of sessions working. The display may still sleep, and a closed lid on battery still sleeps the Mac.

## 0.1.2, 2026-10-15

- The menu bar item is the panda and the weekly percentage. The five cell bar is gone; the percentage still goes semibold over pace and the item still dims when the figures are older than an hour.

## 0.1.1, 2026-10-14

- App icon: the panda drawn in 44 terminal cells, also used for the documentation favicon.

## 0.1.0, 2026-10-14

The first version.

- The menu bar item: the weekly percentage and a five cell bar, dimmed when the figures are older than an hour.
- The Claude tab: the weekly and the 5h window with pace in words and clock time, the open sessions and their context, tokens by model, project and session from the local transcripts, the list price equivalent, week over week.
- The Mac tab: CPU, GPU, memory with pressure and swap, battery, the busiest processes.
- Settings: Mac figures in the bar, the two nudges, the list price equivalent, and one row to install or remove the status line entry.
- The status line hook: installed only on a click, chains a status line you already have, keeps the other keys of your entry, and puts the entry back exactly when you remove it.
- The transcript reader works on read(2) and memchr, so a full pass over several gigabytes of transcripts stays near 50 MB of memory.
- The process figures use the Mach timebase, so CPU percentages are right on every Mac.
- The popover renders only when something changed, and the token totals are rebuilt only when a transcript moved or the day turned.
- No network code, no account, no analytics.
