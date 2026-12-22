"""The user flows of tokenpanda as built, each step with its screens, what the user does, and what the
app does now (works, friction, broken, by hand) with the evidence.

FLOWS: brought to the code of 0.1.15 on 4.11.2026 (working tree after v0.1.13), from flow-test-0.1.13.md
and the 0.1.14 and 0.1.15 changes; the steps the code changed after 11.11.2026 11:15 (to 18fe857, 13.11.2026) follow
the code as it is now; "by hand" is a step that needs a person (Gatekeeper, System Settings clicks, a
banner on screen, VoiceOver by ear) and never counts as works. The screens draw 0.1.15 (main at 274b15c);
the first open (01.4, 01.5) and 12.3 draw 0.1.20, Developer ID and notarised, from flow-test-0.1.20-signed.md (24.11.2026).
13.7, 14.3 and 14.6 follow the 0.1.21 code at 29edd02; the VM run is flow-test-0.1.21-final-dbeccb6.md (20.12.2026), before fix round 6.
GAPS, PAPPLE and LEFT_OUT below are still the record of the first flow test:
Walked on 31.10.2026 against main at 4ca4160 (0.1.7), debug build with the Command Line Tools.
Four kinds of evidence, named in each step:
  live-<name>: the real debug binary run with CFFIXED_USER_HOME on a throwaway home folder and a crafted
               status line feed, its own --live-snapshot flag rendering the three tabs and the item;
  fixtures/<name>: the binary's --snapshot flag over Sources/UI/Fixtures.swift;
  states/<name>: crafted inputs rendered by the app's own ScreenBuilder, Grammar and SnapshotWriter
               (a harness linked against the debug objects, no app code changed);
  hookrun: the real Hook code (install, the hook script run with a sample feed, uninstall) on throwaway folders;
plus the real data folder of the running 0.1.7 on this Mac, read only, and file:line in the repo.
Screenshots were taken in a scratch folder and are not kept in the repository.
"""
import json
from prune import prune
import re


def S(text, screens, do, now, ev):
    return dict(text=text, screens=screens if isinstance(screens, list) else [screens], do=do, now=now, ev=ev)


FLOWS = [
 dict(id='01', name='Download and first open', steps=[
  S('The releases page offers the zip of each version and its .sha256; the README says it runs on a Mac with Apple silicon (M1 or later) on macOS 14 or later.', 'browser-release', 'Download both.', 'works', 'README.md, Install (0.1.15); flow-test-0.1.13 01.1.'),
  S('In Terminal, shasum -a 256 -c checks the zip and prints OK; unzip and move tokenpanda.app to Applications.', 'term-shasum', 'Run the two lines.', 'works', 'README.md, Install; flow-test-0.1.13 01.2.'),
  S('With Homebrew instead: brew install --cask tokenpandadev/tap/tokenpanda, with no trust step; the cask declares Apple silicon only, so an Intel Mac is refused, and the caveats explain the zap and what to do when it stops.', 'term-brew', 'Read the caveats.', 'works', 'Casks/tokenpanda.rb: depends_on arch: :arm64 (0.1.14), caveats; README.md, Install. The tap copy still prints the old Open Anyway paragraph until the release copies the template over (flow-test-0.1.20-signed C1).'),
  S('Double click in Applications: one macOS question, "tokenpanda" is an app downloaded from the Internet. Are you sure you want to open it?, with the line that Safari downloaded it and Apple checked it for malicious software and none was detected (it can also say "created by the app Safari", and the line can start "As of <date>"); Cancel and Open. No Privacy and Security, no password, also offline.', ['finder-apps', 'gk-open'], 'Click Open.', 'works', 'Developer ID, notarised, ticket stapled (0.1.20); spctl: accepted, source=Notarized Developer ID; flow-test-0.1.20-final A1 and A2 (online wording), flow-test-0.1.20-signed A4 ("created by the app Safari"), flow-test-0.1.20-final second run S3 (offline, "downloaded from the Internet" with "As of"). Until 0.1.19: Not Opened, Open Anyway in Privacy and Security, a second warning and the password.'),
  S('Installed with brew, the same one question says "is an app downloaded from the Internet" and "Homebrew Cask downloaded this file"; Cancel and Open.', 'gk-open-brew', 'Click Open.', 'works', 'flow-test-0.1.20-signed C6.'),
  S('No notification prompt at launch: the app asks when the first nudge is due, or when Nudge or Reopen sessions is ticked.', 'desk-nofeed', 'Nothing.', 'works', 'Notifier.swift, refreshState and authorize; Controller.swift, applicationDidFinishLaunching.'),
  S('The menu bar shows the panda alone at half strength: no figures yet. No window, no Dock icon.', 'desk-nofeed', 'Click the panda.', 'works', 'ScreenBuilder.itemFigures; LSUIElement in scripts/build-app.sh.'),
  S('If the icon is not on screen five seconds after the first launch, one window: "tokenpanda is running". From macOS 26 the icon "may be switched off in System Settings, Menu Bar, hidden behind the notch when the menu bar is full, or kept out of view by an app that hides menu bar icons, such as Bartender or Ice", with "Open Menu Bar Settings" and "OK"; before macOS 26 the menu bar is "most likely" full, quitting another menu bar app makes room, and a menu bar manager can also keep the icon out of view, with "OK" only. The notch is named only on a Mac with one: with no notch the text says "left out when the menu bar is full", and when it is not known (a connected screen has a notch, the item\'s screen is not known) both causes are named. While the screen is locked, the session is switched away or the display sleeps, it waits and asks again. It shows once.', ['desk-hidden', 'dlg-hidden-26', 'dlg-hidden-26-nonotch', 'dlg-hidden-26-unknown', 'dlg-hidden-15', 'dlg-hidden-15-nonotch', 'dlg-hidden-15-unknown'], 'Click Open Menu Bar Settings.', 'works', 'Grammar.hiddenIconHint and Grammar.notch (0.1.15: the notch named only on a Mac with one, a menu bar manager named in every text; texts approved 2026-11-04) and Controller.checkItemShows (0.1.14: the switch offered only from macOS 26, no verdict while locked, away or asleep); tests theHiddenIconHintOffersTheSwitchOnlyWhereThereIsOne, theNotchFollowsTheScreenThatHoldsTheItem. The real macOS 26 switch and the notch were not reproduced.'),
  S('The window takes the keyboard without a click while the app in front stays in front: Return presses its first button, Tab moves the ring between the buttons, Esc closes it as OK does. With OK alone (macOS 14 and 15) Esc closes it too, also with Caps Lock on, but not with Command, Option, Control or Shift held. A Return meant for the window presses nothing in the panel: the panel closes when the window comes.', ['dlg-hidden-26', 'dlg-hidden-15'], 'Press Return or Esc.', 'works', 'KeyAlert.prepare and KeyAlert.run (0.1.20: 99cdeff, 941a6f9, 7eaae92; spec 24.72); test theHiddenIconAlertTakesTheKeyboardWithoutAClick; VM run of 05.12.2026 at 404d020, H32 (macOS 26: Esc closed it, Tab moved the ring, Space opened Menu Bar settings) and AL1 (Return with the panel\'s ring on a link closed the window by its default button and pressed nothing in the panel); VM run on macOS 14.8.7 of 05.12.2026 at e5c9b24, L1 to L4 (Esc closed the one-button window, also with Caps Lock; with Command held it stayed; Return closed it). A click on OK was not tried in these runs.'),
  S('Switching the item on in System Settings, Menu Bar, is the user\'s click.', 'sys-menubar', 'Switch tokenpanda on.', 'by hand', 'testing.html, section 5.'),
 ]),
 dict(id='02', name='Set up the feed', steps=[
  S('The Claude tab says what is needed: "needs Claude Code\'s status line feed", "one statusLine entry in ~/.claude/settings.json", "chained if one exists", and one button, Install the status line entry.', 'pop-nohook', 'Read, click Install.', 'works', 'Grammar.limits .noHook; flow-test-0.1.13 02.1.'),
  S('With a status line of your own it says "your current status line is kept and chained".', 'pop-nohook-chained', 'Click Install.', 'works', 'flow-test-0.1.13 02.2: the hook printed the user\'s own output.'),
  S('Install writes one statusLine entry with refreshInterval 5 and keeps every other key; an existing entry keeps its padding and a refreshInterval of 5 or less and is chained. A byte order mark stays, and what is inserted takes the file\'s line ending and member spacing.', 'editor-after', 'Nothing to do.', 'works', 'Hook.install; flow-test-0.1.13 02.3; SettingsBytesTests aByteOrderMarkIsKeptAndTheMemberPlacedByText, insertedValuesUseTheFilesLineEndingAndSpacing (f176c91).'),
  S('The windows then read "no session yet  open Claude Code once".', 'pop-nosession', 'Start Claude Code.', 'works', 'Grammar.limits .noSession; flow-test-0.1.13 02.4.'),
  S('During the first call both windows and the session say "waiting for the first reply".', ['term-claude', 'pop-firstcall'], 'Send a first prompt.', 'works', 'ScreenBuilder.limitsView .firstReply; flow-test-0.1.13 02.5.'),
  S('After the first reply: "Live from Claude Code", the windows with pace, each session with its bar.', 'pop-live', 'Read the figures.', 'works', 'flow-test-0.1.13 02.6.'),
  S('A settings.json that is not valid JSON, or valid JSON that is not an object: Install says why under the button, wrapped, on the Claude tab and in Settings.', ['editor-broken', 'pop-install-failed', 'pop-settings-error'], 'Fix the file, click Install again.', 'works', 'Hook.unreadable; flow-test-0.1.13 02.7 and 02.12.'),
  S('A settings.json that is a link into a folder that does not exist: Install refuses, says why under the button ("it is a link into ~/dotfiles/sub, a folder that does not exist"), and writes nothing: no folder, no script, no backup.', ['pop-install-dangling', 'pop-settings-dangling'], 'Make the folder, or fix the link, and click Install again.', 'works', 'Hook.writableTarget, SettingsFile.reason (0.1.15, audit F-6; text approved 2026-11-04); test in HardeningTests (a dangling ~/.claude link, the reason string).'),
  S('Both places name the button "Install the status line entry", and no line runs past the panel edge.', 'pop-settings-nohook', 'Click it.', 'works', 'Grammar.hookRow and dimLines; flow-test-0.1.13 02.8.'),
  S('Several settings folders each get their own script and backup; a folder with only transcripts is left alone; a lost script offers Install again.', 'pop-settings-folders', 'Click Install.', 'works', 'HookSet; flow-test-0.1.13 02.9.'),
  S('A settings.json that is a link stays a link, and the file it names keeps its mode; a created settings.json is 0600.', 'editor-after', 'Nothing.', 'works', 'SettingsFile; flow-test-0.1.13 02.10.'),
  S('disableAllHooks on: "disableAllHooks is on in settings.json  so Claude Code runs no status line".', 'pop-hooks-disabled', 'Turn it off, or not.', 'works', 'Grammar.limits .hooksDisabled; flow-test-0.1.13 02.11.'),
  S('An entry installed by an earlier version gets the current script at the next launch, its chained command kept.', 'editor-after', 'Nothing.', 'works', 'HookSet.refreshScripts; flow-test-0.1.13 02.13.'),
  S('Install and Remove write settings.json only while it still holds the bytes they read: when Claude Code or an editor changed it in between, nothing is written, the reason reads "settings.json changed while tokenpanda was editing it and was left as it is; click again", and a second click goes through. remove.sh checks the same with cmp.', 'pop-install-failed', 'Click again.', 'by hand', 'Hook.install and uninstall, HookError.settingsChanged (0.1.20, d5ace5c, 0ee7e8e); tests SettingsRaceTests aChangeAfterTheReadIsNeverOverwritten, removeKeepsAChangedFile; RemoveScriptRaceTests aChangeAfterTheReadIsLeftAsItIs. Not driven in a real window.'),
 ]),
 dict(id='03', name='Read the panel', steps=[
  S('The item shows the panda and the weekly percentage; semibold when over pace.', 'desk', 'Glance.', 'works', 'ItemImage; flow-test-0.1.13 03.1.'),
  S('Weekly: bar with the notch at the elapsed share, the reset and countdown, the status and projection, the allowance. Coral past the notch only when over pace.', 'pop-live', 'Read the weekly.', 'works', 'Grammar.windowSection; PaceTests; flow-test-0.1.13 03.2.'),
  S('5h window, the same five lines, for plans that have it.', 'pop-live', 'Read the 5h window.', 'works', 'flow-test-0.1.13 03.3.'),
  S('Open sessions by name (set with -n or /rename), by folder when unnamed, each with its model, its 24 cell context bar and "405.6k of 1M  41%", a blank line between sessions. The name line and the bar line are one row: either one highlights both and opens the tooltip, which breaks over two lines and takes whole lines above the row, never the row itself.', 'pop-session-tip', 'Hover the session.', 'works', 'ScreenBuilder.sessionViews, Grammar.sessionRows (joinsNext), LineView.tipLines and tipLayout; PanelReviewTwoTests everyTooltipSitsOnTheLineGridOffItsRowAndOffTheTabs, theSessionTooltipLeavesNoPixelOfItsDrawingBehind (dd5332c); flow-test-0.1.13 03.4 and 03.12. Hover itself is by hand.'),
  S('Tokens by model, project or session with the price chip, the subagent share and the totals line (today, 7 days, 30 days); click the switch or press m, p, s. A reply is counted once across all transcript files, and a backup copy of a settings folder (a ~/.claude-something folder without settings.json) is not read, so copies no longer double the figures.', ['pop-projects', 'pop-sessions'], 'Press p, then s.', 'works', 'flow-test-0.1.13 03.5; Grammar.tokens; PanelFitTests totalsCloseTheTokenSection; SettingsBytesTests aReplyCountedInOneFileIsNotCountedAgainInAnother, aBackupCopyOfTheSettingsFolderIsNotReadForTranscripts (f176c91, 42bddc3).'),
  S('Week over week: up to four rows, the current week "so far", a hit week marked with the time it hit.', 'pop-live', 'Read the rows.', 'works', 'ScreenBuilder.weekViews; flow-test-0.1.13 03.6.'),
  S('With several sessions open the weekly figure holds still: the highest figure at the latest reset, across every session file.', 'pop-live', 'Watch the item.', 'works', 'Limits.merge and apply (0.1.8); WindowsTests; flow-test-0.1.13 03.7: 28 in all 26 samples.'),
  S('Esc closes, Tab and Shift Tab switch tabs, Command Q quits.', 'pop-live', 'Press Tab.', 'works', 'Controller.handleKey.'),
  S('The header says where the figures come from: "Live from Claude Code", "As of 22:02, last Claude Code session", or "Waiting for a Claude Code session".', ['pop-live', 'pop-asof'], 'Read the header.', 'works', 'ScreenBuilder.headerLine; flow-test-0.1.13 03.9 to 03.11.'),
  S('After midnight the token rows stay: the first pass of a new day sums every record, not only new ones.', 'pop-live', 'Open the panel after midnight.', 'works', 'TokenRefresh.needsAllRecords in Controller.refreshTranscripts (0.1.14); test theTokenRowsSurviveMidnightWithoutANewTranscriptLine. Until 0.1.13 the rows read "nothing in the last 7 days" until the next reply (flow-test-0.1.13 03.13).'),
  S('A time zone change while the app runs redraws the reset times and the clock lines in the new zone.', 'pop-live', 'Travel, or change the zone.', 'works', 'Controller.swift, NSSystemTimeZoneDidChange observer; EdgeTests aTimeZoneChangeWhileOpenDrawsTheResetInTheNewZone (18fe857).'),
  S('On a short or scaled screen the panel stops 60 points short of the screen\'s visible height and scrolls with an overlay scroller and no rubber band, from the top on every open and tab click; the keyboard focus scrolls into view, and a tooltip with no room above opens below its line.', 'pop-small', 'Scroll, or press Down.', 'works', 'PanelSize and Controller.fitPanel (0.1.14); test thePanelIsNeverTallerThanTheScreen. The real scroll on a small screen is by hand (testing.html, section 5).'),
 ]),
 dict(id='04', name='Nudges', steps=[
  S('Permission is asked when the first nudge is due or Nudge is ticked, not at launch, and at most once a launch.', 'pop-settings', 'Allow.', 'works', 'Notifier.postAsking and requestIfNeeded; test anUnansweredPromptIsNotADenial.'),
  S('The weekly passes 80% while a session feeds: "Weekly at 80%" (the percentage when it fires) with the countdown and the landing time, once per weekly window.', 'notif-weekly', 'Read the banner.', 'by hand', 'Controller.checkNudges; PaceModel.nudgeBody. Not posted by the debug binary (flow-test-0.1.13 04.2).'),
  S('15 minutes before the 5h reset: "5h window ends in 15 min" with the percentage, once per window.', 'notif-five', 'Read the banner.', 'by hand', 'Controller.checkNudges.'),
  S('No 5h nudge from a window the plan no longer has.', 'pop-ultra-today', 'Nothing.', 'works', 'Limits.active; flow-test-0.1.13 04.4.'),
  S('Notifications denied (the user answered, not a banner left unanswered): "Notifications are off in System Settings" under Nudge, and under Reopen while it is on, in the accent, a link the keyboard and VoiceOver reach, said once.', 'pop-settings-denied', 'Click it.', 'works', 'Grammar.cbRow (0.1.14: accent, not also the checkbox\'s help); AccessTests; flow-test-0.1.13 04.5 and 04.7.'),
  S('The click opens System Settings, Notifications, at tokenpanda.', 'sys-notifications', 'Turn notifications on.', 'by hand', 'Controller.perform .openNotificationSettings.'),
  S('Notifications turned on in System Settings count at once: the note goes at the next open of the popover, and the next nudge is posted, no restart.', 'pop-settings', 'Open the popover.', 'works', 'Notifier.refreshState on every popover open and authorize before each post, from any state (0.1.14). Until 0.1.13 a denial held until a restart. No test covers the Notifier; a banner on screen is by hand.'),
  S('No nudge comes from stale figures: an hour without a session and the nudges wait.', 'pop-stale', 'Nothing.', 'works', 'Controller.checkNudges.'),
  S('A question not answered yet: Settings says "Notifications wait for your answer", also after the banner went away unanswered, and each launch asks again once (the first open of the panel, nudge or notice due, or tick of Nudge or Reopen sessions); after an answer, never again (0.1.21, spec 25.91, 25.92). Waiting for the VM run: unit tests only so far.', 'pop-settings', 'Leave the banner unanswered, quit, open again.', 'by hand', 'PermissionReader.refreshAsking and authorize, Notifier.settle; tests NotificationQuestionTests, NotifierWiringTests. Not yet driven on macOS 26.'),
 ]),
 dict(id='05', name='The 5 hour window removed for Ultra (30 Oct 2026)', steps=[
  S('The feed stops carrying five_hour while the stored 5h window still runs: the last percent dim, "not in the last feed", no countdown or pace.', 'pop-ultra-evening', 'Nothing.', 'works', 'Limits.apply retired; ScreenBuilder .quiet; flow-test-0.1.13 05.1 and 05.2.'),
  S('A retired 5h window at 100% gives normal eyes and no "5h limit reached".', 'desk-ultra', 'Nothing.', 'works', 'ScreenBuilder.eyes uses Limits.active; flow-test-0.1.13 05.3.'),
  S('No false "5h window ends in 15 min".', 'pop-ultra-evening', 'Nothing.', 'works', 'See 04.4.'),
  S('After the old reset the 5h row goes for good: a reply without five_hour hides it.', 'pop-ultra-today', 'Nothing.', 'works', 'Limits.apply hidden; flow-test-0.1.13 05.5.'),
  S('A new Ultra user sees the weekly alone after the first reply.', 'pop-ultra-today', 'Nothing.', 'works', 'flow-test-0.1.13 05.6.'),
  S('Max and Pro keep both windows.', 'pop-live-max', 'Nothing.', 'works', 'flow-test-0.1.13 05.7.'),
  S('Before the first reply a new Ultra user still sees a "5h window" row, and the Install text is titled "Weekly and 5h window".', ['pop-nosession', 'pop-firstcall'], 'Wait for the first reply.', 'friction', 'Grammar.limits .noSession, .firstReply, .noHook; still open in 0.1.14 (flow-test-0.1.13 05.8).'),
  S('On Ultra the nudge row reads "Nudge at 80%".', 'pop-settings-ultra', 'Nothing.', 'works', 'ScreenBuilder.screen, fiveHour.'),
 ]),
 dict(id='06', name='Weekly reset', steps=[
  S('Before the reset the countdown reads in days and hours, then hours and minutes.', 'pop-week-near', 'Plan the last hour.', 'works', 'PaceModel.countdown.'),
  S('The reset passes with no session: "Reset Sun 17:00  no session since", the item dims; the old week keeps its figure and the new week says "no reply yet".', 'pop-week-rolled', 'Open Claude Code.', 'works', 'ScreenBuilder.windowView .resetPassed, weekViews; flow-test-0.1.13 06.2 and 06.7.'),
  S('The reset passes while idle sessions feed: "new window on the next reply".', 'pop-week-rolled-live', 'Send a prompt.', 'works', 'ScreenBuilder.windowView .nextReply; flow-test-0.1.13 06.3.'),
  S('The next reply brings the new week: a low figure, "On pace" or "Ahead", a new row in week over week.', 'pop-week-new', 'Read the new week.', 'works', 'FeedTests; Weeks.swift.'),
  S('Early in a window the pace row does not guess: "On pace  too early to project" until 5% of the window has passed (8 h 24 min of a week, 15 min of a 5h window). The new week above shows it.', ['pop-pace-early', 'pop-week-new'], 'Read the pace row in the first hours.', 'works', 'PaceModel.reading, earliestProjection (0.1.15, flow test 06.8; texts approved 2026-11-04); test theFirstMinutesOfAWindowProjectOnlyOverPace.'),
  S('On pace or Ahead the projection reads "N% by reset at this rate", N at most 100; Over pace keeps "limit ... at this rate" in every phase, also ten minutes in.', ['pop-pace-reset', 'pop-pace-over-early'], 'Read the pace row.', 'works', 'PaceModel.reading (0.1.15; texts approved 2026-11-04); test aLimitIsNamedOnlyOverPace.'),
  S('Week over week keeps the highest value seen per week.', 'pop-live', 'Trust the history.', 'works', 'WindowsTests weekOverWeekKeepsTheHighestValuePerWeek; flow-test-0.1.13 06.5.'),
  S('A limit reset Claude grants mid-week, with the reset time unchanged, shows: a reply lower than the same session\'s own figure before, at the same reset, is that reset and wins, also a second one in the week; so is the first reply of a session that has not replied since launch, when it is lower than the stored figure (a session started after the reset, or a reset that came while the app was closed), once per window. After a reset only replies move the figure, and only up, so idle sessions repeating the old figure cannot raise it again.', 'pop-live', 'Send a prompt after the reset.', 'works', 'Limits.merge and apply (0.1.20, 815cb26, 914b723); FreeResetTests aLowerReplyInsideTheWeekWinsAndIdleFilesCannotRaiseItAgain, aSecondResetInTheSameWeekShows. Known limits: spec section 3.'),
  S('At 100% the panda shows x x until the reset, and the weekly window reads "limit reached, resets Sun 18:00" in place of the pace lines.', ['desk-weekly-limit', 'pop-live-limit'], 'Wait for the reset.', 'works', 'ItemImage; Grammar.windowSection (spec 24.33); flow-test-0.1.13 06.6.'),
 ]),
 dict(id='07', name='Stale or missing feed', steps=[
  S('The last session closes: its row leaves after 60 s and the header says "As of 13:05, last Claude Code session"; pace is still computed for an hour.', 'pop-asof', 'Read the time.', 'works', 'FeedTests openSessionsTiming; flow-test-0.1.13 07.1.'),
  S('After an hour: the stale form, dim bars, "as of 13:05", the note that limits are shared with the Claude app and other Macs, the item at half strength.', ['pop-stale', 'desk-stale'], 'Open Claude Code to refresh.', 'works', 'flow-test-0.1.13 07.2.'),
  S('Use on the web, in the Claude app or on another Mac shows only with the next Claude Code reply on this Mac; the stale note says so.', 'pop-stale', 'Keep it in mind.', 'friction', 'By design: no network (README.md; flow-test-0.1.13 07.3).'),
  S('Sessions on an API key, Bedrock or Vertex: "these sessions carry no plan limits".', 'pop-nolimits', 'Nothing.', 'works', 'Limits.planless; flow-test-0.1.13 07.4.'),
  S('No transcripts folder: "No transcripts in ~/.claude/projects" in the token section; a read error shows its own message.', 'pop-notranscripts', 'Nothing.', 'works', 'ScreenBuilder.tokensView.'),
  S('A start reads only the transcript bytes added since the last run: the token figures come from transcripts.cache in the data folder (owner only) plus what is new, about 0.25 s instead of 11 s of one core at 150,000 lines (0.1.21, spec 25.79); a changed, cut or replaced file is read from its start.', 'pop-sessions', 'Quit and open the app again.', 'works', 'TranscriptStore, Cache.swift; tests in TranscriptCacheTests and AppTranscriptCacheTests. By hand: timing on the signed build.'),
  S('The statusLine entry removed by hand: the app notices the settings.json change on the next tick and offers Install again.', 'pop-nohook', 'Install again or not.', 'works', 'Controller.refreshFeed, settingsModified.'),
 ]),
 dict(id='08', name='The Mac tab', steps=[
  S('Click Mac or press Tab: CPU, GPU, the memory grid with pressure and swap, battery, the busiest processes.', 'pop-mac', 'Read.', 'works', 'flow-test-0.1.13 08.1.'),
  S('The free cells of the memory grid are #949494, 3 to 1 even over a white desktop.', 'pop-mac', 'Read the grid over a bright wallpaper.', 'works', 'Tokens.dimmer (0.1.14, was #888888, 2.7 to 1); AccessTests.'),
  S('Under memory pressure or a process over 80% CPU for a minute, the Mac tab gets a dot and the item a warning sign.', ['desk-warning', 'pop-mac-warning'], 'Open the Mac tab.', 'works', 'flow-test-0.1.13 08.2.'),
  S('Battery health unknown: "health n/a", never a dash.', 'pop-mac-health', 'Nothing.', 'works', 'flow-test-0.1.13 08.3.'),
  S('Mac figures in the bar appends " CPU 9%" to the item.', 'desk-mac', 'Tick it in Settings.', 'works', 'flow-test-0.1.13 08.4.'),
  S('Claude Code\'s processes show as "Claude Code".', 'pop-mac', 'Nothing.', 'works', 'flow-test-0.1.13 08.5.'),
 ]),
 dict(id='09', name='Settings', steps=[
  S('Settings: Open at login, Mac figures in the bar, nudges, list price, keep awake, reopen sessions with the Open sessions in pop-up, the status line row, "\u29c9 Copy a problem report" with its copy mark, the privacy sentence, the version line, Quit.', 'pop-settings', 'Read the rows.', 'works', 'Grammar.settingsTab, reopenAppRow, reportRow (copy mark, 0055e9e); flow-test-0.1.13 09.1.'),
  S('Open at login: the box shows what macOS says; while macOS waits for approval a dim line opens Login Items.', ['pop-settings-login', 'pop-settings-approval', 'sys-loginitems'], 'Tick it.', 'by hand', 'Controller.clickLogin; not clicked in the flow tests.'),
  S('List price equivalent off: the price chip goes.', 'pop-nochip', 'Untick it.', 'works', 'ScreenBuilder.tokensView.'),
  S('Quit and Command Q end the app; the item goes.', 'desk-quit', 'Click Quit.', 'works', 'Controller.handleKey; flow-test-0.1.13 09.4.'),
  S('The version line says what runs: "tokenpanda 0.1.19".', 'pop-settings', 'Read it.', 'works', 'ScreenBuilder.screen, CFBundleShortVersionString.'),
  S('Light mode: the same layout on a light glass, switching with the Mac\'s appearance.', 'pop-settings', 'Change the appearance.', 'works', 'Ground in Controller.swift; Tokens.light; flow-test-0.1.13 09.6. The live switch is by hand.'),
  S('A tall Settings tab on a short screen scrolls inside the panel, so Quit stays reachable.', 'pop-small-settings', 'Scroll to Quit.', 'works', 'PanelSize (0.1.14); see 03.11.'),
 ]),
 dict(id='10', name='Keep the Mac awake', steps=[
  S('Keep the Mac awake while Claude works: while a session\'s figures move, "awake  1 session working" and one power assertion.', 'pop-settings-awake', 'Tick it.', 'works', 'Controller.updateAwake; FeedTests keep awake.'),
  S('Also while a session waits for you: idle sessions count too, "awake  1 session open".', ['pop-settings-awake-open', 'term-pmset'], 'Tick the second row.', 'works', 'flow-test-0.1.13 10.2.'),
  S('The row says "a closed lid on battery still sleeps".', 'pop-settings-awake', 'Read it.', 'works', 'Grammar.settingsTab; flow-test-0.1.13 10.3.'),
 ]),
 dict(id='11', name='Reopen sessions after a restart', steps=[
  S('Turn on Reopen sessions after a restart: the app keeps the open sessions with their names and start options in restore.json, readable only by you.', 'pop-settings-restore', 'Tick it.', 'works', 'flow-test-0.1.13 11.1.'),
  S('After a restart, one notification names the sessions that were open, with Reopen; when a session was started with --dangerously-skip-permissions or --permission-mode bypassPermissions, the body adds that it runs without permission checks again, as before (0.1.20, ReopenNoticeTests); the end notice says the same. While it is unanswered the record from before the restart stays, so a relaunch within the hour offers the same sessions again.', 'notif-reopen', 'Click Reopen.', 'by hand', 'Controller.offerRestore; RestoreRecord.holdForOffer, ReopenFixTests theRecordStaysWhileTheRestartOfferIsUnanswered (c6b6588); flow-test-0.1.13 11.2 and 11.7.'),
  S('Reopen opens each session as it was started, with --remote-control where it had it, and the fallbacks, in the app picked under "Open sessions in": Terminal, iTerm or Ghostty. When some sessions cannot be reopened, one notification says how many and why, also when the others opened. Each script leaves a two line shell stub in its place, so a split of an iTerm window that Reopen opened gets a shell, not a "no such file" error (0.1.20, RestoreTests theScriptLeavesAShellStubInItsPlace).', 'term-reopen', 'Work on.', 'by hand', 'Reopen.script; ReopenApp.swift, Grammar.reopenAppRow, ReopenAppTests; ReopenWrite.notice, SettingsBytesTests aPartlySkippedReopenSaysHowManyAndWhy (f176c91); flow-test-0.1.13 11.3.'),
  S('With notifications off the Reopen row says so, as the same link as under Nudge; turned on again, the offer and the end notices come without a restart.', 'pop-settings-denied', 'Click the link.', 'works', 'Grammar.settingsTab; Notifier.refreshState and authorize (0.1.14).'),
  S('Turning it off deletes restore.json.', 'pop-settings', 'Untick it.', 'works', 'Controller.perform .toggle.'),
  S('A print run is never reopened; a start prompt is not sent again.', 'term-reopen', 'Nothing.', 'works', 'LaunchOptions; flow-test-0.1.13 11.6.'),
  S('The end notice also comes after a deliberate /exit in a window you keep.', 'notif-ended', 'Dismiss it.', 'friction', 'Controller.watchEnds has no working check; still open in 0.1.14 (flow-test-0.1.13 11.8).'),
 ]),
 dict(id='12', name='Update', steps=[
  S('The app never checks for updates (no network); a new version is found on the releases page or with brew outdated.', 'browser-release', 'Look on GitHub.', 'friction', 'By design (spec 16).'),
  S('brew upgrade --cask tokenpandadev/tap/tokenpanda quits and replaces the app.', 'term-brew-upgrade', 'Run it.', 'by hand', 'Casks/tokenpanda.rb, uninstall quit.'),
  S('From 0.1.20 a new build is notarised: its first open asks once, Cancel or Open, with no Open Anyway; the version line in Settings confirms what runs.', ['term-brew-upgrade', 'gk-open-brew'], 'Click Open.', 'works', 'flow-test-0.1.20-signed A3 to A5 (update in Finder from 0.1.19: one question, login item, notifications and settings kept). brew upgrade from a 0.1.19 cask is not driven yet.'),
  S('Settings, the entry and the records survive the update, and the installed script is brought up to date at launch.', 'pop-live', 'Nothing.', 'works', 'flow-test-0.1.13 12.4.'),
 ]),
 dict(id='13', name='Uninstall', steps=[
  S('Settings, Remove the status line entry puts the previous statusLine back exactly, or removes the key.', 'editor-restored', 'Click it.', 'works', 'Hook.uninstall; flow-test-0.1.13 13.1.'),
  S('A settings.json Install created is deleted on Remove; when it is a link whose file Install created, the file goes and the link stays.', 'term-settings-gone', 'Nothing.', 'works', 'Hook.uninstall resolves the link (0.1.14); test aDanglingLinkStaysALinkAfterRemoveInTheAppAndInTheScript. Until 0.1.13 the link went and the entry stayed in the file.'),
  S('Quit and move the app to the Bin.', 'finder-bin', 'Drag to the Bin.', 'works', 'privacy 9.'),
  S('Moved to the Bin without Remove: the script deletes its folder\'s session files that stopped changing over a minute ago, so the leftover stays small.', 'term-leftover', 'Nothing.', 'works', 'hook/statusline.sh cleanup line (0.1.13); flow-test-0.1.13 13.4 and 13.7.'),
  S('brew uninstall --zap runs remove.sh, which puts the previous status line back, the same way through a link (readlink -f), before the data folder goes. It writes settings.json to a temporary file beside it and renames it over, so a link stays a link and the mode stays, keeps the final line break and a byte order mark as they were, and when it cannot write, says the entry is still there and exits 1. From 0.1.20 the cask runs it with must_succeed: true, so brew stops with that error before the app and the data folder are removed, and a second zap finishes once the cause is gone (settings.json made readable and writable, or another writer done with it); when settings.json no longer holds the entry, the status line saved at install is copied beside it as statusline-before-tokenpanda.json (owner only, never over a file already there) and the zap says where, so the trash step does not take it (0.1.21, spec 25.78); the login item of the removed app can stay in macOS\'s list (flow-test-0.1.20-signed C3 to C5 and C7).', 'term-zap', 'Run it.', 'works', 'Casks/tokenpanda.rb, scripts/cask-test.sh (4fb36d1); HookSet remove script (0.1.14 for the link); SettingsBytesTests theZapWritesTheFileALinkPointsAtAndKeepsTheLink, aZapThatCannotWriteSaysTheEntryIsStillThereAndFails, theZapAddsNoFinalLineBreak (f176c91); flow-test-0.1.13 13.5. brew itself is by hand.'),
  S('Delete Application Support and the preferences file by hand; nothing else was created.', 'finder-bin', 'Delete two paths.', 'works', 'The cask\'s zap trash list.'),
  S('Settings, a settings.json that may still hold the entry but that the app cannot read (not valid JSON with the entry in it, a folder on the way closed, no read right): Remove stays offered, with no Install row for that folder, and the line under it says why before any click ("settings.json is not valid JSON; fix the file, then click Remove", "cannot open ~/.claude, on the way to settings.json; allow access, then click Remove"), with several settings folders the folder first. A refused Remove touches nothing and the line stands in for its error when the error met that folder, so the cause is said once; an error from another settings folder shows under it as well. With several folders Install names only the folders it can reach and puts the entry in each, going on past one that fails. A settings folder that links into a closed folder names that folder. The hook script, the saved entry and remove.sh stay. Once access is back or the file fixed, the line goes at the next feed tick or open. Copy a problem report says the same state ("the entry is there, settings.json is not valid JSON").', ['pop-settings-remove-failed'], 'Fix the file or allow access, click Remove.', 'works', 'Grammar.hookBlockedLine, HookStatus.blocked, ProblemReport.blockedState (0.1.21, spec 25.67, 25.68, 25.70); tests RemoveBlockedTests and AppBlockedTests (installReachesTheOtherFolderWhenTheFirstIsBlocked, aBlockInAnotherFolderLeavesTheErrorAlone, aSettingsFolderThatLinksIntoAClosedFolderNamesThatFolder; code review of 0.1.21, findings 1 to 3, 29edd02); VM run of 20.12.2026 at dbeccb6, P1 to P4, B5 and B2 (flow-test-0.1.21-final-dbeccb6.md). The fix round 6 changes (Install past a blocked folder, both lines, the linked folder) are not driven in a VM yet. Until 0.1.20 the row turned back into Install after a refused Remove (known limit F-109).'),
 ]),
 dict(id='14', name='VoiceOver and the keyboard', steps=[
  S('VoiceOver on the item says "tokenpanda, Weekly 28% used, ahead, resets Sunday 17:00".', 'desk-ultra', 'Listen.', 'by hand', 'ScreenBuilder.itemFigures; Controller.render: the image description, the button title and its label all carry "tokenpanda, " and the figures, since VoiceOver on macOS 27 read the image (956996c).'),
  S('The privacy sentence is one element, and each window, week and Mac figure is one sentence.', 'pop-voiceover', 'Read with VO keys.', 'works', 'AccessTests; flow-test-0.1.13 14.2.'),
  S('Tabs are radio buttons, settings checkboxes with values, Install, Remove, Quit and the notifications link buttons with press, the dim line under Remove its help and no stop of its own (0.1.21, spec 25.53); the Open sessions in pop-up says its choice ("Open sessions in Terminal"), and Copy a problem report is read without its copy mark.', 'pop-voiceover', 'Press Install.', 'by hand', 'LineView accessibility elements; Grammar.reopenAppRow and reportRow (0055e9e); AccessTests, ReopenAppTests thePopUpIsOneControlWithItsValue; test theRemoveButtonSaysItsDimLineAsHelp. VM run of 20.12.2026 at dbeccb6: the Settings walk heard each control as listed, no stop for the dim line under Remove (docs/proof/a11y-2026-12-20-dbeccb6.json; flow-test-0.1.21-final-dbeccb6.md N6).'),
  S('The Down key also stops on the price chip, the subagent chip and the totals line, each read as one line.', 'pop-live', 'Press Down through the token section.', 'works', 'Grammar.tokens, focusable chips and totals (0055e9e).'),
  S('The keyboard reaches every control: Down and Up, Left and Right, Space or Return; a thin accent ring shows where.', 'pop-keyboard', 'Press Down, then Space.', 'works', 'LineView.moveFocus; flow-test-0.1.13 14.4.'),
  S('After a click in the panel, or when the panel opens again, the ring is hidden and the focus stays where it was: the first Space or Return only brings the ring back there and presses nothing; the next one presses. After a new open the first arrow also only brings the ring back, scrolled into view, and the next one moves (0.1.21).', 'pop-keyboard', 'Click a row, then press Space twice.', 'works', 'LineView.moveFocus and panelClosed (0.1.20, e5c9b24; spec 24.73); test spaceAfterAClickOnATabOrAReopenPressesNothingUnseen; VM run of 04.12.2026 at e5c9b24, H25a to H25c, and of 05.12.2026 at 404d020, H25a and H25b: the first Space after a click or a reopen left settings.json and hook.sh unchanged, the second pressed Remove. Until then it pressed the hidden control (VM run of 04.12.2026 at 0b51f47, H25). The first arrow after a reopen: spec 25.50, test theFirstArrowAfterAReopenOnlyShowsTheRing; from 0.1.21 a control reads as focused for VoiceOver only while the ring shows, so that first arrow is a focus change VoiceOver follows (spec 25.73, test theFirstArrowAfterAReopenIsAFocusChangeVoiceOverFollows); VM run of 20.12.2026 at dbeccb6, the first Down after a reopen showed the ring on Copy, the second moved it (docs/proof/a11y-2026-12-20-dbeccb6.json); VoiceOver stayed on the header meanwhile (A21-1, friction).'),
  S('A held Space, Return or keypad Enter presses once: its key repeats do nothing. Held arrows repeat and walk the ring.', 'pop-keyboard', 'Hold Space for 3 s.', 'works', 'LineView.handleKey, called from Controller.handleKey with the event\'s isARepeat (0.1.20, 404d020; spec 24.74, code review CR5-1); test aHeldSpaceOrReturnPressesOnceAndNeverPastTheRing; VM run of 05.12.2026 at 404d020, CR51a to CR51c (Space and Return held 3 s after a click pressed nothing; held on Open at login and on Mac figures in the bar each flipped once) and F2 (held Down and Up walked the ring). The keypad Enter was not sent on its own (VNC sends Return).'),
  S('The key hints read clearly over white, at 4.5 to 1 or more.', 'pop-keyboard', 'Read them.', 'works', 'Tokens.quiet; AccessTests.'),
  S('Reduce motion: the popover opens without animation.', 'pop-live', 'Nothing.', 'works', 'Controller.swift, popover.animates.'),
  S('Down also stops on the key figures, and in a panel shorter than its lines the focused one is scrolled into view.', 'pop-small-settings', 'Press Down to the end.', 'works', 'LineView.focus scrollToVisible (0.1.14); flow-test-0.1.13 14.7.'),
  S('In a panel capped by a small screen VoiceOver reads every line, but before macOS 26 its outline is not shown on a line outside the visible part, since VoiceOver cannot ask the app to scroll there.', 'pop-small', 'Use the keyboard ring to scroll.', 'friction', 'Known limit of 0.1.14 (spec 1, testing.html section 5).'),
 ]),
]

GAPS = [
 dict(t='The 5h window shows a dead figure for Ultra accounts', steps='05.1 to 05.5, 04.4',
      why='Since 30 Oct every verified Ultra user sees a 5h figure that is not real: first a frozen percentage with live pace and possibly - - eyes and a nudge, then for good "Reset 00:10  no session since" under "Usage live". The panel contradicts itself on its main screen.',
      fix='Limits.apply (FeedReader.swift:23-38) drops every stored window whose key is missing from the feed it applies; apply only runs for a snapshot that carries rate_limits, so the first call of a session still changes nothing. Then limitsView (ScreenBuilder.swift:83) draws the fixed keys only while their record exists, with the empty weekly row kept. Max and Pro feeds carry five_hour and see no change. Two tests: a later feed without five_hour removes it; the first call without rate_limits keeps it.',
      size='about 6 lines and 2 tests'),
 dict(t='The weekly figure jumps between sessions', steps='03.7, 06.5',
      why='With several Claude Code sessions open, which is the normal case for this user, the item and the bar change every few seconds between 9% and 28%, and the week over week history records whichever value was last. The one number the app exists for is unreliable.',
      fix='In FeedReader.scan (FeedReader.swift:89-106) merge the rate_limits of every snapshot read in the scan instead of taking the newest file: per key, the latest resets_at, and for that reset the highest used_percentage (usage inside a window never goes down). Keep limits.asOf at the newest write. One test with two sessions writing 12 and 28.',
      size='about 12 lines and 1 test'),
 dict(t='VoiceOver and the keyboard cannot use any control', steps='14.3, 14.4',
      why='Install, the tabs, the section switch and every setting are drawn text with no role or action, and nothing takes keyboard focus. A VoiceOver or keyboard user cannot set up the feed at all. The style guide already specifies the roles.',
      fix='In LineView.rebuildHits give lines with an action an element of role button or checkbox (with its value) and an accessibilityPerformPress that calls onAction; make those elements the key view loop and draw the focus ring the style guide names; Space presses the focused one.',
      size='medium, LineView.swift and Controller.handleKey'),
 dict(t='Install from the Claude tab fails silently', steps='02.7',
      why='A settings.json the JSON reader refuses is common after a hand edit. The click does nothing visible where it was made, and the Settings error is cut before its reason.',
      fix='Pass hookError into LimitsView.noHook and draw it under the button, wrapped over two lines instead of cut (Grammar.swift:100-110, ScreenBuilder.swift:91).',
      size='small'),
 dict(t='Lines run past the popover edge', steps='02.8, 04.5',
      why='"one statusLine entry in ~/.claude/settings.json" and "Notifications are off for this app in System Settings" are cut mid word; the second is the only hint about why nudges never come.',
      fix='Shorten to fit 42 cells at the 5 cell indent ("one entry in ~/.claude/settings.json", "Notifications are off in System Settings") and make the notification note open System Settings, Notifications on a click.',
      size='two strings and one action'),
 dict(t='After a weekly reset the weekly reads "no session since" while sessions are open', steps='06.3',
      why='For the minutes between the reset and the next reply the main figure says no session ran, under "Usage live".',
      fix='The same drop as gap 1 covers it: when the feed comes without seven_day the stored one goes, and the weekly shows its empty row until the new week arrives. Better copy for that empty row: "new week starts with the next reply".',
      size='covered by gap 1, plus one string'),
 dict(t='brew uninstall --zap leaves Claude Code pointing at a deleted script', steps='13.5, 13.4',
      why='The user\'s own status line, chained inside the hook, disappears with the zap; without Remove first, session files pile up for ever.',
      fix='Make the cask zap safe: an uninstall script stanza that runs the app\'s own remove (a release build flag such as --remove-status-line that calls Hook.uninstall) before trashing. In the app, nothing else is needed.',
      size='small, a flag in main.swift and the cask'),
 dict(t='The first call reads "open Claude Code once" while sessions are open', steps='02.5',
      why='Right after setup, the user does what the screen says and the screen keeps saying it until the first reply.',
      fix='When sessions are open and none has replied yet, draw "waiting for the first reply" in both windows (ScreenBuilder.limitsView has the facts).',
      size='one condition, one string'),
 dict(t='The notification prompt comes at launch, out of context', steps='01.7, 04.1',
      why='It is the first thing a new user sees, before the popover explains anything.',
      fix='Ask when the user first opens the popover after the feed works, or on the first nudge that would fire; keep asking at once when the user ticks the row.',
      size='small, Controller.swift:124'),
 dict(t='No version anywhere in the app', steps='09.5, 12.3',
      why='A user cannot tell which build runs after an update or for a bug report.',
      fix='Add the version to the privacy line in Settings, "tokenpanda 0.1.7  no network calls", from CFBundleShortVersionString.',
      size='one line'),
 dict(t='Smaller ones', steps='03.4, 07.3, 10.3, 11.4, 13.2, 14.1, 14.5',
      why='The session tooltip is cut after "9 remo"; use elsewhere is invisible until a session runs; the keep awake row does not say a closed lid on battery still sleeps; the Reopen row does not say notifications are off; an empty settings.json stays after Remove; the spoken weekday is "sun"; the key hints fail contrast.',
      fix='Wrap the tooltip over two lines or drop the list price from it; keep the README line for use elsewhere; add "not with the lid closed on battery" under keep awake; show the notifications note under Reopen too; delete settings.json on Remove when the install created it; use the full weekday in labels; lift quiet to #8a8a8a or drop the hints.',
      size='small each'),
]

PAPPLE = [
 'Lint: python3 -I ~/Developer/apple-native/skills/apple-native/scripts/lint.py on the repository: 33 files, 0 errors, 0 warnings. It checks SwiftUI and Apple API usage; this app is AppKit drawn by hand, so most of what follows is outside its reach.',
 'HIG by eye on the screenshots: a menu bar extra with a template image that follows the light and dark menu bar, a transient popover anchored to it, Esc and Command Q, no Dock icon. The popover is a terminal grammar on purpose (SF Mono 12, block bars), consistent and calm; it does not use system controls, which is where the accessibility gaps come from. Text is cut at the edge in two places (gap 5).',
 'Accessibility: the item has a full spoken label. Inside the popover every line is static text: no button, tab or checkbox roles, no press action, no keyboard focus (gap 3). The style guide section 9 already specifies the right roles, so the code is behind its own spec. Contrast: text 13 to 1, dim 6 to 1, coral 5.5 to 1, key hints 2.1 to 1 (fails).',
 'Reduce motion: honoured (no popover animation). Reduce transparency and Increase contrast: the glass is an NSVisualEffectView, which the system adapts; the tint on top stays at 82 percent.',
 'Dynamic Type: macOS apps have no Dynamic Type; the popover is fixed at SF Mono 12 and ignores the macOS text size setting, while the style guide says text size follows the system monospace font. Friction, not a HIG violation.',
 'Notifications: asked at launch, not in context (gap 9). Permission denial is handled with a note, cut at the edge.',
]

LEFT_OUT = [
 'Gatekeeper on a clean account and across two releases: not walked; this Mac runs the local build. The steps follow the README and spec 17; spctl confirms the ad hoc build is rejected.',
 'Clicks in the running app: this session has no Accessibility or Screen Recording permission, so the popover could not be clicked or captured from the screen. Every screen state was rendered by the app itself (--snapshot, --live-snapshot and the ScreenBuilder harness), and the click paths were read from LineView and Controller. Open at login was not clicked.',
 'Notifications: the debug binary is not an app bundle, so the notifier is unavailable (it says so in Settings); the banner texts come from Controller.swift. The running 0.1.7 bundle was left alone.',
 'The user\'s real ~/.claude was never written. Hook install and remove ran on throwaway folders; the live runs used CFFIXED_USER_HOME on throwaway homes. The real data folder of the running app was only read.',
 'Light menu bar, a desktop Mac without a battery, an Intel Mac: not available in this run.',
]


def reach(SC, a, b):
    return f'href="{b}.html"' in SC[a]['body'] or f'"{b}.html"' in json.dumps(SC[a]['keys'])


def write_all(here, SC, flows):
    titles = {k: re.sub('<[^>]+>', '', v['title']).replace('&amp;', '&') for k, v in SC.items()}
    nsteps = sum(len(f['steps']) for f in flows)
    cnt = {'works': 0, 'friction': 0, 'broken': 0, 'by hand': 0}
    for f in flows:
        for i, st in enumerate(f['steps']):
            st['n'] = str(i + 1)
            cnt[st['now']] += 1
            prev = f['steps'][i - 1]['screens'] if i else None
            st['walk'] = 'start' if not prev else ('click' if any(reach(SC, p, st['screens'][0]) for p in prev) or st['screens'][0] in prev else 'next')
    fl = [{'id': f['id'], 'name': f['name'], 'steps': [{k: s[k] for k in ('n', 'text', 'screens', 'do', 'now', 'ev', 'walk')} for s in f['steps']]} for f in flows]
    (here / 'flows.js').write_text('window.FLOWS = ' + json.dumps(fl, indent=1) + ';\nwindow.TITLES = ' + json.dumps(titles, indent=1) + ';\n')

    # index
    areas = {}
    for k, v in SC.items():
        areas.setdefault(v['area'], []).append(k)
    cards = ''.join(
        f'<li><a class="fl" href="walk.html?f={f["id"]}"><b>{f["id"]} {f["name"]}</b><span>{len(f["steps"])} steps: '
        f'{sum(s["now"] == "works" for s in f["steps"])} work, {sum(s["now"] == "friction" for s in f["steps"])} friction, {sum(s["now"] == "broken" for s in f["steps"])} broken</span>'
        f'<span class="go">Walk this flow</span></a></li>' for f in flows)
    secs = ''.join(f'<section><h3>{a} <span>{len(ids)}</span></h3><ul>' + ''.join(f'<li><a href="screens/{i}.html">{SC[i]["title"]}</a><span>{i}</span></li>' for i in ids) + '</ul></section>' for a, ids in areas.items())
    (here / 'index.html').write_text(f'''<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>tokenpanda wireframes</title><link rel="stylesheet" href="wire.css"><style>
body{{padding:32px 16px 64px}} main{{max-width:1080px}} h1{{color:var(--ink);font-size:22px;margin:0 0 6px}} h2{{color:var(--ink);font-size:15px;margin:32px 0 10px}}
h3{{color:var(--ink);font-size:13px;margin:18px 0 6px}} h3 span{{color:var(--marker);font-weight:400}} p{{max-width:720px}}
ul{{list-style:none;padding:0;margin:0}} .flows{{display:grid;grid-template-columns:repeat(auto-fill,minmax(300px,1fr));gap:10px}}
.fl{{display:flex;flex-direction:column;gap:4px;background:var(--card);border-radius:12px;padding:14px 16px;box-shadow:var(--card-sh)}} .fl b{{color:var(--ink)}}
.fl .go{{color:var(--accent);font-weight:600;font-size:11.5px;margin-top:4px}} section li{{display:flex;gap:10px;padding:3px 0;border-bottom:1px solid var(--line)}}
section li a{{color:var(--ink)}} section li span{{color:var(--marker);font-size:11px;margin-left:auto}}
.cols{{columns:2 360px;column-gap:28px}} section{{break-inside:avoid}}
</style></head><body><main>
<h1>tokenpanda wireframes</h1>
<p>tokenpanda as it is built (main at 274b15c, 0.1.15), every screen and state the user flows touch, on a 1280 by 800 desktop with the menu bar and the popover. {len(SC)} screens, {len(flows)} flows, {nsteps} steps tested against the real app: {cnt["works"]} work, {cnt["friction"]} with friction, {cnt["broken"]} broken.
Controls that lead somewhere are links; the popover keys work too (Esc, Tab, Shift Tab, m, p, s). Other outcomes and other starts are dashed targets: press h on any screen to show them and outline every link. Coral notes name friction on a screen, grey notes say how it works and where in the code. flow-test.md keeps the first flow test (0.1.7) with its gap list, under the steps as of 0.1.14; the flows as text and diagrams in flows/.</p>
<h2>Flows</h2><ul class="flows">{cards}</ul>
<h2>Every screen</h2><div class="cols">{secs}</div>
</main></body></html>
''')

    # walk
    (here / 'walk.html').write_text('''<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Walk a flow</title><link rel="stylesheet" href="wire.css"><style>
body{padding:16px}.wrap{display:flex;gap:16px;align-items:flex-start}
.stage{width:960px;height:600px;flex:none;border-radius:12px;overflow:hidden;box-shadow:var(--card-sh);background:var(--desk)}
.stage iframe{width:1280px;height:800px;border:0;transform:scale(.75);transform-origin:0 0}
.side2{flex:1;min-width:280px;max-width:440px;background:var(--card);border-radius:12px;box-shadow:var(--card-sh);padding:16px;display:flex;flex-direction:column;gap:10px;max-height:calc(100vh - 32px);overflow:auto}
.side2 h1{font-size:15px;color:var(--ink);margin:0}.cur{border:1.5px solid var(--bar2);border-radius:8px;padding:10px 12px;display:flex;flex-direction:column;gap:6px}
.cur b{color:var(--ink)}.steps{list-style:none;padding:0;margin:0}.steps li{padding:4px 6px;border-radius:4px;font-size:11.5px;cursor:pointer;display:flex;gap:8px}
.steps li.on{background:var(--soft);color:var(--ink)}.steps li span:first-child{width:22px;flex:none;color:var(--marker)}
.steps li span.st{width:56px;flex:none;color:var(--marker)}.steps li span.st.friction{color:var(--ink);font-weight:600}.steps li span.st.broken{color:var(--accent);font-weight:600}
.nav2{display:flex;gap:8px;align-items:center}.where{font-size:11px;color:var(--marker)}
.now{font-weight:600}.now.friction{color:var(--ink)}.now.broken{color:var(--accent)}
@media (max-width:1300px){.wrap{flex-direction:column}.stage{width:100%;max-width:960px;height:auto;aspect-ratio:1280/800}}
</style></head><body>
<div class="wrap"><div class="stage" id="stage"><iframe id="fr" title="Wireframe"></iframe></div>
<div class="side2"><div class="nav2"><a class="btn" href="index.html">All flows</a><span class="sp"></span><a class="btn" id="prev">Back</a><a class="btn pri" id="next">Next</a></div>
<h1 id="ft"></h1><div class="cur" id="cur"></div><div class="where" id="where"></div><ul class="steps" id="steps"></ul></div></div>
<script src="flows.js"></script><script>
(function(){
  var q=new URLSearchParams(location.search),fid=q.get('f')?q.get('f'):'01',fl=FLOWS.filter(function(f){return f.id===fid}),flow=fl.length?fl[0]:FLOWS[0];
  var seq=[];flow.steps.forEach(function(s,si){s.screens.forEach(function(sc,k){seq.push({si:si,sc:sc,k:k,of:s.screens.length})})});
  var si0=parseInt(q.get('s')?q.get('s'):'0',10);var i=Math.min(isNaN(si0)?0:si0,seq.length-1);
  document.getElementById('ft').textContent=flow.id+' '+flow.name;
  var fr=document.getElementById('fr'),stage=document.getElementById('stage');
  function fit(){var w=stage.clientWidth;fr.style.transform='scale('+(w/1280)+')';stage.style.height=(w*800/1280)+'px'}
  window.addEventListener('resize',fit);
  function esc(t){var d=document.createElement('div');d.textContent=t;return d.innerHTML}
  function show(){
    var it=seq[i],s=flow.steps[it.si];
    fr.src='screens/'+it.sc+'.html?hot=1';
    document.getElementById('cur').innerHTML='<b>Step '+s.n+(it.of>1?', screen '+(it.k+1)+' of '+it.of:'')+'</b><span>'+esc(s.text)+'</span>'+
      '<span class="note">Do: '+esc(s.do)+'</span><span class="note">In the real app: <span class="now '+s.now+'">'+s.now+'</span>. '+esc(s.ev)+'</span>'+
      '<span class="note">Screen: '+esc(TITLES[it.sc]?TITLES[it.sc]:it.sc)+' ('+it.sc+')</span>';
    var ul=document.getElementById('steps');ul.innerHTML='';
    flow.steps.forEach(function(st,si){var li=document.createElement('li');li.className=si===it.si?'on':'';
      li.innerHTML='<span>'+st.n+'</span><span class="st '+st.now+'">'+st.now+'</span><span>'+esc(st.text)+'</span>';
      li.onclick=function(){for(var j=0;j<seq.length;j++){if(seq[j].si===si){i=j;show();break}}};ul.appendChild(li)});
    history.replaceState(null,'','?f='+flow.id+'&s='+i);
    document.getElementById('prev').style.visibility=i>0?'visible':'hidden';
    document.getElementById('next').textContent=i<seq.length-1?'Next':'Done';
    document.getElementById('where').textContent='';
    fit();
  }
  document.getElementById('prev').onclick=function(){if(i>0){i--;show()}};
  document.getElementById('next').onclick=function(){if(i<seq.length-1){i++;show()}else location.href='index.html'};
  document.addEventListener('keydown',function(e){if(e.key==='ArrowRight'){document.getElementById('next').click()}if(e.key==='ArrowLeft'){document.getElementById('prev').click()}});
  window.addEventListener('message',function(e){if(e.data&&e.data.wireScreen&&e.data.wireScreen!==seq[i].sc){document.getElementById('where').textContent='You clicked through to: '+(TITLES[e.data.wireScreen]?TITLES[e.data.wireScreen]:e.data.wireScreen)+'. Next goes on with the flow.'}});
  show();
})();
</script></body></html>
''')

    # flows/flows.md and one Mermaid file per flow
    fd = here / 'flows'
    fd.mkdir(exist_ok=True)
    written = []
    md = ['# tokenpanda user flows, as built', '',
          'Brought to 0.1.15 (4.11.2026, main at 274b15c; the screens draw 0.1.15 too). Each flow as numbered steps; the screens are in ../screens, the walk in ../walk.html, the results in ../flow-test.md. One Mermaid diagram per flow sits next to this file.', '']
    for f in flows:
        slug = re.sub(r'[^a-z0-9]+', '-', f['name'].lower()).strip('-')
        name = f'{f["id"]}-{slug}.mmd'
        md += [f'## {f["id"]} {f["name"]}', '', f'Diagram: {name}', '']
        md += [f'{s["n"]}. {s["text"]}' for s in f['steps']] + ['']
        lines = ['flowchart TD', '  classDef works fill:#1d2029,stroke:#555b68,color:#eceef1;',
                 '  classDef friction fill:#262a34,stroke:#eceef1,stroke-width:2px,color:#eceef1;',
                 '  classDef broken fill:#1d2029,stroke:#d77757,stroke-width:2px,color:#d77757;',
                 '  classDef byhand fill:#1d2029,stroke:#eceef1,stroke-width:1px,stroke-dasharray:4 3,color:#eceef1;']
        for s in f['steps']:
            words, out, cur = s['text'].replace('"', "'").split(), [], ''
            for w in words:
                if len(cur) + len(w) > 46:
                    out.append(cur)
                    cur = w
                else:
                    cur = (cur + ' ' + w).strip()
            out.append(cur)
            lines.append(f'  S{s["n"]}["{s["n"]}. ' + '<br/>'.join(out) + f'<br/><i>{s["now"]}</i>"]:::{s["now"].replace(" ", "")}')
        for a, b2 in zip(f['steps'], f['steps'][1:]):
            lines.append(f'  S{a["n"]} --> S{b2["n"]}')
        (fd / name).write_text('\n'.join(lines) + '\n')
        written.append(name)
    (fd / 'flows.md').write_text('\n'.join(md))
    prune(fd, '*.mmd', written)   # written first; stale diagrams go after, none when no flow was written

    # flow-test.md
    t = ['# Flow test of tokenpanda as built (31.10.2026)', '',
         'Product: main at 4ca4160, release 0.1.7, the running app on this Mac is the same build. No app code was changed for this test.', '',
         'Method: the product read first (README, CHANGELOG, docs/spec.html, styleguide.html, privacy.html, every file in Sources/ and Tests/, the scripts, the cask), then the flows written as numbered steps (flows/), then every step checked twice:', '',
         '1. In the real app. swift build and the 97 tests pass with the Command Line Tools (DEVELOPER_DIR, the Xcode licence is not accepted on this Mac). The debug binary ran against throwaway homes (CFFIXED_USER_HOME) with crafted status line feeds, rendering its own tabs with --live-snapshot (live-<name>); --snapshot rendered the fixtures (fixtures/<name>); a harness linked against the debug objects rendered crafted inputs through ScreenBuilder, Grammar and SnapshotWriter (states/<name>) and ran the real Hook install, hook script and uninstall on throwaway folders (hookrun). The real data folder of the running 0.1.7 was read, never written. Screenshots were looked at one by one and are not kept in the repository.',
         '2. In the wireframes: every screen of the step exists, and the step can be reached from the step before by a click or a key, or by a dashed target for another outcome or another start (press h, or walk mode, shows them). "click" below means reachable that way, "next" means the walk moves on with Next, "start" is the first step of a flow.',
         '', '## Counts', '',
         f'1. Flows: {len(flows)}. Steps: {nsteps}.',
         f'2. In the real app: {cnt["works"]} work, {cnt["friction"]} friction, {cnt["broken"]} broken.',
         f'3. In the wireframes: {nsteps} of {nsteps} steps drawn; {sum(s["walk"] == "click" for f in flows for s in f["steps"])} reached by a click or key from the step before, {sum(s["walk"] == "start" for f in flows for s in f["steps"])} flow starts, {sum(s["walk"] == "next" for f in flows for s in f["steps"])} reached with Next.',
         f'4. Screens: {len(SC)}, a 1280 by 800 desktop with the menu bar, the popover at its real 380 point width and 16 point lines.', '',
         '## The 5 hour window for Ultra, exactly', '',
         'What happened: on 30 Oct 2026 Anthropic removed the 5 hour window for verified Ultra accounts; Max and Pro keep it. The status line feed stopped carrying rate_limits.five_hour for those accounts. On this Mac the ten live session files carry seven_day only, and limits.json still holds five_hour used 1, resetsAt 31 Oct 00:10, previousResetsAt 30 Oct 19:10, next to a fresh seven_day (asOf 11:11 today).',
         '',
         'Why it sticks: Limits.apply (Sources/Feed/FeedReader.swift:23-38) loops over the keys the feed carries and never removes one it does not carry, and the result is persisted to limits.json. ScreenBuilder.windowView (Sources/UI/ScreenBuilder.swift:60-79) only reaches mode .absent (line 62) when no record exists, so once a five_hour record was ever stored it is drawn for good. Staleness is judged by limits.asOf (line 69), which the weekly keeps fresh, so the old 5h record is never shown as stale.',
         '',
         'What an Ultra user saw and sees:',
         '1. 30 Oct, from the last five_hour feed until its reset at 00:10: the last 5h percentage as if live, with a running countdown, a moving tick, a status word and a projection computed from a figure that no longer changes (an example figure, the last one on this Mac was 1%; states/ultra-evening: "63% used, Resets 00:10 in 2h 40m, Over pace  limit 22:50 at this rate"; states/ultra-late at 23:58: "Ahead  66% by reset at this rate, 185% an hour left"). The real binary does the same: live-ultra-day1 kept five_hour 63 through 50 s of feeds without it.',
         '2. If that last figure was 100: the panda\'s - - eyes and "5h limit reached" in the spoken label until 00:10 (ScreenBuilder.swift:292-299), and a "5h window ends in 15 min" nudge can fire at 23:55 (Controller.swift:420-424).',
         '3. From 00:10 on, today and every day after: "5h window", an empty bar, "Reset 00:10  no session since", under the header "Usage live  Mac live" with open sessions listed below (live-ultra-today, the exact state of this Mac). The clock has no day, so it reads as today.',
         '4. A new Ultra user, whose feed never carried five_hour, sees "5h window", an empty bar, "not in the last feed", for good.',
         '',
         'The smallest correct fix, in two parts:',
         '1. Sources/Feed/FeedReader.swift, Limits.apply, at the start of the function: `for key in windows.keys where rateLimits[key] == nil { windows.removeValue(forKey: key) }`. apply runs only for a snapshot that carries rate_limits (FeedReader.swift:98 and :101), so the first call of a session, which has none, still changes nothing, as the spec requires. The Anthropic doc quoted in spec 3 already says "Each window may be independently absent, and Claude Code drops a window once its resets_at time passes". The next scan writes limits.json without five_hour; the nudge, the eyes and the label stop at once because they read the same record.',
         '2. Sources/UI/ScreenBuilder.swift line 83: draw a fixed key only while its record exists: `var views = keys.filter { limits.windows[$0] != nil }.map { ... }`, and when that leaves nothing, the weekly as .absent. Ultra users then see the weekly alone; without part 2 they see the existing honest mark, an empty bar with "not in the last feed".',
         'Kept for plans that still send it: a Max or Pro feed carries five_hour on every call after the first, so apply keeps setting it and the section stays exactly as today (live-max). Tests to add in FeedTests: a feed with seven_day only after one with both removes five_hour; a first call without rate_limits after that keeps seven_day; the stored record of a Max feed survives. The same change also ends gap 6, the weekly "no session since" after a reset.',
         '']
    for f in flows:
        t += [f'## {f["id"]} {f["name"]}', '']
        for s in f['steps']:
            t.append(f'{s["n"]}. {s["now"]}. {s["text"]} Screens: {", ".join(s["screens"])}. Do: {s["do"]} Evidence: {s["ev"]} Wireframe: {s["walk"]}.')
        t.append('')
    t += ['## Gaps, by user impact', '', 'Each with the smallest fix found and its size.', '']
    for i, g in enumerate(GAPS, 1):
        t += [f'{i}. {g["t"]} (steps {g["steps"]})', f'   Why it matters: {g["why"]}', f'   Fix: {g["fix"]}', f'   Size: {g["size"]}.', '']
    t += ['## Apple standards (P-APPLE)', ''] + [f'{i}. {x}' for i, x in enumerate(PAPPLE, 1)] + ['']
    t += ['## Left out or read from the code', ''] + [f'{i}. {x}' for i, x in enumerate(LEFT_OUT, 1)] + ['']
    text = '\n'.join(t)
    for ch in ['—', '–', '·', '|']:
        assert ch not in text, f'forbidden character {ch!r} in flow-test.md'
        assert ch not in '\n'.join(md), f'forbidden character {ch!r} in flows.md'
    (here / 'flow-test.md').write_text(text)
