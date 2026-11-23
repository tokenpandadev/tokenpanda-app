// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Testing
import Foundation
@testable import Feed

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
            #expect(e.description == "cannot write settings.json: " + Hook.changedSinceRead)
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
}
