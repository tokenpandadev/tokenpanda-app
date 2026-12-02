// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Testing
import Foundation
import Darwin
import Feed

/// 0.1.20, 30.11.2026: Reopen opened 13 of 14 sessions after a shutdown. A session file the shutdown left behind, without
/// procStart, whose pid a new process had got, counted as a running session. A file without procStart written before its
/// process started no longer counts. Files only under TestTemp.root.
struct ReopenSkipTests {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    func id(_ n: Int) -> String { String(format: "3f1a9c2e-0000-4000-8000-%012d", n) }

    func entry(_ n: Int) -> RestoreRecord.Entry {
        RestoreRecord.Entry(id: id(n), folder: "/Users/someone/p\(n)", transcript: nil, lastSeen: t0)
    }

    /// A pid that ran and has ended: a process started and waited for.
    func endedPid() throws -> Int32 {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/true")
        try p.run()
        p.waitUntilExit()
        return p.processIdentifier
    }

    func settingsFolder(with sessions: [(pid: Int32, id: String)]) throws -> URL {
        let f = TestTemp.root.appendingPathComponent("reopenskip-\(UUID().uuidString)", isDirectory: true)
        let dir = f.appendingPathComponent("sessions", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for s in sessions {
            let json = #"{"pid":\#(s.pid),"sessionId":"\#(s.id)","cwd":"/Users/someone","kind":"interactive","entrypoint":"cli"}"#
            try Data(json.utf8).write(to: dir.appendingPathComponent("\(s.pid).json"))
        }
        return f
    }

    @Test func endedSessionsWhoseFilesWereLeftBehindAllReopen() throws {
        // 14 sessions ended at a shutdown; one session file was left with a pid that no longer runs
        let offered = (1...14).map(entry)
        let dead = try endedPid()
        let folder = try settingsFolder(with: [(dead, id(14))])
        let pick = RestoreRecord.toReopen(offered, live: LiveSession.read(settingsFolders: [folder]))
        #expect(pick.entries.map(\.id) == offered.map(\.id))
        #expect(pick.bySessionFile == 0 && pick.byStatusLine == 0)
    }

    @Test func aFileLeftByAnEarlierProcessWithTheSamePidIsNoSession() throws {
        // the morning of 30.11: a file left by the shutdown, without procStart, whose pid a new process got after the boot;
        // both readers leave it out, so all 14 reopen
        let offered = (1...14).map(entry)
        let folder = try settingsFolder(with: [(getpid(), id(14))])
        let file = folder.appendingPathComponent("sessions/\(getpid()).json")
        let started = try #require(ProcessTable.startTime(of: getpid()))
        try FileManager.default.setAttributes([.modificationDate: started.addingTimeInterval(-60)], ofItemAtPath: file.path)
        #expect(LiveSession.read(settingsFolders: [folder]).isEmpty)
        var cache = LiveSessionCache()
        #expect(cache.read(settingsFolders: [folder]).isEmpty)
        let pick = RestoreRecord.toReopen(offered, live: LiveSession.read(settingsFolders: [folder]))
        #expect(pick.entries.count == 14 && pick.bySessionFile == 0)
        // the same file written after the process started is that running session
        try FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: file.path)
        #expect(LiveSession.read(settingsFolders: [folder]).map(\.sessionId) == [id(14)])
        #expect(cache.read(settingsFolders: [folder]).map(\.sessionId) == [id(14)])
    }

    @Test func theFileTimeCountsOnlyWithoutProcStart() {
        let started = Date(timeIntervalSince1970: 1_800_000_000)
        let old = started.addingTimeInterval(-3600)
        // a file with a matching procStart stays a session though its time reads early, as after a clock step forward
        let withStart = LiveSession(pid: 4242, sessionId: id(1), folder: nil, name: nil, procStart: started)
        #expect(withStart.isRunning(fileWritten: old, bootedAt: nil, startTime: { _ in started }, running: { _ in true }))
        let without = LiveSession(pid: 4242, sessionId: id(1), folder: nil, name: nil)
        #expect(!without.isRunning(fileWritten: old, bootedAt: nil, startTime: { _ in started }, running: { _ in true }))
        #expect(without.isRunning(fileWritten: started.addingTimeInterval(-1), bootedAt: nil, startTime: { _ in started }, running: { _ in true }))
        // written 0.6 s after the start while the clock was stepped back 5 s: still that session
        #expect(without.isRunning(fileWritten: started.addingTimeInterval(-4.4), bootedAt: nil, startTime: { _ in started }, running: { _ in true }))
        #expect(without.isRunning(fileWritten: started.addingTimeInterval(-30), bootedAt: nil, startTime: { _ in started }, running: { _ in true }))
        #expect(!without.isRunning(fileWritten: started.addingTimeInterval(-31), bootedAt: nil, startTime: { _ in started }, running: { _ in true }))
        // written seconds before a quick restart: within 30 s of the new process, but before the boot
        let boot = started.addingTimeInterval(-20)
        #expect(!without.isRunning(fileWritten: started.addingTimeInterval(-25), bootedAt: boot, startTime: { _ in started }, running: { _ in true }))
        #expect(without.isRunning(fileWritten: started.addingTimeInterval(-15), bootedAt: boot, startTime: { _ in started }, running: { _ in true }))
        // a file with procStart is never judged by the boot time
        #expect(withStart.isRunning(fileWritten: old, bootedAt: boot, startTime: { _ in started }, running: { _ in true }))
        #expect(without.isRunning(fileWritten: nil, bootedAt: nil, startTime: { _ in started }, running: { _ in true }))
        #expect(without.isRunning(fileWritten: old, bootedAt: nil, startTime: { _ in nil }, running: { _ in true }))
        #expect(!without.isRunning(fileWritten: started, bootedAt: nil, startTime: { _ in started }, running: { _ in false }))
        // the start cannot be read: a file from before the boot still goes; no boot time: the 30 s rule alone
        #expect(!without.isRunning(fileWritten: started.addingTimeInterval(-25), bootedAt: boot, startTime: { _ in nil }, running: { _ in true }))
        #expect(without.isRunning(fileWritten: started.addingTimeInterval(-25), bootedAt: nil, startTime: { _ in started }, running: { _ in true }))
    }

    @Test func aStatusLineFileDatedAheadIsNotOpenAndGoes() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(OpenSessionsRule.isOpen(writtenAt: now.addingTimeInterval(-5), now: now))
        #expect(OpenSessionsRule.isOpen(writtenAt: now.addingTimeInterval(30), now: now))
        #expect(!OpenSessionsRule.isOpen(writtenAt: now.addingTimeInterval(3600), now: now))
        #expect(OpenSessionsRule.shouldDelete(writtenAt: now.addingTimeInterval(3600), now: now))
        #expect(!OpenSessionsRule.shouldDelete(writtenAt: now.addingTimeInterval(30), now: now))
    }

    @Test func aSessionWhoseProcessRunsIsLeftOutAndCounted() throws {
        let offered = (1...3).map(entry)
        let folder = try settingsFolder(with: [(getpid(), id(2))])
        let pick = RestoreRecord.toReopen(offered, live: LiveSession.read(settingsFolders: [folder]), feeding: [id(2)])
        #expect(pick.entries.map(\.id) == [id(1), id(3)])
        #expect(pick.bySessionFile == 1 && pick.byStatusLine == 0)
    }

    @Test func nothingRunningOpensEveryOfferedSession() {
        let offered = (1...5).map(entry)
        let pick = RestoreRecord.toReopen(offered, live: [])
        #expect(pick.entries == offered && pick.bySessionFile == 0 && pick.byStatusLine == 0)
    }

    @Test func aRunningSessionNotOfferedChangesNothing() {
        let offered = [entry(1)]
        let other = LiveSession(pid: getpid(), sessionId: id(9), folder: nil, name: nil)
        let pick = RestoreRecord.toReopen(offered, live: [other])
        #expect(pick.entries == offered && pick.bySessionFile == 0)
    }

    @Test func aSessionFeedingNowIsLeftOutThoughItsSessionFileIsNotSeen() {
        // a session under a settings folder the app does not scan, resumed by hand before the click
        let offered = (1...3).map(entry)
        let pick = RestoreRecord.toReopen(offered, live: [], feeding: [id(3)])
        #expect(pick.entries.map(\.id) == [id(1), id(2)] && pick.byStatusLine == 1 && pick.bySessionFile == 0)
    }
}
