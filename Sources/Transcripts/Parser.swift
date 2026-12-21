// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Foundation
import Prices

/// One assistant message, with only the fields the app keeps. The rest of the line is dropped at decode time.
public struct UsageRecord: Sendable, Equatable {
    public var timestamp: Date
    public var model: String
    public var project: String       // the display name: the working directory's last path segment
    public var session: String
    public var isAgent: Bool
    public var usage: Usage
    public init(timestamp: Date, model: String, project: String, session: String, isAgent: Bool, usage: Usage) {
        self.timestamp = timestamp; self.model = model; self.project = project; self.session = session; self.isAgent = isAgent; self.usage = usage
    }
}

struct RawLine: Decodable {
    var type: String?
    var timestamp: String?
    var isSidechain: Bool?
    var sessionId: String?
    var requestId: String?
    var cwd: String?
    var message: RawMessage?
}
struct RawMessage: Decodable {
    var id: String?
    var model: String?
    var usage: RawUsage?
}
struct RawUsage: Decodable {
    var input_tokens: Int?
    var output_tokens: Int?
    var cache_read_input_tokens: Int?
    var cache_creation_input_tokens: Int?
    var cache_creation: RawCacheCreation?
}
struct RawCacheCreation: Decodable {
    var ephemeral_5m_input_tokens: Int?
    var ephemeral_1h_input_tokens: Int?
}

public enum TranscriptParser {
    // nonisolated(unsafe): ISO8601DateFormatter is not marked Sendable; both are set up once here and then only read by
    // date(from:)
    nonisolated(unsafe) static let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f
    }()
    nonisolated(unsafe) static let isoPlain: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime]; return f
    }()

    public struct Parsed: Sendable, Equatable {
        public var messageId: String
        public var record: UsageRecord
    }

    /// The largest token count one message is taken to carry.
    public static let maxCount = 1 << 40

    /// Decodes one line. Returns nil for anything that is not an assistant line with a usage object,
    /// for a synthetic model, and for a line that cannot be read. Any change to what it returns needs
    /// CacheFormat.version raised (TranscriptParserPinTests, code review R9-5).
    public static func parse(line: Data, file: TranscriptFile) -> Parsed? {
        guard let raw = try? JSONDecoder().decode(RawLine.self, from: line) else { return nil }
        guard raw.type == "assistant", let m = raw.message, let id = m.id, let model = m.model, model != "<synthetic>",
              let u = m.usage, let ts = raw.timestamp else { return nil }
        guard let date = iso.date(from: ts) ?? isoPlain.date(from: ts) else { return nil }
        // a count no message can have (negative, or past about a trillion) marks a broken line: skipped, not summed
        let counts = [u.input_tokens, u.output_tokens, u.cache_read_input_tokens, u.cache_creation_input_tokens,
                      u.cache_creation?.ephemeral_5m_input_tokens, u.cache_creation?.ephemeral_1h_input_tokens].compactMap { $0 }
        guard counts.allSatisfy({ $0 >= 0 && $0 <= maxCount }) else { return nil }
        let project = raw.cwd.map { ($0 as NSString).lastPathComponent } ?? TranscriptLocator.projectName(fromFolder: file.projectFolder)
        let usage = Usage(input: u.input_tokens ?? 0, output: u.output_tokens ?? 0, cacheRead: u.cache_read_input_tokens ?? 0,
                          cacheWrite: u.cache_creation_input_tokens ?? 0,
                          cacheWrite5m: u.cache_creation?.ephemeral_5m_input_tokens, cacheWrite1h: u.cache_creation?.ephemeral_1h_input_tokens)
        let rec = UsageRecord(timestamp: date, model: native(model), project: native(project), session: native(raw.sessionId ?? file.sessionId),
                              isAgent: file.isAgent || (raw.isSidechain ?? false), usage: usage)
        return Parsed(messageId: id, record: rec)
    }

    /// The text as a plain Swift string in UTF-8. A name from a path (lastPathComponent) stays a bridged NSString, and every
    /// dictionary lookup of a summary pass then normalised it again: most of a pass on a month of records (0.1.18).
    static func native(_ s: String) -> String {
        var t = s
        t.makeContiguousUTF8()
        return t
    }

    /// A cheap test before decoding: only assistant lines are worth a decode.
    static let assistantMarker = Data("\"type\":\"assistant\"".utf8)
    static let assistantMarkerSpaced = Data("\"type\": \"assistant\"".utf8)
    public static func looksLikeAssistant(_ line: Data) -> Bool {
        line.range(of: assistantMarker) != nil || line.range(of: assistantMarkerSpaced) != nil
    }
}
