// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Testing
import Foundation
@testable import Feed

/// Method 4.8: an upgrade over every released version, with that version's real files. Each fixture below was written by
/// the release itself: the tag built in its own worktree and run in a throwaway home (CFFIXED_USER_HOME and TMPDIR
/// there), its Install writing hook.sh and statusline-before.json, the sample feed (feed-sample.json, its times moved forward) passed through that hook.sh, and the
/// app then writing limits.json, weeks.json and, from 0.1.7 on, restore.json. Nothing was written by hand: the only
/// edit is that the hook's DIR and PREV values read __DIR__ and __PREV__ again. A version whose files are the same as an
/// earlier one's (the upgrade_paths of the release gate did not change) has no fixture of its own.
/// 0.1.20's set was made by 0.1.20's own Feed code from its tag (git archive) run as a one-off test in a throwaway home,
/// not by the app binary: HookSet.install, the hook script fed the sample, FeedReader.scan, WeekRecords and
/// RestoreRecord saved as the 0.1.20 Controller saves them; the same DIR and PREV edit.
/// The current code reads each of them without loss.
struct UpgradeTests {
    static let versions: [String] = {
        let urls = Bundle.module.urls(forResourcesWithExtension: "json", subdirectory: "Fixtures") ?? []
        return urls.map(\.lastPathComponent).filter { $0.hasPrefix("limits-") }
            .map { String($0.dropFirst("limits-".count).dropLast(".json".count)) }
            .sorted { $0.compare($1, options: .numeric) == .orderedAscending }
    }()
    /// From this version on the app writes restore.json (Reopen, 0.1.7).
    static let restoreFromPatch = 7
    /// From this version on limits.json carries fedAt and restore.json carries configDir (0.1.19).
    static let fedAtFromPatch = 19

    func url(_ stem: String, _ version: String?, _ ext: String) throws -> URL {
        let name = version.map { "\(stem)-\($0)" } ?? stem
        return try #require(Bundle.module.url(forResource: name, withExtension: ext, subdirectory: "Fixtures"), "\(name).\(ext)")
    }

    func tempDir() throws -> URL {
        let u = TestTemp.root.appendingPathComponent("tokenpanda-upgrade-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }

    func minor(_ version: String) -> [Int] { version.split(separator: ".").compactMap { Int($0) } }

    @Test func everyReleasedVersionHasItsFilesHere() {
        // 0.1.0 to 0.1.20, one for each set of files (the release gate's upgrade_paths); the two below are the ones the
        // groups are named after
        #expect(Self.versions.count >= 15, "\(Self.versions)")
        #expect(Self.versions.first == "0.1.0")
        #expect(Self.versions.contains("0.1.18"))
        #expect(Self.versions.contains("0.1.19"))
        #expect(Self.versions.contains("0.1.20"))
    }

    @Test(arguments: UpgradeTests.versions) func limitsJsonIsReadWithoutLoss(version: String) async throws {
        let dir = try tempDir()
        try FileManager.default.copyItem(at: url("limits", version, "json"), to: dir.appendingPathComponent("limits.json"))
        let stored = try JSONDecoder.seconds.decode(Limits.self, from: Data(contentsOf: dir.appendingPathComponent("limits.json")))
        let state = await FeedReader(dataDir: dir).scan(now: stored.asOf)
        let limits = try #require(state.limits, Comment(rawValue: version))
        #expect(Set(limits.windows.keys) == ["five_hour", "seven_day"], Comment(rawValue: version))
        #expect(limits.windows["five_hour"]?.used == 31, Comment(rawValue: version))
        #expect(limits.windows["seven_day"]?.used == 13, Comment(rawValue: version))
        #expect(limits.windows["seven_day"]?.resetsAt.timeIntervalSince1970 ?? 0 > 1_790_000_000, Comment(rawValue: version))
        #expect(limits.windows.values.allSatisfy { !$0.retired && !$0.contradicts && !$0.lowered }, Comment(rawValue: version))
        #expect(!limits.planless && limits.hidden.isEmpty, Comment(rawValue: version))
        #expect(limits.asOf == stored.asOf, Comment(rawValue: version))
        // a file without fedAt (before 0.1.19) takes its asOf
        #expect(limits.fedAt == stored.fedAt, Comment(rawValue: version))
        // 0.1.19 wrote fedAt itself, and it is kept as written (not replaced by asOf)
        if minor(version)[2] >= Self.fedAtFromPatch {
            let raw = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: dir.appendingPathComponent("limits.json"))) as? [String: Any])
            #expect(raw["fedAt"] != nil, Comment(rawValue: version))
            #expect(limits.fedAt == Date(timeIntervalSince1970: try #require(raw["fedAt"] as? Double)), Comment(rawValue: version))
        }
    }

    /// The 0.1.19 file with fedAt later than asOf (an idle file written after the last reply): fedAt is read as written,
    /// never taken from asOf, so this check can fail (verifier NF-3: in the fixture both are equal).
    @Test func aFedAtLaterThanAsOfIsReadAsWritten() throws {
        var raw = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url("limits", "0.1.19", "json"))) as? [String: Any])
        let asOf = try #require(raw["asOf"] as? Double)
        raw["fedAt"] = asOf + 120
        let limits = try JSONDecoder.seconds.decode(Limits.self, from: JSONSerialization.data(withJSONObject: raw))
        #expect(limits.asOf == Date(timeIntervalSince1970: asOf))
        #expect(limits.fedAt == Date(timeIntervalSince1970: asOf + 120))
    }

    @Test(arguments: UpgradeTests.versions) func weeksJsonIsReadWithoutLoss(version: String) throws {
        let records = WeekRecords.load(from: try url("weeks", version, "json"))
        #expect(records.records.count == 1, Comment(rawValue: version))
        let r = try #require(records.records.first)
        #expect(r.lastUsed == 13, Comment(rawValue: version))
        #expect(r.hitAt == nil, Comment(rawValue: version))
        #expect(r.lastSeenAt.timeIntervalSince1970 > 1_790_000_000 && r.resetsAt > r.lastSeenAt, Comment(rawValue: version))
        // the window of the same reset keeps the highest value, and one a week later is a new record
        var week = records
        week.apply(LimitWindow(key: "seven_day", usedPercentage: 100, resetsAt: r.resetsAt), at: r.lastSeenAt.addingTimeInterval(60))
        #expect(week.records.count == 1 && week.records[0].lastUsed == 100 && week.records[0].hitAt != nil, Comment(rawValue: version))
    }

    @Test(arguments: UpgradeTests.versions) func restoreJsonIsReadWithoutLoss(version: String) throws {
        guard minor(version)[2] >= Self.restoreFromPatch else {
            #expect(Bundle.module.url(forResource: "restore-" + version, withExtension: "json", subdirectory: "Fixtures") == nil, "\(version) wrote no restore.json")
            return
        }
        let record = try #require(RestoreRecord.load(from: url("restore", version, "json")), Comment(rawValue: version))
        #expect(record.entries.count == 1, Comment(rawValue: version))
        let e = try #require(record.entries.first)
        #expect(e.id == "3f1a9c2e-0000-4000-8000-000000000001" && e.folder == "/Users/someone/workspace", Comment(rawValue: version))
        #expect(e.transcript?.hasSuffix("3f1a9c2e-0000-4000-8000-000000000001.jsonl") == true, Comment(rawValue: version))
        if minor(version)[2] >= Self.fedAtFromPatch {
            #expect(e.configDir == "/Users/someone/.claude", Comment(rawValue: version))   // 0.1.19 writes it, and it is kept
        } else {
            #expect(e.configDir == nil, Comment(rawValue: version))   // before 0.1.19 none: it reads as ~/.claude
        }
        #expect(e.label == "workspace", Comment(rawValue: version))
    }

    @Test(arguments: UpgradeTests.versions) func theInstalledScriptIsBroughtToTheCurrentOneAndItsBackupRestoresTheOldCommand(version: String) throws {
        let quoted = #"echo '\''mine'\''"#
        let dir = try tempDir()
        let settings = dir.appendingPathComponent("settings.json")
        let hook = Hook(settingsURL: settings, dataDir: dir)
        // the user's settings.json as that version's Install left it: the entry pointing at its script, the old command in the backup
        let oldBackup = try Data(contentsOf: url("statusline-before", version, "json"))
        try oldBackup.write(to: hook.backupPath)
        let script = try String(contentsOf: url("hook", version, "sh"), encoding: .utf8)
        #expect(script.contains("DIR='__DIR__'") || script.contains("DIR=\"__DIR__\""), Comment(rawValue: version))
        let older = script.replacingOccurrences(of: "__DIR__", with: hook.sessionsDir.path).replacingOccurrences(of: "__PREV__", with: quoted)
        try older.write(to: hook.hookPath, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: hook.hookPath.path)
        let entry = ["statusLine": ["type": "command", "command": "'" + hook.hookPath.path + "'", "refreshInterval": 5]] as [String: Any]
        try JSONSerialization.data(withJSONObject: entry).write(to: settings)
        #expect(hook.status().installed, Comment(rawValue: version))
        _ = hook.refreshScript()
        let current = try String(contentsOf: hook.hookPath, encoding: .utf8)
        #expect(current.contains("PREV='" + quoted + "'"), Comment(rawValue: version))
        #expect(!hook.refreshScript(), Comment(rawValue: version))
        // the current script writes the feed the way every version's did
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/bin/sh"); p.arguments = [hook.hookPath.path]
        let inPipe = Pipe(); p.standardInput = inPipe; p.standardOutput = Pipe()
        try p.run()
        inPipe.fileHandleForWriting.write(try Data(contentsOf: url("feed-sample", nil, "json"))); inPipe.fileHandleForWriting.closeFile()
        p.waitUntilExit()
        #expect(FileManager.default.fileExists(atPath: hook.sessionsDir.appendingPathComponent("3f1a9c2e-0000-4000-8000-000000000001.json").path), Comment(rawValue: version))
        // Remove brings the user's own command back from the backup that version wrote
        try hook.uninstall(previousCommand: nil)
        let after = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: settings)) as? [String: Any])
        let sl = try #require(after["statusLine"] as? [String: Any])
        #expect(sl["command"] as? String == "echo 'mine'", Comment(rawValue: version))
        #expect(!FileManager.default.fileExists(atPath: hook.hookPath.path), Comment(rawValue: version))
    }
}

private extension JSONDecoder {
    static var seconds: JSONDecoder { let d = JSONDecoder(); d.dateDecodingStrategy = .secondsSince1970; return d }
}
