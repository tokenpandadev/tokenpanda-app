// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Testing
import Foundation
import UserNotifications
import Feed
import Text
import UI
@testable import tokenpanda

extension AppSuite {
    /// The seams' defaults, the fixed values and keys, the settings store and the places (spec 25.1 to 25.9), the network
    /// rule (25.38) and the Notifier outside a bundle (25.40).
    @Suite @MainActor struct AppSettingsTests {
        @Test func theDefaultSeamsAreTodaysValues() throws {
            #expect(AppSuite.holding == 0)   // no rig holds the store: the app's own is in place
            let today = AppPlaces.today
            #expect(today.home == FileManager.default.homeDirectoryForCurrentUser)
            #expect(today.environment == ProcessInfo.processInfo.environment)
            #expect(today.dataDir == Paths.dataDir)
            #expect(Settings.defaults === UserDefaults.standard)   // by identity: nothing is read
            #expect(Waits() == Waits(restoreSettle: 30, restoreNetwork: 120, endedSettle: 3))
            // the popover, togglePopover and the real timers stay the app's: nil hands them back
            let s = AppSeams(notifier: FakeNotifier(), login: { FakeLogin(.notRegistered) })
            #expect(s.timers == nil && s.panelShown == nil && s.closePanel == nil && s.openPanel == nil)
            #expect(s.waits == Waits())
            // the session file check is the library's own, by its source
            let source = try String(contentsOf: WritePlacesTests.repo.appendingPathComponent("Sources/App/Seams.swift"), encoding: .utf8)
            #expect(source.contains("var sessionRuns: (LiveSession, Date?) -> Bool = { $0.isRunning(fileWritten: $1) }"))
            let launch = try String(contentsOf: WritePlacesTests.repo.appendingPathComponent("Sources/Feed/Launch.swift"), encoding: .utf8)
            #expect(launch.components(separatedBy: "running: RunningCheck = { $0.isRunning(fileWritten: $1) }").count == 3)
            let walk = try String(contentsOf: WritePlacesTests.repo.appendingPathComponent("Sources/Feed/LaunchWalk.swift"),
                                  encoding: .utf8)
            #expect(walk.contains("public typealias RunningCheck = (LiveSession, Date?) -> Bool"))
        }

        /// Each system reach in Sources/App, outside Seams.swift, as a seam's default or inside the seam itself; the
        /// AppKit parts tested by hand and the debug flags are named one by one.
        @Test func aSourceScanFindsEachSystemReachOnlyAsASeamDefault() throws {
            let reaches = [#"UserDefaults\.standard"#, "applicationSupportDirectory", "homeDirectoryForCurrentUser", #"NSWorkspace\.shared"#,
                           "SMAppService", "IOPMAssertion", #"NSPasteboard\.general"#, #"\bNSApp\b"#, #"NSAccessibility\.post"#, "ProcessTable",
                           "getifaddrs"]
            var hits: [(file: String, line: String)] = []
            for r in reaches {
                for h in try WritePlacesTests.hits(r) where h.file.hasPrefix("Sources/App/") && !hits.contains(where: { $0 == h }) { hits.append(h) }
            }
            let allowed: [(file: String, text: String)] = [
                ("Sources/App/ControllerRestore.swift", "guard getifaddrs(&list) == 0"),                      // hasNetworkAddress, the default
                ("Sources/App/Controller.swift", "var awakeAssertion: IOPMAssertionID?"),                      // the type only
                ("Sources/App/Controller.swift", "popover.animates = !NSWorkspace.shared"),                    // AppKit part of launch
                ("Sources/App/Controller.swift", "static func loginStatus(_ service: any LoginService = SMAppService.mainApp)"),
                ("Sources/App/Controller.swift", "if on { try SMAppService.mainApp.register() }"),             // --login-item only
                ("Sources/App/main.swift", "print(\"before \\(Controller.loginStatus())"),                     // --login-item only
                ("Sources/App/main.swift", "print(\"after \\(Controller.loginStatus())"),                      // --login-item only
                ("Sources/App/ReopenApp.swift", "NSWorkspace.shared.urlForApplication"),                       // the installed check
                ("Sources/App/ReopenApp.swift", "parent: ProcessTable.parent(of:)"),                           // windowApp, the default
                ("Sources/App/ReopenApp.swift", "executablePath: ProcessTable.executablePath(of:)"),           // windowApp, the default
                ("Sources/App/ReopenApp.swift", "try await NSWorkspace.shared.openApplication"),               // ReopenApp.open
                ("Sources/App/ReopenApp.swift", "NSWorkspace.shared.open(files, withApplicationAt:"),          // ReopenApp.open
                ("Sources/App/Settings.swift", "static var defaults: any SettingsStore = UserDefaults.standard"),
                ("Sources/App/Settings.swift", "FileManager.default.urls(for: .applicationSupportDirectory"),   // Paths.dataDir
            ]
            for h in hits where h.file != "Sources/App/Seams.swift" {
                #expect(allowed.contains { $0.file == h.file && h.line.contains($0.text) }, "\(h.file): \(h.line)")
            }
            for a in allowed {
                #expect(hits.contains { $0.file == a.file && $0.line.contains(a.text) }, "no longer there: \(a.text)")
            }
            let seams = Set(hits.filter { $0.file == "Sources/App/Seams.swift" }.map(\.line).joined(separator: "\n")
                .components(separatedBy: CharacterSet.alphanumerics.inverted))
            for name in ["homeDirectoryForCurrentUser", "NSWorkspace", "SMAppService", "IOPMAssertionCreateWithName", "IOPMAssertionRelease",
                         "NSPasteboard", "NSApp", "NSAccessibility", "ProcessTable"] {
                #expect(seams.contains(name), "\(name) has no seam default")
            }
        }

        @Test func theRulesKeyCodesAndTimersAreTheSpecsValues() {
            #expect(KeyCode.escape == 53)
            #expect(KeyCode.tab == 48)
            #expect(Rules.hogSustained == 60)
            #expect(Rules.pressureWarn == 2)
            #expect(Rules.keepAwakeGrace == 600)
            #expect(Rules.restoreSettle == 30)
            #expect(Rules.restoreNetworkWait == 120)
            #expect(Rules.endedSettle == 3)
            #expect(Paths.bundleId == "dev.tokenpanda.app")
            let open = Rules.timers(open: true), closed = Rules.timers(open: false)
            #expect([open.feed, open.mac, open.transcripts] == [5, 2, 10])
            #expect([closed.feed, closed.mac, closed.transcripts] == [5, 10, 300])
        }

        @Test func theSettingsKeysKeepTheirNames() {
            let keys = [Settings.macFiguresInBar, Settings.nudges, Settings.listPriceEquivalent, Settings.keepAwake, Settings.keepAwakeWhileOpen,
                        Settings.restoreSessions, Settings.reopenApp, Settings.hookPreviousCommand, Settings.hookPreviousRefresh,
                        NudgeRules.weeklyKey, NudgeRules.fiveHourKey, Controller.hiddenHintKey, Settings.notificationQuestionOpen]
            #expect(keys == ["macFiguresInBar", "nudges", "listPriceEquivalent", "keepAwake", "keepAwakeWhileOpen", "restoreSessions", "reopenApp",
                             "hookPreviousCommand", "hookPreviousRefresh", "nudgedWeeklyWindow", "nudgedFiveHourWindow", "hiddenItemHintShown",
                             "notificationQuestionOpen"])
        }

        @Test func registerGivesTheDefaultsOfSectionTen() async throws {
            try await Rig.with { rig in
                Settings.register()
                #expect(!Settings.bool(Settings.macFiguresInBar))
                #expect(Settings.bool(Settings.nudges))
                #expect(Settings.bool(Settings.listPriceEquivalent))
                #expect(!Settings.bool(Settings.keepAwake))
                #expect(!Settings.bool(Settings.keepAwakeWhileOpen))
                #expect(!Settings.bool(Settings.restoreSessions))
                #expect(Settings.defaults.string(forKey: Settings.reopenApp) == "terminal")
                #expect(rig.store.values.isEmpty)   // registered, nothing stored
                Settings.toggle(Settings.nudges)
                #expect(rig.store.values[Settings.nudges] as? Bool == false)
                Settings.set(Settings.keepAwake, true)
                #expect(rig.store.values[Settings.keepAwake] as? Bool == true)
                #expect(!Settings.bool(Settings.notificationQuestionOpen))   // never asked: no open question
            }
        }

        @Test func theFallbackKeysAreTheOldNamesForDotClaudeAndASuffixElsewhere() {
            #expect(Settings.previousCommandKey(nil) == "hookPreviousCommand")
            #expect(Settings.previousCommandKey("x") == "hookPreviousCommand.x")
            #expect(Settings.previousRefreshKey(nil) == "hookPreviousRefresh")
            #expect(Settings.previousRefreshKey("x") == "hookPreviousRefresh.x")
        }

        @Test func aNudgeMarkReadsNilUntilSetAndGoesWhenTakenBack() async throws {
            try await Rig.with { rig in
                let key = NudgeRules.weeklyKey
                #expect(Settings.nudged(key) == nil)
                Settings.setNudged(key, 0)
                #expect(Settings.nudged(key) == 0)
                Settings.setNudged(key, 1_800_000_000)
                #expect(Settings.nudged(key) == 1_800_000_000)
                Settings.setNudged(key, nil)
                #expect(Settings.nudged(key) == nil)
                #expect(rig.store.values[key] == nil)
            }
        }

        @Test func everyFileLiesUnderTheDataFolderGiven() {
            let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            #expect(Paths.dataDir == support.appendingPathComponent("dev.tokenpanda.app", isDirectory: true))
            let data = TestTemp.root.appendingPathComponent("places-data", isDirectory: true)
            let p = AppPlaces(home: TestTemp.root, environment: [:], dataDir: data)
            #expect(p.weeksFile == data.appendingPathComponent("weeks.json"))
            #expect(p.restoreFile == data.appendingPathComponent("restore.json"))
            #expect(p.reopenDir == data.appendingPathComponent("reopen", isDirectory: true))
            #expect(!FileManager.default.fileExists(atPath: data.path))   // computed, never made
        }

        @Test func aSelfAssignedOrLinkLocalAddressIsNoNetwork() async {
            let up = Int32(IFF_UP | IFF_RUNNING)
            #expect(Controller.isNetwork(flags: up, address: .v4(0xC0A8_0102)))           // 192.168.1.2
            #expect(!Controller.isNetwork(flags: up, address: .v4(0xA9FE_0102)))          // 169.254.1.2
            #expect(Controller.isNetwork(flags: up, address: .v6(0x20, 0x01)))
            #expect(!Controller.isNetwork(flags: up, address: .v6(0xfe, 0x80)))           // fe80::
            #expect(!Controller.isNetwork(flags: up, address: .v6(0xfe, 0xbf)))           // still fe80::/10
            #expect(Controller.isNetwork(flags: up, address: .v6(0xfe, 0xc0)))
            #expect(!Controller.isNetwork(flags: up, address: .other))
            #expect(!Controller.isNetwork(flags: up, address: nil))
            #expect(!Controller.isNetwork(flags: Int32(IFF_UP), address: .v4(0xC0A8_0102)))
            #expect(!Controller.isNetwork(flags: Int32(IFF_RUNNING), address: .v4(0xC0A8_0102)))
            #expect(!Controller.isNetwork(flags: up | Int32(IFF_LOOPBACK), address: .v4(0x7F00_0001)))
            var checks = 0
            await Controller.waitForNetwork(timeout: 0) { checks += 1; return false }
            #expect(checks == 1)
        }

        @Test func theNotifierStaysSilentOutsideABundleAndRoutesEachClick() async {
            let n = Notifier()
            #expect(n.state == .unavailable)
            #expect(n.noteForSettings == "Notifications need the app bundle")
            #expect(await n.deliver(title: "t", body: "b", id: "i") == false)
            #expect(!n.mayRead(now: Date()))
            n.post(title: "t", body: "b", id: "i", category: nil)
            await n.authorize()
            #expect(n.state == .unavailable)
            #expect(Notifier.note(for: .denied) == Grammar.notificationsOff)
            #expect(Notifier.note(for: .allowed) == nil)
            #expect(Notifier.note(for: .undecided) == nil)
            #expect(Notifier.note(for: .undecided, questionOpen: true) == Grammar.notificationsAsked)
            #expect(Notifier.note(for: .denied, questionOpen: true) == Grammar.notificationsOff)
            #expect(Notifier.note(for: .unavailable, questionOpen: true) == "Notifications need the app bundle")
            let r = n.request(title: "Title", body: "Body", id: "reopen-1", category: "reopen")
            #expect(r.content.title == "Title" && r.content.body == "Body" && r.identifier == "reopen-1")
            #expect(r.content.categoryIdentifier == "reopen")
            #expect(r.trigger == nil)
            #expect(n.request(title: "T", body: "B", id: "x", category: nil).content.categoryIdentifier == "")
            let cats = Notifier.categories
            #expect(Set(cats.map(\.identifier)) == ["reopen", "ended"])
            #expect(cats.allSatisfy { $0.actions.map(\.title) == ["Reopen"] && $0.actions.map(\.identifier) == ["reopen"] })
            var got: [String] = []
            n.onReopen = { got.append("reopen") }
            n.onReopenEnded = { got.append("ended " + $0) }
            n.onOpenPanel = { got.append("panel") }
            for click in [NotificationClick.reopen, .reopenEnded("ended-1"), .openPanel, .nothing] { n.route(click) }
            #expect(got == ["reopen", "ended ended-1", "panel"])
            #expect(NotificationClick.decide(category: "reopen", action: UNNotificationDismissActionIdentifier, id: "x") == .nothing)
        }
    }
}
