// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Testing
import Foundation
@testable import Feed

/// Audit F-110: a settings.json that no longer holds tokenpanda's entry (broken, gone from it, another command) let the
/// zap finish and trash the status line saved at install with the data folder. remove.sh now keeps a copy beside
/// settings.json and says where. Each run is in a throwaway home under TestTemp.root, with its own TMPDIR.
struct RemoveScriptSavedTests {
    static let mine = #"{"statusLine":{"type":"command","command":"echo mine"}}"#

    /// A home with ~/.claude/settings.json holding the user's own status line, installed over.
    func installed(before: String = Self.mine) throws -> (home: URL, claude: URL, set: HookSet, script: URL) {
        let base = TestTemp.root.appendingPathComponent("saved-\(UUID().uuidString)", isDirectory: true)
        let home = base.appendingPathComponent("home"), data = base.appendingPathComponent("data")
        let claude = home.appendingPathComponent(".claude")
        try FileManager.default.createDirectory(at: claude, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)
        try Data(before.utf8).write(to: claude.appendingPathComponent("settings.json"))
        let set = HookSet(folders: [claude], dataDir: data, home: home)
        _ = try set.install()
        set.writeRemoveScript()
        return (home, claude, set, try #require(set.removeScriptPath))
    }

    func zap(_ h: (home: URL, claude: URL, set: HookSet, script: URL)) throws -> (status: Int32, out: String) {
        try RemoveScriptKeepTests().runZap(h.script, tmp: h.home.appendingPathComponent("tmp"))
    }

    func kept(_ claude: URL) -> URL { claude.appendingPathComponent("statusline-before-tokenpanda.json") }

    func mode(_ url: URL) -> Int { ((try? FileManager.default.attributesOfItem(atPath: url.path))?[.posixPermissions] as? Int) ?? -1 }

    @Test(arguments: [
        #"{"statusLine": {"#,                                                   // broken, the entry no longer in it
        #"{"theme":"dark"}"#,                                                   // readable, the entry taken out
        #"{"statusLine":{"type":"command","command":"echo other"}}"#,           // another command in its place
    ])
    func aFileWithoutTheEntryKeepsTheSavedStatusLineBesideIt(_ text: String) throws {
        let h = try installed()
        let backup = h.set.hooks[0].backupPath
        let saved = try Data(contentsOf: backup)
        #expect(String(decoding: saved, as: UTF8.self).contains("echo mine"))
        try Data(text.utf8).write(to: h.claude.appendingPathComponent("settings.json"))
        let r = try zap(h)
        #expect(r.status == 0, "\(r.out)")
        let copy = kept(h.claude)
        #expect(r.out.contains("the status line you had before Install is kept in \(copy.path)"), "\(r.out)")
        #expect(try Data(contentsOf: copy) == saved)
        #expect(mode(copy) == 0o600)
        // the settings file itself is left as it was
        #expect(try String(contentsOf: h.claude.appendingPathComponent("settings.json"), encoding: .utf8) == text)
        // a second zap finds the same copy and makes no other
        let again = try zap(h)
        #expect(again.status == 0 && again.out.contains("is kept in \(copy.path)"))
        let names = try FileManager.default.contentsOfDirectory(atPath: h.claude.path).filter { $0.hasPrefix("statusline-before") }
        #expect(names == ["statusline-before-tokenpanda.json"])
    }

    /// R9-1: a launch between the change to settings.json and the zap rewrites remove.sh; the folder stays in it while
    /// the saved status line is there, so the zap still keeps the copy instead of finding no script.
    @Test(arguments: [#"{"theme":"dark"}"#, #"{"statusLine":{"type":"command","command":"echo other"}}"#])
    func aLaunchAfterTheChangeKeepsTheFolderInTheScript(_ text: String) throws {
        let h = try installed()
        try Data(text.utf8).write(to: h.claude.appendingPathComponent("settings.json"))
        #expect(h.set.writeRemoveScript() == nil)
        #expect(FileManager.default.fileExists(atPath: h.script.path))
        let r = try zap(h)
        #expect(r.status == 0, "\(r.out)")
        #expect(r.out.contains("is kept in \(kept(h.claude).path)"), "\(r.out)")
        #expect(String(decoding: try Data(contentsOf: kept(h.claude)), as: UTF8.self).contains("echo mine"))
    }

    /// R9-1: the app's Remove and remove.sh count the same folders: one whose saved status line is left after the hook
    /// script went is cleared by Remove, and then drops out of remove.sh.
    @Test func removeAndTheScriptCountTheSameFolders() throws {
        let h = try installed()
        let hook = h.set.hooks[0]
        try Data(#"{"theme":"dark"}"#.utf8).write(to: h.claude.appendingPathComponent("settings.json"))
        try FileManager.default.removeItem(at: hook.hookPath)
        #expect(h.set.writeRemoveScript() == nil)
        #expect(FileManager.default.fileExists(atPath: h.script.path))
        try h.set.uninstall(previousCommand: { _ in nil }, previousRefresh: { _ in nil })
        #expect(!FileManager.default.fileExists(atPath: hook.backupPath.path))
        #expect(!FileManager.default.fileExists(atPath: h.script.path))
    }

    /// R9-3: settings.json gone since Install: the saved status line is kept beside where it was; with its folder gone
    /// too, the run says where it was saved and goes on.
    @Test func aSettingsFileGoneKeepsTheSavedStatusLineBesideIt() throws {
        let h = try installed()
        try FileManager.default.removeItem(at: h.claude.appendingPathComponent("settings.json"))
        let r = try zap(h)
        #expect(r.status == 0, "\(r.out)")
        #expect(r.out.contains("is kept in \(kept(h.claude).path)"), "\(r.out)")
        #expect(String(decoding: try Data(contentsOf: kept(h.claude)), as: UTF8.self).contains("echo mine"))

        let g = try installed()
        try FileManager.default.removeItem(at: g.claude)
        let s = try zap(g)
        #expect(s.status == 0, "\(s.out)")
        #expect(s.out.contains("\(g.claude.path) is gone"), "\(s.out)")
        #expect(s.out.contains("it was saved in \(g.set.hooks[0].backupPath.path)"), "\(s.out)")
        #expect(!FileManager.default.fileExists(atPath: g.claude.path))
    }

    /// R9b-3: a folder whose hook script is still there counts, also with the saved file gone and another command in
    /// settings.json: remove.sh keeps it, and Remove takes the script away and then drops it.
    @Test func aFolderWithItsHookScriptLeftCounts() throws {
        let h = try installed()
        let hook = h.set.hooks[0]
        try FileManager.default.removeItem(at: hook.backupPath)
        let other = #"{"statusLine":{"type":"command","command":"echo other"}}"#
        try Data(other.utf8).write(to: h.claude.appendingPathComponent("settings.json"))
        #expect(h.set.writeRemoveScript() == nil)
        #expect(FileManager.default.fileExists(atPath: h.script.path))
        try h.set.uninstall(previousCommand: { _ in nil }, previousRefresh: { _ in nil })
        #expect(!FileManager.default.fileExists(atPath: hook.hookPath.path))
        #expect(!FileManager.default.fileExists(atPath: h.script.path))
    }

    /// F-133: a settings folder whose name ends in a line break is that folder, not the one without it: the zap takes
    /// the entry out there, and keeps the saved status line there when the entry is gone or the file is gone. A folder
    /// of the shorter name is there too and must stay untouched.
    @Test(arguments: ["ours", "other", "gone"])
    func aFolderNameEndingInALineBreakIsThatFolder(_ state: String) throws {
        let base = TestTemp.root.appendingPathComponent("saved-nl-\(UUID().uuidString)", isDirectory: true)
        let home = base.appendingPathComponent("home"), data = base.appendingPathComponent("data")
        let folder = home.appendingPathComponent(".claude-work\n")
        let shorter = home.appendingPathComponent(".claude-work")
        for f in [folder, shorter, data] {
            try FileManager.default.createDirectory(at: f, withIntermediateDirectories: true)
        }
        let file = folder.appendingPathComponent("settings.json")
        try Data(Self.mine.utf8).write(to: file)
        let set = HookSet(folders: [folder], dataDir: data, home: home)
        _ = try set.install()
        #expect(set.writeRemoveScript() == nil)
        let script = try #require(set.removeScriptPath)
        if state == "other" { try Data(#"{"theme":"dark"}"#.utf8).write(to: file) }
        if state == "gone" { try FileManager.default.removeItem(at: file) }
        let r = try RemoveScriptKeepTests().runZap(script, tmp: home.appendingPathComponent("tmp"))
        #expect(r.status == 0, "\(r.out)")
        #expect(try FileManager.default.contentsOfDirectory(atPath: shorter.path).isEmpty)
        if state == "ours" {
            #expect(try String(contentsOf: file, encoding: .utf8).contains("echo mine"))
        } else {
            let copy = kept(folder)
            #expect(String(decoding: try Data(contentsOf: copy), as: UTF8.self).contains("echo mine"))
        }
    }

    @Test func aCopyAlreadyThereIsNeverWrittenOver() throws {
        let h = try installed()
        let other = Data("{\"statusLine\":{\"type\":\"command\",\"command\":\"echo older\"}}".utf8)
        try other.write(to: kept(h.claude))
        try Data(#"{"statusLine": {"#.utf8).write(to: h.claude.appendingPathComponent("settings.json"))
        let r = try zap(h)
        #expect(r.status == 0, "\(r.out)")
        #expect(try Data(contentsOf: kept(h.claude)) == other)
        let names = try FileManager.default.contentsOfDirectory(atPath: h.claude.path).filter { $0.hasPrefix("statusline-before-tokenpanda-") }
        #expect(names.count == 1)
        let second = h.claude.appendingPathComponent(try #require(names.first))
        #expect(r.out.contains("is kept in \(second.path)"))
        #expect(String(decoding: try Data(contentsOf: second), as: UTF8.self).contains("echo mine"))
        // R9-4: a rerun names the copy it made before and makes no other
        let again = try zap(h)
        #expect(again.status == 0 && again.out.contains("is kept in \(second.path)"), "\(again.out)")
        let after = try FileManager.default.contentsOfDirectory(atPath: h.claude.path)
            .filter { $0.hasPrefix("statusline-before-tokenpanda-") }
        #expect(after == names)
    }

    @Test func nothingIsKeptWhenThereWasNoStatusLineBefore() throws {
        let h = try installed(before: "{}")
        try Data(#"{"statusLine": {"#.utf8).write(to: h.claude.appendingPathComponent("settings.json"))
        let r = try zap(h)
        #expect(r.status == 0, "\(r.out)")
        #expect(!r.out.contains("kept in"))
        #expect(!FileManager.default.fileExists(atPath: kept(h.claude).path))
    }

    @Test func aFolderClosedToWritingStopsTheZapAndKeepsTheDataFolder() throws {
        let h = try installed()
        try Data(#"{"theme":"dark"}"#.utf8).write(to: h.claude.appendingPathComponent("settings.json"))
        chmod(h.claude.path, 0o500)
        defer { chmod(h.claude.path, 0o755) }
        let r = try zap(h)
        #expect(r.status == 1, "\(r.out)")
        #expect(r.out.contains("could not keep the status line you had before Install"), "\(r.out)")
        #expect(r.out.contains(h.set.hooks[0].backupPath.path))
        #expect(FileManager.default.fileExists(atPath: h.set.hooks[0].backupPath.path))
        #expect(!FileManager.default.fileExists(atPath: kept(h.claude).path))
    }

    @Test func theEntryPutBackKeepsNoCopy() throws {
        let h = try installed()
        let r = try zap(h)
        #expect(r.status == 0, "\(r.out)")
        #expect(r.out.contains("status line entry removed"))
        #expect(!FileManager.default.fileExists(atPath: kept(h.claude).path))
        #expect(try String(contentsOf: h.claude.appendingPathComponent("settings.json"), encoding: .utf8).contains("echo mine"))
    }
}
