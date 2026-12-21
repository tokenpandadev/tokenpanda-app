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
