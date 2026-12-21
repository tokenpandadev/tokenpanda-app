// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Testing
import Foundation
import Transcripts
@testable import tokenpanda

extension AppSuite {
    /// The Controller keeps the transcript cache in its data folder, owner only (spec 25.79, 25.71), writes nothing else
    /// for it, and a second Controller over the same home starts from it with the same figures.
    @Suite @MainActor struct AppTranscriptCacheTests {
        /// Every path under a folder, with its kind and mode.
        static func listing(_ root: URL) -> [String: Int] {
            var out: [String: Int] = [:]
            let fm = FileManager.default
            guard let e = fm.enumerator(atPath: root.path) else { return out }
            while let p = e.nextObject() as? String {
                out[p] = (try? fm.attributesOfItem(atPath: root.appendingPathComponent(p).path))?[.posixPermissions] as? Int ?? -1
            }
            return out
        }

        @Test func theCacheIsWrittenOwnerOnlyIntoTheDataFolderAndOnlyThere() async throws {
            try await Rig.with { rig in
                let project = rig.claude.appendingPathComponent("projects/-w-proj", isDirectory: true)
                try FileManager.default.createDirectory(at: project, withIntermediateDirectories: true)
                let ts = ISO8601DateFormatter().string(from: Date().addingTimeInterval(-600))
                let text = #"{"type":"assistant","timestamp":"\#(ts)","cwd":"/w/proj","sessionId":"s","message":{"id":"m1","model":"claude-opus-5-5","usage":{"input_tokens":40,"output_tokens":2}}}"# + "\n"
                try Data(text.utf8).write(to: project.appendingPathComponent("s.jsonl"))
                Settings.register()
                let before = Self.listing(rig.root)
                let c = rig.controller()
                await c.transcriptPass()
                let file = rig.data.appendingPathComponent("transcripts.cache")
                #expect(c.places.transcriptCacheFile == file)
                let after = Self.listing(rig.root)
                let added = Set(after.keys).subtracting(before.keys)
                #expect(added == ["data/transcripts.cache"])
                #expect(after["data/transcripts.cache"] == 0o600)
                #expect(after["data"] == 0o700)
                for (p, m) in before where p != "data" { #expect(after[p] == m, "\(p) changed") }   // data is made 0700
                #expect(c.tokens?.tokens30d == 42)
                // a second start over the same home: the same figures, the file taken from the cache
                let again = rig.controller()
                await again.transcriptPass()
                #expect(again.tokens == c.tokens)
            }
        }
    }
}
