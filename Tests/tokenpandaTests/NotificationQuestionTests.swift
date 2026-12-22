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
        var prompts: [CheckedContinuation<NotificationPromptReply, Never>] = []
        var replyAtOnce: NotificationPromptReply? = nil  // a reply with no banner, as for an app macOS already decided
        var stored: Bool? = nil                     // the preferences' mark, nil before the first ask
        func read() -> NotificationPermission { decided ?? (requested ? .denied : .undecided) }
        func ask() async -> NotificationPromptReply {
            asks += 1; requested = true
            if let reply = replyAtOnce { return reply }
            return await withCheckedContinuation { prompts.append($0) }
        }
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
        let again = Task { await second.refreshAsking() }              // the first open of the panel asks again
        #expect(await mac.settle { mac.prompts.count == 2 })
        #expect(mac.asks == 2)
        // Don't Allow: now denied is the user's, the mark goes, and no launch asks again
        mac.decided = .denied
        mac.prompts[1].resume(returning: .notAllowed)
        #expect(await again.value)
        #expect(second.state == .denied && !second.questionOpen && mac.stored == false)
        #expect(Notifier.note(for: second.state, questionOpen: second.questionOpen) == Grammar.notificationsOff)
        let third = mac.launch()
        await third.authorize()
        #expect(third.state == .denied && mac.asks == 2)
        mac.prompts[0].resume(returning: .failed)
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
        yes.prompts[0].resume(returning: .allowed)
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
        late.prompts[0].resume(returning: .failed)
        await a2.value
        // provisional counts as an answer too (NotificationPermission.from)
        #expect(NotificationPermission.from(.provisional) == .allowed)
        // Don't Allow while the panel's read is on its way: whichever lands last, denied is the user's now
        let no = Mac26Centre()
        let r4 = no.launch()
        let a4 = Task { await r4.authorize() }
        #expect(await no.settle { no.prompts.count == 1 })
        no.decided = .denied
        no.prompts[0].resume(returning: .notAllowed)
        await a4.value
        await r4.refresh()
        #expect(r4.state == .denied && !r4.questionOpen && no.stored == false)
    }

    /// A request that fails opens no question of its own: a system that holds no decision keeps the app undecided with
    /// no note. Followed by a denied read it is a denial, also with a question left open: a Don't Allow given in
    /// Notification Center while the app was closed must not read "wait for your answer" and be asked at every launch.
    @Test @MainActor func aFailedRequestOpensNoQuestionAndADeniedReadAfterItIsADenial() async {
        @MainActor final class Store { var mark: Bool? }
        let store = Store()
        let reader = PermissionReader(read: { .undecided }, ask: { .failed }, remember: { store.mark = $0 })
        await reader.authorize()
        #expect(reader.state == .undecided && !reader.questionOpen && store.mark != true)
        #expect(Notifier.note(for: reader.state, questionOpen: reader.questionOpen) == nil)
        let later = PermissionReader(questionOpen: true, read: { .denied }, ask: { .failed }, remember: { store.mark = $0 })
        await later.refresh()
        #expect(later.state == .undecided && later.questionOpen)        // before the ask: still the open question
        await later.authorize()
        #expect(later.state == .denied && !later.questionOpen && store.mark == false && later.asked)
        #expect(Notifier.note(for: later.state, questionOpen: later.questionOpen) == Grammar.notificationsOff)
        await later.authorize()
        #expect(later.state == .denied)
    }

    /// Review of 14737b1, finding 3: if macOS 26 replied false when its banner goes away unanswered while the app runs,
    /// the reply is taken as a denial (macOS reads denied then). Settings then says off, with the link to System
    /// Settings that ends it, never "wait" with no end; the VM run says which macOS does.
    @Test @MainActor func aFalseReplyWithNoDecisionReadsOffWithItsLink() async {
        let mac = Mac26Centre()
        mac.replyAtOnce = .notAllowed            // no one answered: decided stays nil, macOS reads denied
        let r = mac.launch()
        await r.authorize()
        #expect(mac.decided == nil && mac.asks == 1)
        #expect(r.state == .denied && !r.questionOpen && mac.stored == false)
        #expect(Notifier.note(for: r.state, questionOpen: r.questionOpen) == Grammar.notificationsOff)
        // a turn on in System Settings, through the link, is read at the next open
        mac.decided = .allowed
        #expect(await r.refreshAsking())
        #expect(r.state == .allowed && mac.asks == 1)
    }

    /// Review of 14737b1, finding 1: a denial macOS holds while the mark is still open (Don't Allow in Notification
    /// Center after a quit), with Nudge and Reopen sessions off, so no nudge or notice ever asks. The first open of
    /// the panel asks; macOS replies at once, without a banner, and the note turns to off. Launch alone never asks.
    @Test @MainActor func aDenialLeftAsAnOpenQuestionEndsAtTheFirstOpenOfThePanel() async {
        let mac = Mac26Centre()
        mac.stored = true
        mac.decided = .denied
        mac.replyAtOnce = .notAllowed
        let r = mac.launch()
        await r.refresh()                          // launch
        #expect(mac.asks == 0 && r.state == .undecided)
        #expect(Notifier.note(for: r.state, questionOpen: r.questionOpen) == Grammar.notificationsAsked)
        #expect(await r.refreshAsking())          // the panel opens
        #expect(mac.asks == 1 && r.state == .denied && !r.questionOpen && mac.stored == false)
        #expect(await r.refreshAsking() == false) // later opens only read
        #expect(mac.asks == 1)
        // the same with a request that throws (macOS refusing it), and with a never asked user: the open never asks
        let thrown = Mac26Centre()
        thrown.stored = true; thrown.decided = .denied; thrown.replyAtOnce = .failed
        let t = thrown.launch()
        await t.refreshAsking()
        #expect(t.state == .denied && thrown.stored == false)
        let fresh = Mac26Centre()
        let f = fresh.launch()
        await f.refreshAsking()
        #expect(fresh.asks == 0 && f.state == .undecided && !f.questionOpen)
    }
}

extension AppSuite {
    /// The Notifier's wiring of the reader: made at its first use, never outside a bundle; the open question read from
    /// and written to Settings.notificationQuestionOpen; the panel's open asks again, launch does not.
    @Suite @MainActor struct NotifierWiringTests {
        @Test func theReaderIsMadeAtFirstUseFromTheStoredMark() async throws {
            try await Rig.with { rig in
                let mac = NotificationQuestionTests.Mac26Centre()
                var made = 0
                let n = Notifier(available: true, reader: {
                    made += 1
                    return Notifier.reader(read: { mac.read() }, ask: { await mac.ask() })
                })
                #expect(made == 0)
                // stored after the notifier was made and before its first use: the reader takes it
                Settings.set(Settings.notificationQuestionOpen, true)
                mac.requested = true                                   // an earlier launch asked
                #expect(await n.settle(askIfOpen: false) == false)    // launch: the mark said open already, nothing moved
                #expect(made == 1 && mac.asks == 0)
                #expect(n.state == .undecided && n.noteForSettings == Grammar.notificationsAsked)
                // the open of the panel asks; Allow clears the mark in the store
                mac.replyAtOnce = .allowed                         // Allow in the banner
                #expect(await n.settle(askIfOpen: true))
                #expect(mac.asks == 1 && n.state == .allowed && n.noteForSettings == nil)
                #expect(rig.store.values[Settings.notificationQuestionOpen] as? Bool == false)
                #expect(made == 1)
            }
        }

        @Test func theFirstAskStoresTheMarkBeforeTheBanner() async throws {
            try await Rig.with { rig in
                let mac = NotificationQuestionTests.Mac26Centre()
                let n = Notifier(available: true, reader: { Notifier.reader(read: { mac.read() }, ask: { await mac.ask() }) })
                let ask = Task { await n.authorize() }
                #expect(await mac.settle { mac.prompts.count == 1 })
                #expect(rig.store.values[Settings.notificationQuestionOpen] as? Bool == true)
                #expect(await n.settle(askIfOpen: true) == false)    // asked this launch: the open only reads
                #expect(mac.asks == 1 && n.noteForSettings == Grammar.notificationsAsked)
                mac.decided = .denied
                mac.prompts[0].resume(returning: .notAllowed)
                await ask.value
                #expect(n.noteForSettings == Grammar.notificationsOff)
                #expect(rig.store.values[Settings.notificationQuestionOpen] as? Bool == false)
            }
        }

        @Test func outsideABundleTheReaderIsNeverMade() async throws {
            try await Rig.with { rig in
                var made = 0
                let n = Notifier(available: false, reader: { made += 1; return PermissionReader(read: { .denied }, ask: { .failed }) })
                #expect(await n.settle(askIfOpen: true) == false)
                await n.authorize()
                #expect(n.state == .unavailable && !n.mayRead(now: Date()) && n.noteForSettings == "Notifications need the app bundle")
                #expect(made == 0 && rig.store.values.isEmpty)
            }
        }
    }
}
