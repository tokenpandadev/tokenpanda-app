// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Testing
import Foundation
import AppKit
import ServiceManagement
import Feed
import Text
import UI
@testable import tokenpanda

extension AppSuite {
    /// The Controller over a throwaway home and data folder: its scans, launch order and panel bookkeeping (spec 25.10 to
    /// 25.13).
    @Suite @MainActor struct AppControllerTests {
        @Test func theControllerScansOnlyTheHomeItIsGiven() async throws {
            let rig = Rig()
            try rig.settingsFolder()
            let c = rig.controller()
            #expect(c.folders == [rig.claude])
            #expect(c.hook.targets == ["~/.claude"])
            #expect(c.hook.hooks.map(\.settingsURL) == [rig.claude.appendingPathComponent("settings.json")])
            #expect(c.hook.hooks.allSatisfy { $0.dataDir == rig.data })
            #expect(c.feed.sessionsDir == rig.data.appendingPathComponent("sessions", isDirectory: true))
            #expect(c.transcriptRoots == [rig.claude.appendingPathComponent("projects", isDirectory: true),
                                          rig.home.appendingPathComponent(".config/claude/projects", isDirectory: true)])
            let now = Date()
            let soon = c.folderClock.due(now: now), later = c.folderClock.due(now: now.addingTimeInterval(61))
            #expect(!soon)    // the look of init counted
            #expect(later)    // the next unforced one a minute later
            await rig.done()
        }

        @Test func aSettingsFolderMadeAfterInitJoinsAtTheNextLook() async throws {
            let rig = Rig()
            try rig.settingsFolder()
            let c = rig.controller()
            let work = try rig.settingsFolder(".claude-work")
            if c.folderClock.due(now: Date(), force: true) { c.refreshFolders() }   // as the panel's open does
            #expect(c.folders == [rig.claude, work])
            #expect(c.hook.targets == ["~/.claude", "~/.claude-work"])
            #expect(c.transcriptRoots.contains(work.appendingPathComponent("projects", isDirectory: true)))
            // with no new folder the set is not made again, so the status is not read again
            c.hookStatus = HookStatus(installed: true, previousCommand: "marker")
            if c.folderClock.due(now: Date(), force: true) { c.refreshFolders() }
            #expect(c.hookStatus.previousCommand == "marker")
            await rig.done()
        }

        /// An old Reopen folder, as a cancelled prompt leaves it.
        func leftover(in folder: URL) throws -> URL {
            let u = folder.appendingPathComponent(Reopen.folderPrefix + "old", isDirectory: true)
            try FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
            try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-3600)], ofItemAtPath: u.path)
            return u
        }

        @Test func theLaunchStepsRunInTheOrderTheOfferNeeds() async throws {
            let rig = Rig()
            rig.environment = ["TMPDIR": rig.temp.path]
            try rig.settingsFolder()
            // an entry installed by an earlier run, its sessions folder and remove script gone since
            _ = try HookSet(folders: [rig.claude], dataDir: rig.data, home: rig.home).install()
            for gone in ["sessions", "remove.sh"] { try FileManager.default.removeItem(at: rig.data.appendingPathComponent(gone)) }
            let now = Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded(.down))   // whole seconds, as the files keep them
            var weeks = WeekRecords()
            weeks.apply(LimitWindow(key: "seven_day", usedPercentage: 40, resetsAt: now.addingTimeInterval(86_400)), at: now)
            weeks.save(to: rig.places.weeksFile)
            let boot = now.addingTimeInterval(-3600)
            rig.boot = boot
            let before = boot.addingTimeInterval(-60)
            let entry = RestoreRecord.Entry(id: "3f1a9c2e-0000-4000-8000-0000000000a1", folder: rig.root.path, transcript: nil, lastSeen: before)
            RestoreRecord(entries: [entry], lastScan: before).save(to: rig.places.restoreFile)
            rig.store.values[Settings.restoreSessions] = true
            let oldReopen = try leftover(in: rig.places.reopenDir)
            let oldTemp = try leftover(in: rig.temp)
            let c = rig.controller()
            c.launch(ui: { rig.log.append("ui") })
            #expect(rig.log == ["register", "ui", "bootTime", "refreshState", "timers false"])
            #expect(c.weeks == weeks)
            #expect(c.hookStatus.installed)
            #expect(FileManager.default.fileExists(atPath: rig.data.appendingPathComponent("sessions").path))   // made while installed
            #expect(FileManager.default.fileExists(atPath: rig.data.appendingPathComponent("remove.sh").path))
            #expect(!FileManager.default.fileExists(atPath: oldReopen.path))
            #expect(!FileManager.default.fileExists(atPath: oldTemp.path))
            #expect(c.pendingReopen.map(\.id) == [entry.id])   // the offer saw the record from before the boot
            #expect(c.feedWatch != nil)
            await c.refreshFeed()   // the first scan: the record from before the boot stays while the offer waits
            #expect(RestoreRecord.load(from: rig.places.restoreFile)?.lastScan == before)
            await rig.until { rig.notifier.posts.count == 1 }
            #expect(!rig.notifier.calls.contains("requestIfNeeded"))   // no permission prompt at launch
            #expect(rig.notifier.calls.first == "refreshState")
            await rig.done()
        }

        @Test func theOpenAndCloseBookkeepingRunsWithoutAPopover() async throws {
            let rig = Rig()
            let settings = try rig.settingsFolder().appendingPathComponent("settings.json")
            rig.login.status = .enabled
            let c = rig.controller()
            Settings.register()
            c.readHookStatus()
            // a settings.json changed since the last tick shows at this open
            try #"{"statusLine":{"type":"command","command":"echo mine"}}"#.write(to: settings, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(5)], ofItemAtPath: settings.path)
            c.offer = (title: "t", body: "b", id: "reopen-1")
            c.offerRepeat.didPost()
            c.pendingReopen = [RestoreRecord.Entry(id: "3f1a9c2e-0000-4000-8000-0000000000a1", folder: rig.root.path, transcript: nil, lastSeen: Date())]
            var shows = 0
            c.panelOpens { shows += 1 }
            #expect(shows == 1)
            #expect(c.login == ScreenBuilder.loginItem(.enabled))
            #expect(c.hookStatus.previousCommand == "echo mine")
            #expect(rig.notifier.posts.map(\.id) == ["reopen-1"])
            #expect(rig.notifier.calls.contains("refreshState"))
            #expect(rig.timers == [true])
            // the folder look is forced at every open
            let work = try rig.settingsFolder(".claude-work")
            c.lastScreen = ScreenBuilder.screen(c.input)
            c.reportCopied = true
            var hides = 0
            c.panelCloses { hides += 1 }
            #expect(hides == 1 && c.lastScreen == nil && c.reportCopied == nil)
            #expect(rig.timers == [true, false])
            c.panelOpens {}
            #expect(c.folders.contains(work))
            #expect(rig.notifier.posts.count == 1)   // the offer is said once more, never a third time
            await rig.done()
        }

        func key(_ code: UInt16, _ chars: String, _ flags: NSEvent.ModifierFlags = []) throws -> NSEvent {
            try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil,
                                          characters: chars, charactersIgnoringModifiers: chars, isARepeat: false, keyCode: code))
        }

        @Test func eachKeyOfThePanelDoesWhatTheSpecSays() async throws {
            let rig = Rig()
            let c = rig.controller()
            Settings.register()
            #expect(c.handleKey(try key(53, "\u{1b}")))
            #expect(rig.closes == 1)
            #expect(c.handleKey(try key(48, "\t")) && c.tab == 1)
            await rig.until { rig.powerReads.value == 1 }
            #expect(rig.powerReads.value == 1)   // the Mac tab asks for the battery word
            #expect(c.handleKey(try key(48, "\t", .shift)) && c.tab == 0)
            #expect(c.handleKey(try key(48, "\t", .shift)) && c.tab == 2)
            #expect(c.handleKey(try key(12, "q", .command)))
            #expect(rig.terminates == 1)
            #expect(!c.handleKey(try key(13, "w", .command)))
            c.tab = 0
            c.section = 2
            #expect(c.handleKey(try key(46, "m")) && c.section == 0)
            #expect(c.handleKey(try key(35, "p")) && c.section == 1)
            #expect(c.handleKey(try key(1, "s")) && c.section == 2)
            #expect(!c.handleKey(try key(7, "x")))
            for t in [1, 2] {
                c.tab = t
                #expect(!c.handleKey(try key(46, "m")))
                #expect(c.section == 2)
            }
            await rig.settle()
            #expect(rig.powerReads.value == 1)
            await rig.done()
        }

        @Test func aTabOrSectionActionPicksItAndOnlyTheMacTabReadsTheBattery() async {
            let rig = Rig()
            let c = rig.controller()
            Settings.register()
            c.reportCopied = true
            c.perform(.tab(2))
            #expect(c.tab == 2 && c.reportCopied == nil)
            c.perform(.tab(0))
            await rig.settle()
            #expect(rig.powerReads.value == 0)
            c.perform(.tab(1))
            await rig.until { rig.powerReads.value == 1 }
            #expect(c.tab == 1 && rig.powerReads.value == 1)
            c.perform(.section(2))
            #expect(c.section == 2)
            await rig.done()
        }

        @Test func aSwitchFlipsItsKeyAndOpenAtLoginWritesNone() async {
            let rig = Rig()
            let c = rig.controller()
            Settings.register()
            c.perform(.toggle(Settings.macFiguresInBar))
            #expect(rig.store.values[Settings.macFiguresInBar] as? Bool == true)
            c.perform(.toggle(Settings.macFiguresInBar))
            #expect(rig.store.values[Settings.macFiguresInBar] as? Bool == false)
            let keys = Set(rig.store.values.keys)
            c.perform(.toggle(Grammar.loginKey))
            #expect(rig.login.calls == ["register"])
            #expect(Set(rig.store.values.keys) == keys)
            await rig.done()
        }

        @Test func turningNudgesOrReopenOnAsksForThePermissionOnce() async {
            let rig = Rig()
            let c = rig.controller()
            Settings.register()
            func asks() -> Int { rig.notifier.calls.filter { $0 == "requestIfNeeded" }.count }
            c.perform(.toggle(Settings.nudges))   // on by default: now off
            #expect(asks() == 0)
            c.perform(.toggle(Settings.nudges))
            #expect(asks() == 1)
            c.perform(.toggle(Settings.restoreSessions))
            #expect(asks() == 2)
            #expect(FileManager.default.fileExists(atPath: rig.places.restoreFile.path))   // recorded at once
            c.perform(.toggle(Settings.restoreSessions))
            #expect(asks() == 2)
            await rig.done()
        }

        @Test func theLoginRowFollowsTheServiceAndSaysItsError() async {
            let rig = Rig()
            let c = rig.controller()
            Settings.register()
            rig.login.after = .enabled
            c.loginError = "old"
            c.faults.login = Fault(.openAtLogin, .register)
            c.perform(.toggle(Grammar.loginKey))
            #expect(rig.login.calls == ["register"])
            #expect(c.loginError == nil && c.faults.login == nil)
            #expect(c.login == ScreenBuilder.loginItem(.enabled))
            rig.login.refuse = true
            let refusal = CocoaError(.featureUnsupported)
            c.clickLogin()
            #expect(c.loginError == "Could not turn it off: " + refusal.localizedDescription)
            #expect(c.faults.login == ReportFaults.login(on: false, refusal))
            rig.login.status = .notRegistered
            c.clickLogin()
            #expect(c.loginError == "Could not turn it on: " + refusal.localizedDescription)
            #expect(c.faults.login == ReportFaults.login(on: true, refusal))
            rig.login.status = .requiresApproval
            rig.login.calls = []
            c.clickLogin()
            #expect(rig.loginItemsOpened == 1)
            #expect(rig.login.calls.isEmpty)
            await rig.done()
        }
    }
}
