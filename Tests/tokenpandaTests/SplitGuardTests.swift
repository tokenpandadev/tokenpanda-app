// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Testing
import Foundation
import AppKit
import Text
@testable import Feed
@testable import UI

/// 0.1.21 (spec 25.45): the cases Muter found untested in the files of the five split functions, written before the
/// splits so the splits are held to them.
struct SplitGuardTests {
    /// Three days ahead in whole seconds: merge drops a window whose reset has passed.
    static let reset = Date(timeIntervalSince1970: (Date().timeIntervalSince1970 + 3 * 86_400).rounded())

    func dataDir() throws -> URL {
        let url = TestTemp.root.appendingPathComponent("tokenpanda-tests-\(UUID().uuidString)", isDirectory: true)
        let sessions = url.appendingPathComponent("sessions")
        try FileManager.default.createDirectory(at: sessions, withIntermediateDirectories: true)
        return url
    }

    func feed(_ sid: String, context: Double, weekly: Double) throws -> Data {
        let window: [String: Any] = ["used_percentage": weekly, "resets_at": Self.reset.timeIntervalSince1970]
        let d: [String: Any] = ["session_id": sid, "context_window": ["used_percentage": context],
                                "rate_limits": ["seven_day": window]]
        return try JSONSerialization.data(withJSONObject: d)
    }

    func write(_ data: Data, as name: String, in dir: URL, at time: Date) throws {
        let url = dir.appendingPathComponent("sessions/\(name).json")
        try data.write(to: url)
        try FileManager.default.setAttributes([.modificationDate: time], ofItemAtPath: url.path)
    }

    func store(_ limits: Limits, in dir: URL) throws {
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .secondsSince1970
        try enc.encode(limits).write(to: dir.appendingPathComponent("limits.json"))
    }

    func stored(weekly: Double, asOf: Date, fedAt: Date) -> Limits {
        var l = Limits(asOf: asOf)
        l.windows["seven_day"] = Limits.Record(used: weekly, resetsAt: Self.reset)
        l.fedAt = fedAt
        return l
    }

    // MARK: FeedReader.scan

    /// The open sessions come largest context first, whatever the order of the files.
    @Test func openSessionsComeLargestContextFirst() async throws {
        let dir = try dataDir()
        let now = Date()
        try write(try feed("small", context: 12, weekly: 30), as: "a", in: dir, at: now.addingTimeInterval(-1))
        try write(try feed("large", context: 80, weekly: 30), as: "b", in: dir, at: now.addingTimeInterval(-1))
        try write(try feed("middle", context: 40, weekly: 30), as: "c", in: dir, at: now.addingTimeInterval(-1))
        let state = await FeedReader(dataDir: dir).scan(now: now)
        #expect(state.sessions.map(\.snapshot.sessionId) == ["large", "middle", "small"])
    }

    /// A stored feed time after now (the clock was ahead) does not hold back a file older than it, whether the time
    /// ahead is the feed time or the record time.
    @Test func aStoredTimeAheadDoesNotHoldBackTheFeed() async throws {
        let now = Date()
        let file = now.addingTimeInterval(-2)
        let fedAhead = try dataDir()
        let before = now.addingTimeInterval(-30), later = now.addingTimeInterval(3600)
        let justBefore = now.addingTimeInterval(-1)
        try store(stored(weekly: 10, asOf: before, fedAt: later), in: fedAhead)
        try write(try feed("s", context: 5, weekly: 55), as: "s", in: fedAhead, at: file)
        let a = await FeedReader(dataDir: fedAhead).scan(now: now)
        #expect(a.limits?.windows["seven_day"]?.used == 55)
        let asOfAhead = try dataDir()
        try store(stored(weekly: 10, asOf: later, fedAt: justBefore), in: asOfAhead)
        try write(try feed("s", context: 5, weekly: 55), as: "s", in: asOfAhead, at: file)
        let b = await FeedReader(dataDir: asOfAhead).scan(now: now)
        #expect(b.limits?.windows["seven_day"]?.used == 55)
        // neither ahead: a file older than the stored feed time changes nothing
        let neither = try dataDir()
        try store(stored(weekly: 10, asOf: now.addingTimeInterval(-30), fedAt: now.addingTimeInterval(-1)), in: neither)
        try write(try feed("s", context: 5, weekly: 55), as: "s", in: neither, at: file)
        let c = await FeedReader(dataDir: neither).scan(now: now)
        #expect(c.limits?.windows["seven_day"]?.used == 10)
    }

    /// A hidden window the feed carries again is shown again.
    @Test func aHiddenWindowTheFeedCarriesIsShownAgain() {
        let dayBefore = Self.reset.addingTimeInterval(-86_400)
        var l = stored(weekly: 10, asOf: dayBefore, fedAt: dayBefore)
        l.hidden = ["seven_day", "five_hour"]
        let window = LimitWindow(key: "seven_day", usedPercentage: 20, resetsAt: Self.reset)
        l.apply(["seven_day": window], at: Self.reset.addingTimeInterval(-3600))
        #expect(l.hidden == ["five_hour"])
        #expect(l.active("seven_day") != nil && l.active("five_hour") == nil)
    }

    // MARK: SnapshotParser.parse

    func parse(_ d: [String: Any]) throws -> Snapshot {
        try #require(SnapshotParser.parse(try JSONSerialization.data(withJSONObject: d), writtenAt: Self.reset))
    }

    /// The workspace's project folder wins over cwd; cwd stands in only when there is none.
    @Test func theWorkspaceFolderWinsOverTheWorkingDirectory() throws {
        let both = try parse(["session_id": "s", "workspace": ["project_dir": "/p/app"], "cwd": "/p/app/sub"])
        #expect(both.projectDir == "/p/app")
        #expect(try parse(["session_id": "s", "workspace": [:], "cwd": "/p/app/sub"]).projectDir == "/p/app/sub")
        #expect(try parse(["session_id": "s", "cwd": "/p/app/sub"]).projectDir == "/p/app/sub")
        #expect(try parse(["session_id": "s"]).projectDir == nil)
    }

    /// A spend limit alone carries no window, nor does a window left out as null; an object under any other key does.
    @Test func aSpendLimitAloneCarriesNoWindow() throws {
        let spend = try parse(["session_id": "s", "rate_limits": ["spend_limit": ["used_percentage": 3]]])
        #expect(!spend.rateLimitsCarriedWindows && spend.rateLimits == [:] && !spend.rateLimitsUnreadable)
        let null = try parse(["session_id": "s", "rate_limits": ["seven_day": NSNull()]])
        #expect(!null.rateLimitsCarriedWindows)
        let noReset: [String: Any] = ["used_percentage": 3, "resets_at": NSNull()]
        let passed = try parse(["session_id": "s", "rate_limits": ["seven_day": noReset]])
        #expect(passed.rateLimitsCarriedWindows && passed.rateLimits == [:])
    }

    // MARK: LaunchOptions.keptNoting

    func kept(_ argv: String...) -> (options: [String], dropped: [String])? {
        LaunchOptions.keptNoting(fromArguments: argv)
    }

    /// A variadic option keeps its paths and is named as dropped for its JSON value; an option whose only value is JSON
    /// goes, named.
    @Test func aJSONValueAmongPathsIsNamedAndLeftOut() throws {
        let some = try #require(kept("claude", "--mcp-config", "/a.json", "{\"mcpServers\": {}}", "--verbose"))
        #expect(some.options == ["--mcp-config", "/a.json", "--verbose"] && some.dropped == ["--mcp-config"])
        let only = try #require(kept("claude", "--settings", "{\"a\": 1}", "--verbose"))
        #expect(only.options == ["--verbose"] && only.dropped == ["--settings"])
        let paths = try #require(kept("claude", "--add-dir", "/a", "/b"))
        #expect(paths.options == ["--add-dir", "/a", "/b"] && paths.dropped.isEmpty)
        // an optional value is taken when one follows, and not when an option follows
        #expect(kept("claude", "--debug", "api", "--verbose")?.options == ["--debug", "api", "--verbose"])
        #expect(kept("claude", "--debug", "--verbose")?.options == ["--debug", "--verbose"])
        #expect(kept("node", "/x/cli.js", "--verbose") == nil)
        #expect(kept("node", "/x/claude/cli.js", "--verbose")?.options == ["--verbose"])
    }

    // MARK: LineView.rebuildAccessibility

    func lines(_ name: String) throws -> [Line] {
        Grammar.popover(ScreenBuilder.screen(try #require(Fixtures.all().first { $0.0 == name }?.1)))
    }

    /// The tabs sit inside their tab group; a checkbox sits on the view itself.
    @Test @MainActor func aTabsParentIsItsGroupAndACheckboxsIsTheView() throws {
        let v = LineView()
        v.lines = try lines("settings")
        let tab = try #require(v.controls.firstIndex { $0.label == "Claude" })
        let group = try #require(v.accessibilityElement(forControl: tab)?.accessibilityParent() as? PanelElement)
        #expect(group.accessibilityRole() == .tabGroup)
        let box = try #require(v.controls.firstIndex { $0.label == "List price equivalent" })
        #expect(v.accessibilityElement(forControl: box)?.accessibilityParent() as? LineView === v)
    }

    /// An image line with no control is kept under its place and "image", a text line under its place and its words
    /// without figures. The memory grid is a key figure, so its image line is made not focusable here: with a control
    /// it would be keyed by the control and the "image" key would go untested.
    @Test @MainActor func anImageLineIsKeyedAsAnImage() throws {
        let v = LineView()
        let name = try #require(Fixtures.all().first { f in
            Grammar.popover(ScreenBuilder.screen(f.1)).contains { $0.image && !$0.hidden }
        }?.0)
        var fixture = try lines(name)
        let li = try #require(fixture.firstIndex { $0.image && !$0.hidden })
        fixture[li].focusable = false
        v.lines = fixture
        #expect(!v.controls.contains { $0.line == li })
        let image = try #require(v.elements["t|\(li)|image"])
        #expect(image.accessibilityRole() == .image && image.rect.minY == v.lineY(li))
        #expect(!v.elements.keys.contains { $0.hasSuffix("|image") && $0 != "t|\(li)|image" })
        let text = try #require(v.lines.indices.first { i in
            let l = v.lines[i]
            let blank = l.plain.trimmingCharacters(in: .whitespaces).isEmpty
            return !l.image && !l.hidden && !blank && !v.controls.contains { $0.line == i }
        })
        let words = String(v.lines[text].plain.filter { !$0.isNumber }.trimmingCharacters(in: .whitespaces).prefix(24))
        #expect(v.elements["t|\(text)|\(words)"]?.accessibilityRole() == .staticText)
    }

    /// A control whose value moved is listed for the value notice; one that did not is not (after the split, through
    /// the rebuild's own value, since the notice itself is VoiceOver's and no test posts one).
    @Test @MainActor func aControlWhoseValueMovedIsListedForTheNotice() throws {
        let v = LineView()
        v.lines = try lines("settings")
        let box = try #require(v.controls.firstIndex { $0.kind == .checkbox && $0.checked == true })
        let e = try #require(v.accessibilityElement(forControl: box))
        var same = LineView.AccessBuild()
        _ = v.controlElement(box, parent: v, into: &same)
        #expect(same.changed.isEmpty)
        e.setAccessibilityValue(NSNumber(value: 0))
        var moved = LineView.AccessBuild()
        _ = v.controlElement(box, parent: v, into: &moved)
        #expect(moved.changed.count == 1 && moved.changed.first === e)
    }
}
