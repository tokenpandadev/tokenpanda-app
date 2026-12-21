// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Testing
import Foundation
@testable import Feed

/// Pentest of 0.1.21 at dbeccb6 (low): the data folder is made 0700, also when an earlier version left it 0755, and
/// restore.json is 0600 from the start, written through a 0600 temporary file. Files only under TestTemp.root.
struct OwnerOnlyTests {
    func mode(_ url: URL) throws -> Int {
        try #require(FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int)
    }

    func base() -> URL { TestTemp.root.appendingPathComponent("owner-\(UUID().uuidString)", isDirectory: true) }

    @Test func installMakesTheDataFolderAndTheSessionsFolderOwnerOnly() throws {
        let b = base(), home = b.appendingPathComponent("home"), data = b.appendingPathComponent("data")
        let claude = home.appendingPathComponent(".claude")
        try FileManager.default.createDirectory(at: claude, withIntermediateDirectories: true)
        let set = HookSet(folders: [claude], dataDir: data, home: home)
        _ = try set.install()
        #expect(try mode(data) == 0o700)
        #expect(try mode(set.hooks[0].sessionsDir) == 0o700)
    }

    @Test func aDataFolderAnEarlierVersionLeftOpenIsClosedAtInstall() throws {
        let b = base(), home = b.appendingPathComponent("home"), data = b.appendingPathComponent("data")
        let claude = home.appendingPathComponent(".claude")
        try FileManager.default.createDirectory(at: claude, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o755])
        #expect(try mode(data) == 0o755)
        _ = try HookSet(folders: [claude], dataDir: data, home: home).install()
        #expect(try mode(data) == 0o700)
    }

    @Test func restoreJsonIsOwnerOnlyInAnOwnerOnlyFolder() throws {
        let data = base().appendingPathComponent("data")
        let url = data.appendingPathComponent("restore.json")
        let r = RestoreRecord(entries: [], lastScan: Date(timeIntervalSince1970: 0))
        #expect(r.save(to: url) == nil)
        #expect(try mode(url) == 0o600)
        #expect(try mode(data) == 0o700)
        #expect(r.save(to: url) == nil)   // over the file again: the same mode, no temporary file left
        #expect(try mode(url) == 0o600)
        #expect(try FileManager.default.contentsOfDirectory(atPath: data.path) == ["restore.json"])
        #expect(RestoreRecord.load(from: url) == r)
    }

    /// limits.json written through the FeedReader, as the app does, and weeks.json, each into a data folder an earlier
    /// version left 0755 (code review of 0.1.21, round 6, R6-2: this test saved only weeks.json).
    @Test func limitsAndWeeksLandInAnOwnerOnlyFolder() async throws {
        let data = base().appendingPathComponent("data")
        let sessions = data.appendingPathComponent("sessions", isDirectory: true)
        try FileManager.default.createDirectory(at: sessions, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o755])
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: data.path)
        let now = Date(), id = "3f1a9c2e-0000-4000-8000-000000000001"
        let feed = #"{"session_id":"\#(id)","rate_limits":{"seven_day":{"used_percentage":30,"resets_at":\#(Int(now.timeIntervalSince1970) + 86_400)}}}"#
        try feed.write(to: sessions.appendingPathComponent(id + ".json"), atomically: true, encoding: .utf8)
        _ = await FeedReader(dataDir: data).scan(now: now)
        #expect(FileManager.default.fileExists(atPath: data.appendingPathComponent("limits.json").path))
        #expect(try mode(data) == 0o700)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: data.path)
        #expect(WeekRecords().save(to: data.appendingPathComponent("weeks.json")) == nil)
        #expect(try mode(data) == 0o700)
    }

    /// Hook.install on its own makes the data folder and sessions/ 0700 before it writes hook.sh and the backup, also
    /// when an earlier version left the data folder open (pentest rerun at 29edd02: they were the default mode until
    /// installEach set 0700 after the writes).
    @Test func hookInstallMakesTheDataFolderOwnerOnlyBeforeItWrites() throws {
        let b = base(), data = b.appendingPathComponent("data")
        let claude = b.appendingPathComponent("home/.claude")
        try FileManager.default.createDirectory(at: claude, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o755])
        let hook = Hook(settingsURL: claude.appendingPathComponent("settings.json"), dataDir: data)
        _ = try hook.install()
        #expect(try mode(data) == 0o700)
        #expect(try mode(hook.sessionsDir) == 0o700)
    }

    /// Install fails after hook.sh is written (the settings folder refuses the temporary file): the data folder is
    /// already 0700 then, so a change that sets the mode after the writes leaves it open here (code review of 0.1.21,
    /// round 7, R7-1).
    @Test func theDataFolderIsOwnerOnlyWhenInstallFailsAfterHookShIsWritten() throws {
        let b = base(), data = b.appendingPathComponent("data")
        let claude = b.appendingPathComponent("home/.claude")
        try FileManager.default.createDirectory(at: claude, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o755])
        try Data("{}".utf8).write(to: claude.appendingPathComponent("settings.json"))
        let hook = Hook(settingsURL: claude.appendingPathComponent("settings.json"), dataDir: data)
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: claude.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: claude.path) }
        #expect(throws: (any Error).self) { try hook.install() }
        #expect(FileManager.default.fileExists(atPath: hook.hookPath.path))
        #expect(try mode(data) == 0o700)
        #expect(try mode(hook.sessionsDir) == 0o700)
    }

    /// The launch step while an entry is installed: an upgrade from 0.1.20 finds the data folder and sessions/ 0755 and
    /// leaves them 0700 (code review of 0.1.21, round 6, R6-2; write keys 4a4734107a23 and 70eafd502cfd).
    @Test func theLaunchStepClosesAnOpenDataFolderAndSessionsFolder() throws {
        let b = base(), home = b.appendingPathComponent("home"), data = b.appendingPathComponent("data")
        let claude = home.appendingPathComponent(".claude")
        try FileManager.default.createDirectory(at: claude, withIntermediateDirectories: true)
        let set = HookSet(folders: [claude], dataDir: data, home: home)
        _ = try set.install()
        let sessions = set.hooks[0].sessionsDir
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: data.path)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: sessions.path)
        #expect(set.prepareSessionsFolder())
        #expect(try mode(data) == 0o700)
        #expect(try mode(sessions) == 0o700)
    }

    /// remove.sh is written into a data folder made 0700, also when it was left open (code review of 0.1.21, round 6,
    /// R6-2; write key 4604236a8f45).
    @Test func theRemoveScriptLandsInAnOwnerOnlyFolder() throws {
        let b = base(), home = b.appendingPathComponent("home"), data = b.appendingPathComponent("data")
        let claude = home.appendingPathComponent(".claude")
        try FileManager.default.createDirectory(at: claude, withIntermediateDirectories: true)
        let set = HookSet(folders: [claude], dataDir: data, home: home)
        _ = try set.install()
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: data.path)
        #expect(set.writeRemoveScriptError() == nil)
        #expect(FileManager.default.fileExists(atPath: try #require(set.removeScriptPath).path))
        #expect(try mode(data) == 0o700)
    }

    /// The 0600 temporary file of restore.json goes when the rename over the file is refused (restore.json made
    /// immutable): the save returns the error, restore.json keeps its bytes and nothing else is left in the folder
    /// (code review of 0.1.21, round 6, R6-3).
    @Test func aRefusedRestoreWriteLeavesNoTemporaryFile() throws {
        let data = base().appendingPathComponent("data")
        let url = data.appendingPathComponent("restore.json")
        let r = RestoreRecord(entries: [], lastScan: Date(timeIntervalSince1970: 0))
        #expect(r.save(to: url) == nil)
        let bytes = try Data(contentsOf: url)
        #expect(chflags(url.path, UInt32(UF_IMMUTABLE)) == 0)
        defer { chflags(url.path, 0) }
        let later = RestoreRecord(entries: [], lastScan: Date(timeIntervalSince1970: 86_400))
        #expect(later.save(to: url) != nil)
        #expect(try Data(contentsOf: url) == bytes)
        #expect(try FileManager.default.contentsOfDirectory(atPath: data.path) == ["restore.json"])
    }

    /// The same for settings.json: its temporary file beside it goes when the rename is refused, and the file keeps
    /// its bytes (write keys of SettingsFile.write, the open, unlink and rename).
    @Test func aRefusedSettingsWriteLeavesNoTemporaryFile() throws {
        let dir = base().appendingPathComponent("claude")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("settings.json")
        try Data("{}".utf8).write(to: url)
        #expect(chflags(url.path, UInt32(UF_IMMUTABLE)) == 0)
        defer { chflags(url.path, 0) }
        #expect(throws: (any Error).self) { try SettingsFile.write(Data("{\"a\":1}".utf8), to: url) }
        #expect(try Data(contentsOf: url) == Data("{}".utf8))
        #expect(try FileManager.default.contentsOfDirectory(atPath: dir.path) == ["settings.json"])
    }
}
