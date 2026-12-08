// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
// What a feed scan does with each snapshot it reads, and the limits it applies at the end. Split from FeedReader.swift
// in 0.1.21 (code quality): FeedReader.scan was one function of complexity 50; the rules and their order are as before.
import Foundation

extension FeedReader {
    /// What one scan gathers from the files, before the reader's state takes it over.
    struct ScanPass {
        var sessions: [OpenSession] = []
        var feeds: [[String: LimitWindow]] = []
        var replyFeeds: [[String: LimitWindow]] = []      // the feeds of sessions that replied in this scan
        // replies lower than the same session's own figure at the same reset
        var dropFeeds: [[String: LimitWindow]] = []
        var newReplyFeeds: [[String: LimitWindow]] = []   // replies of sessions whose file carried no windows before
        var windows: [String: [String: LimitWindow]] = [:]
        var figures: [String: ReplyFigures] = [:]
        var parsed: [String: Parsed] = [:]
        var newestLimits: Date?
        var lastWrite: Date?
        var repliedAt: Date?
        var formatChanged = false
        var carriedWindows = false
    }

    /// A snapshot into the pass: its write time, its figures, its windows and whether its session is open.
    func take(_ snap: Snapshot, writtenAt mtime: Date, now: Date, into pass: inout ScanPass) {
        if mtime > (pass.lastWrite ?? .distantPast) { pass.lastWrite = mtime }
        let figures = ReplyFigures(tokens: snap.currentUsageTokens, cost: snap.totalCostUSD)
        // a reply: a session seen before whose figures moved; the first sight of a file after launch is not one
        let replied = snap.currentUsageTokens != nil && figuresSeen[snap.sessionId].map { $0 != figures } == true
        if snap.rateLimitsUnreadable {
            pass.formatChanged = true      // windows under keys the parser does not know: never read as "no windows"
        } else if snap.rateLimits != nil || replied {
            addFeed(snap, writtenAt: mtime, replied: replied, into: &pass)
        }
        pass.figures[snap.sessionId] = figures
        if let rl = snap.rateLimits { pass.windows[snap.sessionId] = rl }
        if OpenSessionsRule.isOpen(writtenAt: mtime, now: now) { pass.sessions.append(OpenSession(snapshot: snap)) }
    }

    /// A feed with windows, or a reply without rate_limits (an API key, Bedrock, Vertex): a feed with no plan windows.
    func addFeed(_ snap: Snapshot, writtenAt mtime: Date, replied: Bool, into pass: inout ScanPass) {
        pass.feeds.append(snap.rateLimits ?? [:])
        if snap.rateLimitsCarriedWindows { pass.carriedWindows = true }
        if mtime > (pass.newestLimits ?? .distantPast) { pass.newestLimits = mtime }
        guard replied else { return }
        pass.repliedAt = max(pass.repliedAt ?? mtime, mtime)
        guard let rl = snap.rateLimits else { return }
        noteReply(rl, session: snap.sessionId, into: &pass)
    }

    /// A reply with windows. A figure before only counts once the session replied in this run: the first look after a
    /// launch may already show a reset that came while the app was closed (verifier NF-4).
    func noteReply(_ rl: [String: LimitWindow], session sid: String, into pass: inout ScanPass) {
        pass.replyFeeds.append(rl)
        if let before = windowsSeen[sid], repliedSessions.contains(sid) {
            let dropped = rl.filter { key, w in
                before[key].map { $0.resetsAt == w.resetsAt && w.usedPercentage < $0.usedPercentage } ?? false
            }
            if !dropped.isEmpty { pass.dropFeeds.append(dropped) }
        } else {
            pass.newReplyFeeds.append(rl)
        }
        repliedSessions.insert(sid)
    }

    /// The pass's feeds onto the kept limits, when a file is newer than the last feed. A stored time after now was
    /// written while the clock was ahead: it would hold back every file until the clock catches up, so the newest file
    /// is taken whatever its time.
    func applyLimits(_ pass: ScanPass, now: Date) {
        let ahead = limits.map {
            OpenSessionsRule.isAhead($0.fedAt, now: now) || OpenSessionsRule.isAhead($0.asOf, now: now)
        } ?? false
        guard let t = pass.newestLimits, ahead || t > (limits?.fedAt ?? .distantPast) else { return }
        var l = limits ?? Limits(asOf: t)
        l.apply(Limits.merge(pass.feeds, now: now), at: t, repliedAt: pass.repliedAt,
                carriedWindows: pass.carriedWindows,
                replies: Limits.merge(pass.replyFeeds, now: now), drops: Limits.merge(pass.dropFeeds, now: now),
                newReplies: Limits.merge(pass.newReplyFeeds, now: now))
        guard l != limits else { return }
        limits = l
        persistIfDue(now: now)
    }
}
