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
}
