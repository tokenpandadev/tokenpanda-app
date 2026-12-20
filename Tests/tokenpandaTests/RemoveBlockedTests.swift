// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Testing
import Foundation
import Text
import UI
@testable import Feed

/// 0.1.21, audit F-108 and F-109: a settings.json that may still hold the entry but cannot be read keeps Remove
/// offered, and the row says why before any click: the file's cause, or the folder tokenpanda cannot open. Files only
/// under TestTemp.root.
struct RemoveBlockedTests {
    struct Dirs {
        let home: URL, data: URL, claude: URL
        var settings: URL { claude.appendingPathComponent("settings.json") }
    }

    func dirs() throws -> Dirs {
        let base = TestTemp.root.appendingPathComponent("blocked-\(UUID().uuidString)", isDirectory: true)
        let d = Dirs(home: base.appendingPathComponent("home"), data: base.appendingPathComponent("data"),
                     claude: base.appendingPathComponent("home/.claude"))
        try FileManager.default.createDirectory(at: d.claude, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: d.data, withIntermediateDirectories: true)
        return d
    }

    /// The settings tab's status line rows for a status, as the panel draws them, trimmed.
    func rows(_ st: HookStatus, error: String? = nil) -> [String] {
        let line = st.blocked.map {
            Grammar.hookBlockedLine(target: $0.target, cause: $0.cause, closedFolder: $0.closedFolder)
        }
        let lines = Grammar.hookRow(installed: st.installed, someInstalled: st.anyInstalled && !st.installed,
                                    error: error, targets: st.targets, blocked: line, installable: st.installable)
        return lines.map { $0.plain.trimmingCharacters(in: .whitespaces) }
    }

    /// settings.json with the entry still in it, cut short so it is no longer JSON.
    func breakKeepingTheEntry(_ d: Dirs, escapeSlashes: Bool = false) throws {
        var text = try String(contentsOf: d.settings, encoding: .utf8)
        if escapeSlashes { text = text.replacingOccurrences(of: "/", with: "\\/") }
        try Data(String(text.dropLast(3)).utf8).write(to: d.settings)
    }

    func removeAll(_ set: HookSet) throws {
        try set.uninstall(previousCommand: { _ in nil }, previousRefresh: { _ in nil })
    }

    @Test func brokenJSONWithTheEntryOffersRemoveAndSaysWhyBeforeAClick() throws {
        let d = try dirs()
        let set = HookSet(folders: [d.claude], dataDir: d.data, home: d.home)
        _ = try set.install()
        try breakKeepingTheEntry(d)
        let st = set.status()
        #expect(!st.installed)
        #expect(st.blocked == HookBlocked(cause: "settings.json is not valid JSON", entrySeen: true))
        #expect(!st.installable)
        let r = rows(st)
        #expect(r.contains("Remove the status line entry"))
        #expect(!r.contains("Install the status line entry"))
        #expect(r.joined(separator: " ").contains("settings.json is not valid JSON; fix the file, then click Remove"))
    }

    @Test func afterARefusedRemoveTheCauseIsSaidOnce() throws {
        let d = try dirs()
        let set = HookSet(folders: [d.claude], dataDir: d.data, home: d.home)
        _ = try set.install()
        try breakKeepingTheEntry(d)
        var said = ""
        do { try removeAll(set) } catch { said = "Could not remove the entry: \(error)" }
        #expect(said.contains("not valid JSON"))
        let text = rows(set.status(), error: said).joined(separator: " ")
        #expect(text.components(separatedBy: "not valid JSON").count == 2)   // once
    }

    @Test func brokenJSONWithEscapedSlashesCountsToo() throws {
        let d = try dirs()
        let set = HookSet(folders: [d.claude], dataDir: d.data, home: d.home)
        _ = try set.install()
        try breakKeepingTheEntry(d, escapeSlashes: true)
        #expect(set.status().blocked?.cause == "settings.json is not valid JSON")
    }

    @Test func brokenJSONWithoutTheEntryStillOffersInstall() throws {
        let d = try dirs()
        let set = HookSet(folders: [d.claude], dataDir: d.data, home: d.home)
        _ = try set.install()
        try Data("{\"statusLine\": {".utf8).write(to: d.settings)
        let st = set.status()
        #expect(st.blocked == nil)
        #expect(st.installable)
        #expect(rows(st).first == "Install the status line entry")
    }

    @Test func aFileThatCannotBeOpenedKeepsRemoveAndSaysSo() throws {
        let d = try dirs()
        let set = HookSet(folders: [d.claude], dataDir: d.data, home: d.home)
        _ = try set.install()
        chmod(d.settings.path, 0o200)
        defer { chmod(d.settings.path, 0o600) }
        let st = set.status()
        #expect(st.blocked?.cause.hasPrefix("settings.json cannot be read: Permission denied") == true)
        #expect(st.blocked?.closedFolder == nil)
        #expect(rows(st).contains("Remove the status line entry"))
    }

    @Test func withTheScriptAndTheSavedEntryGoneNothingIsBlocked() throws {
        let d = try dirs()
        let set = HookSet(folders: [d.claude], dataDir: d.data, home: d.home)
        _ = try set.install()
        try breakKeepingTheEntry(d)
        try FileManager.default.removeItem(at: set.hooks[0].hookPath)
        try FileManager.default.removeItem(at: set.hooks[0].backupPath)
        let st = set.status()
        #expect(st.blocked == nil)   // the known limit F-102: nothing of ours left to lose
        #expect(st.installable)
    }

    @Test func nothingIsBlockedAfterInstallOrAfterRemove() throws {
        let d = try dirs()
        let set = HookSet(folders: [d.claude], dataDir: d.data, home: d.home)
        _ = try set.install()
        #expect(set.status().blocked == nil)
        try removeAll(set)
        let st = set.status()
        #expect(st.blocked == nil)
        #expect(st.installable)
    }

    /// Moves settings.json into a folder closed to search and leaves a link in its place; returns that folder.
    func closeBehindALink(_ d: Dirs) throws -> URL {
        let closed = d.home.appendingPathComponent("closed", isDirectory: true)
        let target = closed.appendingPathComponent("settings.json")
        try FileManager.default.createDirectory(at: closed, withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: d.settings, to: target)
        try FileManager.default.createSymbolicLink(at: d.settings, withDestinationURL: target)
        chmod(closed.path, 0o600)
        return closed
    }

    @Test func afterRemoveRefusesAClosedFolderRemoveStaysAndTheFolderIsNamed() throws {
        let d = try dirs()
        let set = HookSet(folders: [d.claude], dataDir: d.data, home: d.home)
        _ = try set.install()
        let closed = try closeBehindALink(d)
        defer { chmod(closed.path, 0o755) }
        #expect(throws: HookError.self) { try removeAll(set) }
        let st = set.status()
        #expect(st.blocked?.closedFolder == "~/closed")
        #expect(!st.installable)
        let r = rows(st)
        #expect(r.contains("Remove the status line entry"))
        #expect(!r.contains("Install the status line entry"))
        #expect(r.joined(separator: " ").contains("cannot open ~/closed, on the way to settings.json"))
    }

    @Test func withSeveralFoldersTheBlockedOneIsNamedAndInstallStaysForTheOther() throws {
        let d = try dirs()
        let work = d.home.appendingPathComponent(".claude-work")
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        let set = HookSet(folders: [d.claude, work], dataDir: d.data, home: d.home)
        _ = try set.install()
        let closed = try closeBehindALink(d)
        defer { chmod(closed.path, 0o755) }
        #expect(throws: HookError.self) { try removeAll(set) }
        let st = set.status()
        #expect(st.blocked?.target == "~/.claude")
        #expect(st.installable)   // ~/.claude-work was removed and can take the entry again
        let r = rows(st)
        #expect(r.contains("Install the status line entry") && r.contains("Remove the status line entry"))
        #expect(r.joined(separator: " ").contains("~/.claude: cannot open ~/closed"))
    }

    @Test func theSettingsTabGetsTheBlockedLineThroughTheScreen() throws {
        var st = HookStatus(installed: false, previousCommand: nil)
        st.blocked = HookBlocked(cause: "settings.json is not valid JSON")
        st.installable = false
        let screen = ScreenBuilder.screen(Fixtures.input(hook: st))
        #expect(screen.settings.hookBlocked == "settings.json is not valid JSON; fix the file, then click Remove")
        #expect(!screen.settings.hookInstallable)
        let text = Grammar.settingsTab(screen.settings).map(\.plain)
        #expect(text.contains { $0.contains("Remove the status line entry") })
        #expect(!text.contains { $0.contains("Install the status line entry") })
    }

    /// ~/.claude is itself a link into ~/vault/claude and ~/vault is closed: the line names ~/vault, the folder to
    /// open, not ~/.claude, which opens (code review of 0.1.21, finding 3).
    @Test func aSettingsFolderThatLinksIntoAClosedFolderNamesThatFolder() throws {
        let d = try dirs()
        let fm = FileManager.default
        let vault = d.home.appendingPathComponent("vault"), real = vault.appendingPathComponent("claude")
        try fm.createDirectory(at: real, withIntermediateDirectories: true)
        try fm.removeItem(at: d.claude)
        try fm.createSymbolicLink(at: d.claude, withDestinationURL: real)
        let set = HookSet(folders: [d.claude], dataDir: d.data, home: d.home)
        _ = try set.install()
        chmod(vault.path, 0o600)
        defer { chmod(vault.path, 0o755) }
        #expect(Hook.closedFolder(d.settings).map { ConfigFolders.display($0, home: d.home) } == "~/vault")
        let st = set.status()
        #expect(st.blocked?.closedFolder == "~/vault")
        #expect(rows(st).joined(separator: " ").contains("cannot open ~/vault, on the way to settings.json"))
    }

    @Test func everyFolderOpensSoNoneIsClosed() throws {
        let d = try dirs()
        #expect(Hook.closedFolder(d.settings) == nil)
    }
}
