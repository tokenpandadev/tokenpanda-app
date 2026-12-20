// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Foundation
import ServiceManagement
import Text
import Pace
import Prices
import Feed
import Transcripts
import MacStats

/// Everything the popover and the item are built from, as data. The App fills it from the readers.
public struct LiveInput: Sendable {
    public var feed: FeedState
    public var hook: HookStatus
    public var tokens: TokenSummary?
    public var transcriptsRootsExist: Bool
    public var transcriptsError: String?
    public var mac: MacSample?
    public var weeks: WeekRecords
    public var macInBar: Bool
    public var nudges: Bool
    public var listPrice: Bool
    public var nudgeNote: String?
    public var hookError: String?
    public var keepAwake: Bool
    public var keepAwakeWhileOpen: Bool
    public var awake: KeepAwake?       // why the power assertion is held; nil when it is not
    public var login: LoginItem        // SMAppService.mainApp.status, read when the popover opens and while Settings shows
    public var loginError: String?
    public var restoreSessions: Bool
    public var warn: Bool
    public var tab: Int
    public var section: Int
    public var now: Date
    public var timeZone: TimeZone
    public var calendar: Calendar
    public var version: String?        // the bundle's CFBundleShortVersionString; nil in a bare debug binary
    public var sessionNames: [String: String] = [:]   // session id to the name set with -n or /rename, from Claude Code's sessions files
    public var removeScriptError: String? = nil       // why remove.sh could not be written, shown under the status line row
    public var reopenApp: TerminalApp = .terminal     // the app Reopen opens the sessions in: the pick, or Terminal when it is gone
    public var reportCopied: Bool?                    // "Copy a problem report": true copied, false refused, nil not clicked
    /// The stored Install or Remove error met the same folder as the blocked line, which then stands for it; false when
    /// it is about another folder, so both lines show (code review of 0.1.21, finding 2).
    public var hookErrorIsTheBlock = true
    /// The transcript folders the reader looks in, as the user knows them ("~/.claude/projects"): the empty and error
    /// texts of the token section name these (0.1.19). The App fills it from the store's roots (folderNames).
    public var transcriptFolders: [String] = ["~/.claude/projects"]

    public init(feed: FeedState, hook: HookStatus, tokens: TokenSummary?, transcriptsRootsExist: Bool, transcriptsError: String?,
                mac: MacSample?, weeks: WeekRecords, macInBar: Bool, nudges: Bool, listPrice: Bool, nudgeNote: String?, hookError: String? = nil,
                keepAwake: Bool = false, keepAwakeWhileOpen: Bool = false, awake: KeepAwake? = nil, login: LoginItem = .off, loginError: String? = nil,
                restoreSessions: Bool = false, warn: Bool, tab: Int, section: Int, now: Date, timeZone: TimeZone = .current, calendar: Calendar = .current,
                version: String? = nil) {
        self.version = version
        self.feed = feed; self.hook = hook; self.tokens = tokens; self.transcriptsRootsExist = transcriptsRootsExist
        self.transcriptsError = transcriptsError; self.mac = mac; self.weeks = weeks; self.macInBar = macInBar; self.nudges = nudges
        self.listPrice = listPrice; self.nudgeNote = nudgeNote; self.hookError = hookError; self.warn = warn
        self.keepAwake = keepAwake; self.keepAwakeWhileOpen = keepAwakeWhileOpen; self.awake = awake; self.login = login; self.loginError = loginError; self.restoreSessions = restoreSessions; self.tab = tab; self.section = section
        self.now = now; self.timeZone = timeZone; self.calendar = calendar
    }
}

public enum ScreenBuilder {
    static let keys = Limits.fixedKeys

    public static func clock(_ d: Date, _ tz: TimeZone, weekday: Bool = false) -> String {
        PaceModel.clock(d, weekday: weekday, timeZone: tz)
    }

    // MARK: the windows

    /// Folders as the user knows them: the home folder as "~". For LiveInput.transcriptFolders.
    public static func folderNames(_ urls: [URL], home: URL = FileManager.default.homeDirectoryForCurrentUser) -> [String] {
        let h = home.standardizedFileURL.path
        return urls.map { u in
            let p = u.standardizedFileURL.path
            return p == h ? "~" : p.hasPrefix(h + "/") ? "~" + p.dropFirst(h.count) : p
        }
    }

    /// The title of a window: the known ones by name, any other the feed's key made readable, underscores as spaces
    /// (0.1.19; it was the raw key). Grammar cuts it to the panel.
    public static func windowTitle(_ key: String) -> String {
        let t = WindowKind.title(forKey: key)
        return t == key ? key.replacingOccurrences(of: "_", with: " ") : t
    }

    public static func windowView(key: String, limits: Limits, now: Date, tz: TimeZone) -> WindowView {
        let title = windowTitle(key)
        guard let rec = limits.windows[key] else { return WindowView(title: title, used: 0, mode: .absent) }
        guard !limits.isUnknown(key), let length = WindowKind.length(forKey: key) else { return WindowView(title: title, used: rec.used, mode: .unknown) }
        let weekday = WindowKind.showsWeekday(length: length)
        if now >= rec.resetsAt {
            let reset = PaceModel.resetText(reset: rec.resetsAt, weekday: weekday, timeZone: tz, passed: true)
            // sessions still feed but dropped the passed window: the next reply brings the new one
            return WindowView(title: title, used: rec.used, mode: rec.retired ? .nextReply(reset: reset) : .resetPassed(reset: reset))
        }
        // retired before its reset: the last figure stays, without countdown, pace or projection
        if rec.retired { return WindowView(title: title, used: rec.used, mode: .quiet) }
        let start = rec.resetsAt.addingTimeInterval(-length)
        let stale = OpenSessionsRule.isStale(asOf: limits.asOf, now: now)
        guard let r = PaceModel.reading(used: rec.used, start: start, reset: rec.resetsAt, now: now, timeZone: tz) else {
            return WindowView(title: title, used: rec.used, mode: .absent)
        }
        if stale {
            return WindowView(title: title, used: rec.used, mode: .stale(asOf: clock(limits.asOf, tz), reset: r.resetText, elapsed: r.elapsedShare))
        }
        // at 100% the line says the limit is reached and when it resets, in place of the pace lines (0.1.19)
        // nothing used yet, so no rate to project: the status line still says where the week lands, "Ahead  0% by reset
        // at this rate", never the bare word (0.1.19)
        let projection = r.projection ?? (rec.used <= 0 ? "0% by reset at this rate" : nil)
        let p = PaceLines(reset: r.resetText, countdown: r.countdown, status: r.status.rawValue, projection: projection,
                          allowance: r.allowance, over: r.status == .overPace, elapsed: r.elapsedShare,
                          limitReached: rec.used >= 100 ? clock(rec.resetsAt, tz, weekday: weekday) : nil)
        return WindowView(title: title, used: rec.used, mode: .live(p))
    }

    public static func limitsView(_ i: LiveInput) -> LimitsView {
        if i.feed.formatChanged { return .formatChanged }
        if i.hook.installed, i.hook.hooksDisabled, !i.feed.isLive(now: i.now) { return .hooksDisabled }
        if let limits = i.feed.limits {
            // the newest reply carried no plan windows: the stored ones are another sign in, not these sessions
            if limits.planless { return .noLimits }
            // a window a reply came without is one the plan no longer has: no row
            let shown = keys + limits.windows.keys.sorted().filter { !keys.contains($0) }
            let views = shown.filter { !limits.hidden.contains($0) }.map { windowView(key: $0, limits: limits, now: i.now, tz: i.timeZone) }
            if views.isEmpty { return .noLimits }
            let stale = views.contains { if case .stale = $0.mode { return true } else { return false } }
            return .windows(views, staleNote: stale)
        }
        if i.feed.lastWriteAt == nil {
            return i.hook.installed ? .noSession : .noHook(previous: i.hook.previousCommand, slowerRefresh: i.hook.slowerRefresh != nil,
                                                           error: i.hookError, targets: i.hook.targets)
        }
        // a feed arrived and carried no rate_limits: after the first reply that means the account has none to show
        let answered = i.feed.sessions.contains { $0.snapshot.currentUsageTokens != nil }
        if answered { return .noLimits }
        // a session is open and has not replied: it brings the windows with its first reply
        return i.feed.sessions.isEmpty ? .noSession : .firstReply
    }

    // MARK: open sessions

    /// The hue of every model family on the screen: the table's for the known ones, the next unused palette hue for each
    /// other one, the token rows' families first, then the open sessions' (style guide section 1; 0.1.19).
    static func familyHues(_ i: LiveInput) -> [String: RGBA] {
        // the "other" row of a long list is a mix of models, not a family: it keeps the plain white and takes no hue
        let families = (i.tokens?.byModel7d.filter { $0.key != "other" }.map { PriceTable.family(forModel: $0.key) } ?? [])
            + i.feed.sessions.map { PriceTable.family(forModel: $0.snapshot.modelId ?? "") }
        return Tokens.hues(forFamilies: families)
    }

    /// The name an open session goes by: the one set with -n or /rename, else its project folder, else the start of its id.
    static func sessionName(_ snap: Snapshot, _ i: LiveInput) -> String {
        i.sessionNames[snap.sessionId] ?? snap.projectName ?? snap.sessionId.prefix(8).description
    }

    public static func sessionViews(_ i: LiveInput) -> ([SessionView], Int) {
        let hues = familyHues(i)
        let all = i.feed.sessions.map { s -> SessionView in
            let snap = s.snapshot
            let family = PriceTable.family(forModel: snap.modelId ?? "")
            let size = snap.contextWindowSize ?? 0
            let figure = (snap.currentUsageTokens.map { Format.contextTokens($0) } ?? "0") + " of " + Format.contextTokens(size, decimal: false)
            // the list price only while its setting is on, as with the chip (0.1.19)
            var tip = i.listPrice ? Format.usd(snap.totalCostUSD ?? 0, cents: true) + " list price equivalent  " : ""
            tip += "\(snap.linesAdded ?? 0) added  \(snap.linesRemoved ?? 0) removed"
            if let e = snap.effortLevel { tip += "  effort \(e)" }
            let pct = min(max(snap.contextUsedPercentage ?? 0, 0), 999)
            // the session's own name (-n or /rename) first: several sessions in one folder are told apart by it
            return SessionView(name: sessionName(snap, i), model: snap.modelDisplayName ?? "",
                               hue: hues[family.lowercased()] ?? Tokens.hue(forFamily: family), used: Int(pct.isFinite ? pct.rounded() : 0),
                               figure: figure, tip: tip, waiting: snap.currentUsageTokens == nil,
                               compacted: snap.currentUsageTokens == nil && (snap.totalCostUSD ?? 0) > 0)
        }
        return (Array(all.prefix(5)), max(0, all.count - 5))
    }

    // MARK: tokens

    public static func tokensView(_ i: LiveInput) -> TokensView {
        // the folders looked in, not always ~/.claude/projects (0.1.19)
        let folders = i.transcriptFolders.isEmpty ? "~/.claude/projects" : i.transcriptFolders.joined(separator: ", ")
        guard i.transcriptsRootsExist else {
            return TokensView(section: i.section, rows: [[], [], []], priceChip: nil, agentChip: nil, empty: "No transcripts in " + folders,
                              noTranscripts: true)
        }
        if let e = i.transcriptsError, i.tokens == nil {
            return TokensView(section: i.section, rows: [[], [], []], priceChip: nil, agentChip: nil, empty: "Cannot read " + folders, errorLine: e)
        }
        guard let t = i.tokens else {
            return TokensView(section: i.section, rows: [[], [], []], priceChip: nil, agentChip: nil, empty: "reading the transcripts")
        }
        func rows(_ g: [TokenGroup], hue: (TokenGroup) -> RGBA, unit: String, name: (TokenGroup) -> String = { $0.name }) -> [RowView] {
            let scale = Format.tokenScale(g.map(\.tokens).max() ?? 0)
            return g.map { RowView(name: name($0), hue: hue($0), share: $0.share, figure: Format.tokens($0.tokens, scale: scale),
                                   tip: "\(Format.tokens($0.tokens, scale: scale)) tokens  \($0.share)% of \(unit)") }
        }
        let hues = familyHues(i)
        let models = rows(t.byModel7d, hue: { g in
            if g.key == "other" { return Tokens.procWhite }
            let f = PriceTable.family(forModel: g.key)
            return hues[f.lowercased()] ?? Tokens.hue(forFamily: f)
        }, unit: "7 days")
        let projects = rows(t.byProject7d, hue: { _ in Tokens.blue }, unit: "7 days")
        // a session's row goes by the name Open sessions shows for it, where there is one (0.1.19; the id's start before)
        var names = i.sessionNames
        for s in i.feed.sessions where names[s.snapshot.sessionId] == nil { names[s.snapshot.sessionId] = sessionName(s.snapshot, i) }
        let sessions = rows(t.bySessionToday, hue: { _ in Tokens.blue2 }, unit: "today", name: { names[$0.key] ?? $0.name })
        var price: String? = nil
        if i.listPrice, t.tokens7d > 0 {
            // two decimals under USD 10, so 1.498 reads USD 1.50, never USD 1 (0.1.19; cents only under USD 1 before)
            var chip = "[list price equivalent  7 days  " + Format.usd(t.listPrice7d, cents: t.listPrice7d < 10)
            if t.unpricedModels == 1 { chip += "  one model unpriced" } else if t.unpricedModels > 1 { chip += "  \(t.unpricedModels) models unpriced" }
            price = chip + "]"
        }
        let agents: String? = t.tokens7d > 0 ? "[\(t.agentShare7d)% by subagents  7 days]" : nil
        // the totals of spec 5: today, 7 days, 30 days (0.1.19)
        let totals = "today \(Format.tokens(t.tokensToday))  7 days \(Format.tokens(t.tokens7d))  30 days \(Format.tokens(t.tokens30d))"
        return TokensView(section: i.section, rows: [models, projects, sessions], priceChip: price, agentChip: agents, totals: totals)
    }

    // MARK: weeks

    public static func weekViews(_ i: LiveInput) -> [WeekView] {
        let tz = i.timeZone
        let f = DayFormatter(timeZone: tz)
        var out: [WeekView] = []
        guard let weeklyLength = WindowKind.length(forKey: "seven_day") else { return [] }
        let current = (i.feed.limits?.planless ?? false) ? nil : i.feed.limits?.windows["seven_day"]
        // a week is labelled by its first full day: the window starts Sunday 18:00, the row says Monday
        var cal = i.calendar; cal.timeZone = tz
        func label(_ reset: Date) -> String {
            let start = reset.addingTimeInterval(-weeklyLength)
            let midnight = cal.startOfDay(for: start)
            return f.string(from: midnight == start ? start : cal.date(byAdding: .day, value: 1, to: midnight) ?? start)
        }
        for r in i.weeks.records where r.resetsAt <= i.now || r.resetsAt == current?.resetsAt {
            let date = label(r.resetsAt)
            if let c = current, r.resetsAt == c.resetsAt, i.now < c.resetsAt {
                let stale = i.feed.limits.map { OpenSessionsRule.isStale(asOf: $0.asOf, now: i.now) } ?? true
                let start = c.resetsAt.addingTimeInterval(-weeklyLength)
                let reading = PaceModel.reading(used: c.used, start: start, reset: c.resetsAt, now: i.now, timeZone: tz)
                out.append(WeekView(date: date, used: Format.percentUsed(c.used), hit: false, note: "so far",
                                    elapsed: reading?.elapsedShare, over: !stale && !c.retired && reading?.status == .overPace))
            } else {
                out.append(WeekView(date: date, used: Format.percentUsed(r.lastUsed), hit: r.hitAt != nil,
                                    note: r.hitAt.map { clock($0, tz, weekday: true) }))
            }
        }
        // without a live window the current row is the week after the last reset seen, labelled like the others; with no
        // reset seen, the calendar week of today by its Monday. A Sunday evening reset starts the week of the next Monday,
        // so the row after "26 Oct" says "2 Nov", never "26 Oct" twice.
        var weekCal = cal; weekCal.firstWeekday = 2
        var thisWeek = f.string(from: weekCal.dateInterval(of: .weekOfYear, for: i.now)?.start ?? i.now)
        let lastReset = [current?.resetsAt, i.weeks.records.last?.resetsAt].compactMap { $0 }.filter { $0 <= i.now }.max()
        if let r = lastReset, i.now < r.addingTimeInterval(weeklyLength) { thisWeek = label(r.addingTimeInterval(weeklyLength)) }
        if let c = current, i.now >= c.resetsAt {
            // the window rolled while no session fed: the new week has no figure until the next reply (the old week keeps its own)
            out.append(WeekView(date: thisWeek, used: nil, note: "no reply yet"))
        } else if current == nil {
            // sessions that feed without plan figures (an API key): the week has none to show, the feed is there (0.1.19)
            out.append(WeekView(date: thisWeek, used: nil, note: limitsView(i) == .noLimits ? "no plan limits" : "no feed yet"))
        }
        return Array(out.suffix(4))
    }

    // MARK: the Mac tab

    public static func macTab(_ i: LiveInput) -> MacTab {
        guard let m = i.mac else {
            return MacTab(cpu: 0, cpuLine: "sampling", gpu: nil, memory: nil, battery: nil, processes: [], sampling: true)
        }
        let cpu = Int(m.cpuBusy.rounded())
        let line = "user \(Int(m.cpuUser.rounded()))%  system \(Int(m.cpuSystem.rounded()))%  \(m.cores) cores"
        var mem: MemView? = nil
        if m.memoryTotal > 0 {
            let total = Double(m.memoryTotal), used = Double(m.memoryUsed), swap = Double(m.swapUsed)
            let cells = Grammar.memCols * Grammar.memRows
            // the swap cells come from the end; with memory full they take their place from the used cells, and swap above
            // zero shows at least one, so the grid matches the legend (0.1.19; full memory hid the swap)
            let swapCells = swap > 0 ? min(cells, max(1, Int((swap / total * Double(cells)).rounded()))) : 0
            let usedCells = min(cells - swapCells, Int((used / total * Double(cells)).rounded()))
            let totalGB = total / 1_073_741_824
            let totalText = totalGB == totalGB.rounded() ? String(Int(totalGB)) : String(format: "%.1f", totalGB)
            mem = MemView(usedCells: usedCells, swapCells: swapCells,
                          usedLine: "\(Format.gb(m.memoryUsed)) of \(totalText) GB (\(Int((used / total * 100).rounded()))%)",
                          freeLine: "\(Format.gb(m.memoryTotal - min(m.memoryUsed, m.memoryTotal))) GB",
                          swapLine: "\(Format.gb(m.swapUsed)) GB", pressure: m.pressureWord)
        }
        var battery: BatteryView? = nil
        if let b = m.battery {
            var l1: String
            if b.charging {
                l1 = "charging"
                if let w = b.watts, w > 0 { l1 += "  \(String(format: "%.1f", w)) W in" }
                if let a = b.adapterWatts { l1 += "  \(a) W adapter" }
            } else if b.onAC {
                l1 = b.charged ? "charged" : "on power"
                if let a = b.adapterWatts { l1 += "  \(a) W adapter" }
            } else {
                l1 = "discharging"
                if let w = b.watts, w < 0 { l1 += "  \(String(format: "%.1f", -w)) W out" }
            }
            var parts: [String] = []
            if b.charging, let m = b.minutesToFull { parts.append("full in " + minutes(m)) }
            if !b.onAC, let m = b.minutesToEmpty { parts.append("empty in " + minutes(m)) }
            if let h = b.health { parts.append(h == .normal ? "health normal" : "health: see System Settings") }
            if let c = b.cycles { parts.append("\(c) cycles") }
            battery = BatteryView(percent: b.percent, line1: l1, line2: parts.joined(separator: "  "))
        }
        let inUse = max(m.processTotalCPU, 0.1)
        let procs = m.processes.map { p -> RowView in
            let share = min(100, Int((p.cpuPercent / inUse * 100).rounded()))
            let fig = Format.cpu(p.cpuPercent)   // "123%" from 100% up, so it stays in its column (0.1.19)
            return RowView(name: p.name, hue: Tokens.procWhite, share: share, figure: fig, tip: fig + " CPU  " + memory(p.footprint) + " memory")
        }
        return MacTab(cpu: cpu, cpuLine: line, gpu: m.gpuUtilisation, memory: mem, battery: battery, processes: procs, processError: m.processError)
    }

    struct DayFormatter {
        let timeZone: TimeZone
        func string(from d: Date) -> String { PaceModel.format(d, "d MMM", timeZone: timeZone) }
    }

    static func minutes(_ m: Int) -> String {
        m >= 60 ? "\(m / 60) h \(m % 60) min" : "\(m) min"
    }

    static func memory(_ bytes: UInt64) -> String {
        bytes >= 1_073_741_824 ? "\(Format.gb(bytes)) GB" : "\(bytes / 1_048_576) MB"
    }

    // MARK: the whole screen and the item

    /// The keep awake rows' note, only while the power assertion is held.
    public static func awakeNote(_ awake: KeepAwake?) -> String? {
        guard let awake, awake.sessions > 0 else { return nil }
        let n = awake.sessions
        let what: String
        switch awake {
        case .working: what = "working"
        case .open: what = "open"
        }
        return "awake  \(n) session\(n == 1 ? "" : "s") " + what
    }

    /// The login item's state from the system's status. Not registered, or not found, is off.
    public static func loginItem(_ status: SMAppService.Status) -> LoginItem {
        switch status {
        case .enabled: return .on
        case .requiresApproval: return .needsApproval
        case .notRegistered, .notFound: return .off
        @unknown default: return .off
        }
    }

    /// "Live from Claude Code" only while a session fed in the last minute; between sessions the time of the last
    /// figures; before any feed arrived, says it waits. The Mac figures are always live, so the line does not say so.
    public static func headerLine(_ i: LiveInput) -> String {
        if i.feed.isLive(now: i.now) { return "Live from Claude Code" }
        if let l = i.feed.limits { return "As of \(clock(l.asOf, i.timeZone)), last Claude Code session" }
        return "Waiting for a Claude Code session"
    }

    public static func screen(_ i: LiveInput) -> Screen {
        let (sessions, more) = sessionViews(i)
        let claude = ClaudeTab(limits: limitsView(i), sessions: sessions, moreSessions: more, tokens: tokensView(i), weeks: weekViews(i))
        var s = SettingsTab(macInBar: i.macInBar, nudges: i.nudges, listPrice: i.listPrice, nudgeNote: i.nudgeNote,
                            hookInstalled: i.hook.installed, hookError: i.hookError, keepAwake: i.keepAwake,
                            keepAwakeWhileOpen: i.keepAwakeWhileOpen, awakeNote: awakeNote(i.awake),
                            openAtLogin: i.login, loginError: i.loginError, restoreSessions: i.restoreSessions,
                            hookSlowerRefresh: !i.hook.installed && i.hook.slowerRefresh != nil,
                            hookSomeInstalled: i.hook.anyInstalled && !i.hook.installed,
                            hookTargets: i.hook.targets.filter { !i.hook.unreachable.contains($0) },
                            hookScriptMissing: i.hook.scriptMissing, version: i.version.map { "tokenpanda " + $0 })
        s.removeScriptError = i.removeScriptError; s.reopenApp = i.reopenApp; s.reportCopied = i.reportCopied
        s.hookInstallable = i.hook.installable; s.hookErrorIsTheBlock = i.hookErrorIsTheBlock
        s.hookBlocked = i.hook.blocked.map {
            Grammar.hookBlockedLine(target: $0.target, cause: $0.cause, closedFolder: $0.closedFolder) }
        if let l = i.feed.limits, l.active("seven_day") != nil, l.active("five_hour") == nil { s.fiveHour = false }
        return Screen(tab: i.tab, headerLine: headerLine(i), warn: i.warn, claude: claude, mac: macTab(i), settings: s)
    }

    /// A window at 100% shows in the panda's eyes until its reset passes, stale or not; the weekly window wins.
    /// A retired or hidden window never does.
    public static func eyes(_ limits: Limits?, now: Date) -> Eyes {
        func atLimit(_ key: String) -> Bool {
            guard let w = limits?.active(key) else { return false }
            return w.used >= 100 && now < w.resetsAt
        }
        if atLimit("seven_day") { return .weeklyLimit }
        if atLimit("five_hour") { return .fiveHourLimit }
        return .normal
    }

    public static func item(_ i: LiveInput) -> ItemState {
        var st = itemFigures(i)
        st.eyes = eyes(i.feed.limits, now: i.now)
        switch st.eyes {
        case .weeklyLimit: st.label += ", weekly limit reached"
        case .fiveHourLimit: st.label += ", 5h limit reached"
        case .normal: break
        }
        return st
    }

    /// The weekday in full for VoiceOver: "Sunday 17:00", where the panel writes "Sun 17:00".
    static func spokenDay(_ d: Date, _ tz: TimeZone) -> String { PaceModel.format(d, "EEEE HH:mm", timeZone: tz) }

    static func itemFigures(_ i: LiveInput) -> ItemState {
        let macText = i.macInBar ? i.mac.map { " CPU \(Int($0.cpuBusy.rounded()))%" } : nil
        guard let limits = i.feed.limits, !limits.planless, !limits.hidden.contains("seven_day"), let rec = limits.windows["seven_day"], !limits.isUnknown("seven_day"),
              let length = WindowKind.length(forKey: "seven_day") else {
            return ItemState(used: nil, elapsed: nil, over: false, stale: true, warn: i.warn, macText: macText,
                             label: "Claude usage, no figures yet" + (i.warn ? ", Mac warning" : ""))
        }
        let stale = OpenSessionsRule.isStale(asOf: limits.asOf, now: i.now)
        if rec.retired, i.now < rec.resetsAt {
            return ItemState(used: Format.percentUsed(rec.used), elapsed: nil, over: false, stale: stale, warn: i.warn, macText: macText,
                             label: "Weekly \(Format.percentUsed(rec.used))% used, not in the last feed" + (i.warn ? ", Mac warning" : ""))
        }
        if i.now >= rec.resetsAt {
            return ItemState(used: nil, elapsed: nil, over: false, stale: true, warn: i.warn, macText: macText,
                             label: "Claude usage, reset passed " + spokenDay(rec.resetsAt, i.timeZone) + (i.warn ? ", Mac warning" : ""))
        }
        let r = PaceModel.reading(used: rec.used, start: rec.resetsAt.addingTimeInterval(-length), reset: rec.resetsAt, now: i.now, timeZone: i.timeZone)
        let over = !stale && r?.status == .overPace
        var label = "Weekly \(Format.percentUsed(rec.used))% used"
        if let r { label += ", " + r.status.rawValue.lowercased() + ", resets " + spokenDay(rec.resetsAt, i.timeZone) }
        if stale { label += ", as of " + clock(limits.asOf, i.timeZone) }
        if i.warn { label += ", Mac warning" }
        return ItemState(used: Format.percentUsed(rec.used), elapsed: r?.elapsedShare, over: over, stale: stale, warn: i.warn, macText: macText, label: label)
    }
}
