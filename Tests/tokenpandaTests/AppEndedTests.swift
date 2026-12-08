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

        /// A session seen running at one scan and gone at the next; the scan's time lies between before and after.
        private func end(_ k: Ending) async throws -> (rig: Rig, c: Controller, before: Date, after: Date) {
            let rig = Rig()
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
            return (rig, c, before, after)
        }

        func sessionFile(_ rig: Rig, pid: Int32, cwd: String?) throws {
            let dir = rig.claude.appendingPathComponent("sessions", isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let folder = cwd.map { #""cwd":"\#($0)","# } ?? ""
            try #"{"pid":\#(pid),"sessionId":"\#(Self.id)",\#(folder)"kind":"interactive","entrypoint":"cli","name":"Docs","nameSource":"user"}"#
                .write(to: dir.appendingPathComponent("\(pid).json"), atomically: true, encoding: .utf8)
        }

        @Test func aSessionThatEndsInAnOpenWindowGetsOneNotice() async throws {
            let r = try await end(Ending())
            let post = try #require(r.rig.notifier.posts.first)
            #expect(r.rig.notifier.posts.count == 1)
            #expect(post.title == "Docs ended" && post.category == "ended")
            #expect(post.id.hasPrefix("ended-\(Self.id)-"))
            let epoch = try #require(Double(post.id.dropFirst("ended-\(Self.id)-".count)))
            #expect(epoch >= r.before.timeIntervalSince1970 && epoch <= r.after.timeIntervalSince1970)
            let at = Date(timeIntervalSince1970: epoch).formatted(date: .omitted, time: .shortened)
            #expect(post.body == "At \(at). Its Terminal window is still open. Reopen starts it again as it was started.")
            #expect(r.c.endedEntries[post.id]?.options == ["--model", "opus"])
            await r.rig.done()

            let noWindow = try await end(Ending(window: nil))
            #expect(noWindow.rig.notifier.posts.first?.body.contains(". Its window is still open.") == true)
            await noWindow.rig.done()

            // not in the record yet: its options and settings folder from the last scan's process read
            let early = try await end(Ending(recorded: false))
            let entry = try #require(early.c.endedEntries.values.first)
            #expect(entry.options == ["--model", "opus"] && entry.configDir == early.rig.claude.path)
            await early.rig.done()

            for k in [Ending(parentRuns: false), Ending(parent: nil), Ending(runsAgainAs: 6002), Ending(recorded: false, folder: false)] {
                let none = try await end(k)
                #expect(none.rig.notifier.posts.isEmpty, "\(k)")
                await none.rig.done()
            }
        }

        @Test func theEndNoticesReopenOpensItsSessionOnce() async throws {
            let r = try await end(Ending())
            let id = try #require(r.rig.notifier.posts.first?.id)
            r.c.reopenEnded(id)
            await r.rig.until { r.rig.reopened.count == 1 }
            #expect(r.rig.reopened.map { $0.map(\.lastPathComponent) } == [[Self.id + ".command"]])
            r.c.reopenEnded(id)              // a second click
            r.c.reopenEnded("ended-unknown")  // an unknown id
            r.c.endedEntries["ended-again"] = RestoreRecord.Entry(id: Self.id, folder: r.rig.root.path, transcript: nil, lastSeen: Date())
            try sessionFile(r.rig, pid: 6003, cwd: r.rig.root.path)
            r.rig.running.insert(6003)
            r.c.reopenEnded("ended-again")   // the session runs again
            await r.rig.settle()
            #expect(r.rig.reopened.count == 1)
            await r.rig.done()
        }

        @Test func theReopenAppPickIsStoredAndTheMenuMarksWhatIsInstalled() async {
            let rig = Rig()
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
            await rig.done()
        }
    }
}
