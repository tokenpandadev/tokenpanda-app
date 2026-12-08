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
    /// Session restore through the Controller: the record, the restart offer and its repeat, Reopen, the end notices and
    /// the Reopen app (spec 25.31 to 25.37, 25.39).
    @Suite @MainActor struct AppRestoreTests {
        static let a = "3f1a9c2e-0000-4000-8000-0000000000a1"
        static let b = "3f1a9c2e-0000-4000-8000-0000000000b2"

        /// A status line file of a session, written now.
        func feed(_ rig: Rig, id: String) throws {
            let dir = rig.data.appendingPathComponent("sessions", isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try #"{"session_id":"\#(id)","workspace":{"project_dir":"\#(rig.root.path)"}}"#
                .write(to: dir.appendingPathComponent(id + ".json"), atomically: true, encoding: .utf8)
        }

        /// Claude Code's session file of a process; no folder when cwd is nil.
        func sessionFile(_ rig: Rig, pid: Int32, id: String, name: String, cwd: String?) throws {
            let dir = rig.claude.appendingPathComponent("sessions", isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let folder = cwd.map { #""cwd":"\#($0)","# } ?? ""
            try #"{"pid":\#(pid),"sessionId":"\#(id)",\#(folder)"kind":"interactive","entrypoint":"cli","name":"\#(name)","nameSource":"user"}"#
                .write(to: dir.appendingPathComponent("\(pid).json"), atomically: true, encoding: .utf8)
        }

        @Test func theRestoreRecordIsWrittenOnlyWhileReopenIsOnAndDeletedWhenOff() async throws {
            try await Rig.with { rig in
                try rig.settingsFolder()
                let c = rig.controller()
                Settings.register()
                try feed(rig, id: Self.a)
                try sessionFile(rig, pid: 5001, id: Self.a, name: "Docs", cwd: rig.root.path)
                rig.running = [5001]
                rig.arguments[5001] = ["claude", "--model", "opus", "--settings", #"{"apiKeyHelper":"x"}"#]
                await c.refreshFeed()
                let file = rig.places.restoreFile
                #expect(!FileManager.default.fileExists(atPath: file.path))   // Reopen off
                c.perform(.toggle(Settings.restoreSessions))
                #expect(rig.notifier.calls.contains("requestIfNeeded"))
                let entry = try #require(RestoreRecord.load(from: file)?.entries.first)
                #expect(entry.id == Self.a && entry.name == "Docs" && entry.options == ["--model", "opus"])   // the inline JSON is never kept
                await c.refreshFeed()
                #expect(rig.argumentReads == [5001])   // once per process
                try feed(rig, id: Self.b)
                try sessionFile(rig, pid: 5001, id: Self.b, name: "API", cwd: rig.root.path)
                await c.refreshFeed()
                #expect(rig.argumentReads == [5001, 5001])   // the process shows another session
                // while a restart offer waits, the record from before is not written over
                let kept = try #require(RestoreRecord.load(from: file))
                c.pendingReopen = [entry]
                c.restoreOfferedAt = Date()
                try sessionFile(rig, pid: 5001, id: Self.a, name: "Docs again", cwd: rig.root.path)
                await c.refreshFeed()
                #expect(RestoreRecord.load(from: file) == kept)
                c.perform(.toggle(Settings.restoreSessions))
                #expect(!FileManager.default.fileExists(atPath: file.path))
                #expect(c.restore == nil && c.restoreSaved.isEmpty && c.launches.isEmpty && c.sessionWatch == SessionWatch())
            }
        }

        /// A record from before the boot with these sessions, Reopen on.
        func record(_ rig: Rig, _ entries: [(id: String, name: String, options: [String]?)], boot: Date) {
            let before = boot.addingTimeInterval(-60)
            let e = entries.map { RestoreRecord.Entry(id: $0.id, folder: rig.root.path, transcript: nil, lastSeen: before, name: $0.name, options: $0.options) }
            RestoreRecord(entries: e, lastScan: before).save(to: rig.places.restoreFile)
            rig.store.values[Settings.restoreSessions] = true
        }

        /// A Controller that made its restart offer, and the offer once posted.
        func offered(_ rig: Rig) async -> Controller {
            let c = rig.controller()
            Settings.register()
            rig.notifier.posts = []
            c.offerRestore(now: Date())
            await rig.until { !rig.notifier.posts.isEmpty }
            return c
        }

        @Test func theRestartOfferIsPostedOnceWithTheSpecsWords() async throws {
            try await Rig.with { rig in
                let boot = Date(timeIntervalSince1970: (Date().timeIntervalSince1970 - 3600).rounded(.down))
                rig.boot = boot
                record(rig, [(Self.a, "Docs", nil), (Self.b, "API", nil)], boot: boot)
                _ = await offered(rig)
                let two = try #require(rig.notifier.posts.first)
                #expect(rig.notifier.posts.count == 1)
                #expect(two.title == "2 Claude Code sessions were open before the restart")
                #expect(two.body == "Docs and API. Reopen opens each in Terminal as they were started.")
                #expect(two.id == "reopen-\(Int(boot.timeIntervalSince1970))" && two.category == "reopen")
                #expect(rig.notifier.calls.firstIndex(of: "authorize") ?? 99 < rig.notifier.calls.firstIndex(of: "post") ?? 0)
                record(rig, [(Self.a, "Docs", ["--dangerously-skip-permissions"])], boot: boot)
                _ = await offered(rig)
                #expect(rig.notifier.posts.map(\.title) == ["1 Claude Code session was open before the restart"])
                #expect(rig.notifier.posts.first?.body == "Docs. Reopen opens it in Terminal as it was started. It runs without permission checks again, as before.")
                // Reopen off, no record, or a record written after the boot: nothing
                let setups: [() -> Void] = [{ rig.store.values[Settings.restoreSessions] = false },
                                            { _ = try? FileManager.default.removeItem(at: rig.places.restoreFile) },
                                            { rig.boot = boot.addingTimeInterval(-7200) }]
                for setup in setups {
                    record(rig, [(Self.a, "Docs", nil)], boot: boot)
                    rig.boot = boot
                    setup()
                    let c = rig.controller()
                    rig.notifier.posts = []
                    c.offerRestore(now: Date())
                    await rig.settle()
                    #expect(rig.notifier.posts.isEmpty && c.pendingReopen.isEmpty)
                }
            }
        }

        @Test func theRestartOfferIsRepeatedOnceAtTheFirstOpen() async throws {
            try await Rig.with { rig in
                let boot = Date().addingTimeInterval(-3600)
                rig.boot = boot
                record(rig, [(Self.a, "Docs", nil)], boot: boot)
                var c = await offered(rig)
                let first = rig.notifier.posts
                c.panelOpens {}
                #expect(rig.notifier.posts.count == 2 && rig.notifier.posts[1] == first[0])   // the same id once more
                c.panelOpens {}
                #expect(rig.notifier.posts.count == 2)   // never a third time
                c = await offered(rig)
                c.reopen()   // Reopen took them
                c.panelOpens {}
                #expect(rig.notifier.posts.count == 1)
                c = await offered(rig)
                c.openPanelFromNotification()   // a click on the notice opens the panel and spends the repeat
                #expect(rig.activates == 1 && rig.opens == 1)
                c.panelOpens {}
                #expect(rig.notifier.posts.count == 1)
                rig.shown = true
                c.openPanelFromNotification()
                #expect(rig.opens == 1)   // already shown
            }
        }

        @Test func reopenOpensOnlyTheSessionsNotOpenAgain() async throws {
            try await Rig.with { rig in
                try rig.settingsFolder()
                let c = rig.controller()
                Settings.register()
                let fed = "3f1a9c2e-0000-4000-8000-0000000000c3", gone = "3f1a9c2e-0000-4000-8000-0000000000d4"
                try sessionFile(rig, pid: 8001, id: Self.b, name: "API", cwd: rig.root.path)
                rig.running = [8001]
                c.feedState = FeedState(sessions: [OpenSession(snapshot: Snapshot(sessionId: fed, writtenAt: Date()))])
                func entry(_ id: String, _ folder: String) -> RestoreRecord.Entry {
                    RestoreRecord.Entry(id: id, folder: folder, transcript: nil, lastSeen: Date(), name: "S")
                }
                c.pendingReopen = [entry(Self.a, rig.root.path), entry(Self.b, rig.root.path), entry(fed, rig.root.path),
                                   entry(gone, rig.root.appendingPathComponent("not-there").path)]
                c.reopen()
                #expect(c.pendingReopen.isEmpty)
                await rig.until { !rig.reopened.isEmpty }
                let files = try #require(rig.reopened.first)
                #expect(files.map(\.lastPathComponent) == [Self.a + ".command"])
                #expect(files.allSatisfy { $0.path.hasPrefix(rig.places.reopenDir.path + "/") })
                #expect(rig.notifier.posts.count == 1 && rig.notifier.posts[0].id.hasPrefix("reopen-failed-"))
                c.pendingReopen = [entry(Self.b, rig.root.path)]   // open again: nothing written, nothing opened
                c.reopen()
                await rig.settle()
                #expect(rig.reopened.count == 1 && rig.notifier.posts.count == 1)
            }
        }

        @Test func aNoticePostedWhileReopenWasOnStillReopensAfterItIsTurnedOff() async throws {
            try await Rig.with { rig in
                let c = rig.controller()
                Settings.register()
                rig.store.values[Settings.restoreSessions] = true
                let e = RestoreRecord.Entry(id: Self.a, folder: rig.root.path, transcript: nil, lastSeen: Date(), name: "Docs")
                c.pendingReopen = [e]
                c.endedEntries["ended-\(Self.b)-1"] = RestoreRecord.Entry(id: Self.b, folder: rig.root.path, transcript: nil, lastSeen: Date())
                c.perform(.toggle(Settings.restoreSessions))   // off
                c.reopen()
                c.reopenEnded("ended-\(Self.b)-1")
                await rig.until { rig.reopened.count == 2 }
                #expect(Set(rig.reopened.map { $0.map(\.lastPathComponent) }) == [[Self.a + ".command"], [Self.b + ".command"]])
            }
        }
    }
}
