// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Testing
import Foundation
@testable import Transcripts

/// The start with and without the transcript cache, at a heavy month (spec 25.79): a throwaway home written by
/// scripts/transcript-load.py (TP_CACHE_BENCH_HOME), the cache in a folder of the run (TP_CACHE_BENCH_DIR). Prints wall
/// and CPU time of a full read, of the first pass that also writes the cache, and of a start from the cache, and checks
/// that the start gives the full read's records. Runs only when both are set, so an ordinary `swift test` skips it.
struct TranscriptCacheBenchTests {
    static let env = ProcessInfo.processInfo.environment

    static func cpu() -> Double {
        var ru = rusage(); getrusage(RUSAGE_SELF, &ru)
        return Double(ru.ru_utime.tv_sec) + Double(ru.ru_utime.tv_usec) / 1e6 + Double(ru.ru_stime.tv_sec) + Double(ru.ru_stime.tv_usec) / 1e6
    }

    static func timed(_ body: () async -> TranscriptStore.Result) async -> (TranscriptStore.Result, Double, Double) {
        let w = Date(), c = cpu()
        let r = await body()
        return (r, Date().timeIntervalSince(w), cpu() - c)
    }

    @Test(.enabled(if: env["TP_CACHE_BENCH_HOME"] != nil && env["TP_CACHE_BENCH_DIR"] != nil))
    func aStartFromTheCacheAgainstAFullRead() async throws {
        let home = URL(fileURLWithPath: try #require(Self.env["TP_CACHE_BENCH_HOME"]), isDirectory: true)
        let dir = URL(fileURLWithPath: try #require(Self.env["TP_CACHE_BENCH_DIR"]), isDirectory: true)
        let roots = [home.appendingPathComponent(".claude/projects", isDirectory: true)]
        let url = dir.appendingPathComponent("transcripts.cache")
        try? FileManager.default.removeItem(at: url)
        let cache = TranscriptCache(url: url) { u, d in try d.write(to: u) }
        let now = Date()
        let (full, fw, fc) = await Self.timed { await TranscriptStore(roots: roots).refresh(now: now) }
        let (first, pw, pc) = await Self.timed { await TranscriptStore(roots: roots, cache: cache).refresh(now: now) }
        let size = ((try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? Int) ?? 0
        let starter = TranscriptStore(roots: roots, cache: cache)
        let (start, sw, sc) = await Self.timed { await starter.refresh(now: now) }
        // a later write of the cache, as every five minutes while records come in: encode and write
        let w0 = Date(), c0 = Self.cpu()
        try await starter.cacheData().write(to: url)
        let (ww, wc) = (Date().timeIntervalSince(w0), Self.cpu() - c0)
        #expect(first.records == full.records && start.records == full.records)
        print(String(format: "transcript cache bench: %d files, %d records; full read %.3f s wall %.3f s cpu; "
                     + "first pass with cache write %.3f s wall %.3f s cpu; cache %d bytes; start from cache %.3f s wall %.3f s cpu; "
                     + "a later cache write %.3f s wall %.3f s cpu",
                     full.fileCount, full.records.count, fw, fc, pw, pc, size, sw, sc, ww, wc))
    }
}
