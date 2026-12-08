// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Testing
import Foundation
import AppKit
import Feed
import Text
import UI
@testable import tokenpanda

extension AppSuite {
    /// Install, Remove and the problem report through the Controller, and tokenpanda --remove-status-line (spec 25.19 to
    /// 25.21, 25.41).
    @Suite @MainActor struct AppHookTests {
        static let mine = #"{"statusLine":{"type":"command","command":"echo mine","refreshInterval":30}}"#

        /// The status line of a settings.json, as read back.
        func statusLine(_ folder: URL) throws -> [String: Any]? {
            let d = try Data(contentsOf: folder.appendingPathComponent("settings.json"))
            return (try JSONSerialization.jsonObject(with: d) as? [String: Any])?["statusLine"] as? [String: Any]
        }

        /// Runs body with the folder closed to writes, and opens it again.
        func readOnly(_ folder: URL, _ body: () throws -> Void) throws {
            try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path)
            defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path) }
            try body()
        }

        @Test func installStoresTheFallbackPerFolderAndSaysAFailure() async throws {
            try await Rig.with { rig in
                try rig.settingsFolder(json: Self.mine)
                let work = try rig.settingsFolder(".claude-work", json: #"{"statusLine":{"type":"command","command":"echo work"}}"#)
                let c = rig.controller()
                Settings.register()
                let workId = c.hook.hooks[1].id
                c.hookError = "old"
                c.faults.hook = Fault(.statusLine, .install)
                c.perform(.install)
                #expect(rig.store.stringReads.contains(Settings.previousCommandKey(nil)))
                #expect(rig.store.stringReads.contains(Settings.previousCommandKey(workId)))
                #expect(rig.store.values[Settings.previousCommandKey(nil)] as? String == "echo mine")
                #expect(rig.store.values[Settings.previousCommandKey(workId)] as? String == "echo work")
                #expect(rig.store.values[Settings.previousRefreshKey(nil)] as? Double == 30)   // Install lowered it
                #expect(rig.store.values[Settings.previousRefreshKey(workId)] == nil)
                #expect(c.hookError == nil && c.faults.hook == nil)
                #expect(c.feedWatch?.state.watching == true)
                c.feedWatch?.stop()
                #expect(FileManager.default.fileExists(atPath: rig.data.appendingPathComponent("remove.sh").path))
                #expect(c.hookStatus.installed)
                #expect(try statusLine(work)?["command"] as? String != "echo work")
            }
            try await installThatCannotWrite()
        }

        /// A settings.json Install cannot write: the error with its reason, and the install fault.
        func installThatCannotWrite() async throws {
            try await Rig.with { rig in
                try rig.settingsFolder(json: Self.mine)
                let c = rig.controller()
                Settings.register()
                try readOnly(rig.claude) { c.perform(.install) }
                #expect(c.hookError?.hasPrefix("Could not install the entry: ") == true)
                #expect(c.faults.hook?.area == .statusLine && c.faults.hook?.verb == .install)
                #expect(!c.hookStatus.installed)
            }
        }

        @Test func removeRestoresTheOwnLineAndDeletesTheFallbackKeys() async throws {
            try await Rig.with { rig in
                try rig.settingsFolder(json: Self.mine)
                let work = try rig.settingsFolder(".claude-work", json: #"{"statusLine":{"type":"command","command":"echo work"}}"#)
                let c = rig.controller()
                Settings.register()
                c.perform(.install)
                #expect(c.hookStatus.installed)
                try readOnly(rig.claude) { c.perform(.uninstall) }
                #expect(c.hookError?.hasPrefix("Could not remove the entry: ") == true)
                #expect(c.faults.hook?.verb == .remove)
                c.hookError = nil
                #expect(c.faults.hook == nil)   // the error back to nil clears its fault
                c.perform(.uninstall)
                #expect(c.hookError == nil)
                #expect(try statusLine(rig.claude)?["command"] as? String == "echo mine")
                #expect(try statusLine(rig.claude)?["refreshInterval"] as? Int == 30)
                #expect(try statusLine(work)?["command"] as? String == "echo work")
                for h in c.hook.hooks {
                    #expect(rig.store.values[Settings.previousCommandKey(h.id)] == nil)
                    #expect(rig.store.values[Settings.previousRefreshKey(h.id)] == nil)
                }
                #expect(c.feedWatch?.state.watching != true)
                #expect(!c.hookStatus.installed)
            }
        }

        @Test func removeUsesTheStoredFallbackWhenTheBackupIsGone() async throws {
            try await Rig.with { rig in
                try rig.settingsFolder(json: Self.mine)
                let c = rig.controller()
                Settings.register()
                c.perform(.install)
                try FileManager.default.removeItem(at: rig.data.appendingPathComponent("statusline-before.json"))
                c.perform(.uninstall)
                #expect(try statusLine(rig.claude)?["command"] as? String == "echo mine")
                #expect(try statusLine(rig.claude)?["refreshInterval"] as? Int == 30)
                #expect(rig.store.values[Settings.previousCommandKey(nil)] == nil)
            }
        }

        @Test func theReportComesFromTheStoreAndTheShownFaultsOnly() async throws {
            try await Rig.with { rig in
                try rig.settingsFolder()
                let c = rig.controller()
                Settings.register()
                rig.store.values[Settings.macFiguresInBar] = true
                rig.store.values[Settings.nudges] = false
                let asOf = Date(timeIntervalSince1970: 1_800_000_000), wrote = asOf.addingTimeInterval(60)
                let open = ["3f1a9c2e-0000-4000-8000-0000000000e1", "3f1a9c2e-0000-4000-8000-0000000000e2"].map {
                    OpenSession(snapshot: Snapshot(sessionId: $0, writtenAt: wrote))
                }
                c.feedState = FeedState(limits: Limits(asOf: asOf), sessions: open, lastWriteAt: nil)
                c.sessionNames = [open[0].snapshot.sessionId: "Quarterly secret plan"]
                c.faults.hook = Fault(.statusLine, .install)
                var r = c.problemReport()
                #expect(r.macInBar && !r.nudges && r.listPrice)
                #expect(r.folders == [ProblemReport.Folder(name: "~/.claude", installed: false)])
                #expect(r.lastData == asOf)
                #expect(r.sessions == 2)
                #expect(r.faults == c.shownFaults() && r.faults == [Fault(.statusLine, .install)])
                #expect(!r.text.contains("Quarterly secret plan"))
                c.feedState.lastWriteAt = wrote
                r = c.problemReport()
                #expect(r.lastData == wrote)
                c.copyProblemReport()
                #expect(rig.pasteboard.string(forType: .string) == c.problemReport().text)
                #expect(c.reportCopied == true)
                await rig.until { !rig.announced.isEmpty }
                #expect(rig.announced == [Grammar.reportCopied])
                // a clipboard that refuses the write (AppKit cannot make an NSPasteboard subclass, so the seam refuses)
                rig.refuseCopy = true
                rig.announced = []
                c.copyProblemReport()
                #expect(c.reportCopied == false)
                await rig.until { !rig.announced.isEmpty }
                #expect(rig.announced == [Grammar.reportFailed])
            }
        }

        @Test func removeStatusLineSaysWhatItDidAndExitsWithItsCode() async throws {
            try await Rig.with { rig in
                try rig.settingsFolder(json: Self.mine)
                let c = rig.controller()
                Settings.register()
                c.perform(.install)
                var done = Controller.removeStatusLine(places: rig.places)
                #expect(done.text == "tokenpanda: status line entry removed from ~/.claude" && done.code == 0)
                #expect(try statusLine(rig.claude)?["command"] as? String == "echo mine")
                #expect(rig.store.values[Settings.previousCommandKey(nil)] == nil && rig.store.values[Settings.previousRefreshKey(nil)] == nil)
                c.perform(.install)
                try FileManager.default.removeItem(at: rig.data.appendingPathComponent("hook.sh"))   // the script is missing
                done = Controller.removeStatusLine(places: rig.places)
                #expect(done.text == "tokenpanda: status line entry removed from ~/.claude" && done.code == 0)
                done = Controller.removeStatusLine(places: rig.places)
                #expect(done.text == "tokenpanda: no status line entry of tokenpanda's found" && done.code == 0)
                c.perform(.install)
                try readOnly(rig.claude) { done = Controller.removeStatusLine(places: rig.places) }
                #expect(done.text.hasPrefix("tokenpanda: ") && done.code == 1)
            }
        }
    }
}
