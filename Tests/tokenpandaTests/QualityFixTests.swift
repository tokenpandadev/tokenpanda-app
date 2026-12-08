// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Testing
import Foundation
import AppKit
import Prices
@testable import Text
@testable import Feed
@testable import Transcripts
@testable import UI

/// 0.1.21 code quality (spec 25.42): each force unwrap taken out of the app gets the case it assumed away.
struct QualityFixTests {
    static let now = Date(timeIntervalSince1970: 1_793_620_800)   // 2026-11-02 12:00 UTC
    static let hour: TimeInterval = 3600
    static var utc: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(secondsFromGMT: 0) ?? c.timeZone
        return c
    }

    static func record(_ offset: TimeInterval) -> UsageRecord {
        UsageRecord(timestamp: now.addingTimeInterval(offset), model: "claude-fable-5-1", project: "p", session: "s",
                    isAgent: false, usage: Usage(input: 1, output: 0, cacheRead: 0, cacheWrite: 0))
    }

    /// 25.42 (a): the window edges come from the earliest record whatever the order, the first record of a window
    /// included; with no record there is no edge.
    @Test func theNextEdgeComesFromTheEarliestRecordInAnyOrder() {
        let day = 24 * Self.hour
        func edge(_ offsets: [TimeInterval]) -> Date? {
            Aggregator.summarize(offsets.map(Self.record), now: Self.now, calendar: Self.utc).nextEdge
        }
        #expect(edge([]) == nil)
        // ahead of now only: the nearest one enters first
        #expect(edge([3 * Self.hour, Self.hour, 2 * Self.hour]) == Self.now.addingTimeInterval(Self.hour))
        // in the week, out of order: the oldest leaves the week first
        #expect(edge([-2 * day, -5 * day, -1 * day]) == Self.now.addingTimeInterval(2 * day))
        // older than a week only: the oldest leaves the month
        #expect(edge([-10 * day, -20 * day, -15 * day]) == Self.now.addingTimeInterval(10 * day))
    }

    /// 25.42 (b): the names a notification lists, joined for no name, one, two and more.
    @Test func sessionNamesJoinNoneOneAndMany() {
        #expect(SessionNames.join([]) == "")
        #expect(SessionNames.join(["Backend"]) == "Backend")
        #expect(SessionNames.join(["Backend", "Docs"]) == "Backend and Docs")
        #expect(SessionNames.join(["Backend", "Docs", "Web"]) == "Backend, Docs and Web")
        #expect(SessionNames.list([], named: []) == "")
    }

    /// 25.42 (c): a folder name met three times is numbered from its second sight, each kind on its own count.
    @Test func aFolderNameMetAgainIsNumbered() {
        let names = ["~/.claude", "~/.claude/", "~/.claude-a", "~/.claude", "/x", "~/.claude-b", "/y"]
        #expect(ProblemReport.folderNames(names) == ["~/.claude", "~/.claude 2", "~/.claude-(name)", "~/.claude 3",
                                                     "other folder", "~/.claude-(name) 2", "other folder 2"])
        #expect(ProblemReport.folderNames([]) == [])
    }

    /// 25.42 (d): the focused control goes and the next render has fewer controls: the focus moves to the last one and
    /// takes its key; with no control at all the focus goes.
    @Test @MainActor func theFocusOnAControlThatWentMovesToTheLastOrGoes() throws {
        let v = LineView()
        let many = try #require(Fixtures.all().first { $0.0 == "claude-overpace" }?.1)
        let fewer = try #require(Fixtures.all().first { $0.0 == "settings" }?.1)
        v.lines = Grammar.popover(ScreenBuilder.screen(many))
        let all = v.controls.count
        v.setFocus(all - 1, visible: true, announce: false)
        let gone = try #require(v.focusKey)
        v.lines = Grammar.popover(ScreenBuilder.screen(fewer))
        #expect(v.controls.count < all && !v.controls.contains { $0.key == gone })
        #expect(v.focus == v.controls.count - 1)
        #expect(v.focusKey == v.controls.last?.key)
        v.lines = []
        #expect(v.focus == nil && v.focusKey == nil)
    }
}
