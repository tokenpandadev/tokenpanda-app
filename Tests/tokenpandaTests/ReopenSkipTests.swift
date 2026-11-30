// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Testing
import Foundation
import Darwin
import Feed

/// 0.1.20, 30.11.2026: Reopen opened 13 of 14 sessions. The one left out had written its status line until it ended,
/// and the last scan still listed it as open. Open now means a running process only. Files only under TestTemp.root.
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

    @Test func allFourteenEndedSessionsReopenThoughOneWroteItsStatusLineLast() throws {
        // the morning of 30.11: 14 sessions ended at a shutdown; their session files were left with pids that no longer run
        let offered = (1...14).map(entry)
        let dead = try endedPid()
        let folder = try settingsFolder(with: [(dead, id(14))])
        let pick = RestoreRecord.toReopen(offered, live: LiveSession.read(settingsFolders: [folder]))
        #expect(pick.entries.map(\.id) == offered.map(\.id))
        #expect(pick.open.isEmpty)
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

    @Test func reopenNoLongerReadsTheFeedScan() throws {
        // the app's reopen() decides open by running processes only: no feedState in it
        let src = try String(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../Sources/App/ControllerRestore.swift").standardized, encoding: .utf8)
        guard let start = src.range(of: "func reopen() {"), let end = src.range(of: "func openSessions(", range: start.upperBound..<src.endIndex) else {
            Issue.record("reopen() not found"); return
        }
        let body = src[start.upperBound..<end.lowerBound]
        #expect(!body.contains("feedState"))
        #expect(body.contains("RestoreRecord.toReopen"))
    }
}
