// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Testing
import Foundation
@testable import UI

/// One nudge per window when the feed's reset moves (spec 25.51, F-122).
@MainActor
struct NudgeWindowTests {
    @MainActor final class Marks { var stored: [String: Double] = [:] }

    static func offer(_ key: String, _ w: Double) -> NudgeOffer {
        NudgeOffer(key: key, window: w, title: "Weekly at 85%", body: "", id: "weekly-\(Int(w))")
    }

    @Test func aResetThatMovesKeepsItsNudgeSpent() async throws {
        let marks = Marks()
        let ledger = NudgeLedger(mark: { marks.stored[$0] }, setMark: { marks.stored[$0] = $1 })
        let key = NudgeRules.weeklyKey, window = 1_762_250_000.0
        var posts = 0
        let started = ledger.offer(Self.offer(key, window), ask: {}, stillDue: { _ in true },
                                   post: { posts += 1; return true })
        let first = try #require(started)
        #expect(await first.value)
        #expect(posts == 1)
        // the feed's resets_at moves by seconds, back, or by an hour: the same window, no second nudge
        for moved in [window + 1, window + 7, window - 30, window + 3600, window - 3600] {
            #expect(!ledger.isDue(key, window: moved))
            let again = ledger.offer(Self.offer(key, moved), ask: {}, stillDue: { _ in true },
                                     post: { posts += 1; return true })
            #expect(again == nil)
        }
        #expect(posts == 1)
        // a reset 2 days on is a new window, as FeedReader takes one after the old passed or another account (0.1.20
        // posted it); the next week too
        #expect(ledger.isDue(key, window: window + 2 * 86_400))
        #expect(ledger.isDue(key, window: window + 7 * 86_400))
        // the 5h mark the same: an hour off is the same window, 5 hours on the next
        let five = NudgeRules.fiveHourKey
        marks.stored[five] = 1_000_000
        #expect(!ledger.isDue(five, window: 1_000_000 + 3600) && !ledger.isDue(five, window: 1_000_000 - 60))
        #expect(ledger.isDue(five, window: 1_000_000 + 5 * 3600))
        // the edge: 2 hours
        #expect(NudgeRules.sameWindow(0, 2 * 3600 - 1) && !NudgeRules.sameWindow(0, 2 * 3600))
    }

    @Test func aMovedResetWaitsForThePostOnItsWay() async throws {
        let marks = Marks()
        let ledger = NudgeLedger(mark: { marks.stored[$0] }, setMark: { marks.stored[$0] = $1 })
        let key = NudgeRules.weeklyKey, window = 1_762_250_000.0
        var prompt: CheckedContinuation<Void, Never>?
        let started = ledger.offer(Self.offer(key, window), ask: { await withCheckedContinuation { prompt = $0 } },
                                   stillDue: { _ in true }, post: { true })
        let task = try #require(started)
        for _ in 0..<1000 where prompt == nil { await Task.yield() }
        // the permission prompt is up, nothing is marked yet: only the post on its way holds back the moved reset
        #expect(marks.stored[key] == nil)
        #expect(!ledger.isDue(key, window: window + 5) && !ledger.isDue(key, window: window + 3600))
        #expect(ledger.isDue(key, window: window + 2 * 86_400))
        try #require(prompt).resume()
        #expect(await task.value)
        #expect(marks.stored[key] == window)
    }
}
