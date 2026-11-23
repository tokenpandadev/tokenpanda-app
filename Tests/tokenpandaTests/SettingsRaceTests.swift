// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Testing
import Foundation
@testable import Feed
import Text
import UI

/// Audit F-95 (0.1.20): Install and Remove read settings.json, edit it, then write it back. A change Claude Code or an
/// editor made to the file in between must survive: the write is refused, and the file keeps the other writer's bytes.
/// Every file is made under TestTemp.root.
struct SettingsRaceTests {
    func hook() throws -> Hook {
        let root = TestTemp.root.appendingPathComponent("settingsrace-\(UUID().uuidString)", isDirectory: true)
        let claude = root.appendingPathComponent(".claude"), data = root.appendingPathComponent("data")
        try FileManager.default.createDirectory(at: claude, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)
        return Hook(settingsURL: claude.appendingPathComponent("settings.json"), dataDir: data)
    }

    @Test func aChangeAfterTheReadIsNeverOverwritten() throws {
        let h = try hook()
        try Data("{\"model\": \"a\"}\n".utf8).write(to: h.settingsURL)
        let read = try #require(h.readSettingsText())
        let theirs = Data("{\"model\": \"b\", \"theme\": \"dark\"}\n".utf8)
        try theirs.write(to: h.settingsURL)
        var edited = read.settings
        edited["statusLine"] = ["type": "command", "command": "x"]
        #expect(throws: HookError.self) { try h.writeSettings(edited, original: read.data) }
        #expect(try Data(contentsOf: h.settingsURL) == theirs)
    }

    @Test func aFileMadeAfterTheReadIsNeverOverwritten() throws {
        let h = try hook()
        let theirs = Data("{\"model\": \"b\"}\n".utf8)
        try theirs.write(to: h.settingsURL)
        #expect(throws: HookError.self) { try h.writeSettings(["statusLine": ["command": "x"]], original: nil) }
        #expect(try Data(contentsOf: h.settingsURL) == theirs)
    }

    @Test func theRefusalSaysWhatHappened() throws {
        let h = try hook()
        try Data("{}\n".utf8).write(to: h.settingsURL)
        do {
            try h.writeSettings(["a": 1], original: Data("{\"x\": 1}\n".utf8))
            Issue.record("the write went through")
        } catch let e as HookError {
            #expect(e.description == "settings.json changed while tokenpanda was editing it and was left as it is; click again")
        }
    }

    @Test func anUnchangedFileIsWritten() throws {
        let h = try hook()
        try Data("{\"model\": \"a\"}\n".utf8).write(to: h.settingsURL)
        let read = try #require(h.readSettingsText())
        var edited = read.settings
        edited["statusLine"] = ["type": "command", "command": "x"]
        try h.writeSettings(edited, original: read.data)
        let back = try #require(h.readSettingsText())
        #expect((back.settings["statusLine"] as? [String: Any])?["command"] as? String == "x")
        #expect(back.settings["model"] as? String == "a")
    }

    /// Another writer adds a key the moment before tokenpanda checks.
    func racing(_ h: Hook, with text: String) -> Hook {
        var h = h
        let url = h.settingsURL
        h.beforeCheck = { try? Data(text.utf8).write(to: url) }
        return h
    }

    @Test func installLeavesTheFileScriptAndBackupAsTheyWere() throws {
        let h = try hook()
        try Data("{\"model\": \"a\"}\n".utf8).write(to: h.settingsURL)
        let theirs = "{\"model\": \"b\"}\n"
        #expect(throws: HookError.self) { _ = try racing(h, with: theirs).install() }
        #expect(try String(contentsOf: h.settingsURL, encoding: .utf8) == theirs)
        #expect(!FileManager.default.fileExists(atPath: h.hookPath.path))
        #expect(!FileManager.default.fileExists(atPath: h.backupPath.path))
    }

    @Test func removeKeepsAChangedFileItsInstallCreated() throws {
        let h = try hook()
        _ = try h.install()   // no settings.json before: Install creates it
        #expect(FileManager.default.fileExists(atPath: h.settingsURL.path))
        let theirs = "{\"model\": \"b\"}\n"
        #expect(throws: HookError.self) { try racing(h, with: theirs).uninstall(previousCommand: nil) }
        #expect(try String(contentsOf: h.settingsURL, encoding: .utf8) == theirs)
    }

    @Test func removeKeepsAChangedFile() throws {
        let h = try hook()
        try Data("{\"model\": \"a\"}\n".utf8).write(to: h.settingsURL)
        _ = try h.install()
        let object: [String: Any] = ["model": "b", "statusLine": ["type": "command", "command": h.hookCommand]]
        let theirs = String(decoding: try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]), as: UTF8.self)
        #expect((try JSONSerialization.jsonObject(with: Data(theirs.utf8))) is [String: Any])
        #expect(throws: HookError.self) { try racing(h, with: theirs).uninstall(previousCommand: nil) }
        #expect(try String(contentsOf: h.settingsURL, encoding: .utf8) == theirs)
    }

    @Test func theProblemReportNamesTheReason() {
        let f = ReportFaults.hook(install: true, HookError.inFolder("~/.claude", HookError.settingsChanged))
        #expect(f.reason == .changedSinceRead)
        #expect(f.step == .writeSettings)
    }
}
