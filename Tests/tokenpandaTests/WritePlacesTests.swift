// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Testing
import Foundation
import Feed
import Text
@testable import UI

/// Each write of scripts/write-places.txt kept inside its place (docs/writes-tested.md names the test of each write).
/// The file writes run against a throwaway tree under TestTemp.root and compare the whole tree before and after: what
/// a write may add or change is listed, anything else in the tree must stay as it was. The writes that live in the app
/// target (preferences, the login item, the launch cleanups), which the tests cannot link, are checked in the source:
/// every such call goes to the one place the write list names.
struct WritePlacesTests {
    let fm = FileManager.default

    func dir(_ name: String) throws -> URL {
        let u = TestTemp.root.appendingPathComponent("writeplaces-\(name)-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }

    /// Every file, folder and link under a folder, by path relative to it: a folder as "dir", a link as "link:" and its
    /// target, a file as its bytes.
    func tree(_ root: URL) -> [String: String] {
        var out: [String: String] = [:]
        let base = root.resolvingSymlinksInPath().path
        guard let e = fm.enumerator(atPath: base) else { return out }
        while let rel = e.nextObject() as? String {
            let path = base + "/" + rel
            var st = stat()
            guard lstat(path, &st) == 0 else { continue }
            switch st.st_mode & S_IFMT {
            case S_IFDIR: out[rel] = "dir"
            case S_IFLNK: out[rel] = "link:" + ((try? fm.destinationOfSymbolicLink(atPath: path)) ?? "?")
            default: out[rel] = (try? Data(contentsOf: URL(fileURLWithPath: path))).map { $0.base64EncodedString() } ?? "?"
            }
        }
        return out
    }

    /// The paths that differ between two trees: added, removed or changed.
    func changed(_ a: [String: String], _ b: [String: String]) -> Set<String> {
        Set(a.keys).union(b.keys).filter { a[$0] != b[$0] }
    }

    func setTime(_ url: URL, _ t: Date) throws {
        try fm.setAttributes([.modificationDate: t], ofItemAtPath: url.path)
    }

    /// The modification time of a link itself, not of the file it names.
    func setLinkTime(_ url: URL, _ t: Date) {
        var times = [timespec(tv_sec: Int(t.timeIntervalSince1970), tv_nsec: 0), timespec(tv_sec: Int(t.timeIntervalSince1970), tv_nsec: 0)]
        _ = utimensat(AT_FDCWD, url.path, &times, AT_SYMLINK_NOFOLLOW)
    }

    // MARK: the feed folder

    /// The scan deletes only feed files (.json, .json.tmp) older than a minute, only directly in sessions/, and a link
    /// as a link: the file it names, the data folder around it and anything else in sessions/ stay.
    @Test func theScanDeletesOnlyOldFeedFilesInsideTheSessionsFolder() async throws {
        let root = try dir("scan")
        let data = root.appendingPathComponent("data", isDirectory: true)
        let sessions = data.appendingPathComponent("sessions", isDirectory: true)
        let outside = root.appendingPathComponent("elsewhere", isDirectory: true)
        try fm.createDirectory(at: sessions.appendingPathComponent("sub"), withIntermediateDirectories: true)
        try fm.createDirectory(at: outside, withIntermediateDirectories: true)
        let now = Date()
        let old = now.addingTimeInterval(-3600)
        func file(_ u: URL, _ text: String = "{}", at t: Date) throws { try text.write(to: u, atomically: true, encoding: .utf8); try setTime(u, t) }
        try file(sessions.appendingPathComponent("old.json"), at: old)
        try file(sessions.appendingPathComponent("old.json.tmp"), at: old)
        try file(sessions.appendingPathComponent("fresh.json.tmp"), at: now)
        try file(sessions.appendingPathComponent("notes.txt"), at: old)
        try file(sessions.appendingPathComponent("sub/inner.json"), at: old)
        try file(data.appendingPathComponent("other.json"), at: old)
        let target = outside.appendingPathComponent("target.json")
        try file(target, at: old)
        let link = sessions.appendingPathComponent("link.json")
        try fm.createSymbolicLink(at: link, withDestinationURL: target)
        setLinkTime(link, old)
        let before = tree(root)
        _ = await FeedReader(dataDir: data).scan(now: now)
        let after = tree(root)
        #expect(changed(before, after) == ["data/sessions/old.json", "data/sessions/old.json.tmp", "data/sessions/link.json"])
        #expect(after["elsewhere/target.json"] == before["elsewhere/target.json"])
    }

    /// The scan writes nothing but limits.json in its data folder; the folder above it and the feed files stay.
    @Test func theFeedReaderWritesOnlyLimitsJSONInItsDataFolder() async throws {
        let root = try dir("limits")
        let data = root.appendingPathComponent("data", isDirectory: true)
        let sessions = data.appendingPathComponent("sessions", isDirectory: true)
        try fm.createDirectory(at: sessions, withIntermediateDirectories: true)
        try "keep".write(to: root.appendingPathComponent("beside.txt"), atomically: true, encoding: .utf8)
        let now = Date()
        let feed = #"{"session_id":"3f1a9c2e-0000-4000-8000-000000000001","rate_limits":{"seven_day":{"used_percentage":30,"resets_at":\#(Int(now.timeIntervalSince1970) + 86_400)}}}"#
        try feed.write(to: sessions.appendingPathComponent("3f1a9c2e-0000-4000-8000-000000000001.json"), atomically: true, encoding: .utf8)
        let before = tree(root)
        let st = await FeedReader(dataDir: data).scan(now: now)
        #expect(st.limits?.windows["seven_day"]?.used == 30)
        #expect(changed(before, tree(root)) == ["data/limits.json"])
    }

    // MARK: the records

    /// weeks.json and restore.json: each save makes its folder when missing and writes its one file there, atomically,
    /// with no temporary file left beside it.
    @Test func recordsAreWrittenOnlyToTheirOwnFile() throws {
        let root = try dir("records")
        try "keep".write(to: root.appendingPathComponent("beside.txt"), atomically: true, encoding: .utf8)
        let before = tree(root)
        var weeks = WeekRecords()
        weeks.apply(LimitWindow(key: "seven_day", usedPercentage: 40, resetsAt: Date(timeIntervalSince1970: 1_800_000_000)), at: Date(timeIntervalSince1970: 1_799_900_000))
        #expect(weeks.save(to: root.appendingPathComponent("data/weeks.json")) == nil)
        #expect(RestoreRecord(lastScan: Date(timeIntervalSince1970: 1_799_900_000)).save(to: root.appendingPathComponent("data/restore.json")) == nil)
        #expect(changed(before, tree(root)) == ["data", "data/weeks.json", "data/restore.json"])
        #expect(WeekRecords.load(from: root.appendingPathComponent("data/weeks.json")) == weeks)
    }

    // MARK: Install and Remove

    /// Install and Remove in a throwaway home: Install adds only its own files to the data folder (hook.sh, the backup,
    /// sessions/, remove.sh) and changes only settings.json in the settings folder; Remove takes all of them away again
    /// and puts settings.json back byte for byte. Nothing else in the home changes at any step.
    @Test func installAndRemoveTouchOnlyTheirOwnFiles() throws {
        let home = try dir("home")
        let claude = home.appendingPathComponent(".claude", isDirectory: true)
        let data = home.appendingPathComponent("Library/Application Support/dev.tokenpanda.app", isDirectory: true)
        try fm.createDirectory(at: claude, withIntermediateDirectories: true)
        try fm.createDirectory(at: data, withIntermediateDirectories: true)
        let original = "{\n  \"model\": \"opus\",\n  \"statusLine\": {\n    \"type\": \"command\",\n    \"command\": \"echo mine\"\n  }\n}\n"
        try original.write(to: claude.appendingPathComponent("settings.json"), atomically: true, encoding: .utf8)
        try "notes".write(to: claude.appendingPathComponent("CLAUDE.md"), atomically: true, encoding: .utf8)
        try "keep".write(to: data.appendingPathComponent("keep.txt"), atomically: true, encoding: .utf8)
        try "dotfile".write(to: home.appendingPathComponent(".zshrc"), atomically: true, encoding: .utf8)
        let set = HookSet(folders: [claude], dataDir: data, home: home)
        let before = tree(home)
        _ = try set.install()
        let d = "Library/Application Support/dev.tokenpanda.app/"
        #expect(changed(before, tree(home)) == [".claude/settings.json", d + "hook.sh", d + "statusline-before.json", d + "sessions", d + "remove.sh"])
        try set.uninstall(previousCommand: { _ in nil }, previousRefresh: { _ in nil })
        #expect(changed(before, tree(home)).isEmpty)
        #expect(try String(contentsOf: claude.appendingPathComponent("settings.json"), encoding: .utf8) == original)
        // one folder's own Remove (removeSessions on): its sessions folder goes with its script and backup
        let hook = Hook(settingsURL: claude.appendingPathComponent("settings.json"), dataDir: data)
        _ = try hook.install()
        try hook.uninstall(previousCommand: nil)
        #expect(changed(before, tree(home)).isEmpty)
    }

    /// The status line script writes only into the sessions folder it was given, makes that folder when it is missing,
    /// and a payload without a session id, or with one that is not of the id's shape, lands in latest.json there.
    @Test func theStatusLineScriptWritesOnlyInsideItsFolder() throws {
        let root = try dir("script")
        let sessions = root.appendingPathComponent("data/sessions", isDirectory: true)
        let script = root.appendingPathComponent("bin/hook.sh")
        try fm.createDirectory(at: script.deletingLastPathComponent(), withIntermediateDirectories: true)
        try HookScript.render(sessionsDir: sessions.path, previousCommand: nil).write(to: script, atomically: true, encoding: .utf8)
        func run(_ payload: String) throws {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/bin/sh")
            p.arguments = [script.path]
            p.currentDirectoryURL = root   // a relative write would land here and show in the tree
            let inPipe = Pipe()
            p.standardInput = inPipe; p.standardOutput = Pipe()
            try p.run()
            inPipe.fileHandleForWriting.write(Data(payload.utf8))
            inPipe.fileHandleForWriting.closeFile()
            p.waitUntilExit()
            #expect(p.terminationStatus == 0)
        }
        let before = tree(root)
        try run(#"{"session_id":"3f1a9c2e-0000-4000-8000-000000000001","x":1}"#)
        #expect(changed(before, tree(root)) == ["data", "data/sessions", "data/sessions/3f1a9c2e-0000-4000-8000-000000000001.json"])
        try run(#"{"no_id":true}"#)
        try run(#"{"session_id":"../../escaped"}"#)
        #expect(changed(before, tree(root)) == ["data", "data/sessions", "data/sessions/3f1a9c2e-0000-4000-8000-000000000001.json",
                                                "data/sessions/latest.json"])
        #expect(try String(contentsOf: sessions.appendingPathComponent("latest.json"), encoding: .utf8) == #"{"session_id":"../../escaped"}"#)
    }

    // MARK: the debug snapshot writer

    #if DEBUG
    /// The snapshot writer of the debug flags writes the one PNG it is given and nothing else.
    @Test @MainActor func theSnapshotWriterWritesOnlyTheFileItIsGiven() throws {
        let root = try dir("snapshot")
        let before = tree(root)
        try SnapshotWriter.writeScreen(ScreenBuilder.screen(Fixtures.input()), to: root.appendingPathComponent("panel.png"))
        try SnapshotWriter.writeItem(ScreenBuilder.item(Fixtures.input()), to: root.appendingPathComponent("item.png"))
        #expect(changed(before, tree(root)) == ["panel.png", "item.png"])
        let png = try Data(contentsOf: root.appendingPathComponent("panel.png"))
        #expect(png.starts(with: [0x89, 0x50, 0x4E, 0x47]))
    }
    #endif

    // MARK: the app target, in the source

    static let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    /// Every Swift file under Sources with its lines, comment lines left out.
    static func sources() throws -> [(file: String, lines: [String])] {
        let base = repo.appendingPathComponent("Sources")
        let e = try #require(FileManager.default.enumerator(atPath: base.path))
        var out: [(String, [String])] = []
        while let rel = e.nextObject() as? String {
            guard rel.hasSuffix(".swift") else { continue }
            let text = try String(contentsOf: base.appendingPathComponent(rel), encoding: .utf8)
            let lines = text.components(separatedBy: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            out.append(("Sources/" + rel, lines))
        }
        return out.sorted { $0.0 < $1.0 }
    }

    static func hits(_ pattern: String) throws -> [(file: String, line: String)] {
        let re = try NSRegularExpression(pattern: pattern)
        return try sources().flatMap { f in
            f.lines.filter { re.firstMatch(in: $0, range: NSRange($0.startIndex..., in: $0)) != nil }.map { (f.file, $0.trimmingCharacters(in: .whitespaces)) }
        }
    }

    /// Preferences go only to the app's own defaults domain (UserDefaults.standard of the bundle dev.tokenpanda.app, the
    /// id the build script gives it), through Settings.defaults, under the keys Settings names. No other domain, no
    /// suite, no CFPreferences, no persistent domain write anywhere in the code.
    @Test func preferencesAreWrittenOnlyToTheAppsOwnDomain() throws {
        let uses = try Self.hits(#"UserDefaults"#)
        #expect(uses.map(\.file) == ["Sources/App/Settings.swift", "Sources/App/Settings.swift"])
        #expect(uses.map(\.line) == ["extension UserDefaults: SettingsStore {}", "static var defaults: any SettingsStore = UserDefaults.standard"])
        #expect(try Self.hits(#"suiteName|CFPreferences|setPersistentDomain|removePersistentDomain|NSUserDefaultsController"#).isEmpty)
        let build = try String(contentsOf: Self.repo.appendingPathComponent("scripts/build-app.sh"), encoding: .utf8)
        #expect(build.contains("BUNDLE_ID=\"dev.tokenpanda.app\""))
        // every write and delete, and the key it names
        let writes = try Self.hits(#"defaults\.(set|removeObject)\("#)
        let keyRe = try NSRegularExpression(pattern: #"forKey: ([^)]*\)?)\)"#)
        var keys: Set<String> = []
        for w in writes {
            #expect(w.line.contains("Settings.defaults.") || w.file == "Sources/App/Settings.swift", "\(w.file): \(w.line)")
            guard let m = keyRe.firstMatch(in: w.line, range: NSRange(w.line.startIndex..., in: w.line)),
                  let r = Range(m.range(at: 1), in: w.line) else { Issue.record("no key in \(w.line)"); continue }
            keys.insert(String(w.line[r]))
        }
        // Settings.set and setNudged take the key as `key`: the spec's switch keys and the nudge marks
        #expect(keys == ["key", "Self.hiddenHintKey", "Settings.previousCommandKey(h.id)", "Settings.previousRefreshKey(h.id)", "Settings.reopenApp"])
        #expect(writes.count == 8)
    }

    /// The login item is the app's own (SMAppService.mainApp, never another item, agent or daemon), registered or
    /// unregistered by the Open at login switch through LoginSwitch.click(seams.login()), whose default is
    /// SMAppService.mainApp, and by the debug flag --login-item through Controller.setLogin.
    @Test func theLoginItemIsChangedOnlyByTheOpenAtLoginSwitch() throws {
        let changes = try Self.hits(#"SMAppService[^\n]*\.(register|unregister)\(\)"#)
        #expect(changes.map(\.file) == ["Sources/App/Controller.swift"])
        #expect(changes.map(\.line) == ["if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }"])
        #expect(try Self.hits(#"SMAppService\.(loginItem|agent|daemon)\("#).isEmpty)
        #expect(try Self.hits(#"SMLoginItemSetEnabled|LSSharedFileList"#).isEmpty)
        // setLogin is the debug flag's only (--login-item); the switch goes through LoginSwitch with the app's own item
        let callers = try Self.hits(#"setLogin\(on:"#).filter { !$0.line.hasPrefix("static func") }
        #expect(callers.map(\.file) == ["Sources/App/main.swift"])
        let clicks = try Self.hits(#"LoginSwitch\.click\("#)
        #expect(clicks.map(\.file) == ["Sources/App/Controller.swift"])
        #expect(clicks.allSatisfy { $0.line.contains("LoginSwitch.click(seams.login())") })
        #expect(try Self.hits(#"var login: \(\) -> any LoginService = \{ SMAppService\.mainApp \}"#).map(\.file) == ["Sources/App/Seams.swift"])
        #expect(try Self.hits(#"clickLogin\(\)"#).map(\.line).contains("if key == Grammar.loginKey { clickLogin(); return }"))
    }

    /// restore.json is deleted in one place: when the Reopen switch goes off. The file is the data folder's.
    @Test func restoreJSONIsDeletedOnlyWhenReopenIsSwitchedOff() throws {
        let deletes = try Self.hits(#"removeItem\(at: places\.restoreFile\)"#)
        #expect(deletes.count == 1)
        let seams = try String(contentsOf: Self.repo.appendingPathComponent("Sources/App/Seams.swift"), encoding: .utf8)
        #expect(seams.contains("var restoreFile: URL { dataDir.appendingPathComponent(\"restore.json\") }"))
        let actions = try String(contentsOf: Self.repo.appendingPathComponent("Sources/App/ControllerActions.swift"),
                                 encoding: .utf8)
        let at = try #require(actions.range(of: "try? FileManager.default.removeItem(at: places.restoreFile)"))
        let from = actions.index(at.lowerBound, offsetBy: -400, limitedBy: actions.startIndex) ?? actions.startIndex
        let lead = String(actions[from..<at.lowerBound])
        #expect(lead.contains("func restoreSwitched(on: Bool) {"))
        #expect(lead.contains("if on { notifier.requestIfNeeded(); recordSessions(now: Date()); return }"))
        // the only caller is the Reopen switch
        #expect(try Self.hits(#"restoreSwitched\(on:"#).map(\.line).filter { !$0.hasPrefix("func ") }
                == ["if key == Settings.restoreSessions { restoreSwitched(on: Settings.bool(key)) }"])
    }

    /// The launch cleanups run Reopen.removeLeftovers on the data folder's reopen/ and on the temporary folder
    /// (Reopen.tempFolder, which follows TMPDIR), and nowhere else; ReopenWrite runs it on the folder it writes into.
    @Test func reopenCleanupRunsOnlyOnTheReopenFolders() throws {
        let calls = try Self.hits(#"removeLeftovers\(in:"#).filter { !$0.line.hasPrefix("public static func") }
        let places = calls.map { $0.line.components(separatedBy: "removeLeftovers(in: ")[1].components(separatedBy: ",")[0] }
        #expect(places.sorted() == ["Reopen.tempFolder(environment: places.environment)", "base", "places.reopenDir"])
        #expect(try Self.hits(#"var reopenDir: URL \{ Reopen\.baseFolder\(dataDir: dataDir\) \}"#).count == 1)
    }
}
