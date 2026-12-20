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
    /// a stale cause goes once the block clears, through the feed tick and the panel's open, no line names
    /// settings.json twice, and the problem report says what the panel says. Test data only, under the rig's folders.
    @Suite @MainActor struct AppBlockedTests {
        /// The Settings tab's lines as the panel draws them from the Controller's state.
        func rows(_ c: Controller) -> [String] {
            Grammar.settingsTab(ScreenBuilder.screen(c.input).settings)
                .map { $0.plain.trimmingCharacters(in: .whitespaces) }
        }

        /// Moves settings.json into a folder closed to search and leaves a link in its place; returns that folder.
        func closeBehindALink(_ claude: URL, home: URL) throws -> URL {
            let settings = claude.appendingPathComponent("settings.json")
            let closed = home.appendingPathComponent("closed", isDirectory: true)
            let target = closed.appendingPathComponent("settings.json")
            try FileManager.default.createDirectory(at: closed, withIntermediateDirectories: true)
            try FileManager.default.moveItem(at: settings, to: target)
            try FileManager.default.createSymbolicLink(at: settings, withDestinationURL: target)
            chmod(closed.path, 0o600)
            return closed
        }

        /// Installs, closes the folder, clicks Remove (refused), opens the folder again; then `step` reads again.
        func staleCause(_ step: (Controller) async -> Void) async throws {
            try await Rig.with { rig in
                let claude = try rig.settingsFolder()
                let c = rig.controller()
                Settings.register()
                c.perform(.install)
                c.feedWatch?.stop()
                let closed = try closeBehindALink(claude, home: rig.home)
                defer { chmod(closed.path, 0o755) }
                c.perform(.uninstall)
                #expect(c.hookError != nil)
                var r = rows(c)
                #expect(r.contains("Remove the status line entry"))
                #expect(r.contains { $0.contains("cannot open ~/closed") })
                #expect(!r.contains { $0.contains("Permission denied") })   // the block line stands for the error
                chmod(closed.path, 0o755)   // access is back; the link's own time did not move
                await step(c)
                #expect(c.hookStatus.blocked == nil && c.hookError == nil)
                r = rows(c)
                #expect(!r.contains { $0.contains("Permission denied") || $0.contains("cannot open") })
                #expect(r.contains("Remove the status line entry"))   // the entry is still installed
            }
        }

        @Test func aStaleCauseGoesAtTheNextFeedTick() async throws {
            try await staleCause { await $0.refreshFeed() }
        }

        @Test func aStaleCauseGoesWhenThePanelOpens() async throws {
            try await staleCause { $0.panelOpens {} }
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
                await c.refreshFeed()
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

        @Test func aFileThatCannotBeOpenedIsReportedAsMaybeThere() async throws {
            try await Rig.with { rig in
                let claude = try rig.settingsFolder()
                let c = rig.controller()
                Settings.register()
                c.perform(.install)
                c.feedWatch?.stop()
                let settings = claude.appendingPathComponent("settings.json")
                chmod(settings.path, 0o200)
                defer { chmod(settings.path, 0o600) }
                let state = c.problemReport().folders.first?.blocked
                #expect(state == "the entry may be there, settings.json cannot be read: Permission denied")
            }
        }

        @Test func aClosedFolderIsReportedWithoutItsName() async throws {
            try await Rig.with { rig in
                let claude = try rig.settingsFolder()
                let c = rig.controller()
                Settings.register()
                c.perform(.install)
                c.feedWatch?.stop()
                let closed = try closeBehindALink(claude, home: rig.home)
                defer { chmod(closed.path, 0o755) }
                let report = c.problemReport()
                let state = "the entry may be there, a folder on the way to settings.json cannot be opened"
                #expect(report.folders.first?.blocked == state)
                #expect(!report.text.contains("closed"))
            }
        }

        /// ~/.claude-work is blocked, Install fails on ~/.claude for another reason: fixing ~/.claude-work leaves the
        /// ~/.claude error where it is.
        @Test func aBlockInAnotherFolderLeavesTheErrorAlone() async throws {
            try await Rig.with { rig in
                let claude = try rig.settingsFolder()
                let work = try rig.settingsFolder(".claude-work")
                let c = rig.controller()
                Settings.register()
                c.perform(.install)
                c.feedWatch?.stop()
                try "{}\n".write(to: claude.appendingPathComponent("settings.json"), atomically: true, encoding: .utf8)
                let workFile = work.appendingPathComponent("settings.json")
                let good = try String(contentsOf: workFile, encoding: .utf8)
                try Data(String(good.dropLast(3)).utf8).write(to: workFile)
                await c.refreshFeed()
                #expect(c.hookStatus.blocked?.target == "~/.claude-work")
                chmod(claude.path, 0o555)
                defer { chmod(claude.path, 0o755) }
                c.perform(.install)
                let error = try #require(c.hookError)
                #expect(error.contains("~/.claude:") && !error.contains("~/.claude-work"))
                // right after the click both are said: the ~/.claude error and the ~/.claude-work block (review finding 2)
                let now = rows(c).joined(separator: " ")
                #expect(now.contains("~/.claude: cannot write") && now.contains("~/.claude-work: settings.json is not valid JSON"))
                try good.write(to: workFile, atomically: true, encoding: .utf8)
                await c.refreshFeed()
                #expect(c.hookStatus.blocked == nil)
                #expect(c.hookError == error)
                #expect(rows(c).joined(separator: " ").contains("~/.claude: cannot write"))
            }
        }

        /// ~/.claude is blocked (broken, the entry in it), ~/.claude-work has no entry: Install names only the folder it
        /// can reach, a click puts the entry there, and the rows then say why ~/.claude has none (review finding 1).
        @Test func installReachesTheOtherFolderWhenTheFirstIsBlocked() async throws {
            try await Rig.with { rig in
                let claude = try rig.settingsFolder()
                let work = try rig.settingsFolder(".claude-work")
                let c = rig.controller()
                Settings.register()
                c.perform(.install)
                c.feedWatch?.stop()
                let workFile = work.appendingPathComponent("settings.json")
                try "{}\n".write(to: workFile, atomically: true, encoding: .utf8)
                let file = claude.appendingPathComponent("settings.json")
                let text = try String(contentsOf: file, encoding: .utf8)
                try Data(String(text.dropLast(3)).utf8).write(to: file)
                await c.refreshFeed()
                let before = rows(c)
                #expect(before.contains("Install the status line entry"))
                #expect(before.contains("one entry in ~/.claude-work/settings.json"))
                c.perform(.install)
                c.feedWatch?.stop()
                #expect(try String(contentsOf: workFile, encoding: .utf8).contains("statusLine"))
                #expect(c.hookStatus.anyInstalled && !c.hookStatus.installed)
                let after = rows(c)
                #expect(after != before)
                #expect(!after.contains("Install the status line entry") && after.contains("Remove the status line entry"))
                let said = after.joined(separator: " ")
                #expect(said.contains("~/.claude: settings.json is not valid JSON; fix the file, then click Remove"))
                #expect(said.components(separatedBy: "not valid JSON").count == 2)   // the cause once
                #expect(try String(contentsOf: file, encoding: .utf8) == String(text.dropLast(3)))   // left as it was
            }
        }

        /// As above, with ~/.claude-work read only too: the click fails in both folders and says ~/.claude-work's own
        /// cause beside the ~/.claude block line, so the rows change (code review of 0.1.21, round 6, R6-1: the blocked
        /// folder's error was kept and stood for both, and the click showed nothing new).
        @Test func installSaysTheReachableFoldersErrorWhenTheBlockedOneComesFirst() async throws {
            try await Rig.with { rig in
                let claude = try rig.settingsFolder()
                let work = try rig.settingsFolder(".claude-work")
                let c = rig.controller()
                Settings.register()
                c.perform(.install)
                c.feedWatch?.stop()
                let workFile = work.appendingPathComponent("settings.json")
                try "{}\n".write(to: workFile, atomically: true, encoding: .utf8)
                let file = claude.appendingPathComponent("settings.json")
                let text = try String(contentsOf: file, encoding: .utf8)
                try Data(String(text.dropLast(3)).utf8).write(to: file)
                chmod(work.path, 0o555)
                defer { chmod(work.path, 0o755) }
                await c.refreshFeed()
                let before = rows(c)
                #expect(before.contains("one entry in ~/.claude-work/settings.json"))
                c.perform(.install)
                c.feedWatch?.stop()
                #expect(try String(contentsOf: workFile, encoding: .utf8) == "{}\n")
                let error = try #require(c.hookError)
                #expect(error.contains("~/.claude-work:") && !error.contains("~/.claude:"))
                let after = rows(c)
                #expect(after != before)
                let said = after.joined(separator: " ")
                #expect(said.contains("~/.claude-work: cannot write"))
                #expect(said.contains("~/.claude: settings.json is not valid JSON; fix the file, then click Remove"))
                #expect(try String(contentsOf: file, encoding: .utf8) == String(text.dropLast(3)))   // left as it was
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
