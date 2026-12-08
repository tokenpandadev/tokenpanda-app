// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Testing
import Foundation
import Feed
import Text
import UI
@testable import tokenpanda

extension AppSuite {
    /// The nudges, a feed pass and a transcript pass over the throwaway places (spec 25.25, 25.28, 25.30).
    @Suite @MainActor struct AppFeedTests {
        /// Limits with the weekly at `used`, fresh now, resetting in two days and a half hour (off a minute's edge, so the
        /// text is the same when the rule is checked again a moment later).
        func limits(used: Double, now: Date) -> Limits {
            Limits(windows: ["seven_day": Limits.Record(used: used, resetsAt: now.addingTimeInterval(2 * 86_400 + 1800))], asOf: now)
        }

        @Test func theNudgeIsPostedOnceThroughTheLedgerAndTheStore() async throws {
            try await Rig.with { rig in
                let c = rig.controller()
                Settings.register()
                let now = Date()
                let l = limits(used: 85, now: now)
                c.feedState = FeedState(limits: l)
                let offer = try #require(NudgeRules.due(limits: l, now: now, enabled: true).first)
                c.checkNudges(now: now)
                await rig.until { rig.notifier.posts.count == 1 }
                #expect(rig.notifier.posts == [FakeNotifier.Post(title: offer.title, body: offer.body, id: offer.id, category: nil)])
                #expect(offer.title == "Weekly at 85%")
                #expect(Settings.nudged(Settings.nudgedWeeklyWindow) == offer.window)
                c.checkNudges(now: now)   // a second check posts nothing
                await rig.settle()
                #expect(rig.notifier.posts.count == 1)
                // Nudges off, or a notifier that may not read now: nothing posted, nothing marked
                Settings.setNudged(Settings.nudgedWeeklyWindow, nil)
                rig.store.values[Settings.nudges] = false
                c.checkNudges(now: now)
                rig.store.values[Settings.nudges] = true
                rig.notifier.mayReadNow = false
                c.checkNudges(now: now)
                await rig.settle()
                #expect(rig.notifier.posts.count == 1 && Settings.nudged(Settings.nudgedWeeklyWindow) == nil)
                // a refused delivery takes the mark back
                rig.notifier.mayReadNow = true
                rig.notifier.delivers = false
                c.checkNudges(now: now)
                await rig.until { rig.notifier.calls.contains("deliver") }
                await rig.settle()
                #expect(Settings.nudged(Settings.nudgedWeeklyWindow) == nil)
                // Nudges turned off while the permission prompt is up
                rig.notifier.delivers = true
                rig.notifier.calls = []
                rig.notifier.duringAuthorize = { rig.store.values[Settings.nudges] = false }
                c.checkNudges(now: now)
                await rig.until { rig.notifier.calls.contains("authorize") }
                await rig.settle()
                #expect(!rig.notifier.calls.contains("deliver"))
                #expect(rig.notifier.posts.count == 1 && Settings.nudged(Settings.nudgedWeeklyWindow) == nil)
            }
        }

        /// A status line file in the throwaway sessions folder, written now.
        func feed(_ rig: Rig, id: String, weekly: Int, reset: Date) throws {
            let dir = rig.data.appendingPathComponent("sessions", isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let text = #"{"session_id":"\#(id)","workspace":{"project_dir":"\#(rig.root.path)"},"#
                + #""rate_limits":{"seven_day":{"used_percentage":\#(weekly),"resets_at":\#(Int(reset.timeIntervalSince1970))}}}"#
            let url = dir.appendingPathComponent(id + ".json")
            try text.write(to: url, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: url.path)
        }

        /// Claude Code's own session file for a process.
        func sessionFile(_ folder: URL, pid: Int32, id: String, name: String) throws {
            let dir = folder.appendingPathComponent("sessions", isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let text = #"{"pid":\#(pid),"sessionId":"\#(id)","cwd":"/tmp","kind":"interactive","entrypoint":"cli","name":"\#(name)","nameSource":"user"}"#
            try text.write(to: dir.appendingPathComponent("\(pid).json"), atomically: true, encoding: .utf8)
        }

        @Test func aFeedPassWritesWeeksOnlyWhenTheyMove() async throws {
            try await Rig.with { rig in
                let settings = try rig.settingsFolder().appendingPathComponent("settings.json")
                let c = rig.controller()
                Settings.register()
                let id = "3f1a9c2e-0000-4000-8000-0000000000f1"
                let reset = Date(timeIntervalSince1970: (Date().timeIntervalSince1970 + 3 * 86_400).rounded(.down))
                try sessionFile(rig.claude, pid: 4001, id: id, name: "Docs")
                rig.running = [4001]
                try feed(rig, id: id, weekly: 30, reset: reset)
                await c.refreshFeed()
                #expect(c.feedState.sessions.map(\.snapshot.sessionId) == [id])
                #expect(c.sessionNames == [id: "Docs"])
                let weeks = rig.places.weeksFile
                #expect(WeekRecords.load(from: weeks).records.map(\.lastUsed) == [30])
                let old = Date().addingTimeInterval(-3600)
                try FileManager.default.setAttributes([.modificationDate: old], ofItemAtPath: weeks.path)
                c.hookStatus = HookStatus(installed: true, previousCommand: "marker")
                await c.refreshFeed()   // nothing moved: weeks.json is not written again, the status is not read again
                #expect((try FileManager.default.attributesOfItem(atPath: weeks.path)[.modificationDate] as? Date) == old)
                #expect(c.hookStatus.previousCommand == "marker")
                try feed(rig, id: id, weekly: 40, reset: reset)
                try #"{"statusLine":{"type":"command","command":"echo mine"}}"#.write(to: settings, atomically: true, encoding: .utf8)
                try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(5)], ofItemAtPath: settings.path)
                await c.refreshFeed()
                #expect(WeekRecords.load(from: weeks).records.map(\.lastUsed) == [40])
                #expect(c.hookStatus.previousCommand == "echo mine")
            }
        }

        @Test func aTranscriptPassInTheGivenHomeSetsTheTokens() async throws {
            try await Rig.with { rig in
                let project = try rig.settingsFolder().appendingPathComponent("projects/-Users-someone-work", isDirectory: true)
                try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
                let iso = ISO8601DateFormatter()
                iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
                let ts = iso.string(from: Date().addingTimeInterval(-1))
                let line = #"{"type":"assistant","timestamp":"\#(ts)","cwd":"/Users/someone/work","sessionId":"3f1a9c2e-0000-4000-8000-0000000000f2","#
                    + #""message":{"id":"msg_1","model":"claude-opus-5-5","usage":{"input_tokens":100,"output_tokens":10}}}"#
                try (line + "\n").write(to: project.appendingPathComponent("3f1a9c2e-0000-4000-8000-0000000000f2.jsonl"), atomically: true, encoding: .utf8)
                let c = rig.controller()
                Settings.register()
                let early = Task { await c.refreshTranscripts() }   // asked for while the next one runs: runs once after it
                await c.refreshTranscripts()
                await early.value
                #expect(c.tokens?.tokens7d == 110)
                #expect(rig.notifier.noteReads == 2)   // two passes, each ending in one render
                #expect(!c.transcriptGate.busy && !c.transcriptGate.pending)
            }
        }
    }
}
