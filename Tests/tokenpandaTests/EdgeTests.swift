// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Testing
import Foundation
import Feed
import Pace
@testable import Text
@testable import UI

/// Edges of method 4.5 that had no test of their own (docs/edges.md lists every edge and its test): the feed folder
/// moved away and back, two writers at the same second, two copies of the app on one data folder, a scan after sleep,
/// a time zone change while open and right to left text in the user's own data. Throwaway folders under TestTemp only.
struct EdgeTests {
    let t0 = Date(timeIntervalSince1970: 1793520000)            // Sun 1 Nov 2026 08:00 UTC
    var week: Date { t0.addingTimeInterval(3 * 86400) }          // the weekly reset ahead

    func tempDir() throws -> URL {
        let url = TestTemp.root.appendingPathComponent("tokenpanda-edges-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url.appendingPathComponent("sessions"), withIntermediateDirectories: true)
        return url
    }

    /// One status line feed: the weekly window and the cost, which moves with a reply.
    func feed(_ sid: String, used: Double, reset: Date, cost: Double) -> Data {
        let d: [String: Any] = ["session_id": sid, "cost": ["total_cost_usd": cost],
                                "context_window": ["context_window_size": 1_000_000, "used_percentage": 10,
                                                   "current_usage": ["input_tokens": 1000, "output_tokens": 0, "cache_creation_input_tokens": 0,
                                                                     "cache_read_input_tokens": 0]],
                                "rate_limits": ["seven_day": ["used_percentage": used, "resets_at": reset.timeIntervalSince1970]]]
        return (try? JSONSerialization.data(withJSONObject: d)) ?? Data()
    }

    func write(_ sid: String, _ data: Data, in dir: URL, folder: String = "sessions", at t: Date) throws {
        let url = dir.appendingPathComponent("\(folder)/\(sid).json")
        try data.write(to: url)
        try FileManager.default.setAttributes([.modificationDate: t], ofItemAtPath: url.path)
    }

    // MARK: files moved away and back

    /// The sessions folder moved away (renamed) while the app runs: no open session and no error, the stored limits stay;
    /// moved back, the next write is read as before.
    @Test func theSessionsFolderMovedAwayAndBackIsReadAgain() async throws {
        let dir = try tempDir()
        let fm = FileManager.default
        let reader = FeedReader(dataDir: dir)
        try write("s", feed("s", used: 30, reset: week, cost: 1), in: dir, at: t0)
        #expect(await reader.scan(now: t0).sessions.count == 1)
        let away = dir.appendingPathComponent("sessions-moved")
        try fm.moveItem(at: dir.appendingPathComponent("sessions"), to: away)
        let gone = await reader.scan(now: t0.addingTimeInterval(5))
        #expect(gone.sessions.isEmpty && gone.scanError == nil)
        #expect(gone.limits?.windows["seven_day"]?.used == 30)
        try fm.moveItem(at: away, to: dir.appendingPathComponent("sessions"))
        try write("s", feed("s", used: 34, reset: week, cost: 2), in: dir, at: t0.addingTimeInterval(10))
        let back = await reader.scan(now: t0.addingTimeInterval(10))
        #expect(back.sessions.count == 1)
        #expect(back.limits?.windows["seven_day"]?.used == 34)
    }

    // MARK: two writers at the same second

    /// Two sessions write their files in the same second: inside one reset the higher figure wins whichever file is read
    /// first; with two resets the later one wins.
    @Test func twoWritersAtTheSameSecondMergeToTheHighestFigure() async throws {
        for order in [["a", "b"], ["b", "a"]] {
            let dir = try tempDir()
            let figures = ["a": 20.0, "b": 35.0]
            for sid in order { try write(sid, feed(sid, used: figures[sid]!, reset: week, cost: 1), in: dir, at: t0) }
            #expect(await FeedReader(dataDir: dir).scan(now: t0).limits?.windows["seven_day"]?.used == 35, "\(order)")
        }
        let dir = try tempDir()
        try write("a", feed("a", used: 80, reset: week, cost: 1), in: dir, at: t0)
        try write("b", feed("b", used: 5, reset: week.addingTimeInterval(7 * 86400), cost: 1), in: dir, at: t0)
        let w = await FeedReader(dataDir: dir).scan(now: t0).limits?.windows["seven_day"]
        #expect(w?.used == 5 && w?.resetsAt == week.addingTimeInterval(7 * 86400))
    }

    // MARK: two copies running

    /// Two copies of the app on one data folder (two readers, scanning at the same time): both delete old files without
    /// tripping over each other, limits.json stays whole JSON with the highest figure, and no temporary file is left.
    @Test func twoCopiesOnOneDataFolderKeepLimitsJSONWhole() async throws {
        let dir = try tempDir()
        let a = FeedReader(dataDir: dir), b = FeedReader(dataDir: dir)
        var last = t0
        for k in 0..<100 {
            let now = t0.addingTimeInterval(Double(k) * 5)
            last = now
            try write("s", feed("s", used: 10 + Double(k) * 0.5, reset: week, cost: Double(k)), in: dir, at: now)
            try write("old\(k)", feed("old\(k)", used: 1, reset: week, cost: 1), in: dir, at: now.addingTimeInterval(-120))
            async let x = a.scan(now: now)
            async let y = b.scan(now: now)
            let (sx, sy) = await (x, y)
            #expect(sx.sessions.count == 1 && sy.sessions.count == 1, "scan \(k)")
        }
        let third = await FeedReader(dataDir: dir).scan(now: last)
        #expect(third.limits?.windows["seven_day"]?.used == 59.5)
        let names = try FileManager.default.contentsOfDirectory(atPath: dir.path).sorted()
        #expect(names == ["limits.json", "sessions"])
        #expect(try FileManager.default.contentsOfDirectory(atPath: dir.appendingPathComponent("sessions").path) == ["s.json"])
    }

    // MARK: sleep and wake

    /// The Mac sleeps eight hours with a session open: the first scan after wake drops the session's file, shows no open
    /// session, keeps the figures and calls them stale; the pacer scans at once; the next reply brings them back live.
    @Test func aScanAfterSleepDropsTheOldFilesAndKeepsTheLimits() async throws {
        let dir = try tempDir()
        let reader = FeedReader(dataDir: dir)
        try write("s", feed("s", used: 40, reset: week, cost: 1), in: dir, at: t0)
        _ = await reader.scan(now: t0)
        try write("s", feed("s", used: 41, reset: week, cost: 2), in: dir, at: t0.addingTimeInterval(5))
        _ = await reader.scan(now: t0.addingTimeInterval(5))
        let wake = t0.addingTimeInterval(8 * 3600)
        var pacer = FeedPacer()
        pacer.scanned(at: t0.addingTimeInterval(5))
        #expect(pacer.event(now: wake) == .scanNow)
        let st = await reader.scan(now: wake)
        #expect(st.sessions.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: dir.appendingPathComponent("sessions/s.json").path))
        let l = try #require(st.limits)
        #expect(l.windows["seven_day"]?.used == 41)
        #expect(OpenSessionsRule.isStale(asOf: l.asOf, now: wake))
        // after wake the session writes again, then replies
        try write("s", feed("s", used: 43, reset: week, cost: 2), in: dir, at: wake.addingTimeInterval(5))
        _ = await reader.scan(now: wake.addingTimeInterval(5))
        try write("s", feed("s", used: 44, reset: week, cost: 3), in: dir, at: wake.addingTimeInterval(10))
        let live = try #require(await reader.scan(now: wake.addingTimeInterval(10)).limits)
        #expect(live.windows["seven_day"]?.used == 44)
        #expect(!OpenSessionsRule.isStale(asOf: live.asOf, now: wake.addingTimeInterval(10)))
    }

    // MARK: a time zone change while open

    /// The reset and the clock are drawn in the zone each render passes: a change from Zurich to Tokyo and back draws
    /// each in its own zone, the formatter kept for one zone never answers for another.
    @Test func aTimeZoneChangeWhileOpenDrawsTheResetInTheNewZone() throws {
        let zurich = try #require(TimeZone(identifier: "Europe/Zurich")), tokyo = try #require(TimeZone(identifier: "Asia/Tokyo"))
        #expect(PaceModel.clock(t0, weekday: false, timeZone: zurich) == "09:00")
        #expect(PaceModel.clock(t0, weekday: false, timeZone: tokyo) == "17:00")
        #expect(PaceModel.clock(t0, weekday: false, timeZone: zurich) == "09:00")
        #expect(PaceModel.clock(t0, weekday: true, timeZone: tokyo) == "Sun 17:00")
        let start = week.addingTimeInterval(-7 * 86400)
        let inZurich = try #require(PaceModel.reading(used: 30, start: start, reset: week, now: t0, timeZone: zurich))
        let inTokyo = try #require(PaceModel.reading(used: 30, start: start, reset: week, now: t0, timeZone: tokyo))
        #expect(inZurich.resetText != inTokyo.resetText)
        #expect(inZurich.resetText.hasSuffix("09:00") && inTokyo.resetText.hasSuffix("17:00"))
    }

    // MARK: right to left text

    /// Hebrew and Arabic project names in the user's data: one cell a letter, the name kept whole when it fits and cut
    /// with an ellipsis when it does not, and no line of any tab runs past the panel.
    @Test func rightToLeftTextInTheUsersDataFitsAndStaysWhole() {
        let hebrew = "פרויקט", arabic = "مَشْرُوع"
        #expect(Cells.width(hebrew) == 6)
        #expect(Cells.width(arabic) == arabic.count)
        let long = String(repeating: hebrew + " ", count: 12)
        let snaps = [Fixtures.snapshot("a0000000-0000-4000-8000-000000000001", project: hebrew, model: "Fable 5.1", modelId: "claude-fable-5-1",
                                       tokens: 1000, used: 10, cost: 1, added: 0, removed: 0),
                     Fixtures.snapshot("a0000000-0000-4000-8000-000000000002", project: arabic, model: "Opus 5.5", modelId: "claude-opus-5-5",
                                       tokens: 2000, used: 20, cost: 1, added: 0, removed: 0),
                     Fixtures.snapshot("a0000000-0000-4000-8000-000000000003", project: long, model: "Sonnet 5.5", modelId: "claude-sonnet-5-5",
                                       tokens: 3000, used: 30, cost: 1, added: 0, removed: 0)]
        let state = FeedState(limits: Fixtures.limits(weekly: 61, five: 30), sessions: snaps.map { OpenSession(snapshot: $0) },
                              lastWriteAt: Fixtures.now.addingTimeInterval(-2))
        let plain = Grammar.sessionRows(ScreenBuilder.screen(Fixtures.input(feedState: state)).claude.sessions, more: 0).map(\.plain)
        #expect(plain.contains { $0.contains(hebrew) })
        #expect(plain.contains { $0.contains(arabic) })
        #expect(plain.contains { $0.contains("\u{2026}") })   // the long name is cut, not wrapped past the panel
        for tab in 0..<3 {
            var i = Fixtures.input(feedState: state); i.tab = tab
            for line in Grammar.popover(ScreenBuilder.screen(i)) {
                #expect(line.cells <= Grammar.popCells + 1, "tab \(tab): \(line.plain)")
            }
        }
    }
}
