// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Testing
import Foundation
import Feed

/// The feed scan keeps a file's parse while the file does not change, and folder events are paced (0.1.16).
struct FeedCacheTests {
    func fixture(_ name: String) throws -> Data {
        let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))
        return try Data(contentsOf: url)
    }

    func tempDir() throws -> URL {
        let url = TestTemp.root.appendingPathComponent("tokenpanda-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url.appendingPathComponent("sessions"), withIntermediateDirectories: true)
        return url
    }

    /// As the hook writes: a new file moved over the old one.
    func write(_ name: String, _ data: Data, in dir: URL, at time: Date) throws {
        let url = dir.appendingPathComponent("sessions/\(name).json")
        let tmp = dir.appendingPathComponent("sessions/\(name).json.tmp")
        try data.write(to: tmp)
        try FileManager.default.setAttributes([.modificationDate: time], ofItemAtPath: tmp.path)
        _ = rename(tmp.path, url.path)
    }

    /// The sample with its token and cost figures moved, as after a reply.
    func replied(_ data: Data, extraTokens: Int) throws -> Data {
        var d = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        var cw = try #require(d["context_window"] as? [String: Any])
        var cu = try #require(cw["current_usage"] as? [String: Any])
        cu["output_tokens"] = (cu["output_tokens"] as? Int ?? 0) + extraTokens
        cw["current_usage"] = cu
        d["context_window"] = cw
        return try JSONSerialization.data(withJSONObject: d)
    }

    @Test func unchangedFileIsNotParsedAgainAndChangedOneIs() async throws {
        let dir = try tempDir()
        let now = Date()
        let reader = FeedReader(dataDir: dir)
        try write("a", try fixture("feed-sample"), in: dir, at: now.addingTimeInterval(-1))
        try write("b", try fixture("feed-first"), in: dir, at: now.addingTimeInterval(-1))
        let first = await reader.scan(now: now)
        #expect(await reader.parseCount == 2)
        let second = await reader.scan(now: now.addingTimeInterval(1))
        #expect(await reader.parseCount == 2)        // nothing written: both parses kept
        #expect(second.sessions == first.sessions)
        try write("a", try fixture("feed-sample"), in: dir, at: now.addingTimeInterval(1.5))
        let third = await reader.scan(now: now.addingTimeInterval(2))
        #expect(await reader.parseCount == 3)        // only the rewritten file
        #expect(third.sessions.count == 2)
        #expect(third.lastWriteAt == now.addingTimeInterval(1.5))
    }

    @Test func unchangedFilesStillCloseAndExpireByTheClock() async throws {
        let dir = try tempDir()
        let now = Date()
        let reader = FeedReader(dataDir: dir)
        try write("a", try fixture("feed-sample"), in: dir, at: now)
        #expect(await reader.scan(now: now).sessions.count == 1)
        // no write since: the kept parse leaves the open list after 10 s and the file goes after 60 s
        let later = await reader.scan(now: now.addingTimeInterval(11))
        #expect(later.sessions.isEmpty)
        #expect(later.isLive(now: now.addingTimeInterval(11)))
        #expect(await reader.parseCount == 1)
        let gone = await reader.scan(now: now.addingTimeInterval(61))
        #expect(gone.sessions.isEmpty)
        #expect(gone.lastWriteAt == nil)
        #expect(!FileManager.default.fileExists(atPath: dir.appendingPathComponent("sessions/a.json").path))
        // written again after that: read afresh, the first sight again
        try write("a", try fixture("feed-sample"), in: dir, at: now.addingTimeInterval(62))
        #expect(await reader.scan(now: now.addingTimeInterval(62)).sessions.count == 1)
        #expect(await reader.parseCount == 2)
    }

    @Test func repliesAreStillToldWithKeptParses() async throws {
        // a session without rate_limits that replies makes the record planless; a kept parse is never a reply
        let dir = try tempDir()
        let now = Date(timeIntervalSince1970: 1791900924)
        let reader = FeedReader(dataDir: dir)
        var plain = try #require(try JSONSerialization.jsonObject(with: try fixture("feed-sample")) as? [String: Any])
        plain.removeValue(forKey: "rate_limits")
        let base = try JSONSerialization.data(withJSONObject: plain)
        try write("a", base, in: dir, at: now)
        #expect(await reader.scan(now: now).limits == nil)        // the first sight is not a reply
        #expect(await reader.scan(now: now.addingTimeInterval(1)).limits == nil)   // unchanged: kept, not a reply
        try write("a", try replied(base, extraTokens: 50), in: dir, at: now.addingTimeInterval(2))
        let st = await reader.scan(now: now.addingTimeInterval(2))
        #expect(st.limits?.planless == true)
        #expect(st.limits?.asOf == now.addingTimeInterval(2))
    }

    @Test func pacerScansAtOnceThenFoldsABurstIntoOneTrailingScan() {
        var p = FeedPacer()
        let t = Date(timeIntervalSince1970: 1_000_000)
        #expect(p.event(now: t) == .scanNow)
        p.scanned(at: t)
        #expect(p.event(now: t.addingTimeInterval(0.1)) == .scanAt(t.addingTimeInterval(FeedPacer.gap)))
        #expect(p.event(now: t.addingTimeInterval(0.2)) == .wait)
        #expect(p.event(now: t.addingTimeInterval(0.9)) == .wait)
        // the timer scanning meanwhile does not drop the trailing scan: a write after its read still needs one
        p.scanned(at: t.addingTimeInterval(0.5))
        #expect(p.event(now: t.addingTimeInterval(0.95)) == .wait)
        p.scanned(at: t.addingTimeInterval(FeedPacer.gap), trailing: true)
        // an event just after the trailing scan sets the next one; after a quiet gap the next event scans at once
        #expect(p.event(now: t.addingTimeInterval(FeedPacer.gap + 0.1)) == .scanAt(t.addingTimeInterval(2 * FeedPacer.gap)))
        p.scanned(at: t.addingTimeInterval(2 * FeedPacer.gap), trailing: true)
        #expect(p.event(now: t.addingTimeInterval(5)) == .scanNow)
    }

    /// Events that come before the scan task of the first one runs: one scans now, the rest fold into the trailing scan.
    @Test func eventsBeforeTheFirstScanRunsScanOnlyOnce() {
        var p = FeedPacer()
        let t = Date(timeIntervalSince1970: 1_000_000)
        #expect(p.event(now: t) == .scanNow)
        #expect(p.event(now: t.addingTimeInterval(0.01)) == .scanAt(t.addingTimeInterval(FeedPacer.gap)))
        #expect(p.event(now: t.addingTimeInterval(0.02)) == .wait)
        p.scanned(at: t.addingTimeInterval(0.03))   // the task of the first event runs now
        #expect(p.event(now: t.addingTimeInterval(0.04)) == .wait)
    }

    @Test func pacerTreatsAClockStepBackAsQuiet() {
        var p = FeedPacer()
        let t = Date(timeIntervalSince1970: 1_000_000)
        p.scanned(at: t)
        #expect(p.event(now: t.addingTimeInterval(-30)) == .scanNow)
    }

    @Test func liveSessionCacheReadsLikeAFreshReadAndParsesOnlyChanges() throws {
        let folder = TestTemp.root.appendingPathComponent("tokenpanda-live-\(UUID().uuidString)", isDirectory: true)
        let dir = folder.appendingPathComponent("sessions", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let me = getpid()
        func put(_ name: String?) throws {
            var d: [String: Any] = ["pid": Int(me), "sessionId": "3f1a9c2e-0000-4000-8000-000000000001", "cwd": "/tmp/w",
                                    "kind": "interactive", "entrypoint": "cli"]
            if let name { d["name"] = name; d["nameSource"] = "user" }
            let tmp = dir.appendingPathComponent("x.tmp")
            try JSONSerialization.data(withJSONObject: d).write(to: tmp)
            _ = rename(tmp.path, dir.appendingPathComponent("\(me).json").path)
        }
        try put("first")
        var cache = LiveSessionCache()
        let a = cache.read(settingsFolders: [folder])
        #expect(a == LiveSession.read(settingsFolders: [folder]))
        #expect(a.first?.name == "first")
        #expect(cache.parseCount == 1)
        _ = cache.read(settingsFolders: [folder])
        #expect(cache.parseCount == 1)
        try put("renamed")   // /rename writes the file again
        #expect(cache.read(settingsFolders: [folder]).first?.name == "renamed")
        #expect(cache.parseCount == 2)
        try FileManager.default.removeItem(at: dir.appendingPathComponent("\(me).json"))
        #expect(cache.read(settingsFolders: [folder]).isEmpty)
    }

    /// Every path of the cached read against a fresh read: sessions in several folders, a folder without sessions, a pid
    /// in two folders (the first running one counts), an unparsable file kept as such, a link parsed on each pass and
    /// never kept, a file that is not .json, a session that does not run, and a file whose time alone changed.
    @Test func liveSessionCacheMatchesAFreshReadOnEveryPath() throws {
        let fm = FileManager.default
        let root = TestTemp.root.appendingPathComponent("tokenpanda-live-paths-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: root) }
        let a = root.appendingPathComponent("a", isDirectory: true), b = root.appendingPathComponent("b", isDirectory: true)
        let none = root.appendingPathComponent("none", isDirectory: true)
        for f in [a, b] { try fm.createDirectory(at: f.appendingPathComponent("sessions"), withIntermediateDirectories: true) }
        try fm.createDirectory(at: none, withIntermediateDirectories: true)
        let t = Date(timeIntervalSince1970: 1_800_000_000)
        func sid(_ n: Int) -> String { "3f1a9c2e-0000-4000-8000-\(String(format: "%012d", n))" }
        func put(_ folder: URL, _ file: String, _ body: Data, at time: Date) throws {
            let url = folder.appendingPathComponent("sessions/\(file)")
            let tmp = folder.appendingPathComponent("sessions/x.tmp")
            try body.write(to: tmp)
            try fm.setAttributes([.modificationDate: time], ofItemAtPath: tmp.path)
            _ = rename(tmp.path, url.path)
        }
        func session(_ pid: Int, _ n: Int) throws -> Data {
            try JSONSerialization.data(withJSONObject: ["pid": pid, "sessionId": sid(n), "cwd": "/w/\(n)",
                                                        "kind": "interactive", "entrypoint": "cli"])
        }
        try put(a, "100.json", session(100, 1), at: t)
        try put(a, "200.json", session(200, 2), at: t.addingTimeInterval(1))
        try put(a, "500.json", session(500, 5), at: t)           // does not run here; the same pid in b does
        try put(a, "bad.json", Data("not json".utf8), at: t)
        try put(a, "note.txt", session(700, 7), at: t)           // not a session file
        try fm.createSymbolicLink(at: a.appendingPathComponent("sessions/link.json"),
                                  withDestinationURL: a.appendingPathComponent("sessions/100.json"))
        try put(b, "100.json", session(100, 3), at: t)           // the pid a already gave
        try put(b, "300.json", session(300, 4), at: t)           // does not run
        try put(b, "500.json", session(500, 6), at: t.addingTimeInterval(2))
        let folders = [a, none, b]
        var asked: [String: Date?] = [:]
        let running: RunningCheck = { s, written in
            asked[s.sessionId] = written
            return s.sessionId != sid(5) && s.pid != 300
        }
        func ids(_ list: [LiveSession]) -> [String] { list.map(\.sessionId) }
        var cache = LiveSessionCache()
        let first = cache.read(settingsFolders: folders, running: running)
        #expect(first == LiveSession.read(settingsFolders: folders, running: running))
        #expect(Set(ids(Array(first.prefix(2)))) == [sid(1), sid(2)])
        #expect(ids(Array(first.dropFirst(2))) == [sid(6)])
        #expect(first.map(\.settingsFolder) == [a.path, a.path, b.path])
        #expect(first.first { $0.pid == 200 }?.folder == "/w/2")
        #expect(cache.parseCount == 8)                          // five in a, three in b
        #expect(asked[sid(2)] == t.addingTimeInterval(1) && asked[sid(6)] == t.addingTimeInterval(2))
        #expect(asked[sid(3)] == nil)                           // a pid already read is not asked again
        // nothing changed: only the link is parsed again, the unparsable file stays unparsable
        #expect(cache.read(settingsFolders: folders, running: running) == first)
        #expect(cache.parseCount == 9)
        // none runs: nothing is read, nothing parsed but the link
        #expect(cache.read(settingsFolders: folders, running: { _, _ in false }).isEmpty)
        #expect(cache.parseCount == 10)
        // the unparsable file is written as a session; 200.json's time alone moves
        try put(a, "bad.json", session(600, 8), at: t)
        try fm.setAttributes([.modificationDate: t.addingTimeInterval(60)], ofItemAtPath: a.appendingPathComponent("sessions/200.json").path)
        let next = cache.read(settingsFolders: folders, running: running)
        #expect(next == LiveSession.read(settingsFolders: folders, running: running))
        #expect(Set(ids(next)) == [sid(1), sid(2), sid(8), sid(6)])
        #expect(cache.parseCount == 13)
        #expect(asked[sid(2)] == t.addingTimeInterval(60))
        // a removed file is gone, and written again it is parsed again
        try fm.removeItem(at: b.appendingPathComponent("sessions/500.json"))
        #expect(ids(cache.read(settingsFolders: folders, running: running)).contains(sid(6)) == false)
        #expect(cache.parseCount == 14)
        try put(b, "500.json", session(500, 6), at: t.addingTimeInterval(2))
        #expect(ids(cache.read(settingsFolders: folders, running: running)).last == sid(6))
        #expect(cache.parseCount == 16)
    }

    /// Audit R8-1: each part of the stamp counts alone. A file rewritten in place (same file number, same time, other
    /// size) and a file replaced by one of the same size (other file number, same time) are each parsed again; a link's
    /// own time, not its target's, goes to the running check.
    @Test func eachPartOfTheStampAloneForcesAParseAndALinkHandsItsOwnTime() throws {
        let fm = FileManager.default
        let root = TestTemp.root.appendingPathComponent("tokenpanda-live-stamp-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: root) }
        let dir = root.appendingPathComponent("sessions", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let t = Date(timeIntervalSince1970: 1_800_000_000)
        func sid(_ n: Int) -> String { "3f1a9c2e-0000-4000-8000-\(String(format: "%012d", n))" }
        func body(_ pid: Int, _ n: Int, _ cwd: String) throws -> Data {
            try JSONSerialization.data(withJSONObject: ["pid": pid, "sessionId": sid(n), "cwd": cwd,
                                                        "kind": "interactive", "entrypoint": "cli"])
        }
        let file = dir.appendingPathComponent("100.json")
        try body(100, 1, "/w/one").write(to: file)
        try fm.setAttributes([.modificationDate: t], ofItemAtPath: file.path)
        var asked: [String: Date] = [:]
        var askedNil: Set<String> = []
        let running: RunningCheck = { s, written in
            if let written { asked[s.sessionId] = written } else { askedNil.insert(s.sessionId) }
            return true
        }
        var cache = LiveSessionCache()
        #expect(cache.read(settingsFolders: [root], running: running).first?.folder == "/w/one")
        #expect(cache.parseCount == 1)
        // rewritten in place: same file number, time set back, other size
        try body(100, 1, "/w/in-place-longer").write(to: file)
        try fm.setAttributes([.modificationDate: t], ofItemAtPath: file.path)
        #expect(cache.read(settingsFolders: [root], running: running).first?.folder == "/w/in-place-longer")
        #expect(cache.parseCount == 2)
        // replaced by a file of the same size through a rename, time set back: other file number
        let tmp = dir.appendingPathComponent("x.tmp")
        try body(100, 1, "/w/swapped-in-plac").write(to: tmp)
        try fm.setAttributes([.modificationDate: t], ofItemAtPath: tmp.path)
        let sizeBefore = (try fm.attributesOfItem(atPath: file.path))[.size] as? NSNumber
        let sizeTmp = (try fm.attributesOfItem(atPath: tmp.path))[.size] as? NSNumber
        #expect(sizeBefore == sizeTmp)
        _ = rename(tmp.path, file.path)
        #expect(cache.read(settingsFolders: [root], running: running).first?.folder == "/w/swapped-in-plac")
        #expect(cache.parseCount == 3)
        // a link: its own time goes to the running check, never nil and not its target's
        let target = root.appendingPathComponent("target.dat")
        try body(300, 3, "/w/linked").write(to: target)
        try fm.setAttributes([.modificationDate: t], ofItemAtPath: target.path)
        try fm.createSymbolicLink(at: dir.appendingPathComponent("link.json"), withDestinationURL: target)
        let linkTime = (try fm.attributesOfItem(atPath: dir.appendingPathComponent("link.json").path))[.modificationDate] as? Date
        #expect(linkTime != nil && linkTime != t)
        _ = cache.read(settingsFolders: [root], running: running)
        #expect(askedNil.isEmpty)
        #expect(asked[sid(3)] == linkTime)
    }

    /// The feed watch: a write is an event; after the folder is deleted and made again (the hook script makes it), a write
    /// in the new folder is still one. The watch never makes the folder itself (0.1.16).
    /// Audit F-14: with no folder for good (before Install, after Remove) the tries thin out to one a minute.
    @Test func aMissingFolderIsTriedLessAndLessOften() {
        let gaps = (0..<9).map { FolderWatch.delay(misses: $0, retry: 1, maxRetry: 60) }
        #expect(gaps == [1, 2, 4, 8, 16, 32, 60, 60, 60])
        #expect(FolderWatch.delay(misses: 1000, retry: 1, maxRetry: 60) == 60)
        #expect(FolderWatch.delay(misses: -1, retry: 1, maxRetry: 60) == 1)
    }

    @Test func theFolderWatchSurvivesTheFolderBeingDeletedAndMadeAgain() async throws {
        let fm = FileManager.default
        let dir = TestTemp.root.appendingPathComponent("tokenpanda-watch-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }
        let count = Counter()
        let w = FolderWatch(path: dir.path, queue: DispatchQueue(label: "test.watch"), retry: 0.05) { count.add() }
        // each wait is by the clock, against what the first start and the first event took on this machine in this run:
        // a busy CI runner missed a wait of 100 tries of 20 ms (run 47795610174), spec 25.58
        func until(_ limit: TimeInterval, _ ok: () -> Bool) async -> Bool {
            let end = Date().addingTimeInterval(limit)
            while !ok(), Date() < end { try? await Task.sleep(for: .milliseconds(10)) }
            return ok()
        }
        let t0 = Date()
        w.start()
        defer { w.stop() }
        #expect(await until(60) { w.state.watching })
        let started = Date().timeIntervalSince(t0)
        let t1 = Date()
        try Data("1".utf8).write(to: dir.appendingPathComponent("a.json"))
        #expect(await until(60) { count.value > 0 })
        let limit = max(5, 50 * max(started, Date().timeIntervalSince(t1)))
        try fm.removeItem(at: dir)
        #expect(await until(limit) { !w.state.watching })
        try? await Task.sleep(for: .milliseconds(200))   // four retries of the watch
        #expect(!fm.fileExists(atPath: dir.path))     // not made by the watch
        #expect(!w.state.watching)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        #expect(await until(limit) { w.state.watching && w.state.restarts == 1 })
        let before = count.value
        try Data("2".utf8).write(to: dir.appendingPathComponent("b.json"))
        #expect(await until(limit) { count.value > before })
        // a rename takes the folder away as well
        #expect(FolderWatch.restarts(on: .rename) && FolderWatch.restarts(on: [.write, .delete]) && !FolderWatch.restarts(on: .write))
    }
}

/// A thread safe count for the watch test.
final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var n = 0
    func add() { lock.lock(); n += 1; lock.unlock() }
    var value: Int { lock.lock(); defer { lock.unlock() }; return n }
}
