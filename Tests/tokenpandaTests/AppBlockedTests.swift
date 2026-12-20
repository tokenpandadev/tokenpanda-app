// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Testing
import Foundation
import Feed
import Text
import UI
@testable import tokenpanda

extension AppSuite {
    /// A blocked settings.json through the Controller, as the app reads it (VM run of 0.1.21 at 77b46cf, B5 and B2):
    /// a stale cause goes once the block clears, no line names settings.json twice, and the problem report says what
    /// the panel says. Test data only, under the rig's folders.
    @Suite @MainActor struct AppBlockedTests {
        /// The Settings tab's lines as the panel draws them from the Controller's state.
        func rows(_ c: Controller) -> [String] {
            Grammar.settingsTab(ScreenBuilder.screen(c.input).settings)
                .map { $0.plain.trimmingCharacters(in: .whitespaces) }
        }

        /// The tick's step for the status line entry, as the feed timer runs it.
        func tick(_ c: Controller) { if c.hookStatusMayHaveMoved() { c.readHookStatus() } }

        @Test func aStaleCauseGoesOnceAccessIsBack() async throws {
            try await Rig.with { rig in
                let claude = try rig.settingsFolder()
                let c = rig.controller()
                Settings.register()
                c.perform(.install)
                c.feedWatch?.stop()
                let settings = claude.appendingPathComponent("settings.json")
                let closed = rig.home.appendingPathComponent("closed", isDirectory: true)
                try FileManager.default.createDirectory(at: closed, withIntermediateDirectories: true)
                let target = closed.appendingPathComponent("settings.json")
                try FileManager.default.moveItem(at: settings, to: target)
                try FileManager.default.createSymbolicLink(at: settings, withDestinationURL: target)
                chmod(closed.path, 0o600)
                defer { chmod(closed.path, 0o755) }
                c.perform(.uninstall)
                #expect(c.hookError != nil)
                var r = rows(c)
                #expect(r.contains("Remove the status line entry"))
                #expect(r.contains { $0.contains("cannot open ~/closed") })
                #expect(!r.contains { $0.contains("Permission denied") })   // the block line stands for the error
                chmod(closed.path, 0o755)   // access is back; the link's own time did not move
                tick(c)
                #expect(c.hookStatus.blocked == nil && c.hookError == nil)
                r = rows(c)
                #expect(!r.contains { $0.contains("Permission denied") || $0.contains("cannot open") })
                #expect(r.contains("Remove the status line entry"))   // the entry is still installed
            }
        }

        @Test func aBrokenFileSaysItsCauseOnceAndTheReportAgrees() async throws {
            try await Rig.with { rig in
                let claude = try rig.settingsFolder()
                let c = rig.controller()
                Settings.register()
                c.perform(.install)
                c.feedWatch?.stop()
                let settings = claude.appendingPathComponent("settings.json")
                let text = try String(contentsOf: settings, encoding: .utf8)
                try Data(String(text.dropLast(3)).utf8).write(to: settings)
                tick(c)
                c.perform(.uninstall)
                let r = rows(c)
                #expect(r.contains("Remove the status line entry") && !r.contains("Install the status line entry"))
                let said = r.joined(separator: " ")
                #expect(said.components(separatedBy: "not valid JSON").count == 2)
                for line in r { #expect(line.components(separatedBy: "settings.json").count <= 2, "\(line)") }
                let report = c.problemReport()
                #expect(report.folders.first?.blocked == "the entry is there, settings.json is not valid JSON")
                let line = "Status line entry in ~/.claude: the entry is there, settings.json is not valid JSON"
                #expect(report.text.contains(line))
                #expect(!report.text.contains("not set up"))
            }
        }

        @Test func anErrorThatIsNoBlockStays() async throws {
            try await Rig.with { rig in
                _ = try rig.settingsFolder()
                let c = rig.controller()
                Settings.register()
                c.hookError = "Could not install the entry: cannot write settings.json: denied"
                c.readHookStatus()
                #expect(c.hookError != nil)   // nothing was blocked before, so nothing cleared it
            }
        }
    }
}
