// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Testing
import Foundation
import AppKit
import Text
import Pace
import Prices
import Feed
import Transcripts
import MacStats
@testable import UI

/// The view switch benchmark (docs/budgets.md): the time from a change of tab, section or state to the drawn panel, as the
/// open panel does it (ScreenBuilder.screen, Grammar.popover, LineView layout and draw), and for the menu bar item
/// (ScreenBuilder.item, ItemImage.make, drawn). It prints times and asserts none: the budget lives in the table of
/// docs/budgets.md, which the release gate compares with this log. It runs only when TP_BUDGET_LOG names the log to write,
/// so an ordinary `swift test` skips it. Release build, on the Mac that measures:
///   scripts/budgets-measure.sh
/// The heavy data is a throwaway home written by scripts/transcript-load.py (TP_BUDGET_HEAVY_HOME), read and summed here
/// before the timing starts; the realistic data is the sample (the figures of Fixtures, which exists in debug builds only).
@MainActor
struct ViewSwitchBenchTests {
    static let env = ProcessInfo.processInfo.environment
    static let runs = 41

    static var tz: TimeZone { TimeZone.gmt }
    static var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = tz; return c }
    static func date(_ y: Int, _ mo: Int, _ d: Int, _ h: Int, _ mi: Int) -> Date {
        cal.date(from: DateComponents(year: y, month: mo, day: d, hour: h, minute: mi)) ?? Date(timeIntervalSince1970: 0)
    }

    static func session(_ n: Int, project: String, model: String, id: String) -> OpenSession {
        var s = Snapshot(sessionId: String(format: "%08x-0000-4000-8000-%012d", n, n), writtenAt: now.addingTimeInterval(-2))
        s.projectDir = "/Users/someone/" + project
        s.modelDisplayName = model; s.modelId = id; s.effortLevel = "high"
        s.contextWindowSize = 1_000_000; s.contextUsedPercentage = Double(5 + n % 80); s.currentUsageTokens = 80_000 + n * 7_000
        s.totalCostUSD = 6.1 + Double(n); s.linesAdded = 100 + n; s.linesRemoved = n
        s.rateLimits = ["seven_day": LimitWindow(key: "seven_day", usedPercentage: 61, resetsAt: weeklyReset),
                        "five_hour": LimitWindow(key: "five_hour", usedPercentage: 24, resetsAt: fiveReset)]
        return OpenSession(snapshot: s)
    }

    static let now = date(2026, 10, 15, 14, 20)
    static let weeklyReset = date(2026, 10, 18, 18, 0)
    static let fiveReset = date(2026, 10, 15, 17, 45)

    static func mac() -> MacSample {
        let gb: UInt64 = 1_073_741_824
        let procs = [ProcessSample(pid: 501, name: "Safari", cpuPercent: 6.1, footprint: UInt64(6.2 * Double(gb))),
                     ProcessSample(pid: 502, name: "Xcode", cpuPercent: 2.3, footprint: UInt64(1.4 * Double(gb))),
                     ProcessSample(pid: 503, name: "WindowServer", cpuPercent: 1.4, footprint: 512 * 1_048_576),
                     ProcessSample(pid: 504, name: "Terminal", cpuPercent: 0.8, footprint: 128 * 1_048_576),
                     ProcessSample(pid: 505, name: "Music", cpuPercent: 0.6, footprint: UInt64(2.1 * Double(gb)))]
        let battery = BatterySample(percent: 75, charging: true, charged: false, onAC: true, minutesToFull: 51, minutesToEmpty: nil,
                                    adapterWatts: 94, watts: 47.6, cycles: 316, health: .normal)
        var s = MacSample(cpuBusy: 9, cpuUser: 5, cpuSystem: 4, cores: 10, gpuUtilisation: 11, memoryUsed: UInt64(25.5 * Double(gb)),
                          memoryTotal: 36 * gb, pressureLevel: 1, swapUsed: UInt64(0.9 * Double(gb)), battery: battery, processes: procs,
                          processError: nil, hogPid: nil)
        s.processTotalCPU = 9
        return s
    }

    static let sampleTokens = TokenSummary(
        byModel7d: [TokenGroup(name: "Fable 5.1", key: "claude-fable-5-1", tokens: 1_020_000_000, share: 49),
                    TokenGroup(name: "Opus 5.5", key: "claude-opus-5-5", tokens: 710_000_000, share: 34),
                    TokenGroup(name: "Sonnet 5.5", key: "claude-sonnet-5-5", tokens: 240_000_000, share: 11),
                    TokenGroup(name: "Haiku 4.5", key: "claude-haiku-4-5-20251001", tokens: 130_000_000, share: 6)],
        byProject7d: [TokenGroup(name: "workspace", key: "workspace", tokens: 1_460_000_000, share: 70),
                      TokenGroup(name: "website", key: "website", tokens: 420_000_000, share: 20),
                      TokenGroup(name: "tooling", key: "tooling", tokens: 140_000_000, share: 7),
                      TokenGroup(name: "other", key: "other", tokens: 80_000_000, share: 4)],
        bySessionToday: [TokenGroup(name: "3f1a9c2e", key: "3f1a9c2e", tokens: 31_200_000, share: 43),
                         TokenGroup(name: "7b2d4e6f", key: "7b2d4e6f", tokens: 18_000_000, share: 25),
                         TokenGroup(name: "other", key: "other", tokens: 10_600_000, share: 15)],
        agentShare7d: 44, listPrice7d: 1140, unpricedModels: 0, tokensToday: 72_400_000, tokens7d: 2_100_000_000, tokens30d: 9_800_000_000)

    static func input(tokens: TokenSummary, sessions: [OpenSession], weeks weekCount: Int) -> LiveInput {
        var w = WeekRecords()
        // one step at a time: Swift 6.3 did not type-check the whole expression in reasonable time
        w.records = (0..<weekCount).map { (k: Int) -> WeekRecord in
            let weeksBack: Int = weekCount - 1 - k
            let offset: TimeInterval = -Double(weeksBack) * 7 * 86_400
            let used: Double = Double(50 + (k * 7) % 50)
            return WeekRecord(resetsAt: weeklyReset.addingTimeInterval(offset), lastUsed: used, lastSeenAt: now.addingTimeInterval(-60))
        }
        let limits = Limits(windows: ["seven_day": .init(used: 61, resetsAt: weeklyReset, previousResetsAt: nil, contradicts: false),
                                      "five_hour": .init(used: 24, resetsAt: fiveReset, previousResetsAt: nil, contradicts: false)],
                            asOf: now.addingTimeInterval(-60))
        let feed = FeedState(limits: limits, sessions: sessions, lastWriteAt: now.addingTimeInterval(-2))
        var i = LiveInput(feed: feed, hook: HookStatus(installed: true, previousCommand: nil), tokens: tokens, transcriptsRootsExist: true,
                          transcriptsError: nil, mac: mac(), weeks: w, macInBar: false, nudges: true, listPrice: true, nudgeNote: nil,
                          warn: false, tab: 0, section: 0, now: now, timeZone: tz, calendar: cal)
        i.keepAwake = true; i.login = .on; i.restoreSessions = true
        return i
    }

    /// A view: the state it switches to, and the one the panel was on before (a switch never starts on the same view).
    struct View { let name: String; let tab: Int; let section: Int; let from: (Int, Int) }
    static let views = [
        View(name: "Claude tab", tab: 0, section: 0, from: (1, 0)),
        View(name: "Claude tab, projects", tab: 0, section: 1, from: (0, 0)),
        View(name: "Claude tab, sessions", tab: 0, section: 2, from: (0, 1)),
        View(name: "Mac tab", tab: 1, section: 0, from: (0, 0)),
        View(name: "Settings tab", tab: 2, section: 0, from: (0, 0)),
    ]

    static func ms(_ ns: UInt64) -> Double { Double(ns) / 1_000_000 }
    static func median(_ v: [Double]) -> Double { let s = v.sorted(); return s[s.count / 2] }

    /// Median of runs switches, in ms: the panel is on `from`, then the clock runs from the change to the drawn bitmap.
    static func time(_ view: View, _ base: LiveInput) -> Double {
        let lv = LineView()
        lv.appearance = NSAppearance(named: .darkAqua)
        lv.drawsStage = true
        var samples: [Double] = []
        for run in 0..<(runs + 3) {
            var before = base; before.tab = view.from.0; before.section = view.from.1
            lv.lines = Grammar.popover(ScreenBuilder.screen(before))
            lv.frame = NSRect(x: 0, y: 0, width: LineView.width, height: lv.contentHeight)
            var after = base; after.tab = view.tab; after.section = view.section
            let t0 = DispatchTime.now().uptimeNanoseconds
            let lines = Grammar.popover(ScreenBuilder.screen(after))
            lv.lines = lines
            lv.frame = NSRect(x: 0, y: 0, width: LineView.width, height: lv.contentHeight)
            guard let rep = lv.bitmapImageRepForCachingDisplay(in: lv.bounds) else { return -1 }
            lv.cacheDisplay(in: lv.bounds, to: rep)
            let t1 = DispatchTime.now().uptimeNanoseconds
            if run >= 3 { samples.append(ms(t1 - t0)) }   // the first three runs warm the font and layout caches
        }
        return median(samples)
    }

    /// The menu bar item: the figures to the drawn image, the weekly figure changing each time.
    static func timeItem(_ base: LiveInput) -> Double {
        var samples: [Double] = []
        for run in 0..<(runs + 3) {
            var i = base
            i.feed.limits?.windows["seven_day"]?.used = Double(20 + run % 70)
            let t0 = DispatchTime.now().uptimeNanoseconds
            let image = ItemImage.make(ScreenBuilder.item(i))
            let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(image.size.width * 2), pixelsHigh: Int(image.size.height * 2),
                                       bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                       bytesPerRow: 0, bitsPerPixel: 0)
            if let rep, let ctx = NSGraphicsContext(bitmapImageRep: rep) {
                NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = ctx
                image.draw(in: NSRect(origin: .zero, size: NSSize(width: image.size.width * 2, height: image.size.height * 2)))
                NSGraphicsContext.restoreGraphicsState()
            }
            let t1 = DispatchTime.now().uptimeNanoseconds
            if run >= 3 { samples.append(ms(t1 - t0)) }
        }
        return median(samples)
    }

    @Test func measure() async throws {
        guard let log = Self.env["TP_BUDGET_LOG"], let home = Self.env["TP_BUDGET_HEAVY_HOME"] else { return }
        // the heavy data: the throwaway home's transcripts through the store and the one-pass sum, as the app reads them
        let root = URL(fileURLWithPath: home).appendingPathComponent(".claude/projects", isDirectory: true)
        let t0 = DispatchTime.now().uptimeNanoseconds
        let store = TranscriptStore(roots: [root])
        let r = await store.refresh()
        let heavyTokens = Aggregator.summarize(r.records, now: Date())
        let loadMs = Self.ms(DispatchTime.now().uptimeNanoseconds - t0)

        let realistic = Self.input(tokens: Self.sampleTokens, sessions: [
            Self.session(1, project: "workspace", model: "Fable 5.1", id: "claude-fable-5-1"),
            Self.session(2, project: "tooling", model: "Opus 5.5", id: "claude-opus-5-5")], weeks: 4)
        let heavySessions = (0..<22).map { Self.session($0 + 1, project: "project-\($0 % 9)", model: "Opus 5.5", id: "claude-opus-5-5") }
        let heavy = Self.input(tokens: heavyTokens, sessions: heavySessions, weeks: 52)

        var out = "view switch benchmark, \(Self.env["TP_BUDGET_BUILD"] ?? "release build")\n"
        out += "commit \(Self.env["TP_BUDGET_COMMIT"] ?? "unknown")\(Self.env["TP_BUDGET_DIRTY"].map { " (\($0))" } ?? "")\n"
        out += "measured \(ISO8601DateFormatter().string(from: Date())) on this Mac, \(ProcessInfo.processInfo.processorCount) cores, macOS \(ProcessInfo.processInfo.operatingSystemVersionString)\n"
        out += "load average at start \(Self.env["TP_BUDGET_LOAD_START"] ?? "?"), at end see line below\n"
        out += "heavy data: \(r.fileCount) transcript files, \(r.records.count) assistant records read in \(String(format: "%.0f", loadMs)) ms (not a view switch), summed to \(heavyTokens.tokens30d) tokens in 30 days\n"
        out += "realistic data: the sample (2 open sessions, 4 weeks, the sample token summary); heavy: the summary of that month, 22 open sessions, 52 weeks\n"
        out += "each figure is the median of \(Self.runs) switches in ms, from the change of view to the drawn bitmap (view | realistic | heavy)\n"
        for v in Self.views {
            let a = Self.time(v, realistic), h = Self.time(v, heavy)
            out += String(format: "%@ | %.2f | %.2f\n", v.name, a, h)
        }
        let a = Self.timeItem(realistic), h = Self.timeItem(heavy)
        out += String(format: "Menu bar item | %.2f | %.2f\n", a, h)
        try out.write(toFile: log, atomically: true, encoding: .utf8)
        print(out)
    }
}
