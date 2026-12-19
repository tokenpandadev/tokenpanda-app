// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
// Session restore: the offer after a restart, the end notice, and Reopen. Split from Controller.swift so the class body
// stays within its length rule; the state it uses lives in Controller.
import AppKit
import os
import Text
import Feed

extension Controller {
    /// How a running session was started, by process: its id and its launch.
    typealias Launched = (id: String, launch: RestoreRecord.Launch)

    // MARK: session restore

    /// At launch: when the record was written before this boot, one notification offers the sessions that were open then.
    func offerRestore(now: Date) {
        guard Settings.bool(Settings.restoreSessions) else { return }
        let record = RestoreRecord.load(from: places.restoreFile)
        guard let boot = seams.bootTime(), let lost = record?.lost(bootTime: boot, now: now), !lost.isEmpty else {
            return
        }
        pendingReopen = lost
        restoreOfferedAt = now
        restoreLog.info("restore: \(lost.count, privacy: .public) sessions were open before this boot")
        let n = lost.count
        let names = SessionNames.list(lost.map(\.label), named: Set(lost.compactMap(\.name)))
        Task { @MainActor in
            // right after login the notification centre may not show anything yet: wait a little, and for the network,
            // which Remote Control needs when the sessions start
            try? await Task.sleep(for: .seconds(seams.waits.restoreSettle))
            await Self.waitForNetwork(timeout: seams.waits.restoreNetwork, check: seams.hasNetwork)
            await notifier.authorize()
            restoreLog.info("restore: posting the offer")
            let app = ReopenApp.current(found: seams.installed).title
            let o = (title: "\(n) Claude Code session\(n == 1 ? " was" : "s were") open before the restart",
                     body: "\(names). Reopen opens \(n == 1 ? "it" : "each") in \(app) as \(n == 1 ? "it was" : "they were") started."
                        + (ReopenNotice.offerNote(lost).map { " " + $0 } ?? ""),
                     id: "reopen-\(Int(boot.timeIntervalSince1970))")
            offer = o
            notifier.post(title: o.title, body: o.body, id: o.id, category: Notifier.reopenCategory)
            offerRepeat.didPost()
        }
    }

    /// The first open of the panel after the restart notice: said once more, with the same id, so a notice that went under
    /// macOS's "Login Item Added" banner at login comes up again while the user looks (0.1.19, flow test 11.2).
    func repeatOfferIfDue() {
        guard offerRepeat.panelOpened(pending: !pendingReopen.isEmpty), let o = offer else { return }
        restoreLog.info("restore: the offer once more, at the first panel open")
        notifier.post(title: o.title, body: o.body, id: o.id, category: Notifier.reopenCategory)
    }

    /// A click on the restore or end notification itself: the panel opens, nothing starts (only Reopen starts sessions).
    func openPanelFromNotification() {
        seams.activate()
        _ = offerRepeat.panelOpened(pending: true)   // the notice was just seen and clicked: no repeat of it now
        if !panelShown { openPanel() }
    }

    /// Whether an interface other than loopback is up, running and has an address, read with getifaddrs.
    /// It reads the interfaces' state and opens no connection.
    static func hasNetworkAddress() -> Bool {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else { return false }
        defer { freeifaddrs(list) }
        for p in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let flags = Int32(p.pointee.ifa_flags)
            guard flags & IFF_UP != 0, flags & IFF_RUNNING != 0, flags & IFF_LOOPBACK == 0, let addr = p.pointee.ifa_addr else { continue }
            if isNetwork(flags: flags, address: address(addr)) { return true }
        }
        return false
    }

    /// One interface's address as the network rule reads it.
    enum InterfaceAddress: Equatable {
        case v4(UInt32)          // the address, host order
        case v6(UInt8, UInt8)    // its first two bytes
        case other
    }

    static func address(_ addr: UnsafeMutablePointer<sockaddr>) -> InterfaceAddress {
        switch Int32(addr.pointee.sa_family) {
        case AF_INET:
            let v4 = addr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr.s_addr }
            return .v4(UInt32(bigEndian: v4))
        case AF_INET6:
            let v6 = addr.withMemoryRebound(to: sockaddr_in6.self, capacity: 1) { $0.pointee.sin6_addr }
            return .v6(v6.__u6_addr.__u6_addr8.0, v6.__u6_addr.__u6_addr8.1)
        default:
            return .other
        }
    }

    /// Whether one interface reaches a network: up, running and not loopback, with an address that is not self
    /// assigned.
    nonisolated static func isNetwork(flags: Int32, address: InterfaceAddress?) -> Bool {
        guard flags & IFF_UP != 0, flags & IFF_RUNNING != 0, flags & IFF_LOOPBACK == 0, let address else {
            return false
        }
        switch address {
        // a self assigned address (169.254.x.x) means no network answered
        case .v4(let a): return a >> 16 != 0xA9FE
        // a link local address (fe80::) alone reaches nothing
        case .v6(let b0, let b1): return !(b0 == 0xfe && b1 & 0xc0 == 0x80)
        case .other: return false
        }
    }

    /// Returns once the Mac has a network address, checked every 2 s, or after the timeout.
    static func waitForNetwork(timeout: TimeInterval, check: () -> Bool) async {
        let end = Date().addingTimeInterval(timeout)
        while !check(), Date() < end { try? await Task.sleep(for: .seconds(2)) }
    }

    /// Each scan while the setting is on: the open sessions go into the record, written only when the set of ids changes.
    func recordSessions(now: Date, live given: [LiveSession]? = nil) {
        guard Settings.bool(Settings.restoreSessions) else { return }
        let live = given ?? liveSessions.read(settingsFolders: folders, running: seams.sessionRuns)
        // the launches of the last scan: a session that is gone now drops out of readLaunches, its options stay here for watchEnds
        let before = launches
        readLaunches(live)
        var byId: [String: RestoreRecord.Launch] = [:]
        for (_, v) in launches { byId[v.id] = v.launch }
        var r = restore ?? RestoreRecord(lastScan: now)
        r.apply(feedState.sessions, launches: byId, now: now)
        restore = r
        // written when a session comes or goes, or a name, the options or the settings folder change, and every few
        // minutes for the last scan alone, which the offer after a restart goes by
        let key = r.saveKey
        if !RestoreRecord.holdForOffer(pending: !pendingReopen.isEmpty, offeredAt: restoreOfferedAt, now: now),
           RestoreRecord.shouldSave(key: key, savedKey: restoreSaved, lastScan: r.lastScan, savedScan: restoreSavedAt) {
            restoreSaved = key; restoreSavedAt = r.lastScan; r.save(to: places.restoreFile)
        }
        watchEnds(live, now: now, launchesBefore: before)
    }

    /// Reads the start options of each session process not seen before, once per process; the name is read every time,
    /// as /rename changes it.
    func readLaunches(_ live: [LiveSession]) {
        var next: [Int32: Launched] = [:]
        for s in live {
            var options = launches[s.pid]?.launch.options
            if launches[s.pid]?.id != s.sessionId || options == nil {
                let read = seams.arguments(s.pid).flatMap { LaunchOptions.keptNoting(fromArguments: $0) }
                options = read?.options
                // an inline JSON value can hold a key or a token: never kept, only its option's name is logged
                if let d = read?.dropped, !d.isEmpty {
                    restoreLog.info("restore: left out \(d.count, privacy: .public) start options given as inline JSON (\(d.joined(separator: " "), privacy: .public))")
                }
            }
            next[s.pid] = (s.sessionId, RestoreRecord.Launch(name: s.name, options: options, configDir: s.settingsFolder))
        }
        launches = next
    }

    /// A session that ended while its window stays open gets one notification with its name and a Reopen button.
    func watchEnds(_ live: [LiveSession], now: Date, launchesBefore: [Int32: Launched] = [:]) {
        let gone = sessionWatch.apply(live) { seams.parent($0) }
        for w in gone {
            guard let parent = w.parent,
                  let e = endedEntry(w, now: now, launchesBefore: launchesBefore) else { continue }
            Task { @MainActor in await noticeIfWindowStays(e, parent: parent, now: now) }
        }
    }

    /// The record entry for a session that ended, with its start options and name as last seen.
    func endedEntry(_ w: SessionWatch.Watched, now: Date,
                    launchesBefore: [Int32: Launched]) -> RestoreRecord.Entry? {
        let entry = restore?.entries.first { $0.id == w.sessionId } ?? w.folder.map {
            RestoreRecord.Entry(id: w.sessionId, folder: $0, transcript: nil, lastSeen: now, name: w.name)
        }
        guard var e = entry else { return nil }
        // a session that ended before its first status line write is not in the record yet: its start options come
        // from the process read of the last scan (VM test 05.11: it came back with its name only)
        if let l = launchesBefore.values.first(where: { $0.id == w.sessionId }) {
            if e.options == nil { e.options = l.launch.options }
            if e.configDir == nil { e.configDir = l.launch.configDir }
        }
        if let n = w.name { e.name = n }
        return e
    }

    /// After a moment, while the window's shell still runs and the session has not come back, one notification.
    func noticeIfWindowStays(_ e: RestoreRecord.Entry, parent: Int32, now: Date) async {
        // a closed window takes its shell with it a moment later; a shutdown closes them all
        try? await Task.sleep(for: .seconds(seams.waits.endedSettle))
        guard seams.isRunning(parent), !liveNow().contains(where: { $0.sessionId == e.id }) else { return }
        let id = "ended-\(e.id)-\(Int(now.timeIntervalSince1970))"
        endedEntries[id] = e
        restoreLog.info("restore: a session ended while its window stays open")
        let at = now.formatted(date: .omitted, time: .shortened)
        // the app the window is in, found from the shell's parents: it need not be the one Reopen opens in
        let window = seams.windowApp(parent).map { "Its \($0.title) window" } ?? "Its window"
        let body = ReopenNotice.endedBody(at: at, window: window, options: e.options)
        notifier.postAsking(title: "\(e.label) ended", body: body, id: id, category: Notifier.endedCategory)
    }

    /// Reopen on an end notification: that one session, as it was started.
    func reopenEnded(_ notificationId: String) {
        guard let e = endedEntries.removeValue(forKey: notificationId) else { return }
        guard !liveNow().contains(where: { $0.sessionId == e.id }) else { return }
        openSessions([e])
    }

    /// Reopen: one .command file per session in a private folder under the data folder, opened in the picked app
    /// (Terminal, iTerm or Ghostty) through Launch Services so no Automation permission is needed. Each file puts a
    /// plain shell stub in its own place when it runs, so a split of an iTerm window gets a shell; scripts that never ran
    /// go after ten minutes and stubs after 30 days, at the next Reopen or launch, and all by the zap with the data folder.
    func reopen() {
        // a session already open again, from a terminal window or an earlier click, is not opened a second time
        let pick = RestoreRecord.toReopen(pendingReopen, live: liveNow(),
                                          feeding: feedState.sessions.map(\.snapshot.sessionId))
        let entries = pick.entries
        pendingReopen = []
        restoreLog.info("reopen: \(entries.count, privacy: .public) of the offered sessions, the others are open already")
        restoreLog.info("reopen: left out as open: \(pick.bySessionFile, privacy: .public) by a running process, \(pick.byStatusLine, privacy: .public) by the status line")
        guard !entries.isEmpty else { return }
        openSessions(entries)
    }

    /// One .command file per session, each starting the session with its name and options, opened in the picked app.
    /// A session it cannot write a script for is logged with its code, and one notification says how many were skipped
    /// and why, also when others opened.
    func openSessions(_ entries: [RestoreRecord.Entry]) {
        let done = ReopenWrite.write(entries, into: places.reopenDir, now: Date(), home: places.home)
        for s in done.skipped { restoreLog.error("reopen: skipped a session: \(s.code.rawValue, privacy: .public)") }
        if !done.skipped.isEmpty {
            restoreLog.error("reopen: \(done.skipped.count, privacy: .public) of \(entries.count, privacy: .public) sessions skipped (\(done.counts, privacy: .public))")
        }
        if let notice = done.notice() {
            notifier.postAsking(title: notice.title, body: notice.body, id: "reopen-failed-\(Int(Date().timeIntervalSince1970))")
        }
        let files = done.files
        guard !files.isEmpty else { return }
        restoreLog.info("reopen: \(files.count, privacy: .public) start scripts written")
        Task { @MainActor in
            // Remote Control connects once, when a session starts, so the sessions wait for the network; without one they still open
            await Self.waitForNetwork(timeout: seams.waits.restoreNetwork, check: seams.hasNetwork)
            await seams.openReopen(files)
        }
    }
}
