// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Testing
import Foundation
import Text
import UI
@testable import tokenpanda

/// 0.1.21, S2d: the notification question that was asked and not answered yet, kept apart from a denial across
/// launches, and the Settings note each state gives.
struct NotificationQuestionTests {
    /// macOS as the VM run of the signed 0.1.21 at 5036cdc saw it: once the app asked, the system reports denied while
    /// its alert is still up, and again after the alert went away unanswered, also on later launches. A stand-in centre
    /// plays that; the mark of the open question lives in a store that outlives each reader, as the preferences do.
    @MainActor final class Mac26Centre {
        var decided: NotificationPermission? = nil   // what the user answered; nil while nobody did
        var requested = false
        var asks = 0
        var prompts: [CheckedContinuation<Bool?, Never>] = []
        var stored: Bool? = nil                     // the preferences' mark, nil before the first ask
        func read() -> NotificationPermission { decided ?? (requested ? .denied : .undecided) }
        func ask() async -> Bool? { asks += 1; requested = true; return await withCheckedContinuation { prompts.append($0) } }
        /// One launch: a new reader from the stored mark.
        func launch() -> PermissionReader {
            PermissionReader(questionOpen: stored ?? false, read: { self.read() }, ask: { await self.ask() },
                             remember: { self.stored = $0 })
        }
        func settle(_ done: () -> Bool) async -> Bool {
            for _ in 0..<1000 where !done() { await Task.yield() }
            return done()
        }
    }

    /// S2d (VM run of 5036cdc, finding 1): while the alert is up a read says denied, and Settings said "Notifications
    /// are off"; after a quit with the alert unanswered no launch asked again. Now the question stays open, its note
    /// says so, and each later launch asks once more until the user answers.
    @Test @MainActor func aQuestionLeftOpenIsAskedAgainAtTheNextLaunch() async {
        let mac = Mac26Centre()
        let first = mac.launch()
        await first.refresh()
        #expect(first.state == .undecided && !first.questionOpen)      // never asked: no note
        #expect(Notifier.note(for: first.state, questionOpen: first.questionOpen) == nil)
        let nudge = Task { await first.authorize() }                   // the first nudge is due: the alert comes
        #expect(await mac.settle { mac.prompts.count == 1 })
        #expect(mac.stored == true)                                     // kept before the alert, for a quit while it is up
        // the panel opens while the alert is up: macOS says denied, the question is still open
        #expect(await first.refresh() == false)
        #expect(first.state == .undecided && first.questionOpen)
        #expect(Notifier.note(for: first.state, questionOpen: first.questionOpen) == Grammar.notificationsAsked)
        #expect(first.mayRead(now: Date()))                             // not off: read at every pass, for an Allow
        await first.authorize()
        #expect(mac.asks == 1)                                          // once a launch
        #expect(first.state != .allowed)                                // no nudge is posted meanwhile
        // Cmd Q: usernoted takes the alert away unanswered; the process ends with the request still out, so the first
        // launch's reader hears nothing more (its prompt is let go at the end of the test)
        // the next launch: denied again from macOS, the stored mark says the question is open
        let second = mac.launch()
        #expect(second.questionOpen)
        await second.refresh()
        #expect(second.state == .undecided)
        #expect(Notifier.note(for: second.state, questionOpen: second.questionOpen) == Grammar.notificationsAsked)
        let again = Task { await second.authorize() }                  // its first nudge asks again
        #expect(await mac.settle { mac.prompts.count == 2 })
        #expect(mac.asks == 2)
        // Don't Allow: now denied is the user's, the mark goes, and no launch asks again
        mac.decided = .denied
        mac.prompts[1].resume(returning: false)
        await again.value
        #expect(second.state == .denied && !second.questionOpen && mac.stored == false)
        #expect(Notifier.note(for: second.state, questionOpen: second.questionOpen) == Grammar.notificationsOff)
        let third = mac.launch()
        await third.authorize()
        #expect(third.state == .denied && mac.asks == 2)
        mac.prompts[0].resume(returning: nil)
        await nudge.value
    }

    /// Each answer closes the open question the same way, from whichever read or reply comes first.
    @Test @MainActor func anyAnswerClosesTheOpenQuestion() async {
        // Allow in the alert
        let yes = Mac26Centre()
        let r1 = yes.launch()
        let a1 = Task { await r1.authorize() }
        #expect(await yes.settle { yes.prompts.count == 1 })
        yes.decided = .allowed
        yes.prompts[0].resume(returning: true)
        await a1.value
        #expect(r1.state == .allowed && !r1.questionOpen && yes.stored == false)
        // Allow later, in Notification Center after a quit: the next launch's read takes it, nothing is asked
        let late = Mac26Centre()
        let r2 = late.launch()
        let a2 = Task { await r2.authorize() }
        #expect(await late.settle { late.prompts.count == 1 })
        // the app quits with the alert up; the user allows in Notification Center
        late.decided = .allowed
        let r3 = late.launch()
        #expect(r3.questionOpen)
        await r3.authorize()
        #expect(r3.state == .allowed && !r3.questionOpen && late.stored == false && late.asks == 1)
        late.prompts[0].resume(returning: nil)
        await a2.value
        // provisional counts as an answer too (NotificationPermission.from)
        #expect(NotificationPermission.from(.provisional) == .allowed)
        // Don't Allow while the panel's read is on its way: whichever lands last, denied is the user's now
        let no = Mac26Centre()
        let r4 = no.launch()
        let a4 = Task { await r4.authorize() }
        #expect(await no.settle { no.prompts.count == 1 })
        no.decided = .denied
        no.prompts[0].resume(returning: false)
        await a4.value
        await r4.refresh()
        #expect(r4.state == .denied && !r4.questionOpen && no.stored == false)
    }

    /// A request that fails asks nothing: the question is not marked open by it, and a system that holds no decision
    /// keeps the app undecided with no note.
    @Test @MainActor func aFailedRequestOpensNoQuestion() async {
        @MainActor final class Store { var mark: Bool? }
        let store = Store()
        let reader = PermissionReader(read: { .undecided }, ask: { nil }, remember: { store.mark = $0 })
        await reader.authorize()
        #expect(reader.state == .undecided && !reader.questionOpen && store.mark != true)
        #expect(Notifier.note(for: reader.state, questionOpen: reader.questionOpen) == nil)
        // and one that fails on a later launch keeps the question as an earlier launch left it
        let later = PermissionReader(questionOpen: true, read: { .denied }, ask: { nil }, remember: { store.mark = $0 })
        await later.authorize()
        #expect(later.state == .undecided && later.questionOpen && later.asked)
    }
}
