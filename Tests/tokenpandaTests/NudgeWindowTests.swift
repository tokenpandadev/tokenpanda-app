// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Testing
import Foundation
@testable import UI

/// One nudge per window when the feed's reset moves (spec 25.51, F-122).
@MainActor
struct NudgeWindowTests {
    @MainActor final class Marks { var stored: [String: Double] = [:] }

    @Test func aResetThatMovesKeepsItsNudgeSpent() async throws {
        let marks = Marks()
        let ledger = NudgeLedger(mark: { marks.stored[$0] }, setMark: { marks.stored[$0] = $1 })
        let key = NudgeRules.weeklyKey, window = 1_762_250_000.0
        func offer(_ w: Double) -> NudgeOffer {
            NudgeOffer(key: key, window: w, title: "Weekly at 85%", body: "", id: "weekly-\(Int(w))")
        }
        var posts = 0
        let started = ledger.offer(offer(window), ask: {}, stillDue: { _ in true }, post: { posts += 1; return true })
        let first = try #require(started)
        #expect(await first.value)
        #expect(posts == 1)
        // the feed's resets_at moves by seconds, back, or by an hour: the same window, no second nudge
        for moved in [window + 1, window + 7, window - 30, window + 3600, window + 3 * 86_400] {
            #expect(!ledger.isDue(key, window: moved))
            let again = ledger.offer(offer(moved), ask: {}, stillDue: { _ in true }, post: { posts += 1; return true })
            #expect(again == nil)
        }
        #expect(posts == 1)
        // the next window, a full week on, has its own
        #expect(ledger.isDue(key, window: window + 7 * 86_400))
        // the 5h mark: within 2.5 hours the same window, 5 hours on the next
        let five = NudgeRules.fiveHourKey
        marks.stored[five] = 1_000_000
        #expect(!ledger.isDue(five, window: 1_000_000 + 3600) && !ledger.isDue(five, window: 1_000_000 + 2 * 3600))
        #expect(ledger.isDue(five, window: 1_000_000 + 5 * 3600))
        // the edges: half a window
        #expect(NudgeRules.sameWindow(key, 0, 3.5 * 86_400 - 1) && !NudgeRules.sameWindow(key, 0, 3.5 * 86_400))
        #expect(NudgeRules.sameWindow(five, 0, 2.5 * 3600 - 1) && !NudgeRules.sameWindow(five, 0, 2.5 * 3600))
    }
}
