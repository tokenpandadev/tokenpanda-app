// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Testing
import Foundation
import Text
@testable import Feed

/// 0.1.21, audit F-108 and F-109: a settings.json that may still hold the entry but cannot be read keeps Remove offered,
/// and the row says why before any click: the file's cause, or the folder tokenpanda cannot open. Files only under
/// TestTemp.root.
struct RemoveBlockedTests {
    func dirs() throws -> (home: URL, data: URL, claude: URL) {
        let base = TestTemp.root.appendingPathComponent("blocked-\(UUID().uuidString)", isDirectory: true)
        let home = base.appendingPathComponent("home"), data = base.appendingPathComponent("data")
        let claude = home.appendingPathComponent(".claude")
        try FileManager.default.createDirectory(at: claude, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)
        return (home, data, claude)
    }

    /// The settings tab's status line rows for a status, as the panel draws them.
    func rows(_ st: HookStatus) -> [String] {
        let line = st.blocked.map { Grammar.hookBlockedLine(target: $0.target, cause: $0.cause, closedFolder: $0.closedFolder) }
        let lines = Grammar.hookRow(installed: st.installed, someInstalled: st.anyInstalled && !st.installed, error: nil,
                                    targets: st.targets, blocked: line, installable: st.installable)
        return lines.map { $0.plain.trimmingCharacters(in: .whitespaces) }
    }

    /// settings.json with the entry still in it, cut short so it is no longer JSON.
    func breakKeepingTheEntry(_ set: HookSet, _ claude: URL, escapeSlashes: Bool = false) throws {
        let settings = claude.appendingPathComponent("settings.json")
        var text = try String(contentsOf: settings, encoding: .utf8)
        if escapeSlashes { text = text.replacingOccurrences(of: "/", with: "\\/") }
        #expect(text.contains(set.hooks[0].hookPath.path) || escapeSlashes)
        try Data(String(text.dropLast(3)).utf8).write(to: settings)
    }

    @Test func brokenJSONWithTheEntryOffersRemoveAndSaysWhyBeforeAClick() throws {
        let d = try dirs()
        let set = HookSet(folders: [d.claude], dataDir: d.data, home: d.home)
        _ = try set.install()
        try breakKeepingTheEntry(set, d.claude)
        let st = set.status()
        #expect(!st.installed)
        #expect(st.blocked == HookBlocked(cause: "settings.json is not valid JSON"))
        #expect(!st.installable)
        let r = rows(st)
        #expect(r.contains("Remove the status line entry"))
        #expect(!r.contains("Install the status line entry"))
        #expect(r.joined(separator: " ").contains("settings.json is not valid JSON; Remove works once tokenpanda can read it"))
    }

    @Test func brokenJSONWithEscapedSlashesCountsToo() throws {
        let d = try dirs()
        let set = HookSet(folders: [d.claude], dataDir: d.data, home: d.home)
        _ = try set.install()
        try breakKeepingTheEntry(set, d.claude, escapeSlashes: true)
        #expect(set.status().blocked?.cause == "settings.json is not valid JSON")
    }

    @Test func brokenJSONWithoutTheEntryStillOffersInstall() throws {
        let d = try dirs()
        let set = HookSet(folders: [d.claude], dataDir: d.data, home: d.home)
        _ = try set.install()
        try Data("{\"statusLine\": {".utf8).write(to: d.claude.appendingPathComponent("settings.json"))
        let st = set.status()
        #expect(st.blocked == nil)
        #expect(st.installable)
        #expect(rows(st).first == "Install the status line entry")
    }

    /// Moves settings.json into a folder closed to search and leaves a link in its place; returns that folder.
    func closeBehindALink(_ claude: URL, home: URL) throws -> URL {
        let settings = claude.appendingPathComponent("settings.json")
        let closed = home.appendingPathComponent("closed", isDirectory: true)
        try FileManager.default.createDirectory(at: closed, withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: settings, to: closed.appendingPathComponent("settings.json"))
        try FileManager.default.createSymbolicLink(at: settings, withDestinationURL: closed.appendingPathComponent("settings.json"))
        chmod(closed.path, 0o600)
        return closed
    }

    @Test func afterRemoveRefusesAClosedFolderRemoveStaysAndTheFolderIsNamed() throws {
        let d = try dirs()
        let set = HookSet(folders: [d.claude], dataDir: d.data, home: d.home)
        _ = try set.install()
        let closed = try closeBehindALink(d.claude, home: d.home)
        defer { chmod(closed.path, 0o755) }
        #expect(throws: HookError.self) { try set.uninstall(previousCommand: { _ in nil }, previousRefresh: { _ in nil }) }
        let st = set.status()
        #expect(st.blocked?.closedFolder == "~/closed")
        #expect(!st.installable)
        let r = rows(st)
        #expect(r.contains("Remove the status line entry"))
        #expect(!r.contains("Install the status line entry"))
        #expect(r.joined(separator: " ").contains("tokenpanda cannot open ~/closed, the folder settings.json is in"))
    }

    @Test func withSeveralFoldersTheBlockedOneIsNamedAndInstallStaysForTheOther() throws {
        let d = try dirs()
        let work = d.home.appendingPathComponent(".claude-work")
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        let set = HookSet(folders: [d.claude, work], dataDir: d.data, home: d.home)
        _ = try set.install()
        let closed = try closeBehindALink(d.claude, home: d.home)
        defer { chmod(closed.path, 0o755) }
        #expect(throws: HookError.self) { try set.uninstall(previousCommand: { _ in nil }, previousRefresh: { _ in nil }) }
        let st = set.status()
        #expect(st.blocked?.target == "~/.claude")
        #expect(st.installable)   // ~/.claude-work was removed and can take the entry again
        let r = rows(st)
        #expect(r.contains("Install the status line entry") && r.contains("Remove the status line entry"))
        #expect(r.joined(separator: " ").contains("~/.claude: tokenpanda cannot open ~/closed"))
    }

    @Test func everyFolderOpensSoNoneIsClosed() throws {
        let d = try dirs()
        #expect(Hook.closedFolder(d.claude.appendingPathComponent("settings.json")) == nil)
    }
}
