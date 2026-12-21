// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Testing
import Foundation
@testable import Feed

/// Remove in Settings keeps the status line saved at install beside settings.json when the file no longer holds
/// tokenpanda's entry, by the zap's rules (spec 25.86): owner only, never over a file already there, an equal copy
/// named instead of a new one, nothing when the folder is gone. Throwaway homes under TestTemp.root, made as in
/// RemoveScriptSavedTests.
struct RemoveKeepsSavedTests {
    let saved = RemoveScriptSavedTests()
    typealias Home = (home: URL, claude: URL, set: HookSet, script: URL)

    func remove(_ h: Home) throws { try h.set.uninstall(previousCommand: { _ in nil }, previousRefresh: { _ in nil }) }
    func settings(_ h: Home) -> URL { h.claude.appendingPathComponent("settings.json") }
    func copies(_ h: Home) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: h.claude.path)
            .filter { $0.hasPrefix("statusline-before") }.sorted()
    }

    @Test(arguments: [#"{"theme":"dark"}"#, #"{"statusLine":{"type":"command","command":"echo other"}}"#, ""])
    func removeWithoutTheEntryKeepsTheSavedStatusLineBesideTheFile(_ text: String) throws {
        let h = try saved.installed()
        let backup = h.set.hooks[0].backupPath
        let bytes = try Data(contentsOf: backup)
        if text.isEmpty {
            try FileManager.default.removeItem(at: settings(h))
        } else {
            try Data(text.utf8).write(to: settings(h))
        }
        try remove(h)
        let copy = saved.kept(h.claude)
        #expect(try Data(contentsOf: copy) == bytes)
        #expect(saved.mode(copy) == 0o600)
        #expect(!FileManager.default.fileExists(atPath: backup.path))
        if text.isEmpty { #expect(!FileManager.default.fileExists(atPath: settings(h).path)) }
        else { #expect(try String(contentsOf: settings(h), encoding: .utf8) == text) }
    }

    @Test func aFileThereIsNeverWrittenOverAndAnEqualCopyIsNamed() throws {
        let h = try saved.installed()
        let bytes = try Data(contentsOf: h.set.hooks[0].backupPath)
        let other = Data(#"{"statusLine":{"type":"command","command":"echo older"}}"#.utf8)
        try other.write(to: saved.kept(h.claude))
        try bytes.write(to: h.claude.appendingPathComponent("statusline-before-tokenpanda-77.json"))
        try Data(#"{"theme":"dark"}"#.utf8).write(to: settings(h))
        try remove(h)
        #expect(try Data(contentsOf: saved.kept(h.claude)) == other)
        #expect(try copies(h) == ["statusline-before-tokenpanda-77.json", "statusline-before-tokenpanda.json"])
        // without the equal copy a new name is made, never the plain one
        let g = try saved.installed()
        try other.write(to: saved.kept(g.claude))
        try Data(#"{"theme":"dark"}"#.utf8).write(to: settings(g))
        try remove(g)
        #expect(try copies(g) == ["statusline-before-tokenpanda-\(getpid()).json", "statusline-before-tokenpanda.json"])
        #expect(try Data(contentsOf: saved.kept(g.claude)) == other)
    }

    @Test func nothingIsKeptWithoutAStatusLineBeforeOrWhenTheEntryIsPutBack() throws {
        let h = try saved.installed(before: "{}")
        try Data(#"{"theme":"dark"}"#.utf8).write(to: settings(h))
        try remove(h)
        #expect(try copies(h).isEmpty)
        let g = try saved.installed()
        try remove(g)
        #expect(try copies(g).isEmpty)
        #expect(try String(contentsOf: settings(g), encoding: .utf8).contains("echo mine"))
    }

    @Test func aFolderClosedToWritingStopsRemoveAndKeepsTheSavedFile() throws {
        let h = try saved.installed()
        try Data(#"{"theme":"dark"}"#.utf8).write(to: settings(h))
        chmod(h.claude.path, 0o500)
        defer { chmod(h.claude.path, 0o755) }
        #expect(throws: KeepSavedError.self) { try remove(h) }
        #expect(FileManager.default.fileExists(atPath: h.set.hooks[0].backupPath.path))
        #expect(FileManager.default.fileExists(atPath: h.set.hooks[0].hookPath.path))
        #expect(try copies(h).isEmpty)
        do { try remove(h) } catch {
            #expect("\(error)".contains("could not keep the status line you had before Install"))
        }
    }

    @Test func aFolderGoneKeepsNothingAndRemoveGoesOn() throws {
        let h = try saved.installed()
        try FileManager.default.removeItem(at: h.claude)
        try remove(h)
        #expect(!FileManager.default.fileExists(atPath: h.claude.path))
        #expect(!FileManager.default.fileExists(atPath: h.set.hooks[0].backupPath.path))
    }

    /// R9b-1: a second Remove in the same run, with its numbered name already taken by a different copy, takes the
    /// next free name instead of failing.
    @Test func aSecondRemoveInOneRunTakesTheNextFreeName() throws {
        let h = try saved.installed()
        let other = Data(#"{"statusLine":{"type":"command","command":"echo older"}}"#.utf8)
        try other.write(to: saved.kept(h.claude))
        try Data(#"{"statusLine":{"type":"command","command":"echo other"}}"#.utf8).write(to: settings(h))
        try remove(h)
        _ = try h.set.install()
        try Data(#"{"statusLine":{"type":"command","command":"echo third"}}"#.utf8).write(to: settings(h))
        try remove(h)
        let pid = getpid()
        let want = ["statusline-before-tokenpanda-\(pid)-2.json", "statusline-before-tokenpanda-\(pid).json",
                    "statusline-before-tokenpanda.json"]
        #expect(try copies(h) == want)
        let second = h.claude.appendingPathComponent("statusline-before-tokenpanda-\(pid)-2.json")
        #expect(String(decoding: try Data(contentsOf: second), as: UTF8.self).contains("echo other"))
        #expect(!FileManager.default.fileExists(atPath: h.set.hooks[0].backupPath.path))
    }

    /// R9b-2: Install over another command writes that command into the saved file; the status line saved by the
    /// first Install is kept beside settings.json first, never written over. The same command again keeps no copy.
    @Test func installOverAnotherCommandKeepsTheStatusLineSavedBefore() throws {
        let h = try saved.installed()
        try Data(#"{"statusLine":{"type":"command","command":"echo other"}}"#.utf8).write(to: settings(h))
        _ = try h.set.install()
        #expect(String(decoding: try Data(contentsOf: saved.kept(h.claude)), as: UTF8.self).contains("echo mine"))
        let backup = String(decoding: try Data(contentsOf: h.set.hooks[0].backupPath), as: UTF8.self)
        #expect(backup.contains("echo other"))
        let g = try saved.installed()
        try Data(RemoveScriptSavedTests.mine.utf8).write(to: settings(g))
        _ = try g.set.install()
        #expect(try copies(g).isEmpty)
    }

    /// R9b-5: a copy that fails after it was made is taken back, so no part of it is left.
    @Test func aCopyThatFailsAfterItWasMadeIsTakenBack() throws {
        let h = try saved.installed()
        let url = h.claude.appendingPathComponent("statusline-before-tokenpanda.json")
        struct Refused: Error {}
        #expect(throws: Refused.self) { try Hook.createNew(url, Data("{}".utf8), write: { _, _ in throw Refused() }) }
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }

    /// R9c-1: when the copy cannot be made, Install stops before it writes anything and names its own button.
    @Test func installStopsWhenTheCopyCannotBeMade() throws {
        let h = try saved.installed()
        let hook = h.set.hooks[0]
        try Data(#"{"statusLine":{"type":"command","command":"echo other"}}"#.utf8).write(to: settings(h))
        let before = try [hook.backupPath, hook.hookPath, settings(h)].map { try Data(contentsOf: $0) }
        chmod(h.claude.path, 0o500)
        defer { chmod(h.claude.path, 0o755) }
        do {
            _ = try h.set.install()
            Issue.record("Install went on")
        } catch {
            let e = try #require(error as? KeepSavedError, "\(error)")
            #expect(e.description.hasSuffix("make its folder writable and click Install again"), "\(e.description)")
        }
        #expect(try [hook.backupPath, hook.hookPath, settings(h)].map { try Data(contentsOf: $0) } == before)
        #expect(try copies(h).isEmpty)
    }

    /// R9c-2: a reinstall over tokenpanda's own entry (the hook script gone) keeps no copy: the saved file stays the
    /// status line from before the first Install, nothing is written over it.
    @Test func aReinstallOverTheOwnEntryKeepsNoCopy() throws {
        let h = try saved.installed()
        let hook = h.set.hooks[0]
        let bytes = try Data(contentsOf: hook.backupPath)
        try FileManager.default.removeItem(at: hook.hookPath)
        _ = try h.set.install()
        #expect(try copies(h).isEmpty)
        #expect(try Data(contentsOf: hook.backupPath) == bytes)
    }

    /// F-132: a saved status line that does not read (mode 000) stops Remove and stays, as remove.sh stops; one over
    /// the 1 MB cap of the app's JSON reads is still copied, byte for byte.
    @Test func aSavedFileThatDoesNotReadStopsRemoveAndABigOneIsCopied() throws {
        let h = try saved.installed()
        let hook = h.set.hooks[0]
        try Data(#"{"statusLine":{"type":"command","command":"echo other"}}"#.utf8).write(to: settings(h))
        chmod(hook.backupPath.path, 0o000)
        defer { chmod(hook.backupPath.path, 0o600) }
        #expect(throws: KeepSavedError.self) { try remove(h) }
        #expect(FileManager.default.fileExists(atPath: hook.backupPath.path))
        #expect(FileManager.default.fileExists(atPath: hook.hookPath.path))
        #expect(try copies(h).isEmpty)

        let g = try saved.installed()
        let pad = String(repeating: " ", count: 1_100_000)
        let big = Data(#"{"statusLine":{"type":"command","command":"echo mine"},"pad":"\#(pad)"}"#.utf8)
        try big.write(to: g.set.hooks[0].backupPath)
        try Data(#"{"theme":"dark"}"#.utf8).write(to: settings(g))
        try remove(g)
        #expect(try Data(contentsOf: saved.kept(g.claude)) == big)
    }
}
