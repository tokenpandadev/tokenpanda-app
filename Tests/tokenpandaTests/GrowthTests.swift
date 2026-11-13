// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Testing
import Foundation
import Feed
@testable import Text
@testable import Transcripts
@testable import UI

/// Growth and long runs (method 4.6): the data a user piles up, at 10,000 and 50,000 records, and a run of days. Each
/// test is named for the size it runs at. No time is asserted: the checks are on what is held and what is counted.
/// Throwaway folders under TestTemp only.
struct GrowthTests {
    let fm = FileManager.default

    func root(_ name: String) throws -> URL {
        let u = TestTemp.root.appendingPathComponent("tokenpanda-growth-\(name)-\(UUID().uuidString)/projects", isDirectory: true)
        try fm.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }

    nonisolated(unsafe) static let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f
    }()

    /// One assistant line of a transcript with its own message id.
    static func line(id: String, at t: Date, input: Int) -> String {
        #"{"type":"assistant","timestamp":"\#(iso.string(from: t))","sessionId":"s","message":{"id":"\#(id)","model":"claude-fable-5-1","usage":{"input_tokens":\#(input),"output_tokens":1}}}"#
    }

    nonisolated(unsafe) static var stampCache: [String: [String]] = [:]
    static let stampLock = NSLock()

    /// `n` time stamps spread over the last 29 days before `now`, the newest a minute back.
    static func stamps(_ n: Int, now: Date) -> [String] {
        let key = "\(n)|\(now.timeIntervalSince1970)"
        stampLock.lock(); defer { stampLock.unlock() }
        if let s = stampCache[key] { return s }
        let s = (0..<n).map { k in iso.string(from: now.addingTimeInterval(-Double(k) / Double(max(n, 1)) * 29 * 86_400 - 60)) }
        stampCache[key] = s
        return s
    }

    /// A transcript of `lines` replies spread over the last 29 days, in its project folder.
    func transcript(in root: URL, project: Int, session: Int, lines: Int, now: Date) throws -> URL {
        let folder = root.appendingPathComponent("-Users-someone-p\(project)", isDirectory: true)
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(String(format: "%08d-0000-4000-8000-000000000000", session) + ".jsonl")
        // the time stamps formatted once per size: the formatter is most of the cost of writing the files
        let stamps = Self.stamps(lines, now: now)
        var text = ""
        text.reserveCapacity(lines * 200)
        for k in 0..<lines {
            text += #"{"type":"assistant","timestamp":""# + stamps[k] + #"","sessionId":"s","message":{"id":"msg_\#(project)_\#(session)_\#(k)","model":"claude-fable-5-1","usage":{"input_tokens":10,"output_tokens":1}}}"# + "\n"
        }
        try text.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    // MARK: transcripts

    /// One transcript of 10,000 replies: all counted once, then a reply added is the only new read, and a pass with
    /// nothing new hands back no records to aggregate again.
    @Test func transcriptStoreReads10000LinesThenOnlyTheNewOnes() async throws {
        let root = try root("10k")
        let now = Date()
        let file = try transcript(in: root, project: 0, session: 1, lines: 10_000, now: now)
        let store = TranscriptStore(roots: [root])
        let first = await store.refresh(now: now)
        #expect(first.error == nil && first.records.count == 10_000)
        #expect(Aggregator.summarize(first.records, now: now).tokens30d == 10_000 * 11)
        let h = try FileHandle(forWritingTo: file)
        try h.seekToEnd()
        try h.write(contentsOf: Data((Self.line(id: "msg_new", at: now, input: 10) + "\n").utf8))
        try h.close()
        let second = await store.refresh(now: now, onlyIfChanged: true)
        #expect(second.records.count == 10_001)
        let third = await store.refresh(now: now, onlyIfChanged: true)
        #expect(third.records.isEmpty)   // nothing moved: the caller keeps its aggregate
    }

    /// 50,000 replies in 500 transcripts over 50 projects: every reply counted once, the week and the month summed, the
    /// project list cut to five rows.
    @Test func transcriptStoreReads50000LinesAcrossFiveHundredFiles() async throws {
        let root = try root("50k")
        let now = Date()
        for f in 0..<500 { _ = try transcript(in: root, project: f % 50, session: f, lines: 100, now: now) }
        let store = TranscriptStore(roots: [root])
        let r = await store.refresh(now: now)
        #expect(r.error == nil && r.fileCount == 500)
        #expect(r.records.count == 50_000)
        let s = Aggregator.summarize(r.records, now: now)
        #expect(s.tokens30d == 50_000 * 11)
        #expect(s.byProject7d.count <= 5)
        #expect(s.tokens7d > 0 && s.tokens7d < s.tokens30d)
    }

    /// The one pass summary at 50,000 random records, edges and odd values among them, gives what the reference gives.
    @Test func aggregatorMatchesTheReferenceAt50000Records() {
        let now = Date(timeIntervalSince1970: 1_794_300_000)
        var zurich = Calendar(identifier: .gregorian); zurich.timeZone = TimeZone(identifier: "Europe/Zurich")!
        let recs = AggregatorOnePassTests.records(50_000, now: now, seed: 4242)
        #expect(Aggregator.summarize(recs, now: now, calendar: zurich) == AggregatorOnePassTests.reference(recs, now: now, calendar: zurich))
    }

    // MARK: the panel

    /// 10,000 open sessions: the panel shows five and says how many more, and no line of any tab runs past the panel.
    @Test func thePanelShowsFiveOf10000OpenSessionsAndEveryLineFits() {
        let open = (0..<10_000).map { k in
            OpenSession(snapshot: Fixtures.snapshot(String(format: "%08x-0000-4000-8000-000000000000", k), project: "project-\(k)",
                                                    model: "Fable 5.1", modelId: "claude-fable-5-1", tokens: 1000 + k, used: Double(k % 100),
                                                    cost: 1, added: k, removed: 0))
        }
        let state = FeedState(limits: Fixtures.limits(weekly: 61, five: 30), sessions: open, lastWriteAt: Fixtures.now.addingTimeInterval(-2))
        let (shown, more) = ScreenBuilder.sessionViews(Fixtures.input(feedState: state))
        #expect(shown.count == 5 && more == 9_995)
        for tab in 0..<3 {
            var i = Fixtures.input(feedState: state); i.tab = tab
            let lines = Grammar.popover(ScreenBuilder.screen(i))
            #expect(lines.count < 200, "tab \(tab): \(lines.count) lines")
            for line in lines { #expect(line.cells <= Grammar.popCells + 1, "tab \(tab): \(line.plain)") }
        }
    }

    // MARK: a long run of days

    /// Fourteen days of the feed, a scan every 15 minutes (1,344 scans): one session writes throughout and replies, a
    /// second stops on day 2, a third starts on day 5, and two weekly resets pass. The sessions folder never holds a
    /// file of a stopped session past a minute, the week records stay at four at most, limits.json reads back as the
    /// reader holds it, and each week starts at its own figure.
    @Test func feedLongRunOverFourteenDaysKeepsTheFolderAndRecordsBounded() async throws {
        let data = TestTemp.root.appendingPathComponent("tokenpanda-growth-long-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: data.appendingPathComponent("sessions"), withIntermediateDirectories: true)
        let t0 = Date(timeIntervalSince1970: 1793520000)            // Sun 1 Nov 2026 08:00 UTC
        let firstReset = t0.addingTimeInterval(3 * 86400)
        func reset(at t: Date) -> Date {
            var r = firstReset
            while r <= t { r = r.addingTimeInterval(7 * 86400) }
            return r
        }
        func feed(_ sid: String, used: Double, reset: Date, cost: Double) -> Data {
            let d: [String: Any] = ["session_id": sid, "cost": ["total_cost_usd": cost],
                                    "context_window": ["context_window_size": 1_000_000, "used_percentage": 10,
                                                       "current_usage": ["input_tokens": 1000, "output_tokens": 0, "cache_creation_input_tokens": 0,
                                                                         "cache_read_input_tokens": 0]],
                                    "rate_limits": ["seven_day": ["used_percentage": used, "resets_at": reset.timeIntervalSince1970]]]
            return (try? JSONSerialization.data(withJSONObject: d)) ?? Data()
        }
        func write(_ sid: String, _ d: Data, at t: Date) throws {
            let url = data.appendingPathComponent("sessions/\(sid).json")
            try d.write(to: url)
            try fm.setAttributes([.modificationDate: t], ofItemAtPath: url.path)
        }
        let reader = FeedReader(dataDir: data)
        var weeks = WeekRecords()
        var maxFiles = 0
        var weekStarts: [Date: Double] = [:]
        let step: TimeInterval = 15 * 60
        let scans = Int(14 * 86400 / step)
        var now = t0
        for k in 0..<scans {
            now = t0.addingTimeInterval(Double(k) * step)
            let r = reset(at: now)
            let weekStart = r.addingTimeInterval(-7 * 86400)
            // the figure climbs through each week from where it starts: a percent every ten hours
            let used = min(100, 5 + now.timeIntervalSince(max(weekStart, t0)) / 36_000)
            try write("main", feed("main", used: used, reset: r, cost: Double(k)), at: now)
            if now < t0.addingTimeInterval(2 * 86400) { try write("early", feed("early", used: used, reset: r, cost: Double(k)), at: now) }
            if now >= t0.addingTimeInterval(5 * 86400) { try write("late", feed("late", used: used, reset: r, cost: Double(k)), at: now) }
            let st = await reader.scan(now: now)
            let rec = try #require(st.limits?.windows["seven_day"], "scan \(k)")
            #expect(rec.resetsAt == r, "scan \(k)")
            if weekStarts[r] == nil { weekStarts[r] = rec.used }
            if let w = st.limits?.active("seven_day") { weeks.apply(LimitWindow(key: "seven_day", usedPercentage: w.used, resetsAt: w.resetsAt), at: now) }
            let files = try fm.contentsOfDirectory(atPath: data.appendingPathComponent("sessions").path)
            maxFiles = max(maxFiles, files.count)
            if now > t0.addingTimeInterval(2 * 86400 + 60) { #expect(!files.contains("early.json"), "scan \(k)") }
        }
        #expect(maxFiles <= 2)                                   // never the three files at once: early went before late came
        #expect(weekStarts.count == 3)                           // the first week and two resets
        #expect(weekStarts.values.allSatisfy { $0 < 10 })        // each week starts low, not at the last week's figure
        #expect(weeks.records.count == 3 && weeks.records.count <= 4)
        let held = await reader.scan(now: now).limits
        let reread = await FeedReader(dataDir: data).scan(now: now).limits
        #expect(reread?.windows == held?.windows)
        #expect(await reader.parseCount <= scans * 2 + 1)        // a file is parsed once per write, never again unchanged
    }
}
