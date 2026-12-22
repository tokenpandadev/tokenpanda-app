// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
// The parts of launch, of opening and closing the panel and of the Mac sample that need no AppKit, taken out of
// Controller.swift so the tests can run them through the seams (0.1.21, spec 25.12, 25.13, 25.26, 25.41).
import AppKit
import Feed
import MacStats

extension Rules {
    /// The seconds between two runs of each reader.
    struct Timers: Equatable {
        let feed: Double, mac: Double, transcripts: Double
    }

    /// How often each reader runs: the feed every 5 s either way, the Mac every 2 s open and 10 s closed, the
    /// transcripts every 10 s open and 300 s closed.
    static func timers(open: Bool) -> Timers {
        Timers(feed: 5, mac: open ? 2 : 10, transcripts: open ? 10 : 300)
    }
}

extension Controller {
    /// Launch without AppKit, in its order; ui makes the status item and the popover at the point it always did.
    func launch(ui: () -> Void) {
        Settings.register()
        weeks = WeekRecords.load(from: places.weeksFile)
        ui()
        readHookStatus()
        // only while an entry is installed: after Remove deleted the folder, a launch leaves it deleted (0.1.19)
        hook.prepareSessionsFolder()
        // an entry installed by an earlier version gets its remove script now, so brew's zap needs no click first
        noteRemoveScript(hook.writeRemoveScriptError())
        // an entry installed by an earlier version gets the current script, its chained command kept
        hook.refreshScripts()
        notifier.onReopen = { [weak self] in self?.reopen() }
        notifier.onReopenEnded = { [weak self] id in self?.reopenEnded(id) }
        notifier.onOpenPanel = { [weak self] in self?.openPanelFromNotification() }
        Reopen.removeLeftovers(in: places.reopenDir, now: Date())        // scripts a cancelled prompt left
        // and those of 0.1.18 and earlier
        Reopen.removeLeftovers(in: Reopen.tempFolder(environment: places.environment), now: Date())
        offerRestore(now: Date())   // before the first scan, which writes this boot's record over the last one
        notifier.refreshState()   // no prompt at launch: the first nudge that is due asks
        startFeedWatch()
        startTimers(open: false)
    }

    /// The panel opens: the bookkeeping around show, which draws and shows the popover.
    func panelOpens(show: () -> Void) {
        login = Self.loginStatus(seams.login())
        // a settings folder made since the last look
        if folderClock.due(now: Date(), force: true) { refreshFolders() }
        // a settings.json made or changed since the last feed tick (every 5 s, slower when macOS naps the app) shows at
        // this open, not one tick later (VM test 01.12.2026, A5: the line stayed old after the file was made)
        if hookStatusMayHaveMoved() { readHookStatus() }
        repeatOfferIfDue()
        // a change in System Settings shows at once; a question an earlier launch left open is asked again here
        notifier.refreshState(askIfOpen: true) { [weak self] in self?.render() }
        show()
        startTimers(open: true)
    }

    /// The panel closed: the last screen and the copied line go, the timers go back to the closed cadence; hide takes
    /// the key monitor away.
    func panelCloses(hide: () -> Void) {
        lastScreen = nil
        reportCopied = nil
        lineView.panelClosed()
        hide()
        startTimers(open: false)
    }

    /// Whether the panel shows, through the seam; the popover in the app.
    var panelShown: Bool { seams.panelShown?() ?? popover.isShown }

    func closePanel() {
        if let close = seams.closePanel { close() } else { popover.performClose(nil) }
    }

    func openPanel() {
        if let open = seams.openPanel { open() } else { togglePopover() }
    }

    /// The running Claude Code sessions, from their session files.
    func liveNow() -> [LiveSession] { LiveSession.read(settingsFolders: folders, running: seams.sessionRuns) }

    /// The hog step of a sample: a new hog process starts its clock, the same one keeps it, none clears it. The hog is
    /// timed by the clock, so the rule holds at the 2 s and the 10 s cadence alike.
    static func hogStep(pid: Int32?, since: Date?, hog: Int32?, now: Date) -> (pid: Int32?, since: Date?) {
        guard let h = hog else { return (nil, nil) }
        return h == pid ? (pid, since) : (h, now)
    }

    /// The Mac warning: memory pressure at the warn level or above, or one process over the hog line long enough.
    static func warns(mac: MacSample?, hogSince: Date?, now: Date) -> Bool {
        guard let m = mac else { return false }
        let hog = hogSince.map { now.timeIntervalSince($0) >= Rules.hogSustained } ?? false
        return m.pressureLevel >= Rules.pressureWarn || hog
    }

    /// tokenpanda --remove-status-line: Remove, as the Settings row does, in every settings folder of the places given.
    /// The text to print and the exit code; main.swift prints and exits.
    static func removeStatusLine(places: AppPlaces) -> (text: String, code: Int32) {
        let folders = ConfigFolders.find(home: places.home, environment: places.environment)
        let hook = HookSet(folders: folders, dataDir: places.dataDir, home: places.home)
        let had = zip(hook.hooks, hook.targets).filter { h, _ in
            let st = h.status(); return st.installed || st.scriptMissing
        }.map(\.1)
        do {
            try removeEverywhere(hook)
            return (had.isEmpty ? "tokenpanda: no status line entry of tokenpanda's found"
                                : "tokenpanda: status line entry removed from " + had.joined(separator: ", "), 0)
        } catch {
            return ("tokenpanda: " + ((error as? HookError)?.description ?? error.localizedDescription), 1)
        }
    }
}
