// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
// The seams of the app target (0.1.21, spec 25.2): every reach into the home, the data folder, the system and AppKit
// that the Controller makes goes through one of these. Each default is what the app did before; the app passes none,
// the tests give a throwaway home and data folder and fakes.
import AppKit
import IOKit.pwr_mgt
import ServiceManagement
import Text
import UI
import Feed
import MacStats

/// Where the app reads and writes: the home folder, the environment and the data folder.
struct AppPlaces: Sendable {
    var home: URL
    var environment: [String: String]
    var dataDir: URL

    /// The user's home, the process environment and Application Support plus dev.tokenpanda.app.
    static var today: AppPlaces {
        AppPlaces(home: FileManager.default.homeDirectoryForCurrentUser,
                  environment: ProcessInfo.processInfo.environment, dataDir: Paths.dataDir)
    }

    var weeksFile: URL { dataDir.appendingPathComponent("weeks.json") }
    var restoreFile: URL { dataDir.appendingPathComponent("restore.json") }
    /// The transcript store's state across starts, so a start reads only what was added since (0.1.21, spec 25.79).
    var transcriptCacheFile: URL { dataDir.appendingPathComponent("transcripts.cache") }
    /// The Reopen folders, under the data folder so the zap's trash takes a leftover with it (0.1.19, audit F-54).
    var reopenDir: URL { Reopen.baseFolder(dataDir: dataDir) }
}

/// The Notifier as the Controller uses it; a recording fake in the tests.
@MainActor
protocol AppNotifier: AnyObject {
    var onReopen: (() -> Void)? { get set }
    var onReopenEnded: ((String) -> Void)? { get set }
    var onOpenPanel: (() -> Void)? { get set }
    var noteForSettings: String? { get }
    func post(title: String, body: String, id: String, category: String?)
    func postAsking(title: String, body: String, id: String, category: String?)
    func deliver(title: String, body: String, id: String) async -> Bool
    func authorize() async
    func mayRead(now: Date) -> Bool
    func requestIfNeeded()
    func refreshState(askIfOpen: Bool, onChange: (() -> Void)?)
}

extension AppNotifier {
    func postAsking(title: String, body: String, id: String) {
        postAsking(title: title, body: body, id: id, category: nil)
    }
    func refreshState() { refreshState(askIfOpen: false, onChange: nil) }
}

extension Notifier: AppNotifier {}

/// The keep awake assertion: make with a name gives its id, or nil when the system refuses; release takes the id.
@MainActor
struct AwakeHolder {
    var make: (String) -> IOPMAssertionID?
    var release: (IOPMAssertionID) -> Void

    static var iokit: AwakeHolder {
        AwakeHolder(make: { name in
            var id = IOPMAssertionID(0)
            let r = IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
                                                IOPMAssertionLevel(kIOPMAssertionLevelOn), name as CFString, &id)
            return r == kIOReturnSuccess ? id : nil
        }, release: { id in _ = IOPMAssertionRelease(id) })
    }
}

/// The waits of the restore: before the restart notice, for a network, and before an ended session's window is checked.
struct Waits: Sendable, Equatable {
    var restoreSettle = Rules.restoreSettle
    var restoreNetwork = Rules.restoreNetworkWait
    var endedSettle = Rules.endedSettle
}

/// The system reaches of the Controller, each defaulting to what the app does.
@MainActor
struct AppSeams {
    var notifier: any AppNotifier = Notifier()
    var awake = AwakeHolder.iokit
    /// The login item service, fetched at each use as before.
    var login: () -> any LoginService = { SMAppService.mainApp }
    var openLoginItems: () -> Void = { SMAppService.openSystemSettingsLoginItems() }
    var bootTime: () -> Date? = { ProcessTable.bootTime() }
    var isRunning: (Int32) -> Bool = { ProcessTable.isRunning($0) }
    var parent: (Int32) -> Int32? = { ProcessTable.parent(of: $0) }
    var arguments: (Int32) -> [String]? = { ProcessTable.arguments(of: $0) }
    /// Whether a Claude Code session file's process runs, given the file's time (LiveSession.read).
    var sessionRuns: (LiveSession, Date?) -> Bool = { $0.isRunning(fileWritten: $1) }
    var windowApp: (Int32) -> TerminalApp? = { ReopenApp.windowApp(of: $0) }
    var hasNetwork: () -> Bool = { Controller.hasNetworkAddress() }
    var waits = Waits()
    var terminate: () -> Void = { NSApp.terminate(nil) }
    var openURL: (URL) -> Void = { _ = NSWorkspace.shared.open($0) }
    var activate: () -> Void = { NSApp.activate() }
    /// An alert's last step: its window key and in front, then modal (KeyAlert.present).
    var presentAlert: (NSAlert) -> NSApplication.ModalResponse = { KeyAlert.present($0) }
    /// The problem report onto the clipboard, true when the write took.
    var copyReport: (String) -> Bool = { ReportClipboard.write($0, to: NSPasteboard.general) }
    var openReopen: ([URL]) async -> Void = { await ReopenApp.open($0) }
    var announce: (Any, String) -> Void = { element, said in
        NSAccessibility.post(element: element, notification: .announcementRequested,
                             userInfo: [.announcement: said, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }
    var sampler = MacSampler()
    /// Whether Launch Services has Terminal, iTerm or Ghostty; Terminal itself is never looked up
    /// (ReopenApp.isInstalled).
    var installed: (TerminalApp) -> Bool = { ReopenApp.found($0) }
    /// The panel: nil is the popover (whether it shows, performClose, togglePopover).
    var panelShown: (() -> Bool)?
    var closePanel: (() -> Void)?
    var openPanel: (() -> Void)?
    /// The timers: nil starts the real ones at Rules.timers(open:).
    var timers: ((Bool) -> Void)?
    /// The clock and the time zone a render draws in: the Mac's, read at each render (a fake clock and zone in a test,
    /// CR-2).
    var now: () -> Date = { Date() }
    var timeZone: () -> TimeZone = { .current }
    /// The calendar of a render, in the zone it draws in.
    func calendar(_ zone: TimeZone) -> Calendar { var c = Calendar.current; c.timeZone = zone; return c }
}
