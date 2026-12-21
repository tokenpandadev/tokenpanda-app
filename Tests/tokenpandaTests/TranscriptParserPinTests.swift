// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Testing
import Foundation
@testable import Transcripts

/// The parser's output pinned for a committed transcript (code review R9-5). The transcript cache keeps records parsed
/// by an earlier start and trusts them while CacheFormat.version is the same; a parser that gives other records for the
/// same bytes would leave the old ones in every cached file. If this test fails because the parser changed on purpose,
/// raise CacheFormat.version in Sources/Transcripts/Cache.swift in the same commit, then update
/// Fixtures/transcript-parse-expected.json by hand.
struct TranscriptParserPinTests {
    struct Pinned: Codable, Equatable {
        var line: Int, id: String, time: String, model: String, project: String, session: String, agent: Bool
        var input: Int, output: Int, cacheRead: Int, cacheWrite: Int, cacheWrite5m: Int?, cacheWrite1h: Int?
    }

    func fixture(_ name: String, _ ext: String) throws -> URL {
        try #require(Bundle.module.url(forResource: name, withExtension: ext, subdirectory: "Fixtures"), "\(name).\(ext)")
    }

    @Test func theParserGivesThePinnedRecordsForTheCommittedTranscript() throws {
        let url = try fixture("transcript-parse", "jsonl")
        let file = TranscriptFile(url: url, projectFolder: "-work-beta", sessionId: "file-session", isAgent: false,
                                  size: 0, modified: Date(timeIntervalSince1970: 0))
        let lines = try Data(contentsOf: url).split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: false)
        let format = ISO8601DateFormatter()
        format.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        var got: [Pinned] = []
        for (i, line) in lines.enumerated() {
            guard let p = TranscriptParser.parse(line: Data(line), file: file) else { continue }
            let r = p.record, u = r.usage
            got.append(Pinned(line: i + 1, id: p.messageId, time: format.string(from: r.timestamp), model: r.model,
                              project: r.project, session: r.session, agent: r.isAgent, input: u.input, output: u.output,
                              cacheRead: u.cacheRead, cacheWrite: u.cacheWrite, cacheWrite5m: u.cacheWrite5m,
                              cacheWrite1h: u.cacheWrite1h))
        }
        let want = try JSONDecoder().decode([Pinned].self, from: Data(contentsOf: fixture("transcript-parse-expected", "json")))
        #expect(got == want)
        #expect(lines.filter { !$0.isEmpty }.count == 12)
    }
}
