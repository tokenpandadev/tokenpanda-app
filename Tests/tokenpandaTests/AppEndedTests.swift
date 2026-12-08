// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Testing
import Foundation
import AppKit
import Feed
import Text
import UI
@testable import tokenpanda

/// One way a session can end: recorded or not, with or without a folder, its parent and window.
private struct Ending {
    var recorded = true
    var folder = true
    var parent: Int32? = 7001
    var parentRuns = true
    var runsAgainAs: Int32? = nil
    var window: TerminalApp? = .terminal
}

extension AppSuite {
    /// The end notices, Reopen on them, and the Reopen app's pick and menu (spec 25.36, 25.37, 25.39).
    @Suite @MainActor struct AppEndedTests {
        static let id = "3f1a9c2e-0000-4000-8000-0000000000a6"

        /// A session seen running at one scan and gone at the next, on the rig given; the scan's time lies between before
        /// and after.
        private func end(_ rig: Rig, _ k: Ending) async throws -> (c: Controller, before: Date, after: Date) {
            try rig.settingsFolder()
            let c = rig.controller()
            Settings.register()
            rig.store.values[Settings.restoreSessions] = true
            let sessions = rig.data.appendingPathComponent("sessions", isDirectory: true)
            try FileManager.default.createDirectory(at: sessions, withIntermediateDirectories: true)
            if k.recorded {
                try #"{"session_id":"\#(Self.id)","workspace":{"project_dir":"\#(rig.root.path)"}}"#
                    .write(to: sessions.appendingPathComponent(Self.id + ".json"), atomically: true, encoding: .utf8)
            }
            try sessionFile(rig, pid: 6001, cwd: k.folder ? rig.root.path : nil)
            rig.running = [6001]
            if k.parentRuns, let p = k.parent { rig.running.insert(p) }
            rig.parents[6001] = k.parent
            rig.arguments[6001] = ["claude", "--model", "opus"]
            rig.window = k.window
            await c.refreshFeed()
            rig.running.remove(6001)
            if let again = k.runsAgainAs { try sessionFile(rig, pid: again, cwd: rig.root.path); rig.running.insert(again) }
            let before = Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded(.down))
            await c.refreshFeed()
            let after = Date()
            await rig.settle()
            return (c, before, after)
        }

        func sessionFile(_ rig: Rig, pid: Int32, cwd: String?) throws {
            let dir = rig.claude.appendingPathComponent("sessions", isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let folder = cwd.map { #""cwd":"\#($0)","# } ?? ""
            try #"{"pid":\#(pid),"sessionId":"\#(Self.id)",\#(folder)"kind":"interactive","entrypoint":"cli","name":"Docs","nameSource":"user"}"#
                .write(to: dir.appendingPathComponent("\(pid).json"), atomically: true, encoding: .utf8)
        }

        @Test func aSessionThatEndsInAnOpenWindowGetsOneNotice() async throws {
            try await Rig.with { rig in
                let r = try await end(rig, Ending())
                let post = try #require(rig.notifier.posts.first)
                #expect(rig.notifier.posts.count == 1)
                #expect(post.title == "Docs ended" && post.category == "ended")
                #expect(post.id.hasPrefix("ended-\(Self.id)-"))
                let epoch = try #require(Double(post.id.dropFirst("ended-\(Self.id)-".count)))
                #expect(epoch >= r.before.timeIntervalSince1970 && epoch <= r.after.timeIntervalSince1970)
                let at = Date(timeIntervalSince1970: epoch).formatted(date: .omitted, time: .shortened)
                #expect(post.body == "At \(at). Its Terminal window is still open. Reopen starts it again as it was started.")
                #expect(r.c.endedEntries[post.id]?.options == ["--model", "opus"])
            }
            try await Rig.with { rig in
                _ = try await end(rig, Ending(window: nil))
                #expect(rig.notifier.posts.first?.body.contains(". Its window is still open.") == true)
            }
            // not in the record yet: its options and settings folder from the last scan's process read
            try await Rig.with { rig in
                let r = try await end(rig, Ending(recorded: false))
                let entry = try #require(r.c.endedEntries.values.first)
                #expect(entry.options == ["--model", "opus"] && entry.configDir == rig.claude.path)
            }
            for k in [Ending(parentRuns: false), Ending(parent: nil), Ending(runsAgainAs: 6002), Ending(recorded: false, folder: false)] {
                try await Rig.with { rig in
                    _ = try await end(rig, k)
                    #expect(rig.notifier.posts.isEmpty, "\(k)")
                }
            }
        }

        @Test func theEndNoticesReopenOpensItsSessionOnce() async throws {
            try await Rig.with { rig in
                let c = try await end(rig, Ending()).c
                let id = try #require(rig.notifier.posts.first?.id)
                c.reopenEnded(id)
                await rig.until { rig.reopened.count == 1 }
                #expect(rig.reopened.map { $0.map(\.lastPathComponent) } == [[Self.id + ".command"]])
                c.reopenEnded(id)              // a second click
                c.reopenEnded("ended-unknown")  // an unknown id
                c.endedEntries["ended-again"] = RestoreRecord.Entry(id: Self.id, folder: rig.root.path, transcript: nil, lastSeen: Date())
                try sessionFile(rig, pid: 6003, cwd: rig.root.path)
                rig.running.insert(6003)
                c.reopenEnded("ended-again")   // the session runs again
                await rig.settle()
                #expect(rig.reopened.count == 1)
            }
        }

        @Test func theReopenAppPickIsStoredAndTheMenuMarksWhatIsInstalled() async throws {
            try await Rig.with { rig in
                let c = rig.controller()
                Settings.register()
                let item = NSMenuItem()
                item.representedObject = "ghostty"
                c.pickReopenApp(item)
                #expect(rig.store.values[Settings.reopenApp] as? String == "ghostty")
                item.representedObject = "nonsense"
                c.pickReopenApp(item)
                #expect(rig.store.values[Settings.reopenApp] as? String == "terminal")
                rig.store.values[Settings.reopenApp] = "iterm"
                let onlyIterm: (TerminalApp) -> Bool = { $0 == .iterm }
                let menu = ReopenApp.menu(target: c, action: #selector(Controller.pickReopenApp(_:)), found: onlyIterm)
                #expect(menu.items.map(\.title) == ["Terminal", "iTerm", "Ghostty"])
                #expect(menu.items.map(\.state) == [.off, .on, .off])
                #expect(menu.items.map(\.isEnabled) == [true, true, false])
                #expect(menu.items.map(\.toolTip) == [nil, nil, "Not installed"])
                rig.store.values[Settings.reopenApp] = "ghostty"   // picked, but not installed: Terminal
                #expect(ReopenApp.current(found: onlyIterm) == .terminal)
                #expect(ReopenApp.menu(target: c, action: #selector(Controller.pickReopenApp(_:)), found: onlyIterm).items.map(\.state) == [.on, .off, .off])
                #expect(ReopenApp.menu(target: c, action: #selector(Controller.pickReopenApp(_:)), found: { _ in false }).items.first?.isEnabled == true)
            }
        }
    }
}
