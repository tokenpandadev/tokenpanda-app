// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Testing
import Foundation
import Feed

/// A limit reset Claude grants mid-week lowers the figure without moving the reset time (12.11.2026, 70% to 1%).
/// A fresh reply carries the lower figure; idle sessions keep repeating the old one.
struct FreeResetTests {
    let reset = Date().addingTimeInterval(3 * 86400).rounded()
    func w(_ used: Double) -> [String: LimitWindow] { ["seven_day": LimitWindow(key: "seven_day", usedPercentage: used, resetsAt: reset)] }

    @Test func aLowerReplyInsideTheWeekWinsAndIdleFilesCannotRaiseItAgain() {
        let t = Date()
        var l = Limits(asOf: t)
        l.apply(w(70), at: t)
        // an idle session rewrites 69: no reply, the highest stays
        l.apply(w(69), at: t.addingTimeInterval(5))
        #expect(l.windows["seven_day"]?.used == 70)
        // a reply after the reset says 1, idle files in the same scan still say 69
        l.apply(w(69), at: t.addingTimeInterval(10), repliedAt: t.addingTimeInterval(10), replies: w(1), drops: w(1))
        #expect(l.windows["seven_day"]?.used == 1)
        #expect(l.windows["seven_day"]?.lowered == true)
        // idle files alone: the figure stays at the reply's
        l.apply(w(69), at: t.addingTimeInterval(15))
        #expect(l.windows["seven_day"]?.used == 1)
        // later replies move it again, up as well
        l.apply(w(69), at: t.addingTimeInterval(20), repliedAt: t.addingTimeInterval(20), replies: w(3))
        #expect(l.windows["seven_day"]?.used == 3)
    }

    @Test func aHigherReplyStillOnlyRaisesAndTheNextWeekStartsClean() {
        let t = Date()
        var l = Limits(asOf: t)
        l.apply(w(40), at: t)
        l.apply(w(41), at: t.addingTimeInterval(5), repliedAt: t.addingTimeInterval(5), replies: w(41))
        #expect(l.windows["seven_day"]?.used == 41)
        #expect(l.windows["seven_day"]?.lowered == false)
        l.apply(w(41), at: t.addingTimeInterval(9), repliedAt: t.addingTimeInterval(9), replies: w(2), drops: w(2))
        #expect(l.windows["seven_day"]?.lowered == true)
        // the week ends: a new reset clears the flag
        let next = ["seven_day": LimitWindow(key: "seven_day", usedPercentage: 0, resetsAt: reset.addingTimeInterval(7 * 86400))]
        l.apply(next, at: reset.addingTimeInterval(1), repliedAt: reset.addingTimeInterval(1), replies: next)
        #expect(l.windows["seven_day"]?.used == 0)
        #expect(l.windows["seven_day"]?.lowered == false)
    }

    /// A session started after the reset has no figure before: lower than the stored one, it is the reset. Only once per
    /// window, so a second account's new sessions cannot pull the figure down again.
    @Test func aNewSessionsLowerReplyIsTheResetOnce() {
        let t = Date()
        var l = Limits(asOf: t)
        l.apply(w(60), at: t)
        l.apply(w(60), at: t.addingTimeInterval(5), repliedAt: t.addingTimeInterval(5), replies: w(1), newReplies: w(1))
        #expect(l.windows["seven_day"]?.used == 1)
        l.apply(w(60), at: t.addingTimeInterval(10), repliedAt: t.addingTimeInterval(10), replies: w(60))
        #expect(l.windows["seven_day"]?.used == 60)
        l.apply(w(60), at: t.addingTimeInterval(15), repliedAt: t.addingTimeInterval(15), replies: w(1), newReplies: w(1))
        #expect(l.windows["seven_day"]?.used == 60)
    }

    @Test func theFlagSurvivesARestartAndOldFilesReadWithout() throws {
        var l = Limits(asOf: Date())
        l.windows["seven_day"] = .init(used: 1, resetsAt: reset, lowered: true)
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .secondsSince1970
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .secondsSince1970
        #expect(try dec.decode(Limits.self, from: enc.encode(l)).windows["seven_day"]?.lowered == true)
        let old = Data(#"{"asOf":1794523168,"windows":{"seven_day":{"used":70,"resetsAt":1794758400,"contradicts":false,"retired":false}}}"#.utf8)
        #expect(try dec.decode(Limits.self, from: old).windows["seven_day"]?.lowered == false)
    }

    /// The sessions folder of one scan test, with a writer for one session's file.
    struct Folder {
        let dir = TestTemp.root.appendingPathComponent("tokenpanda-tests-\(UUID().uuidString)", isDirectory: true)
        let reset: Date
        init(reset: Date) throws {
            self.reset = reset
            try FileManager.default.createDirectory(at: dir.appendingPathComponent("sessions"), withIntermediateDirectories: true)
        }
        func write(_ id: String, used: Int, tokens: Int, at time: Date) throws {
            let usage = #""current_usage":{"input_tokens":2,"output_tokens":\#(tokens),"cache_creation_input_tokens":0,"cache_read_input_tokens":0}"#
            let limits = #""rate_limits":{"seven_day":{"used_percentage":\#(used),"resets_at":\#(Int(reset.timeIntervalSince1970))}}"#
            let json = #"{"session_id":"\#(id)","context_window":{"context_window_size":1000000,\#(usage),"used_percentage":4},"cost":{"total_cost_usd":0.1},\#(limits)}"#
            let url = dir.appendingPathComponent("sessions/\(id).json"), tmp = dir.appendingPathComponent("sessions/\(id).json.tmp")
            try Data(json.utf8).write(to: tmp)
            try FileManager.default.setAttributes([.modificationDate: time], ofItemAtPath: tmp.path)
            _ = rename(tmp.path, url.path)
        }
        func remove() { try? FileManager.default.removeItem(at: dir) }
    }

    /// Two accounts in one sessions folder whose weeks reset at the same second, both replying in turn: 60 and 20.
    /// The second account's first reply reads as a reset once (it cannot be told from a reset that came while the app
    /// was closed, verifier NF-4); after that neither session's own figure drops, so it never flips (CR-1, NF-1).
    @Test func twoAccountsWithTheSameResetSecondDoNotFlip() async throws {
        let f = try Folder(reset: reset)
        defer { f.remove() }
        let now = Date()
        let reader = FeedReader(dataDir: f.dir)
        try f.write("a", used: 60, tokens: 4, at: now)
        try f.write("b", used: 20, tokens: 4, at: now)
        #expect(await reader.scan(now: now).limits?.windows["seven_day"]?.used == 60)
        var seen: [Double] = []
        for i in 1...6 {
            let at = now.addingTimeInterval(Double(2 * i))
            if i % 2 == 1 { try f.write("b", used: 20, tokens: 4 + i, at: at) } else { try f.write("a", used: 60, tokens: 4 + i, at: at) }
            seen.append(await reader.scan(now: at.addingTimeInterval(1)).limits?.windows["seven_day"]?.used ?? -1)
        }
        #expect(seen == [20, 60, 60, 60, 60, 60])
    }

    /// A reset that came while the app was closed: at launch the session's file already shows the lower figure, and its
    /// next reply lowers the stored one (verifier NF-4).
    @Test func aResetWhileTheAppWasClosedShowsAtTheFirstReply() async throws {
        let f = try Folder(reset: reset)
        defer { f.remove() }
        let now = Date()
        let before = FeedReader(dataDir: f.dir)
        try f.write("a", used: 60, tokens: 4, at: now)
        _ = await before.scan(now: now)
        try f.write("a", used: 61, tokens: 5, at: now.addingTimeInterval(2))
        #expect(await before.scan(now: now.addingTimeInterval(3)).limits?.windows["seven_day"]?.used == 61)
        // 60 to 61 changed the record, so limits.json was written at once (persistIfDue)
        // the app is closed; the reset comes and the session writes 1
        try f.write("a", used: 1, tokens: 6, at: now.addingTimeInterval(10))
        let after = FeedReader(dataDir: f.dir)
        _ = await after.scan(now: now.addingTimeInterval(11))
        try f.write("a", used: 2, tokens: 7, at: now.addingTimeInterval(13))
        #expect(await after.scan(now: now.addingTimeInterval(14)).limits?.windows["seven_day"]?.used == 2)
    }

    /// Two resets in one week: each shows, since each is the session's own figure dropping (verifier NF-1).
    @Test func aSecondResetInTheSameWeekShows() async throws {
        let f = try Folder(reset: reset)
        defer { f.remove() }
        let now = Date()
        let reader = FeedReader(dataDir: f.dir)
        try f.write("a", used: 70, tokens: 4, at: now)
        #expect(await reader.scan(now: now).limits?.windows["seven_day"]?.used == 70)
        var seen: [Double] = []
        for (i, used) in [1, 30, 2].enumerated() {
            let at = now.addingTimeInterval(Double(2 * (i + 1)))
            try f.write("a", used: used, tokens: 10 + i, at: at)
            seen.append(await reader.scan(now: at.addingTimeInterval(1)).limits?.windows["seven_day"]?.used ?? -1)
        }
        #expect(seen == [1, 30, 2])
    }

    /// The whole scan: session a idles at 70, session b replies with 1 after the reset.
    @Test func theScanTakesTheReplyOverIdleSessions() async throws {
        let dir = TestTemp.root.appendingPathComponent("tokenpanda-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir.appendingPathComponent("sessions"), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        func write(_ id: String, used: Int, tokens: Int, at time: Date) throws {
            let usage = #""current_usage":{"input_tokens":2,"output_tokens":\#(tokens),"cache_creation_input_tokens":0,"cache_read_input_tokens":0}"#
            let limits = #""rate_limits":{"seven_day":{"used_percentage":\#(used),"resets_at":\#(Int(reset.timeIntervalSince1970))}}"#
            let json = #"{"session_id":"\#(id)","context_window":{"context_window_size":1000000,\#(usage),"used_percentage":4},"cost":{"total_cost_usd":0.1},\#(limits)}"#
            let url = dir.appendingPathComponent("sessions/\(id).json"), tmp = dir.appendingPathComponent("sessions/\(id).json.tmp")
            try Data(json.utf8).write(to: tmp)
            try FileManager.default.setAttributes([.modificationDate: time], ofItemAtPath: tmp.path)
            _ = rename(tmp.path, url.path)
        }
        let now = Date()
        let reader = FeedReader(dataDir: dir)
        try write("a", used: 70, tokens: 4, at: now)
        try write("b", used: 70, tokens: 4, at: now)
        #expect(await reader.scan(now: now).limits?.windows["seven_day"]?.used == 70)
        // a idles and rewrites its cached 70; b replies (its tokens moved) with 1
        try write("a", used: 70, tokens: 4, at: now.addingTimeInterval(2))
        try write("b", used: 1, tokens: 9, at: now.addingTimeInterval(2))
        #expect(await reader.scan(now: now.addingTimeInterval(3)).limits?.windows["seven_day"]?.used == 1)
        try write("a", used: 70, tokens: 4, at: now.addingTimeInterval(5))
        #expect(await reader.scan(now: now.addingTimeInterval(6)).limits?.windows["seven_day"]?.used == 1)
    }
}

private extension Date { func rounded() -> Date { Date(timeIntervalSince1970: timeIntervalSince1970.rounded()) } }
