// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Foundation

// The status line feed as the hook writes it, one file per session. The app reads these fields and nothing else.

public struct LimitWindow: Sendable, Equatable, Codable {
    public var key: String
    public var usedPercentage: Double
    public var resetsAt: Date
    public init(key: String, usedPercentage: Double, resetsAt: Date) { self.key = key; self.usedPercentage = usedPercentage; self.resetsAt = resetsAt }
}

public struct Snapshot: Sendable, Equatable {
    public var sessionId: String
    public var projectDir: String?
    public var transcriptPath: String?        // read only for session restore, which looks in it for a Remote Control line
    public var modelDisplayName: String?
    public var modelId: String?
    public var effortLevel: String?
    public var contextWindowSize: Int?
    public var contextUsedPercentage: Double?
    public var currentUsageTokens: Int?        // the four counts of current_usage summed; nil on the first call
    public var totalCostUSD: Double?
    public var linesAdded: Int?
    public var linesRemoved: Int?
    public var rateLimits: [String: LimitWindow]?   // absent on the first call of a session
    public var rateLimitsUnreadable = false          // rate_limits had entries besides spend_limit and none read as a window
    public var rateLimitsCarriedWindows = false      // rate_limits had a window entry, read or not (passed, null reset)
    public var writtenAt: Date

    public init(sessionId: String, writtenAt: Date) { self.sessionId = sessionId; self.writtenAt = writtenAt }

    public var projectName: String? { projectDir.map { ($0 as NSString).lastPathComponent } }
}

public enum SnapshotParser {
    public static func parse(_ data: Data, writtenAt: Date) -> Snapshot? {
        guard let d = object(try? JSONSerialization.jsonObject(with: data)),
              let sid = text(d["session_id"]) else { return nil }
        var s = Snapshot(sessionId: sid, writtenAt: writtenAt)
        readSession(d, into: &s)
        if let c = object(d["context_window"]) { readContext(c, into: &s) }
        if let c = object(d["cost"]) { readCost(c, into: &s) }
        if let r = object(d["rate_limits"]) { readLimits(r, into: &s) }
        return s
    }

    static func object(_ v: Any?) -> [String: Any]? { v as? [String: Any] }
    static func text(_ v: Any?) -> String? { v as? String }

    /// The folder, the transcript, the model and the effort.
    static func readSession(_ d: [String: Any], into s: inout Snapshot) {
        s.projectDir = text(object(d["workspace"])?["project_dir"]) ?? text(d["cwd"])
        s.transcriptPath = text(d["transcript_path"])
        let model = object(d["model"])
        s.modelDisplayName = text(model?["display_name"])
        s.modelId = text(model?["id"])
        s.effortLevel = text(object(d["effort"])?["level"])
    }

    static func readContext(_ c: [String: Any], into s: inout Snapshot) {
        s.contextWindowSize = count(c["context_window_size"])
        s.contextUsedPercentage = percent(c["used_percentage"])
        guard let u = object(c["current_usage"]) else { return }
        let keys = ["input_tokens", "output_tokens", "cache_creation_input_tokens", "cache_read_input_tokens"]
        s.currentUsageTokens = keys.reduce(0) { $0 + (count(u[$1]) ?? 0) }
    }

    static func readCost(_ c: [String: Any], into s: inout Snapshot) {
        s.totalCostUSD = number(c["total_cost_usd"]).flatMap { $0 >= 0 && $0 <= maxCost ? $0 : nil }
        s.linesAdded = count(c["total_lines_added"])
        s.linesRemoved = count(c["total_lines_removed"])
    }

    /// rate_limits: the windows it reads, or unreadable. A renamed field would make every window vanish: say so instead
    /// of reading it as an account without limits.
    static func readLimits(_ r: [String: Any], into s: inout Snapshot) {
        let windows = windows(r)
        s.rateLimitsCarriedWindows = r.contains { $0.key != "spend_limit" && $0.value is [String: Any] }
        if windows.isEmpty, hasUnknownShape(r) {
            s.rateLimitsUnreadable = true
        } else {
            s.rateLimits = windows
        }
    }

    static func windows(_ r: [String: Any]) -> [String: LimitWindow] {
        var windows: [String: LimitWindow] = [:]
        for (key, value) in r {
            guard key != "spend_limit", let w = object(value), let used = percent(w["used_percentage"]),
                  let reset = number(w["resets_at"]), reset >= 0, reset < maxEpoch else { continue }
            windows[key] = LimitWindow(key: key, usedPercentage: used, resetsAt: Date(timeIntervalSince1970: reset))
        }
        return windows
    }

    /// The one known shape that reads as no window is used_percentage a number with resets_at null (no reset yet); a
    /// renamed field, a percentage or reset sent as text, or an entry that is not an object is a format change. A null
    /// entry is a window left out. Numbers outside the ranges keep the known shape: ignored, as spec 3 says.
    static func hasUnknownShape(_ r: [String: Any]) -> Bool {
        r.contains { k, v in
            guard k != "spend_limit", !(v is NSNull) else { return false }
            guard let w = object(v), number(w["used_percentage"]) != nil else { return true }
            return !(w["resets_at"] is NSNull || number(w["resets_at"]) != nil)
        }
    }

    static func number(_ v: Any?) -> Double? {
        guard let n = v as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(), n.doubleValue.isFinite else { return nil }
        return n.doubleValue
    }

    /// The largest count the feed can sensibly carry (tokens, lines, a context window): about a trillion. Anything past it,
    /// negative or not a whole number is ignored, so a broken file can never trap a conversion or a sum.
    static let maxCount = 1 << 40
    static let maxCost = 1e9
    /// A percentage past this is not a reading; 100 is the limit, a little over it is seen.
    static let maxPercent = 1000.0
    /// resets_at before the year 2286.
    static let maxEpoch = 1e10

    static func count(_ v: Any?) -> Int? {
        // a fraction is not a count: ignored as if absent, never rounded (12.5 is no context window size)
        guard let d = number(v), d >= 0, d <= Double(maxCount), d == d.rounded() else { return nil }
        return Int(exactly: d)
    }

    static func percent(_ v: Any?) -> Double? {
        guard let d = number(v), d >= 0, d <= maxPercent else { return nil }
        return d
    }
}

/// The rules for the per session files: open within 10 s of the last write, dropped after 60 s.
public enum OpenSessionsRule {
    public static let openWithin: TimeInterval = 10
    public static let dropAfter: TimeInterval = 60
    public static let staleAfter: TimeInterval = 3600
    public static let liveHeaderWithin: TimeInterval = 60

    /// A file dated more than aheadAfter after now was written while the clock was ahead: it is not open, and it goes, as
    /// a running session writes its file again within seconds (0.1.20: before, it stayed open until the clock caught up).
    public static func isOpen(writtenAt: Date, now: Date) -> Bool { now.timeIntervalSince(writtenAt) <= openWithin && !isAhead(writtenAt, now: now) }
    public static func shouldDelete(writtenAt: Date, now: Date) -> Bool { now.timeIntervalSince(writtenAt) > dropAfter || isAhead(writtenAt, now: now) }
    /// A time this far after now is a clock that ran ahead, not a file stamped just after a scan began.
    public static let aheadAfter: TimeInterval = 60

    /// Older than an hour, or later than now (a record written while the clock was ahead says nothing of its age).
    public static func isStale(asOf: Date, now: Date) -> Bool {
        now.timeIntervalSince(asOf) > staleAfter || isAhead(asOf, now: now)
    }
    public static func isAhead(_ t: Date, now: Date) -> Bool { t.timeIntervalSince(now) > aheadAfter }
}

/// Which open sessions are working, for the keep awake setting. An idle session keeps writing the same figures
/// every refresh interval, so a session works only while its figures move: a change counts, a repeat does not.
public struct WorkingSessions: Sendable, Equatable {
    /// The figures that move while Claude works and stand still while the terminal waits.
    struct Figures: Sendable, Equatable {
        var tokens: Int?
        var cost: Double?
        var added: Int?
        var removed: Int?
        var context: Double?
        init(_ s: Snapshot) {
            tokens = s.currentUsageTokens; cost = s.totalCostUSD; added = s.linesAdded; removed = s.linesRemoved; context = s.contextUsedPercentage
        }
    }
    struct Entry: Sendable, Equatable {
        var figures: Figures
        var changedAt: Date
    }
    var entries: [String: Entry] = [:]   // session id to its last figures and when they last changed

    public init() {}

    /// Applies one scan's open sessions. A session's first snapshot counts as a change; a session no longer open is dropped.
    public mutating func apply(_ sessions: [OpenSession]) {
        var next: [String: Entry] = [:]
        for s in sessions {
            let f = Figures(s.snapshot)
            if let old = entries[s.snapshot.sessionId], old.figures == f {
                next[s.snapshot.sessionId] = old
            } else {
                next[s.snapshot.sessionId] = Entry(figures: f, changedAt: s.snapshot.writtenAt)
            }
        }
        entries = next
    }

    /// The number of open sessions whose figures changed within the grace.
    public func count(now: Date, grace: TimeInterval) -> Int {
        entries.values.filter { now.timeIntervalSince($0.changedAt) <= grace }.count
    }
}

/// Why the keep awake assertion is held, and for how many sessions.
public enum KeepAwake: Sendable, Equatable {
    case working(Int)   // sessions whose figures moved within the grace
    case open(Int)      // open sessions, idle ones too: the second switch, so a session stays reachable from the phone

    /// nil when nothing holds the Mac awake. The second switch counts only while the first is on.
    public static func decide(on: Bool, whileOpen: Bool, working: Int, open: Int) -> KeepAwake? {
        guard on else { return nil }
        if whileOpen, open > 0 { return .open(open) }
        return working > 0 ? .working(working) : nil
    }

    public var sessions: Int {
        switch self {
        case .working(let n), .open(let n): return n
        }
    }
}
