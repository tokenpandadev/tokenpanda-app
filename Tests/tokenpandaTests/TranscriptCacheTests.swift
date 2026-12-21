// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Testing
import Foundation
import CryptoKit
import Prices
@testable import Transcripts

/// The transcript cache (0.1.21, spec 25.79): a start from the cache gives exactly the records, and so the totals, of a
/// full read of the same files, in every case: unchanged, grown, cut, replaced, rewritten in place, deleted, new, a long
/// line skipped across starts, a broken cache, a cache of another version. Files only under TestTemp.root.
struct TranscriptCacheTests {
    let fm = FileManager.default
    let now = Date(timeIntervalSinceReferenceDate: 820_000_000)   // 2026-12-26, fixed: no test reads the clock

    nonisolated(unsafe) static let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f
    }()

    /// One assistant line; `blocks` writes it that many times, as Claude Code writes one line per content block.
    func line(_ id: String, minutesAgo: Int, model: String = "claude-opus-5-5", input: Int = 100, w5: Int? = 30,
              sidechain: Bool = false) -> String {
        let ts = Self.iso.string(from: now.addingTimeInterval(-Double(minutesAgo) * 60))
        let split = w5.map { #","cache_creation":{"ephemeral_5m_input_tokens":\#($0),"ephemeral_1h_input_tokens":0}"# } ?? ""
        let usage = #"{"input_tokens":\#(input),"output_tokens":7,"cache_read_input_tokens":11,"cache_creation_input_tokens":30\#(split)}"#
        return #"{"type":"assistant","isSidechain":\#(sidechain),"timestamp":"\#(ts)","cwd":"/w/proj","sessionId":"s","message":{"id":"\#(id)","model":"\#(model)","usage":\#(usage)}}"#
    }

    struct Tree {
        var root: URL
        var cache: URL
        var a: URL      // a session, its last line not finished yet
        var b: URL      // a subagent file of it
        var c: URL      // a copy in another project that repeats one reply of a
    }

    func tree() throws -> Tree {
        let base = TestTemp.root.appendingPathComponent("tcache-\(UUID().uuidString)", isDirectory: true)
        let root = base.appendingPathComponent("projects", isDirectory: true)
        let p1 = root.appendingPathComponent("-w-proj", isDirectory: true), p2 = root.appendingPathComponent("-w-copy", isDirectory: true)
        let sub = p1.appendingPathComponent("s1/subagents", isDirectory: true)
        for d in [p2, sub] { try fm.createDirectory(at: d, withIntermediateDirectories: true) }
        let a = p1.appendingPathComponent("s1.jsonl"), b = sub.appendingPathComponent("agent-x.jsonl"), c = p2.appendingPathComponent("s2.jsonl")
        let aText = [line("m1", minutesAgo: 600), line("m1", minutesAgo: 600), line("m2", minutesAgo: 300, model: "claude-haiku-4-5", w5: nil),
                     #"{"type":"user","message":{"content":"hi"}}"#, line("m3", minutesAgo: 9000)].joined(separator: "\n") + "\n"
            + String(line("m4", minutesAgo: 5).prefix(60))   // a line Claude Code is still writing
        try Data(aText.utf8).write(to: a)
        try Data((line("x1", minutesAgo: 20, sidechain: true) + "\n").utf8).write(to: b)
        try Data((line("m2", minutesAgo: 300) + "\n" + line("c1", minutesAgo: 50_000) + "\n").utf8).write(to: c)
        return Tree(root: root, cache: base.appendingPathComponent("data/transcripts.cache"), a: a, b: b, c: c)
    }

    /// A store over the tree's root, with the cache or without.
    func store(_ t: Tree, cached: Bool, writes: WriteLog? = nil) -> TranscriptStore {
        guard cached else { return TranscriptStore(roots: [t.root]) }
        let log = writes ?? WriteLog()
        return TranscriptStore(roots: [t.root], cache: TranscriptCache(url: t.cache) { url, data in
            log.add(url)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: url)
        })
    }

    final class WriteLog: @unchecked Sendable {
        private let lock = NSLock()
        private var urls: [URL] = []
        func add(_ u: URL) { lock.lock(); urls.append(u); lock.unlock() }
        var count: Int { lock.lock(); defer { lock.unlock() }; return urls.count }
    }

    /// A start from the cache against a full read of the same files now: the same records in the same order, the same
    /// summary; and how many files came from the cache.
    func startEqualsAFullRead(_ t: Tree, maxLine: Int = TranscriptStore.maxLine, chunk: Int = 1 << 20) async -> Int {
        let cached = store(t, cached: true)
        let fromCache = await cached.refresh(now: now, chunk: chunk, maxLine: maxLine)
        let full = await store(t, cached: false).refresh(now: now, chunk: chunk, maxLine: maxLine)
        #expect(fromCache.records == full.records)
        #expect(fromCache.fileCount == full.fileCount)
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        #expect(Aggregator.summarize(fromCache.records, now: now, calendar: cal) == Aggregator.summarize(full.records, now: now, calendar: cal))
        return await cached.cacheSeeded
    }

    /// The first start reads everything and writes the cache.
    func primed(_ t: Tree, maxLine: Int = TranscriptStore.maxLine, chunk: Int = 1 << 20) async throws {
        let first = store(t, cached: true)
        let r = await first.refresh(now: now, chunk: chunk, maxLine: maxLine)
        #expect(r.records.count == 5)   // m1, m2, m3 of a; x1 of b; c1 of c (m2 counted once); none of the cut line
        #expect(await first.cacheSeeded == 0)
        #expect(fm.fileExists(atPath: t.cache.path))
    }

    @Test func anUnchangedTreeStartsFromTheCacheWithTheSameRecords() async throws {
        let t = try tree()
        try await primed(t)
        #expect(await startEqualsAFullRead(t) == 3)
    }

    @Test func aGrownFileIsReadOnFromItsPlace() async throws {
        let t = try tree()
        try await primed(t)
        // the cut line is finished, new replies come, one repeats an earlier block, one repeats a reply of the copy
        let h = try FileHandle(forWritingTo: t.a)
        try h.seekToEnd()
        let rest = String(line("m4", minutesAgo: 5).dropFirst(60)) + "\n" + line("m4", minutesAgo: 5) + "\n" + line("m5", minutesAgo: 1) + "\n"
            + line("c1", minutesAgo: 50_000) + "\n"
        try h.write(contentsOf: Data(rest.utf8))
        try h.close()
        #expect(await startEqualsAFullRead(t) == 3)
    }

    @Test func aCutFileIsReadFromTheStart() async throws {
        let t = try tree()
        try await primed(t)
        let h = try FileHandle(forWritingTo: t.a)
        try h.truncate(atOffset: 40)   // the same file, shorter than the cached read position
        try h.close()
        try Data((line("n1", minutesAgo: 2) + "\n").utf8).write(to: t.b)   // b replaced by a shorter file
        #expect(await startEqualsAFullRead(t) == 1)   // only c
    }

    @Test func aReplacedOrRewrittenFileIsReadFromTheStart() async throws {
        let t = try tree()
        try await primed(t)
        // a: a new file under the same name (a new inode), longer than before
        let bigger = (try String(contentsOf: t.a, encoding: .utf8)) + "\n" + line("r1", minutesAgo: 3) + "\n"
        try fm.removeItem(at: t.a)
        try Data(bigger.replacingOccurrences(of: "\"m2\"", with: "\"r2\"").utf8).write(to: t.a)
        // b: rewritten in place, same inode, same length and more, other bytes before the read position
        let before = try Data(contentsOf: t.b)
        let h = try FileHandle(forWritingTo: t.b)
        try h.seek(toOffset: 0)
        let other = line("x9", minutesAgo: 20, sidechain: true) + "\n" + line("x8", minutesAgo: 4) + "\n"
        #expect(other.utf8.count >= before.count)
        try h.write(contentsOf: Data(other.utf8))
        try h.close()
        #expect(await startEqualsAFullRead(t) == 1)   // only c
    }

    @Test func aDeletedFileGoesAndANewFileIsReadWhole() async throws {
        let t = try tree()
        try await primed(t)
        try fm.removeItem(at: t.c)
        let d = t.root.appendingPathComponent("-w-proj/s3.jsonl")
        try Data((line("d1", minutesAgo: 8) + "\n" + line("m1", minutesAgo: 600) + "\n").utf8).write(to: d)
        #expect(await startEqualsAFullRead(t) == 2)   // a and b
    }

    @Test func aLongLineSkippedAcrossStartsStaysSkipped() async throws {
        let t = try tree()
        // a line past the limit, not finished when the cache is written: its rest, read alone, would be a reply
        let h = try FileHandle(forWritingTo: t.b)
        try h.seekToEnd()
        try h.write(contentsOf: Data(String(repeating: "x", count: 700).utf8))
        try h.close()
        try await primed(t, maxLine: 600, chunk: 64)
        let h2 = try FileHandle(forWritingTo: t.b)
        try h2.seekToEnd()
        try h2.write(contentsOf: Data((line("x7", minutesAgo: 3) + "\n" + line("x2", minutesAgo: 2) + "\n").utf8))
        try h2.close()
        #expect(await startEqualsAFullRead(t, maxLine: 600, chunk: 64) == 3)
        let ids = await store(t, cached: false).refresh(now: now, chunk: 64, maxLine: 600).records.count
        #expect(ids == 6)   // x2 counted, x7 skipped with its long line
    }

    @Test func aBrokenCacheOrOneOfAnotherVersionIsReadAsNone() async throws {
        let t = try tree()
        try await primed(t)
        let good = try Data(contentsOf: t.cache)
        // a byte changed in the middle, the file cut short, garbage, an empty file
        var flipped = good; flipped[good.count / 2] ^= 0x40
        for bad in [flipped, good.prefix(good.count - 9), Data("not a cache".utf8), Data()] {
            try bad.write(to: t.cache)
            #expect(await startEqualsAFullRead(t) == 0)
        }
        // a whole, checked file of another format version
        var body = [UInt8](good.prefix(good.count - 32))
        body[4] = UInt8(truncatingIfNeeded: CacheFormat.version + 1)
        var other = Data(body); other.append(contentsOf: Array(SHA256Digest.of(body)))
        try other.write(to: t.cache)
        #expect(await startEqualsAFullRead(t) == 0)
        // and the good one again: all three files
        try good.write(to: t.cache)
        #expect(await startEqualsAFullRead(t) == 3)
    }

    @Test func theCacheRoundTripsEveryField() {
        let r = UsageRecord(timestamp: Date(timeIntervalSinceReferenceDate: 812_345_678.123_456_7), model: "claude-opus-5-5",
                            project: "Ünïcode proj", session: "s-1", isAgent: true,
                            usage: Usage(input: Int.max, output: 0, cacheRead: 3, cacheWrite: 4, cacheWrite5m: nil, cacheWrite1h: 0))
        let r2 = UsageRecord(timestamp: Date(timeIntervalSinceReferenceDate: -1), model: "m", project: "p", session: "s-1",
                             isAgent: false, usage: Usage(input: 1, output: 2, cacheRead: 3, cacheWrite: 4, cacheWrite5m: 5, cacheWrite1h: nil))
        let e = CacheFormat.Entry(path: "/a b/c.jsonl", device: .max, inode: 42, offset: 1 << 40, skipping: true,
                                  digest: Array(repeating: 7, count: 32), ids: ["msg_1", "msg_2"], records: [r, r2])
        #expect(CacheFormat.decode(CacheFormat.encode([e, e])) == [e, e])
        #expect(CacheFormat.decode(CacheFormat.encode([])) == [])
    }

    @Test func theCacheIsWrittenAfterTheFirstPassThenAtMostEveryFiveMinutes() async throws {
        let t = try tree()
        let log = WriteLog()
        let s = store(t, cached: true, writes: log)
        _ = await s.refresh(now: now)
        #expect(log.count == 1)
        _ = await s.refresh(now: now.addingTimeInterval(10))   // nothing moved
        #expect(log.count == 1)
        try Data((try String(contentsOf: t.b, encoding: .utf8) + line("x3", minutesAgo: 1) + "\n").utf8).write(to: t.b)
        _ = await s.refresh(now: now.addingTimeInterval(20))   // a record came, but the last write is 20 s old
        #expect(log.count == 1)
        _ = await s.refresh(now: now.addingTimeInterval(320))
        #expect(log.count == 2)
    }

    /// F-134: a FIFO (or anything but a regular file) at the cache's path is read as no cache at once; opening it
    /// used to wait for a writer, which held the first transcript pass.
    @Test func aFifoAtTheCachePathIsReadAsNoneWithoutWaiting() throws {
        let dir = TestTemp.root.appendingPathComponent("tcache-fifo-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let fifo = dir.appendingPathComponent("transcripts.cache")
        #expect(mkfifo(fifo.path, 0o600) == 0)
        let done = DispatchSemaphore(value: 0)
        let result = Box()
        Thread.detachNewThread {
            result.value = TranscriptStore.readCache(fifo)
            done.signal()
        }
        let timedOut = done.wait(timeout: .now() + 2) == .timedOut
        #expect(!timedOut, "readCache waited on the FIFO")
        if timedOut {   // let the blocked open go: a writer on the other end
            let w = open(fifo.path, O_WRONLY | O_NONBLOCK)
            if w >= 0 { close(w) }
            _ = done.wait(timeout: .now() + 2)
        }
        #expect(result.value == nil)
        let folder = dir.appendingPathComponent("folder", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        #expect(TranscriptStore.readCache(folder) == nil)
    }

    final class Box: @unchecked Sendable { var value: Data? }

    /// R9-7: the privacy page names every field CacheFormat.encode writes, each in the page's words, and keeps saying
    /// no transcript text is stored. A field added to the encoder goes on this list and onto the page.
    @Test func thePrivacyPageNamesEveryFieldTheCacheHolds() throws {
        let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let page = try String(contentsOf: repo.appendingPathComponent("docs/privacy.html"), encoding: .utf8)
        let start = try #require(page.range(of: "dev.tokenpanda.app/transcripts.cache</code>"))
        let end = try #require(page.range(of: "</li>", range: start.upperBound..<page.endIndex))
        let item = String(page[start.upperBound..<end.lowerBound])
        let fields = [
            "format mark", "version number", "checksum of the file itself",             // magic, version, trailer
            "its path", "its device and inode numbers", "the read position",            // path, device, inode, offset
            "whether a line too long to read was being skipped",                       // skipping
            "SHA-256 checksum of the part read",                                        // digest
            "message id", "time", "model", "project name", "session id", "whether it came from a subagent",
            "six token counts", "input", "output", "cache read", "cache write", "for 5 minutes and for 1 hour",
            "Never a prompt, a reply or any other text from the transcripts",
        ]
        for f in fields { #expect(item.contains(f), "privacy page, transcripts.cache: \(f)") }
    }
}

/// SHA-256 of bytes, for a test that writes a cache of another version with a valid checksum.
enum SHA256Digest {
    static func of(_ bytes: [UInt8]) -> SHA256.Digest { SHA256.hash(data: bytes) }
}
