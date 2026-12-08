// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Testing
import Foundation
import AppKit
import Feed
import MacStats
import Text
import UI
@testable import tokenpanda

extension AppSuite {
    /// The faults, the system actions, keep awake, the Mac warning, the panel input and the feed events (spec 25.22 to
    /// 25.24, 25.26, 25.27, 25.29).
    @Suite @MainActor struct AppPanelTests {
        @Test func aFaultComesAndGoesWithItsError() async throws {
            try await Rig.with { rig in
                let project = try rig.settingsFolder().appendingPathComponent("projects/-work", isDirectory: true)
                try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
                let c = rig.controller()
                Settings.register()
                let refusal = CocoaError(.fileWriteNoPermission)
                c.noteRemoveScript(refusal)
                #expect(c.removeScriptError == refusal.localizedDescription)
                #expect(c.faults.removeScript == ReportFaults.removeScript(refusal))
                c.noteRemoveScript(nil)
                #expect(c.removeScriptError == nil && c.faults.removeScript == nil)
                // a transcript the reader may not open is an error of the pass; the next pass without it clears it
                let closed = project.appendingPathComponent("3f1a9c2e-0000-4000-8000-0000000000b1.jsonl")
                try "{}\n".write(to: closed, atomically: true, encoding: .utf8)
                try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: closed.path)
                await c.transcriptPass()
                #expect(c.transcriptsError != nil)
                #expect(c.faults.transcripts?.area == .transcripts)
                try FileManager.default.removeItem(at: closed)
                await c.transcriptPass()
                #expect(c.transcriptsError == nil && c.faults.transcripts == nil)
            }
        }

        @Test func systemActionsGoThroughTheirSeam() async throws {
            try await Rig.with { rig in
                let c = rig.controller()
                Settings.register()
                c.perform(.openNotificationSettings)
                #expect(rig.closes == 1)
                #expect(rig.urls.map(\.absoluteString) == ["x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=dev.tokenpanda.app"])
                c.perform(.quit)
                #expect(rig.terminates == 1)
            }
        }

        /// One open session whose figures moved at `at`.
        func session(_ c: Controller, at: Date) {
            c.feedState = FeedState(sessions: [OpenSession(snapshot: Snapshot(sessionId: "3f1a9c2e-0000-4000-8000-0000000000c1", writtenAt: at))])
            c.working.apply(c.feedState.sessions)
        }

        @Test func keepAwakeHoldsOneNamedAssertionAndReleasesIt() async throws {
            try await Rig.with { rig in
                let c = rig.controller()
                Settings.register()
                let now = Date()
                session(c, at: now)
                c.updateAwake(now: now)
                #expect(rig.made.isEmpty)   // the setting is off
                rig.store.values[Settings.keepAwake] = true
                c.updateAwake(now: now)
                #expect(rig.held == ["tokenpanda: Claude Code is working"] && c.awake == .working(1))
                c.updateAwake(now: now)
                #expect(rig.made.count == 1)   // the same reason makes no second one
                rig.store.values[Settings.keepAwakeWhileOpen] = true
                let idle = now.addingTimeInterval(Rules.keepAwakeGrace + 60)
                c.updateAwake(now: idle)
                #expect(rig.held == ["tokenpanda: a Claude Code session is open"] && c.awake == .open(1))
                #expect(rig.mostHeld == 1)   // the old one went before the new one was made
                c.perform(.toggle(Settings.keepAwake))   // off
                #expect(rig.held.isEmpty && c.awake == nil && c.awakeAssertion == nil)
                rig.refuseAwake = true
                c.perform(.toggle(Settings.keepAwake))   // on, the system refuses
                #expect(rig.held.isEmpty && c.awake == nil && c.awakeAssertion == nil)
                rig.refuseAwake = false
                c.updateAwake(now: idle)
                #expect(rig.held.count == 1)
                c.feedState = FeedState()
                c.working.apply([])
                c.updateAwake(now: idle)   // no session left
                #expect(rig.held.isEmpty && c.awake == nil)
                session(c, at: now)
                c.updateAwake(now: now)
                #expect(rig.held.count == 1)
                c.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification))
                #expect(rig.held.isEmpty && c.awakeAssertion == nil)
            }
        }

        func sample(pressure: Int, hog: Int32?) -> MacSample {
            MacSample(cpuBusy: 10, cpuUser: 5, cpuSystem: 5, cores: 8, gpuUtilisation: nil, memoryUsed: 1, memoryTotal: 2, pressureLevel: pressure,
                      swapUsed: 0, battery: nil, processes: [], processError: nil, hogPid: hog)
        }

        @Test func theWarningFollowsPressureAndASustainedHog() {
            let t0 = Date(timeIntervalSince1970: 1_800_000_000)
            #expect(!Controller.warns(mac: nil, hogSince: t0, now: t0.addingTimeInterval(600)))
            #expect(Controller.warns(mac: sample(pressure: 2, hog: nil), hogSince: nil, now: t0))
            #expect(Controller.warns(mac: sample(pressure: 4, hog: nil), hogSince: nil, now: t0))
            #expect(!Controller.warns(mac: sample(pressure: 1, hog: nil), hogSince: nil, now: t0))
            var step = Controller.hogStep(pid: nil, since: nil, hog: 42, now: t0)
            #expect(step.pid == 42 && step.since == t0)
            step = Controller.hogStep(pid: step.pid, since: step.since, hog: 42, now: t0.addingTimeInterval(59))
            #expect(step.since == t0)
            let calm = sample(pressure: 1, hog: 42)
            #expect(!Controller.warns(mac: calm, hogSince: step.since, now: t0.addingTimeInterval(59)))
            #expect(Controller.warns(mac: calm, hogSince: step.since, now: t0.addingTimeInterval(60)))
            step = Controller.hogStep(pid: step.pid, since: step.since, hog: 43, now: t0.addingTimeInterval(70))
            #expect(step.pid == 43 && step.since == t0.addingTimeInterval(70))   // a new hog starts its own clock
            #expect(!Controller.warns(mac: calm, hogSince: step.since, now: t0.addingTimeInterval(70)))
            step = Controller.hogStep(pid: step.pid, since: step.since, hog: nil, now: t0.addingTimeInterval(80))
            #expect(step.pid == nil && step.since == nil)
        }

        @Test func thePanelInputTakesEachSwitchFromTheStore() async throws {
            try await Rig.with { rig in
                try rig.settingsFolder()
                let c = rig.controller()
                Settings.register()
                for (k, v) in [(Settings.macFiguresInBar, true), (Settings.nudges, false), (Settings.listPriceEquivalent, false),
                               (Settings.keepAwake, true), (Settings.keepAwakeWhileOpen, true), (Settings.restoreSessions, false)] {
                    rig.store.values[k] = v
                }
                rig.store.values[Settings.reopenApp] = "iterm"
                rig.installedApps = [.terminal, .iterm]
                c.sessionNames = ["3f1a9c2e-0000-4000-8000-0000000000c1": "Docs"]
                c.removeScriptError = "remove.sh could not be written"
                c.reportCopied = true
                var i = c.input
                #expect(i.macInBar && !i.nudges && !i.listPrice && i.keepAwake && i.keepAwakeWhileOpen && !i.restoreSessions)
                #expect(i.sessionNames == c.sessionNames)
                #expect(i.removeScriptError == "remove.sh could not be written")
                #expect(i.reportCopied == true)
                #expect(i.transcriptFolders == ["~/.claude/projects", "~/.config/claude/projects"])
                c.tab = 2
                #expect(c.input.reopenApp == .terminal)   // Reopen off: no lookup
                rig.store.values[Settings.restoreSessions] = true
                c.tab = 0
                #expect(c.input.reopenApp == .terminal)   // Settings does not show
                c.tab = 2
                i = c.input
                #expect(i.restoreSessions && i.reopenApp == .iterm)
                rig.installedApps = [.terminal]
                #expect(c.input.reopenApp == .terminal)   // the pick is gone
            }
        }

        @Test func aFeedEventScansAtOnceAndTheBatteryWordWaitsForTheMacTab() async throws {
            try await Rig.with { rig in
                let c = rig.controller()
                Settings.register()
                let sessions = rig.data.appendingPathComponent("sessions", isDirectory: true)
                try FileManager.default.createDirectory(at: sessions, withIntermediateDirectories: true)
                let id = "3f1a9c2e-0000-4000-8000-0000000000d1"
                try #"{"session_id":"\#(id)","cwd":"/tmp"}"#.write(to: sessions.appendingPathComponent(id + ".json"), atomically: true, encoding: .utf8)
                c.feedEvent()
                await rig.until { c.feedState.sessions.count == 1 }
                #expect(c.feedState.sessions.count == 1)   // the first event scans at once
                c.feedEvent()   // inside the gap: one trailing scan is planned
                var probe = c.pacer
                #expect(probe.event(now: Date()) == .wait)
                await rig.until { var p = c.pacer; return p.event(now: Date()) != .wait }
                var after = c.pacer
                #expect(after.event(now: Date()) != .wait)   // the trailing scan ran and cleared it
                c.tab = 0
                c.macTabShown()
                await rig.settle()
                #expect(rig.powerReads.value == 0)   // another tab reads nothing
                c.mac = sample(pressure: 1, hog: nil)
                c.mac?.battery = BatterySample(percent: 80, charging: false, charged: false, onAC: false, minutesToFull: nil, minutesToEmpty: nil,
                                               adapterWatts: nil, watts: nil, cycles: 10, health: nil)
                c.tab = 1
                rig.shown = false
                c.macTabShown()
                await rig.until { rig.healthReads.value == 1 }
                await rig.settle()
                #expect(rig.healthReads.value == 1)
                #expect(c.mac?.battery?.health == nil)   // the word came while the panel did not show
            }
        }
    }
}
