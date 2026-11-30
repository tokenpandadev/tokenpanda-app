// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Testing
import Foundation
import Darwin
import Feed

/// 0.1.20, 30.11.2026: Reopen opened 13 of 14 sessions after a shutdown. A session file the shutdown left behind, whose
/// pid a new process had got, counted as a running session. A file from before the boot no longer counts. Files only
/// under TestTemp.root.
struct ReopenSkipTests {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    func id(_ n: Int) -> String { String(format: "3f1a9c2e-0000-4000-8000-%012d", n) }

    func entry(_ n: Int) -> RestoreRecord.Entry {
        RestoreRecord.Entry(id: id(n), folder: "/Users/test/p\(n)", transcript: nil, lastSeen: t0)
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
            let json = #"{"pid":\#(s.pid),"sessionId":"\#(s.id)","cwd":"/Users/test","kind":"interactive","entrypoint":"cli"}"#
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
        #expect(pick.open.isEmpty)
    }

    @Test func aFileFromBeforeTheBootIsNoSessionThoughItsPidRunsAgain() throws {
        // the morning of 30.11: a file left by the shutdown, without procStart, whose low pid a new process got after the
        // boot; both readers must leave it out, so all 14 reopen
        let offered = (1...14).map(entry)
        let folder = try settingsFolder(with: [(getpid(), id(14))])
        let file = folder.appendingPathComponent("sessions/\(getpid()).json")
        let boot = Date()
        try FileManager.default.setAttributes([.modificationDate: boot.addingTimeInterval(-60)], ofItemAtPath: file.path)
        #expect(LiveSession.read(settingsFolders: [folder], bootedAt: boot).isEmpty)
        var cache = LiveSessionCache()
        #expect(cache.read(settingsFolders: [folder], bootedAt: boot).isEmpty)
        let pick = RestoreRecord.toReopen(offered, live: LiveSession.read(settingsFolders: [folder], bootedAt: boot))
        #expect(pick.entries.count == 14 && pick.open.isEmpty)
        // the same file written after the boot is a running session
        try FileManager.default.setAttributes([.modificationDate: boot.addingTimeInterval(1)], ofItemAtPath: file.path)
        #expect(LiveSession.read(settingsFolders: [folder], bootedAt: boot).map(\.sessionId) == [id(14)])
        #expect(cache.read(settingsFolders: [folder], bootedAt: boot).map(\.sessionId) == [id(14)])
    }

    @Test func beforeBootNeedsBothTimes() {
        let b = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(LiveSession.beforeBoot(b.addingTimeInterval(-1), bootedAt: b))
        #expect(!LiveSession.beforeBoot(b, bootedAt: b))
        #expect(!LiveSession.beforeBoot(nil, bootedAt: b) && !LiveSession.beforeBoot(b, bootedAt: nil))
    }

    @Test func aSessionWhoseProcessRunsIsLeftOutAndNamed() throws {
        let offered = (1...3).map(entry)
        let folder = try settingsFolder(with: [(getpid(), id(2))])
        let pick = RestoreRecord.toReopen(offered, live: LiveSession.read(settingsFolders: [folder]))
        #expect(pick.entries.map(\.id) == [id(1), id(3)])
        #expect(pick.open == [id(2)])
    }

    @Test func nothingRunningOpensEveryOfferedSession() {
        let offered = (1...5).map(entry)
        let pick = RestoreRecord.toReopen(offered, live: [])
        #expect(pick.entries == offered && pick.open.isEmpty)
    }

    @Test func aRunningSessionNotOfferedChangesNothing() {
        let offered = [entry(1)]
        let other = LiveSession(pid: getpid(), sessionId: id(9), folder: nil, name: nil)
        let pick = RestoreRecord.toReopen(offered, live: [other])
        #expect(pick.entries == offered && pick.open.isEmpty)
    }

    @Test func aSessionFeedingNowIsLeftOutThoughItsSessionFileIsNotSeen() {
        // a session under a settings folder the app does not scan, resumed by hand before the click
        let offered = (1...3).map(entry)
        let pick = RestoreRecord.toReopen(offered, live: [], feeding: [id(3)])
        #expect(pick.entries.map(\.id) == [id(1), id(2)] && pick.open == [id(3)])
    }
}
