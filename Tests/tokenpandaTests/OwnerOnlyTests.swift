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

    @Test func limitsAndWeeksLandInAnOwnerOnlyFolder() throws {
        let data = base().appendingPathComponent("data")
        #expect(WeekRecords().save(to: data.appendingPathComponent("weeks.json")) == nil)
        #expect(try mode(data) == 0o700)
    }
}
