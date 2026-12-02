// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Testing
import Foundation
@testable import Feed

/// Audit F-95 (0.1.20), the uninstall script: remove.sh, which brew's zap runs, writes settings.json only while the file
/// still holds the bytes it read. The tests run a copy of the script with another writer's file copied in at one of its
/// two marker lines, "# after-read" or "# before-delete"; the shipped script has only the comments.
/// Every file is made under TestTemp.root.
struct RemoveScriptRaceTests {
    struct Setup { let file: URL; let set: HookSet; let root: URL }

    func installed(_ text: String) throws -> Setup {
        let root = TestTemp.root.appendingPathComponent("removerace-\(UUID().uuidString)", isDirectory: true)
        let home = root.appendingPathComponent("home"), data = root.appendingPathComponent("data")
        let claude = home.appendingPathComponent(".claude")
        try FileManager.default.createDirectory(at: claude, withIntermediateDirectories: true)
        let file = claude.appendingPathComponent("settings.json")
        try Data(text.utf8).write(to: file)
        let set = HookSet(folders: [claude], dataDir: data, home: home)
        _ = try set.install()
        return Setup(file: file, set: set, root: root)
    }

    func zap(_ s: Setup, otherWriter: URL?, at marker: String = "# after-read", run: String? = nil, tmpdir: String? = nil) throws -> (status: Int32, out: String) {
        var script = try String(contentsOf: try #require(s.set.removeScriptPath), encoding: .utf8)
        if let other = otherWriter {
            #expect(script.contains(marker))
            script = script.replacingOccurrences(of: marker, with: "/bin/cp '" + other.path + "' \"$T\"")
        } else if let line = run {
            #expect(script.contains(marker))
            script = script.replacingOccurrences(of: marker, with: line)
        }
        let copy = s.root.appendingPathComponent("remove-test.sh")
        try script.write(to: copy, atomically: true, encoding: .utf8)
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = [copy.path]
        // the check copy goes to TMPDIR: a folder of this test's own, so the tests can see it is gone afterwards
        let tmp = s.root.appendingPathComponent("tmp", isDirectory: true)
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        var env = ProcessInfo.processInfo.environment
        env["TMPDIR"] = tmpdir ?? tmp.path
        p.environment = env
        let pipe = Pipe()
        p.standardOutput = pipe; p.standardError = pipe
        try p.run()
        let out = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return (p.terminationStatus, String(decoding: out, as: UTF8.self))
    }

    @Test func aChangeAfterTheReadIsLeftAsItIs() throws {
        let s = try installed("{\"model\": \"a\"}\n")
        let entry = try String(contentsOf: s.file, encoding: .utf8)
        let theirs = entry.replacingOccurrences(of: "\"model\": \"a\"", with: "\"model\": \"b\"")
        #expect(theirs != entry)
        let other = s.root.appendingPathComponent("theirs.json")
        try Data(theirs.utf8).write(to: other)
        let r = try zap(s, otherWriter: other)
        #expect(r.status == 1)
        #expect(r.out.contains("its status line entry is still there"))
        // the file was writable all along: the message says to run the zap again, not to make a folder writable (CR-2)
        #expect(r.out.contains("changed while the zap was editing it"))
        #expect(!r.out.contains("could not"))
        #expect(try String(contentsOf: s.file, encoding: .utf8) == theirs)
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: s.file.deletingLastPathComponent().path)
        #expect(leftovers == ["settings.json"])
    }

    @Test func withoutAChangeTheEntryIsRemoved() throws {
        let s = try installed("{\"model\": \"a\"}\n")
        let r = try zap(s, otherWriter: nil)   // the shipped script as it is
        #expect(r.status == 0, "\(r.out)")
        let back = try #require((try JSONSerialization.jsonObject(with: Data(contentsOf: s.file))) as? [String: Any])
        #expect(back["statusLine"] == nil)
        #expect(back["model"] as? String == "a")
    }

    @Test func aFileInstallCreatedIsKeptWhenAnotherWriterFilledIt() throws {
        let root = TestTemp.root.appendingPathComponent("removerace-\(UUID().uuidString)", isDirectory: true)
        let home = root.appendingPathComponent("home"), data = root.appendingPathComponent("data")
        let claude = home.appendingPathComponent(".claude")
        try FileManager.default.createDirectory(at: claude, withIntermediateDirectories: true)
        let set = HookSet(folders: [claude], dataDir: data, home: home)
        _ = try set.install()   // no settings.json before: Install creates it
        let file = claude.appendingPathComponent("settings.json")
        let s = Setup(file: file, set: set, root: root)
        let theirs = "{\"model\": \"b\"}\n"
        let other = root.appendingPathComponent("theirs.json")
        try Data(theirs.utf8).write(to: other)
        _ = try zap(s, otherWriter: other, at: "# before-delete")
        #expect(try String(contentsOf: file, encoding: .utf8) == theirs)
    }

    /// Code review CR-1 (26.11.2026): a zap stopped after the read leaves no copy of settings.json beside it.
    @Test func aStoppedZapLeavesNoCopyBehind() throws {
        let s = try installed("{\"model\": \"a\", \"env\": {\"K\": \"v\"}}\n")
        let before = try String(contentsOf: s.file, encoding: .utf8)
        let r = try zap(s, otherWriter: nil, run: "kill -INT $$")
        #expect(r.status != 0)
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: s.file.deletingLastPathComponent().path)
        #expect(leftovers == ["settings.json"])
        #expect(try String(contentsOf: s.file, encoding: .utf8) == before)
        #expect(try FileManager.default.contentsOfDirectory(atPath: s.root.appendingPathComponent("tmp").path).isEmpty)
    }

    /// Recheck 30.11.2026: the file is never written over in place, so a settings folder closed to writing stops the zap
    /// with a message that says how to go on, and settings.json stays as it was (0.1.19 wrote over it in place).
    @Test func aFolderClosedToWritingStopsTheZapAndKeepsTheFile() throws {
        let s = try installed("{\"model\": \"a\"}\n")
        let before = try String(contentsOf: s.file, encoding: .utf8)
        let folder = s.file.deletingLastPathComponent()
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.path) }
        let r = try zap(s, otherWriter: nil)
        #expect(r.status == 1)
        #expect(r.out.contains("closed to writing") && r.out.contains("writable and run the zap again"), "\(r.out)")
        #expect(try String(contentsOf: s.file, encoding: .utf8) == before)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == ["settings.json"])
        #expect(try FileManager.default.contentsOfDirectory(atPath: s.root.appendingPathComponent("tmp").path).isEmpty)
    }

    /// Recheck N1: another writer that takes the entry out itself after the read does not stop the zap.
    @Test func anotherWriterThatTookTheEntryOutDoesNotStopTheZap() throws {
        let s = try installed("{\"model\": \"a\"}\n")
        let theirs = "{\"model\": \"b\"}\n"
        let other = s.root.appendingPathComponent("theirs.json")
        try Data(theirs.utf8).write(to: other)
        let r = try zap(s, otherWriter: other)
        #expect(r.status == 0, "\(r.out)")
        #expect(r.out.contains("no longer in"))
        #expect(try String(contentsOf: s.file, encoding: .utf8) == theirs)
    }

    /// Recheck F1 (26.11.2026): a settings.json that cannot be read may hold the entry, so the zap stops instead of trashing.
    @Test func anUnreadableFileStopsTheZap() throws {
        let s = try installed("{\"model\": \"a\"}\n")
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: s.file.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: s.file.path) }
        let r = try zap(s, otherWriter: nil)
        #expect(r.status == 1)
        #expect(r.out.contains("could not read"))
    }

    /// Recheck F2: a TMPDIR that does not exist falls back to /tmp, so a readable file still loses the entry.
    @Test func aMissingTempFolderFallsBackToTmp() throws {
        let s = try installed("{\"model\": \"a\"}\n")
        let r = try zap(s, otherWriter: nil, tmpdir: s.root.appendingPathComponent("gone").path)
        #expect(r.status == 0, "\(r.out)")
        let back = try #require((try JSONSerialization.jsonObject(with: Data(contentsOf: s.file))) as? [String: Any])
        #expect(back["statusLine"] == nil)
    }

    /// Recheck F3: a stop after the edited copy was written and before it replaces the file leaves no copy behind.
    @Test func aStopBeforeTheMoveLeavesNoCopyBehind() throws {
        let s = try installed("{\"model\": \"a\", \"env\": {\"K\": \"v\"}}\n")
        let before = try String(contentsOf: s.file, encoding: .utf8)
        let r = try zap(s, otherWriter: nil, at: "# before-move", run: "kill -INT $$")
        #expect(r.status != 0)
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: s.file.deletingLastPathComponent().path)
        #expect(leftovers == ["settings.json"])
        #expect(try String(contentsOf: s.file, encoding: .utf8) == before)
        #expect(try FileManager.default.contentsOfDirectory(atPath: s.root.appendingPathComponent("tmp").path).isEmpty)
    }

    /// Recheck N2: a file with the script's temp name that this run did not make is never deleted. The run then has no
    /// file of its own to write and stops with settings.json as it was; the next run has another pid, so another name.
    @Test func aForeignTempNamedFileSurvives() throws {
        let s = try installed("{\"model\": \"a\"}\n")
        let before = try String(contentsOf: s.file, encoding: .utf8)
        let line = "/bin/cp \"$T\" \"$N.keep\"; printf foreign > \"$N\""
        let r = try zap(s, otherWriter: nil, run: line)
        #expect(r.status == 1 && r.out.contains("could not write"), "\(r.out)")
        #expect(try String(contentsOf: s.file, encoding: .utf8) == before)
        let folder = s.file.deletingLastPathComponent()
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        let foreign = try #require(names.first { $0.hasPrefix(".tokenpanda-zap-") && !$0.hasSuffix(".keep") })
        #expect(try String(contentsOf: folder.appendingPathComponent(foreign), encoding: .utf8) == "foreign")
    }

    /// Recheck F4: another writer that leaves broken JSON after the read does not count as having taken the entry out.
    @Test func brokenJSONFromAnotherWriterStopsTheZap() throws {
        let s = try installed("{\"model\": \"a\"}\n")
        let other = s.root.appendingPathComponent("theirs.json")
        try Data("{\"model\": ".utf8).write(to: other)
        let r = try zap(s, otherWriter: other)
        #expect(r.status == 1)
        #expect(r.out.contains("run the zap again"))
    }

    /// Recheck 28.11 F1: a write that fails next to the file (a full disk, stood in for by a file size limit of 0) keeps
    /// settings.json whole, leaves no temp file and says it could not write; the in-place edit is not tried after it.
    @Test func aFailedWriteKeepsTheFileWhole() throws {
        let s = try installed("{\"model\": \"a\", \"env\": {\"K\": \"v\"}}\n")
        let before = try String(contentsOf: s.file, encoding: .utf8)
        let r = try zap(s, otherWriter: nil, run: "trap '' XFSZ; ulimit -f 0")
        #expect(r.status == 1)
        #expect(r.out.contains("could not write"))
        #expect(!r.out.contains("changed while"))
        #expect(try String(contentsOf: s.file, encoding: .utf8) == before)
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: s.file.deletingLastPathComponent().path)
        #expect(leftovers == ["settings.json"])
        // bash prints what an append could not write unless its output goes nowhere (recheck 30.11.2026)
        #expect(!r.out.contains("\"model\""))
    }

    /// Recheck 30.11.2026: on a full disk the empty temp file cannot be made either; nothing is written over the file in
    /// place, so settings.json stays whole.
    @Test func aTempFileThatCannotBeMadeKeepsTheFileWhole() throws {
        let s = try installed("{\"model\": \"a\", \"env\": {\"K\": \"v\"}}\n")
        let before = try String(contentsOf: s.file, encoding: .utf8)
        let r = try zap(s, otherWriter: nil, at: "(trap '' INT TERM HUP; set -C; umask 077; : > \"$N\")", run: "{ trap '' XFSZ; ulimit -f 0; false; }")
        #expect(r.status == 1)
        #expect(r.out.contains("could not write"))
        #expect(try String(contentsOf: s.file, encoding: .utf8) == before)
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: s.file.deletingLastPathComponent().path)
        #expect(leftovers == ["settings.json"])
    }

    /// Recheck 30.11.2026: when the JavaScript edit fails, plutil makes the edit, to a string, and it goes through the
    /// same new file renamed over the old one; nothing is written over the file in place.
    let javaScript = "/usr/bin/osascript -l JavaScript -e \"$EDIT\" \"$T\" \"$J\""

    @Test func whenTheJavaScriptEditFailsPlutilRemovesTheEntry() throws {
        let s = try installed("{\"model\": \"a\", \"env\": {\"K\": \"v\"}}\n")
        let r = try zap(s, otherWriter: nil, at: javaScript, run: "/usr/bin/false")
        #expect(r.status == 0, "\(r.out)")
        let back = try #require((try JSONSerialization.jsonObject(with: Data(contentsOf: s.file))) as? [String: Any])
        #expect(back["statusLine"] == nil && back["model"] as? String == "a")
        #expect((back["env"] as? [String: String]) == ["K": "v"])
        #expect(try FileManager.default.contentsOfDirectory(atPath: s.file.deletingLastPathComponent().path) == ["settings.json"])
        #expect(try FileManager.default.contentsOfDirectory(atPath: s.root.appendingPathComponent("tmp").path).isEmpty)
    }

    @Test func whenTheJavaScriptEditFailsPlutilPutsTheSavedEntryBack() throws {
        let s = try installed("{\"model\": \"a\", \"statusLine\": {\"type\": \"command\", \"command\": \"mine\"}}\n")
        let r = try zap(s, otherWriter: nil, at: javaScript, run: "/usr/bin/false")
        #expect(r.status == 0, "\(r.out)")
        let back = try #require((try JSONSerialization.jsonObject(with: Data(contentsOf: s.file))) as? [String: Any])
        #expect((back["statusLine"] as? [String: Any])?["command"] as? String == "mine")
        #expect(back["model"] as? String == "a")
    }

    @Test func plutilsEditKeepsTheLastLineBreakAndTheByteOrderMark() throws {
        let s = try installed("\u{FEFF}{\"model\": \"a\"}\n")
        let r = try zap(s, otherWriter: nil, at: javaScript, run: "/usr/bin/false")
        #expect(r.status == 0, "\(r.out)")
        let bytes = try Data(contentsOf: s.file)
        #expect(bytes.starts(with: [0xEF, 0xBB, 0xBF]) && bytes.last == 0x0A)
        let back = try #require((try JSONSerialization.jsonObject(with: bytes.dropFirst(3))) as? [String: Any])
        #expect(back["statusLine"] == nil && back["model"] as? String == "a")
    }

    @Test func aFileWithoutALastLineBreakGetsNoneFromPlutil() throws {
        let s = try installed("{\"model\": \"a\"}")
        let r = try zap(s, otherWriter: nil, at: javaScript, run: "/usr/bin/false")
        #expect(r.status == 0, "\(r.out)")
        let bytes = try Data(contentsOf: s.file)
        #expect(bytes.last == UInt8(ascii: "}"))
    }

    @Test func aStopByTermOrHupBeforeTheMoveLeavesTheFileAndNothingBeside() throws {
        for signal in ["TERM", "HUP"] {
            let s = try installed("{\"model\": \"a\", \"env\": {\"K\": \"v\"}}\n")
            let before = try String(contentsOf: s.file, encoding: .utf8)
            let r = try zap(s, otherWriter: nil, at: "# before-move", run: "kill -\(signal) $$")
            #expect(r.status != 0)
            #expect(try String(contentsOf: s.file, encoding: .utf8) == before)
            #expect(try FileManager.default.contentsOfDirectory(atPath: s.file.deletingLastPathComponent().path) == ["settings.json"])
            #expect(try FileManager.default.contentsOfDirectory(atPath: s.root.appendingPathComponent("tmp").path).isEmpty)
        }
    }

    @Test func aLinkIntoAFolderClosedToWritingNamesThatFolder() throws {
        let s = try installed("{\"model\": \"a\"}\n")
        let target = s.root.appendingPathComponent("closed", isDirectory: true)
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        let real = target.appendingPathComponent("settings.json")
        try FileManager.default.moveItem(at: s.file, to: real)
        try FileManager.default.createSymbolicLink(at: s.file, withDestinationURL: real)
        let before = try String(contentsOf: real, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: target.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: target.path) }
        let r = try zap(s, otherWriter: nil)
        #expect(r.status == 1 && r.out.contains("closed to writing"), "\(r.out)")
        // the folder the link points into, not the link's own (/tmp reads as /private/tmp there)
        #expect(r.out.contains(target.path.replacingOccurrences(of: "/private/", with: "/") + " writable"), "\(r.out)")
        #expect(try String(contentsOf: real, encoding: .utf8) == before)
    }

    @Test func plutilsEditInAFolderClosedToWritingKeepsTheFile() throws {
        let s = try installed("{\"model\": \"a\"}\n")
        let before = try String(contentsOf: s.file, encoding: .utf8)
        let folder = s.file.deletingLastPathComponent().path
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: folder)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder) }
        let r = try zap(s, otherWriter: nil, at: javaScript, run: "/usr/bin/false")
        #expect(r.status == 1)
        #expect(r.out.contains("closed to writing"))
        #expect(try String(contentsOf: s.file, encoding: .utf8) == before)
    }

    /// Recheck 30.11.2026: a stop right after the temp file is made, before it is named for the clean up, leaves nothing.
    @Test func aStopRightAfterTheTempFileIsMadeLeavesNothing() throws {
        let s = try installed("{\"model\": \"a\"}\n")
        let r = try zap(s, otherWriter: nil, at: "(trap '' INT TERM HUP; set -C; umask 077; : > \"$N\")",
                        run: "(trap '' INT TERM HUP; set -C; umask 077; : > \"$N\"; kill -INT $$)")
        #expect(r.status != 0)
        let names = try FileManager.default.contentsOfDirectory(atPath: s.file.deletingLastPathComponent().path)
        #expect(names == ["settings.json"])
    }

    /// Recheck 30.11.2026: no room for the check copy in the temp folder says so, not that the file cannot be read.
    @Test func noRoomForTheCheckCopySaysSo() throws {
        let s = try installed("{\"model\": \"a\"}\n")
        let before = try String(contentsOf: s.file, encoding: .utf8)
        let r = try zap(s, otherWriter: nil, at: "if ! /bin/cat \"$T\" > \"$RD\"",
                        run: "trap '' XFSZ; ulimit -f 0; if ! /bin/cat \"$T\" > \"$RD\"")
        #expect(r.status == 1)
        #expect(r.out.contains("could not copy"))
        #expect(!r.out.contains("could not read"))
        #expect(try String(contentsOf: s.file, encoding: .utf8) == before)
    }

    /// Recheck 30.11.2026: a settings.json that links to a file with a long name still loses the entry; the temp file has
    /// a short name of its own (the long name plus a suffix went over 255 bytes).
    @Test func aLongFileNameStillLosesTheEntry() throws {
        let s = try installed("{\"model\": \"a\"}\n")
        let folder = s.file.deletingLastPathComponent()
        let long = folder.appendingPathComponent(String(repeating: "s", count: 240) + ".json")
        try FileManager.default.moveItem(at: s.file, to: long)
        try FileManager.default.createSymbolicLink(at: s.file, withDestinationURL: long)
        let r = try zap(s, otherWriter: nil)
        #expect(r.status == 0, "\(r.out)")
        let back = try #require((try JSONSerialization.jsonObject(with: Data(contentsOf: long))) as? [String: Any])
        #expect(back["statusLine"] == nil && back["model"] as? String == "a")
    }

    /// The same for the app's own Install: its temp file has a short name too.
    @Test func installThroughALinkToALongNameWorks() throws {
        let root = TestTemp.root.appendingPathComponent("removerace-\(UUID().uuidString)", isDirectory: true)
        let claude = root.appendingPathComponent("home/.claude")
        try FileManager.default.createDirectory(at: claude, withIntermediateDirectories: true)
        let long = claude.appendingPathComponent(String(repeating: "s", count: 240) + ".json")
        try Data("{\"model\": \"a\"}\n".utf8).write(to: long)
        try FileManager.default.createSymbolicLink(at: claude.appendingPathComponent("settings.json"), withDestinationURL: long)
        let set = HookSet(folders: [claude], dataDir: root.appendingPathComponent("data"), home: root.appendingPathComponent("home"))
        _ = try set.install()
        let back = try #require((try JSONSerialization.jsonObject(with: Data(contentsOf: long))) as? [String: Any])
        #expect(back["statusLine"] != nil && back["model"] as? String == "a")
    }

    /// Recheck 30.11.2026: a folder named settings.json holds no entry; the zap goes on without a message.
    @Test func aFolderNamedSettingsIsNothingToDo() throws {
        let s = try installed("{\"model\": \"a\"}\n")
        try FileManager.default.removeItem(at: s.file)
        try FileManager.default.createDirectory(at: s.file, withIntermediateDirectories: false)
        let r = try zap(s, otherWriter: nil)
        #expect(r.status == 0, "\(r.out)")
        #expect(!r.out.contains("could not read"))
    }

    /// Recheck 30.11.2026: a folder higher up that cannot be searched hides settings.json, which may hold the entry.
    @Test func aFolderHigherUpThatCannotBeSearchedStopsTheZap() throws {
        let s = try installed("{\"model\": \"a\"}\n")
        let home = s.file.deletingLastPathComponent().deletingLastPathComponent().path
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: home)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: home) }
        let r = try zap(s, otherWriter: nil)
        #expect(r.status == 1)
        #expect(r.out.contains("could not read"))
    }

    /// Recheck 28.11 F3: a settings folder that cannot be searched may still hold the entry, so the zap stops.
    @Test func aFolderThatCannotBeSearchedStopsTheZap() throws {
        let s = try installed("{\"model\": \"a\"}\n")
        let folder = s.file.deletingLastPathComponent().path
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: folder)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder) }
        let r = try zap(s, otherWriter: nil)
        #expect(r.status == 1)
        #expect(r.out.contains("could not read"))
    }

    /// Recheck 28.11 F2: a file with the temp name that appears after the check and before the write, followed by a
    /// stop, is not deleted: only a file the noclobber step made is ever named for the clean up.
    @Test func aForeignFileMadeAfterTheCheckSurvivesAStop() throws {
        let s = try installed("{\"model\": \"a\"}\n")
        let step = "if (trap '' INT TERM HUP; set -C"
        let r = try zap(s, otherWriter: nil, at: step,
                        run: "if { printf foreign > \"$N\"; kill -INT $$; } && (trap '' INT TERM HUP; set -C")
        #expect(r.status != 0)
        let folder = s.file.deletingLastPathComponent()
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        let foreign = try #require(names.first { $0.hasPrefix(".tokenpanda-zap-") })
        #expect(try String(contentsOf: folder.appendingPathComponent(foreign), encoding: .utf8) == "foreign")
    }

    /// Code review 01.12.2026: plutil refuses a \u0000 in a string that JSON.parse and the app take; the zap passed over
    /// such a file as if it held no entry, and the entry was left pointing at a deleted script.
    @Test func aFilePlutilCannotReadStillLosesTheEntry() throws {
        let s = try installed("{\"model\": \"a\", \"env\": {\"X\": \"a\\u0000b\"}}\n")
        let r = try zap(s, otherWriter: nil)
        #expect(r.status == 0, "\(r.out)")
        #expect(r.out.contains("status line entry removed"))
        let back = try #require((try JSONSerialization.jsonObject(with: Data(contentsOf: s.file))) as? [String: Any])
        #expect(back["statusLine"] == nil && back["model"] as? String == "a")
        #expect((back["env"] as? [String: String])?["X"] == "a\u{0}b")
    }

    @Test func aSavedEntryPlutilCannotReadIsPutBack() throws {
        let s = try installed("{\"model\": \"a\", \"statusLine\": {\"type\": \"command\", \"command\": \"mine\", \"note\": \"a\\u0000b\"}}\n")
        let r = try zap(s, otherWriter: nil)
        #expect(r.status == 0, "\(r.out)")
        let back = try #require((try JSONSerialization.jsonObject(with: Data(contentsOf: s.file))) as? [String: Any])
        let line = try #require(back["statusLine"] as? [String: Any])
        #expect(line["command"] as? String == "mine" && line["note"] as? String == "a\u{0}b")
    }

    @Test func aFileNoEditorCanReadSaysItCouldNotEdit() throws {
        // the JavaScript cannot run and plutil cannot read the file: nothing is written, and the message names the edit
        let s = try installed("{\"model\": \"a\", \"env\": {\"X\": \"a\\u0000b\"}}\n")
        let before = try Data(contentsOf: s.file)
        let r = try zap(s, otherWriter: nil, at: javaScript, run: "/usr/bin/false")
        #expect(r.status == 1)
        #expect(r.out.contains("could not edit") && r.out.contains("its status line entry is still there"))
        #expect(try Data(contentsOf: s.file) == before)
    }

    /// Recheck 01.12.2026: a readable file that neither plutil nor JSON.parse takes, holding the entry, stops the zap;
    /// one without the entry is nothing to do.
    @Test func aFileNoReaderTakesThatHoldsTheEntryStopsTheZap() throws {
        let s = try installed("{\"model\": \"a\"}\n")
        let good = try String(contentsOf: s.file, encoding: .utf8)
        for broken in [good.replacingOccurrences(of: "\"model\": \"a\"", with: "\"model\": \"a\\u0000\","),
                       good.replacingOccurrences(of: "/", with: "\\/").replacingOccurrences(of: "\"model\": \"a\"", with: "\"model\": \"a\",,")] {
            try Data(broken.utf8).write(to: s.file)
            let r = try zap(s, otherWriter: nil)
            #expect(r.status == 1, "\(r.out)")
            #expect(r.out.contains("could not read") && r.out.contains("may still be there"))
            #expect(try String(contentsOf: s.file, encoding: .utf8) == broken)
        }
        try Data("{\"model\": \"a\",,}\n".utf8).write(to: s.file)
        #expect(try zap(s, otherWriter: nil).status == 0)
    }

    @Test func anApostropheInTheDataPathIsStillFoundInABrokenFile() throws {
        // the command is '...o'\''b...': JSON doubles its backslash, and may escape each slash too (second recheck 01.12.2026)
        let root = TestTemp.root.appendingPathComponent("removerace-\(UUID().uuidString)", isDirectory: true)
        let home = root.appendingPathComponent("home"), data = root.appendingPathComponent("o'b")
        let claude = home.appendingPathComponent(".claude")
        try FileManager.default.createDirectory(at: claude, withIntermediateDirectories: true)
        let file = claude.appendingPathComponent("settings.json")
        try Data("{\"model\": \"a\"}\n".utf8).write(to: file)
        let set = HookSet(folders: [claude], dataDir: data, home: home)
        _ = try set.install()
        let s = Setup(file: file, set: set, root: root)
        let good = try String(contentsOf: file, encoding: .utf8)
        #expect(good.contains("\\\\"))
        for broken in [good.replacingOccurrences(of: "\"model\": \"a\"", with: "\"model\": \"a\","),
                       good.replacingOccurrences(of: "/", with: "\\/").replacingOccurrences(of: "\"model\": \"a\"", with: "\"model\": \"a\",,")] {
            try Data(broken.utf8).write(to: file)
            let r = try zap(s, otherWriter: nil)
            #expect(r.status == 1, "\(r.out)")
            #expect(try String(contentsOf: file, encoding: .utf8) == broken)
        }
    }

    @Test func aSavedEntryNoReaderTakesStopsTheZap() throws {
        let s = try installed("{\"model\": \"a\", \"statusLine\": {\"type\": \"command\", \"command\": \"mine\"}}\n")
        let saved = s.set.hooks[0].backupPath
        try Data("{\"statusLine\": {\"command\": \"mine\"},,}".utf8).write(to: saved)
        let before = try Data(contentsOf: s.file)
        let r = try zap(s, otherWriter: nil)
        #expect(r.status == 1, "\(r.out)")
        #expect(r.out.contains("could not read the entry saved at install"))
        #expect(try Data(contentsOf: s.file) == before)
    }

    /// Audit F-97 (01.12.2026): settings.json a link into a folder closed to search counted as no file; the zap exited 0
    /// and the app's Remove deleted the hook script and the saved entry, with the entry still in the file.
    @Test func aLinkIntoAFolderClosedToSearchStopsTheZapAndTheRemove() throws {
        let s = try installed("{\"model\": \"a\"}\n")
        let dots = s.root.appendingPathComponent("dotfiles", isDirectory: true)
        try FileManager.default.createDirectory(at: dots, withIntermediateDirectories: true)
        let target = dots.appendingPathComponent("settings.json")
        try FileManager.default.moveItem(at: s.file, to: target)
        try FileManager.default.createSymbolicLink(at: s.file, withDestinationURL: target)
        let before = try Data(contentsOf: target)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: dots.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dots.path) }
        let r = try zap(s, otherWriter: nil)
        #expect(r.status == 1, "\(r.out)")
        #expect(r.out.contains("could not read"))
        let hook = s.set.hooks[0]
        #expect(throws: HookError.self) { try hook.uninstall(previousCommand: nil) }
        #expect(FileManager.default.fileExists(atPath: hook.hookPath.path))
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dots.path)
        #expect(try Data(contentsOf: target) == before)
        // a chain: settings.json to an open folder's link, that one into the closed folder (recheck 01.12.2026)
        let hop = s.root.appendingPathComponent("open", isDirectory: true)
        try FileManager.default.createDirectory(at: hop, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(atPath: hop.appendingPathComponent("settings.json").path, withDestinationPath: "../dotfiles/settings.json")
        try FileManager.default.removeItem(at: s.file)
        try FileManager.default.createSymbolicLink(atPath: s.file.path, withDestinationPath: "../../open/settings.json")
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: dots.path)
        let chained = try zap(s, otherWriter: nil)
        #expect(chained.status == 1, "\(chained.out)")
        #expect(chained.out.contains("could not read"))
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dots.path)
        // a loop of links stops the zap, as it stops Remove
        let loop = s.root.appendingPathComponent("loop.json")
        try FileManager.default.createSymbolicLink(at: loop, withDestinationURL: s.file)
        try FileManager.default.removeItem(at: s.file)
        try FileManager.default.createSymbolicLink(at: s.file, withDestinationURL: loop)
        #expect(try zap(s, otherWriter: nil).status == 1)
        #expect(throws: HookError.self) { try hook.uninstall(previousCommand: nil) }
        // a loop in a folder link on the way stops both too (second recheck 01.12.2026)
        let ldir = s.root.appendingPathComponent("ldir")
        try FileManager.default.createSymbolicLink(atPath: ldir.path, withDestinationPath: "ldir")
        try FileManager.default.removeItem(at: s.file)
        try FileManager.default.createSymbolicLink(at: s.file, withDestinationURL: ldir.appendingPathComponent("s.json"))
        #expect(try zap(s, otherWriter: nil).status == 1)
        #expect(throws: HookError.self) { try hook.uninstall(previousCommand: nil) }
        // a link whose target is gone is nothing to do
        try FileManager.default.removeItem(at: s.file)
        try FileManager.default.createSymbolicLink(at: s.file, withDestinationURL: target)
        try FileManager.default.removeItem(at: target)
        #expect(try zap(s, otherWriter: nil).status == 0)
    }

    /// Third recheck of F-97 (01.12.2026): settings.json a plain name in a settings folder that is itself a link into a
    /// closed folder, or a loop; a loop link whose path holds "No such file"; a link to a folder. Zap and Remove agree.
    @Test func zapAndRemoveAgreeOnFolderLinks() throws {
        let s = try installed("{\"model\": \"a\"}\n")
        let hook = s.set.hooks[0]
        let claude = s.file.deletingLastPathComponent()
        let locked = s.root.appendingPathComponent("locked", isDirectory: true)
        try FileManager.default.createDirectory(at: locked, withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: claude, to: locked.appendingPathComponent("claude"))
        try FileManager.default.createSymbolicLink(at: claude, withDestinationURL: locked.appendingPathComponent("claude"))
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: locked.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: locked.path) }
        #expect(try zap(s, otherWriter: nil).status == 1)
        #expect(throws: HookError.self) { try hook.uninstall(previousCommand: nil) }
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: locked.path)
        // the settings folder a loop
        try FileManager.default.removeItem(at: claude)
        try FileManager.default.createSymbolicLink(atPath: claude.path, withDestinationPath: ".claude")
        #expect(try zap(s, otherWriter: nil).status == 1)
        #expect(throws: HookError.self) { try hook.uninstall(previousCommand: nil) }
        // a loop link in a folder named "No such file"
        try FileManager.default.removeItem(at: claude)
        let odd = s.root.appendingPathComponent("No such file", isDirectory: true)
        try FileManager.default.createDirectory(at: odd, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(atPath: odd.appendingPathComponent("l").path, withDestinationPath: "l")
        try FileManager.default.createDirectory(at: claude, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: s.file, withDestinationURL: odd.appendingPathComponent("l"))
        #expect(try zap(s, otherWriter: nil).status == 1)
        #expect(throws: HookError.self) { try hook.uninstall(previousCommand: nil) }
        // a link to a folder is nothing to do for both
        try FileManager.default.removeItem(at: s.file)
        try FileManager.default.createSymbolicLink(at: s.file, withDestinationURL: odd)
        #expect(try zap(s, otherWriter: nil).status == 0)
        try hook.uninstall(previousCommand: nil)
    }

    @Test func theReaderFitsInSingleQuotes() {
        #expect(!SettingsText.zapReadScript.contains("'") && !SettingsText.zapReadScript.contains("\\"))
    }

    @Test func theShippedScriptCarriesNoTestCode() throws {
        let s = try installed("{}\n")
        let script = try String(contentsOf: try #require(s.set.removeScriptPath), encoding: .utf8)
        #expect(!script.contains("TOKENPANDA_TEST"))
        // nothing writes over settings.json in place: no redirect into the file itself (recheck 30.11.2026)
        for write in ["> \"$T\"", ">\"$T\"", ">> \"$T\"", "tee \"$T\"", "cp \"$RD\" \"$T\"", "cat \"$RD\" > "] { #expect(!script.contains(write)) }
        #expect(script.contains("/bin/sync && same && /bin/mv -f \"$N\" \"$T\""))
        #expect(script.contains("# after-read") && script.contains("# before-delete") && script.contains("# before-move"))
    }
}
