// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Foundation
import UserNotifications
import Feed
import Pace

/// What the app knows about its notification permission, from what System Settings says now.
public enum NotificationPermission: Sendable, Equatable {
    case unavailable, undecided, allowed, denied

    /// notDetermined (never asked, or reset with tccutil) is undecided and is asked again at the next nudge;
    /// provisional counts as allowed; a denial is never asked again, the Settings note points to System Settings.
    public static func from(_ status: UNAuthorizationStatus) -> NotificationPermission {
        switch status {
        case .authorized, .provisional: return .allowed
        case .denied: return .denied
        default: return .undecided
        }
    }
}

/// What the permission prompt came back with.
public enum NotificationPromptReply: Sendable, Equatable {
    /// The user chose Allow.
    case allowed
    /// An answer that is not Allow, or macOS refusing the request because notifications are not allowed for the app.
    case notAllowed
    /// The request failed: no answer, and no question of its own.
    case failed
}

/// The permission as the newest read or answer says it. A read of System Settings is asynchronous, so a reply that
/// started before a newer read, or before the answer to the prompt, is stale and must not write over them; a counter
/// orders them. The Notifier gives it the notification centre's read and prompt; the tests give it their own, to play
/// the orders out (0.1.15, audit F-4).
///
/// The question that was asked and not answered yet is kept apart from a denial (0.1.21, S2d): macOS 26 reports denied
/// while its permission alert is still up, and again on later launches when the alert went away unanswered. So once
/// the app asked, a denied read counts only after the prompt came back: until then the state stays undecided, Settings
/// says the question is open, and the next launch asks again, at the first open of the panel, nudge or notice due, or
/// tick of Nudge or Reopen sessions. The mark lives in the preferences, so a quit or a restart keeps it. Any reply
/// but Allow, a failed request included, followed by a denied read is a denial: off has a link to System Settings
/// that ends it, while a denial read as an open question would be asked about at every launch with no end.
@MainActor
public final class PermissionReader {
    public private(set) var state: NotificationPermission
    /// Asked and not answered yet, by this launch or an earlier one.
    public private(set) var questionOpen: Bool
    private let read: @MainActor () async -> NotificationPermission
    /// The prompt.
    private let ask: @MainActor () async -> NotificationPromptReply
    /// Keeps questionOpen across launches.
    private let remember: @MainActor (Bool) -> Void
    /// Counts reads and answers, so only the newest one sets the state.
    private var ticket = 0
    /// The prompt came back this launch with something other than Allow: the next denied read is a denial.
    private var cameBackNo = false
    /// When the last read started; while notifications are off the feed passes read again at most this often.
    public private(set) var lastRead: Date?
    public static let deniedReread: TimeInterval = 60

    public init(state: NotificationPermission = .undecided, questionOpen: Bool = false,
                read: @escaping @MainActor () async -> NotificationPermission,
                ask: @escaping @MainActor () async -> NotificationPromptReply,
                remember: @escaping @MainActor (Bool) -> Void = { _ in }) {
        self.state = state
        self.questionOpen = questionOpen
        self.read = read
        self.ask = ask
        self.remember = remember
    }

    /// Whether a feed pass may read the permission now: always, except while it is off, then once a minute. The panel's
    /// open reads it anyway (0.1.15, spec 20.6.7).
    public func mayRead(now: Date) -> Bool {
        guard state == .denied, let last = lastRead else { return true }
        return now.timeIntervalSince(last) >= Self.deniedReread
    }

    /// Reads what the user decided, without asking. True when the state or the open question moved; a stale reply
    /// changes nothing.
    @discardableResult
    public func refresh(now: Date = Date()) async -> Bool {
        lastRead = now
        ticket += 1
        let mine = ticket
        let read = await read()
        guard mine == ticket else { return false }
        return take(read)
    }

    /// Whether this launch asked already: an app whose request went unanswered is not asked at every nudge.
    public private(set) var asked = false

    /// At an open of the panel: a question an earlier launch left open is asked again, once a launch, where its note
    /// shows; otherwise only a read. Never at launch itself, and never for a user who was never asked. True when the
    /// state or the open question moved.
    @discardableResult
    public func refreshAsking(now: Date = Date()) async -> Bool {
        guard questionOpen, !asked else { return await refresh(now: now) }
        let before = (state, questionOpen)
        await authorize(now: now)
        return before != (state, questionOpen)
    }

    /// Asks when the user never answered, once a launch; otherwise takes what System Settings says now.
    public func authorize(now: Date = Date()) async {
        lastRead = now
        ticket += 1
        let mine = ticket
        let read = await read()
        // a refresh that started later and answered first is newer: this read is dropped (0.1.19, review; spec 9)
        if mine == ticket { take(read) }
        guard state == .undecided, !asked else { return }
        asked = true
        let openBefore = questionOpen
        setOpen(true)   // before the prompt: a quit while it is up leaves the question open for the next launch
        let reply = await ask()
        ticket += 1   // the answer is newer than any read that started while the prompt was up
        switch reply {
        case .allowed:
            state = .allowed
            setOpen(false)
            return
        case .notAllowed:
            cameBackNo = true
        case .failed:
            cameBackNo = true
            setOpen(openBefore)   // the request failed: it opened no question of its own
        }
        // the system decides: denied is a denial now (Don't Allow, or a denial macOS already held), notDetermined
        // leaves the app undecided. Whether macOS 26 also replies false when its banner goes away unanswered while
        // the app runs is for the VM run; if it does, Settings says off, with the link that ends it.
        let mineAfter = ticket
        let after = await self.read()
        if mineAfter == ticket { take(after) }
    }

    /// Takes a read of System Settings. Allowed answers the question; denied counts only once the prompt came back,
    /// otherwise it is macOS's state while its alert is up or after it went away unanswered. True when the state or
    /// the open question moved.
    @discardableResult
    private func take(_ read: NotificationPermission) -> Bool {
        let before = (state, questionOpen)
        switch read {
        case .allowed:
            setOpen(false)
            state = .allowed
        case .denied where questionOpen && !cameBackNo:
            state = .undecided
        case .denied:
            setOpen(false)
            state = .denied
        case .undecided, .unavailable:
            state = read
        }
        return before != (state, questionOpen)
    }

    private func setOpen(_ open: Bool) {
        guard open != questionOpen else { return }
        questionOpen = open
        remember(open)
    }
}

/// What a click on one of the app's notifications does. Only the Reopen button starts sessions; a click on the
/// notification itself opens the panel, as README, the privacy page and Settings say (0.1.19, audit F-50: until 0.1.18
/// the body click started the sessions too).
public enum NotificationClick: Sendable, Equatable {
    case reopen                    // Reopen on the restart notice
    case reopenEnded(String)       // Reopen on a session's end notice, with that notice's id
    case openPanel                 // the notification itself
    case nothing                   // dismissed, or a notification without a click of its own (the nudges)

    public static let reopenCategory = "reopen"
    public static let reopenAction = "reopen"
    public static let endedCategory = "ended"

    public static func decide(category: String, action: String, id: String) -> NotificationClick {
        guard category == reopenCategory || category == endedCategory else { return .nothing }
        if action == reopenAction { return category == reopenCategory ? .reopen : .reopenEnded(id) }
        if action == UNNotificationDefaultActionIdentifier { return .openPanel }
        return .nothing
    }
}

/// One nudge the rule asks for now: its preference key, its window (the reset, seconds since 1970) and its text.
public struct NudgeOffer: Sendable, Equatable {
    public var key: String
    public var window: Double
    public var title: String
    public var body: String
    public var id: String
    /// The notification's id, which is also what makes the window's nudge one notification.
    public init(key: String, window: Double, title: String, body: String, id: String) {
        self.key = key; self.window = window; self.title = title; self.body = body; self.id = id
    }
}

/// When a nudge is due (spec section 9, 20.6.8): Nudge ticked and the feed fresh; the weekly at 80% or more before
/// its reset; the 5h window from 15 minutes before its reset until the reset. Retired and hidden windows never nudge.
public enum NudgeRules {
    public static let weeklyAt = 80.0
    public static let fiveHourLead: TimeInterval = 15 * 60
    /// The preference keys of the marks, the names every version used.
    public static let weeklyKey = "nudgedWeeklyWindow"
    public static let fiveHourKey = "nudgedFiveHourWindow"

    /// How far two resets of one mark may lie apart and still be one window: 2 hours, for both marks. A feed whose
    /// resets_at moves by seconds or an hour keeps its nudge spent (0.1.21, F-122). Kept small: FeedReader takes a new
    /// window less than a full length on (the old one passed, or another account took over), and that one gets its own.
    static let sameWindowTolerance: TimeInterval = 2 * 3600

    public static func sameWindow(_ a: Double, _ b: Double) -> Bool {
        abs(a - b) < sameWindowTolerance
    }

    public static func due(limits: Limits?, now: Date, enabled: Bool) -> [NudgeOffer] {
        guard enabled, let l = limits, !OpenSessionsRule.isStale(asOf: l.asOf, now: now) else { return [] }
        var out: [NudgeOffer] = []
        if let w = l.active("seven_day"), let length = WindowKind.length(forKey: "seven_day"), w.used >= weeklyAt, now < w.resetsAt {
            let start = w.resetsAt.addingTimeInterval(-length)
            let body = PaceModel.reading(used: w.used, start: start, reset: w.resetsAt, now: now).map { PaceModel.nudgeBody($0) } ?? ""
            out.append(NudgeOffer(key: weeklyKey, window: w.resetsAt.timeIntervalSince1970, title: "Weekly at \(Int(w.used.rounded()))%",
                                  body: body, id: "weekly-\(Int(w.resetsAt.timeIntervalSince1970))"))
        }
        if let f = l.active("five_hour"), now >= f.resetsAt.addingTimeInterval(-fiveHourLead), now < f.resetsAt {
            out.append(NudgeOffer(key: fiveHourKey, window: f.resetsAt.timeIntervalSince1970, title: "5h window ends in 15 min",
                                  body: "\(Int(f.used.rounded()))% used.", id: "five-\(Int(f.resetsAt.timeIntervalSince1970))"))
        }
        return out
    }
}

/// Each nudge once per window, and spent only when it was posted. Until 0.1.14 the window was marked right after the
/// post was asked for, so a nudge due while notifications were off was lost for that window (0.1.15, flow test 04.10).
/// The order: ask for the permission, check the rule again with that moment's clock and feed (a prompt may have been
/// up for hours), mark, post, and take the mark back when the post was refused. Marking first means an app quit
/// between the post and the mark never posts the window twice. The marks stay in the preferences as before.
@MainActor
public final class NudgeLedger {
    private let mark: (String) -> Double?
    private let setMark: (String, Double?) -> Void
    /// Windows whose post is on its way, by key and window: a second check of the same window waits for it, the next
    /// window does not.
    private var inFlight: [(key: String, window: Double)] = []

    public init(mark: @escaping (String) -> Double?, setMark: @escaping (String, Double?) -> Void) {
        self.mark = mark
        self.setMark = setMark
    }

    /// Whether the mark of this key already names this window, within NudgeRules.sameWindow.
    func given(_ key: String, _ window: Double) -> Bool {
        mark(key).map { NudgeRules.sameWindow($0, window) } ?? false
    }

    func onItsWay(_ key: String, _ window: Double) -> Bool {
        inFlight.contains { $0.key == key && NudgeRules.sameWindow($0.window, window) }
    }

    /// Whether the window still has its nudge to give: not marked, and no post of it on its way.
    public func isDue(_ key: String, window: Double) -> Bool { !given(key, window) && !onItsWay(key, window) }

    /// Gives the offer's window its nudge unless it was given or is on its way. ask settles the permission (it may
    /// prompt), stillDue checks the rule again after it, post says whether the centre took the notification.
    /// Returns the task, or nil when nothing was started.
    @discardableResult
    public func offer(_ o: NudgeOffer, ask: @escaping @MainActor () async -> Void, stillDue: @escaping @MainActor (NudgeOffer) -> Bool,
                      post: @escaping @MainActor () async -> Bool) -> Task<Bool, Never>? {
        guard isDue(o.key, window: o.window) else { return nil }
        inFlight.append((o.key, o.window))
        return Task { @MainActor in
            defer { inFlight.removeAll { $0.key == o.key && $0.window == o.window } }
            await ask()
            guard stillDue(o), !given(o.key, o.window) else { return false }
            let before = mark(o.key)
            setMark(o.key, o.window)
            let posted = await post()
            if !posted, mark(o.key) == o.window { setMark(o.key, before) }
            return posted
        }
    }
}
