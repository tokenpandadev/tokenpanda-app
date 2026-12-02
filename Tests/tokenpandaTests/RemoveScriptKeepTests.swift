// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Testing
import Foundation
@testable import Feed

/// 0.1.20, audit NF2-1 and NF2-2: a settings.json the app cannot read kept its entry, but launch and Remove deleted
/// remove.sh, so brew's zap found no script, exited 0 and trashed hook.sh and the saved entry. remove.sh now stays while
/// the hook script or the saved entry is there, and Remove names the cause. Files only under TestTemp.root.
struct RemoveScriptKeepTests {
    func dirs() throws -> (home: URL, data: URL, claude: URL) {
        let base = TestTemp.root.appendingPathComponent("keep-\(UUID().uuidString)", isDirectory: true)
        let home = base.appendingPathComponent("home"), data = base.appendingPathComponent("data")
        let claude = home.appendingPathComponent(".claude")
        try FileManager.default.createDirectory(at: claude, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)
        return (home, data, claude)
    }

    @Test func brokenJSONAfterInstallKeepsTheRemoveScript() throws {
        let d = try dirs()
        let set = HookSet(folders: [d.claude], dataDir: d.data, home: d.home)
        _ = try set.install()
        let script = try #require(set.removeScriptPath)
        try Data("{\"statusLine\": {".utf8).write(to: d.claude.appendingPathComponent("settings.json"))
        #expect(set.writeRemoveScript() == nil)   // what launch does
        #expect(FileManager.default.isExecutableFile(atPath: script.path))
        #expect(throws: HookError.self) { try set.uninstall(previousCommand: { _ in nil }, previousRefresh: { _ in nil }) }
        #expect(FileManager.default.isExecutableFile(atPath: script.path))
        #expect(FileManager.default.fileExists(atPath: set.hooks[0].hookPath.path))
    }

    @Test func aLinkIntoAClosedFolderKeepsTheRemoveScriptAndNamesTheCause() throws {
        let d = try dirs()
        let set = HookSet(folders: [d.claude], dataDir: d.data, home: d.home)
        _ = try set.install()
        let script = try #require(set.removeScriptPath)
        let settings = d.claude.appendingPathComponent("settings.json")
        let closed = d.home.appendingPathComponent("closed", isDirectory: true)
        try FileManager.default.createDirectory(at: closed, withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: settings, to: closed.appendingPathComponent("settings.json"))
        try FileManager.default.createSymbolicLink(at: settings, withDestinationURL: closed.appendingPathComponent("settings.json"))
        chmod(closed.path, 0o600)
        defer { chmod(closed.path, 0o755) }
        set.writeRemoveScript()
        #expect(FileManager.default.isExecutableFile(atPath: script.path))
        do {
            try set.uninstall(previousCommand: { _ in nil }, previousRefresh: { _ in nil })
            Issue.record("Remove went on with a file it cannot reach")
        } catch {
            #expect("\(error)".contains("cannot be reached: Permission denied"))
            #expect(!"\(error)".contains("not a regular file"))
        }
        #expect(FileManager.default.isExecutableFile(atPath: script.path))
    }

    @Test func aFileThatCannotBeOpenedSaysSo() throws {
        let d = try dirs()
        let settings = d.claude.appendingPathComponent("settings.json")
        try Data("{}".utf8).write(to: settings)
        chmod(settings.path, 0o200)
        defer { chmod(settings.path, 0o600) }
        #expect(Hook.unreadable(settings).hasPrefix("settings.json cannot be read: Permission denied"))
    }

    @Test func brokenJSONWithNothingOfOursLeftWritesNoScript() throws {
        let d = try dirs()
        let set = HookSet(folders: [d.claude], dataDir: d.data, home: d.home)
        try Data("{\"statusLine\": {".utf8).write(to: d.claude.appendingPathComponent("settings.json"))
        set.writeRemoveScript()
        let script = try #require(set.removeScriptPath)
        #expect(!FileManager.default.fileExists(atPath: script.path))
    }

    /// Runs the written remove.sh as brew's zap does, with a TMPDIR of the test's own.
    func runZap(_ script: URL, tmp: URL) throws -> (status: Int32, out: String) {
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = [script.path]
        var env = ProcessInfo.processInfo.environment
        env["TMPDIR"] = tmp.path
        p.environment = env
        let pipe = Pipe()
        p.standardOutput = pipe; p.standardError = pipe
        try p.run()
        let out = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return (p.terminationStatus, String(decoding: out, as: UTF8.self))
    }

    /// Moves settings.json into a folder closed to search and leaves a link in its place; returns that folder.
    func closeBehindALink(_ claude: URL, home: URL) throws -> URL {
        let settings = claude.appendingPathComponent("settings.json")
        let closed = home.appendingPathComponent("closed-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: closed, withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: settings, to: closed.appendingPathComponent("settings.json"))
        try FileManager.default.createSymbolicLink(at: settings, withDestinationURL: closed.appendingPathComponent("settings.json"))
        chmod(closed.path, 0o600)
        return closed
    }

    @Test func theKeptScriptStopsTheZapForTheClosedFolderOnly() throws {
        let d = try dirs()
        let work = d.home.appendingPathComponent(".claude-work")
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        let set = HookSet(folders: [d.claude, work], dataDir: d.data, home: d.home)
        _ = try set.install()
        let closed = try closeBehindALink(d.claude, home: d.home)
        defer { chmod(closed.path, 0o755) }
        #expect(throws: HookError.self) { try set.uninstall(previousCommand: { _ in nil }, previousRefresh: { _ in nil }) }
        let script = try #require(set.removeScriptPath)
        let text = try String(contentsOf: script, encoding: .utf8)
        #expect(text.contains(d.claude.appendingPathComponent("settings.json").path))
        #expect(!text.contains(work.appendingPathComponent("settings.json").path))   // the open folder was removed
        let r = try runZap(script, tmp: d.home.appendingPathComponent("tmp"))
        #expect(r.status == 1)
        #expect(r.out.contains("could not read") && r.out.contains("may still be there"))
        #expect(FileManager.default.fileExists(atPath: set.hooks[0].hookPath.path))
    }

    @Test func aClosedFolderWithScriptAndSavedEntryGoneIsTheKnownLimit() throws {
        // F-102, accepted 02.12.2026: with hook.sh and the saved entry gone there is nothing a zap can lose
        let d = try dirs()
        let set = HookSet(folders: [d.claude], dataDir: d.data, home: d.home)
        _ = try set.install()
        try? FileManager.default.removeItem(at: set.hooks[0].hookPath)
        try? FileManager.default.removeItem(at: set.hooks[0].backupPath)
        let closed = try closeBehindALink(d.claude, home: d.home)
        defer { chmod(closed.path, 0o755) }
        set.writeRemoveScript()   // what launch does
        #expect(!FileManager.default.fileExists(atPath: try #require(set.removeScriptPath).path))
    }

    @Test func aFileClosedToReadingWithTheScriptThereStopsTheZap() throws {
        let d = try dirs()
        let set = HookSet(folders: [d.claude], dataDir: d.data, home: d.home)
        _ = try set.install()
        let settings = d.claude.appendingPathComponent("settings.json")
        chmod(settings.path, 0o200)
        defer { chmod(settings.path, 0o600) }
        set.writeRemoveScript()
        let script = try #require(set.removeScriptPath)
        #expect(FileManager.default.isExecutableFile(atPath: script.path))
        let r = try runZap(script, tmp: d.home.appendingPathComponent("tmp"))
        #expect(r.status == 1 && r.out.contains("may still be there"), "\(r.out)")
        do {
            try set.uninstall(previousCommand: { _ in nil }, previousRefresh: { _ in nil })
            Issue.record("Remove went on with a file it cannot open")
        } catch { #expect("\(error)".contains("cannot be read: Permission denied")) }
        #expect(FileManager.default.isExecutableFile(atPath: script.path))
        #expect(FileManager.default.fileExists(atPath: set.hooks[0].hookPath.path))
    }

    @Test func aLinkedExtraFolderClosedAboveItsTargetKeepsTheRemoveScript() throws {
        // fourth recheck: ~/.claude-work links to dot/work; closing dot changes the hash in the folder's file names
        let d = try dirs()
        let dot = d.home.appendingPathComponent("dot", isDirectory: true)
        let target = dot.appendingPathComponent("work", isDirectory: true)
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        let work = d.home.appendingPathComponent(".claude-work")
        try FileManager.default.createSymbolicLink(at: work, withDestinationURL: target)
        let set = HookSet(folders: [work], dataDir: d.data, home: d.home)
        _ = try set.install()
        chmod(dot.path, 0o600)
        defer { chmod(dot.path, 0o755) }
        let later = HookSet(folders: [work], dataDir: d.data, home: d.home)   // what the next launch builds
        later.writeRemoveScript()
        let script = try #require(later.removeScriptPath)
        #expect(FileManager.default.isExecutableFile(atPath: script.path))
        #expect(try runZap(script, tmp: d.home.appendingPathComponent("tmp")).status == 1)
        #expect(throws: HookError.self) { try later.uninstall(previousCommand: { _ in nil }, previousRefresh: { _ in nil }) }
        #expect(FileManager.default.isExecutableFile(atPath: script.path))
    }

    @Test func aLockedFolderNeverInstalledStopsNothing() throws {
        // third recheck: ~/.claude installed, a second folder never installed with a locked settings.json
        let d = try dirs()
        let other = d.home.appendingPathComponent(".claude-x")
        try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
        let set = HookSet(folders: [d.claude], dataDir: d.data, home: d.home)
        _ = try set.install()
        let otherSettings = other.appendingPathComponent("settings.json")
        try Data("{}".utf8).write(to: otherSettings)
        chmod(otherSettings.path, 0o000)
        defer { chmod(otherSettings.path, 0o600) }
        let both = HookSet(folders: [d.claude, other], dataDir: d.data, home: d.home)
        both.writeRemoveScript()
        let script = try #require(both.removeScriptPath)
        let text = try String(contentsOf: script, encoding: .utf8)
        #expect(!text.contains(otherSettings.path))
        try both.uninstall(previousCommand: { _ in nil }, previousRefresh: { _ in nil })
        #expect(!FileManager.default.fileExists(atPath: script.path))
        #expect(!both.hooks.contains { $0.status().installed })
    }
}
