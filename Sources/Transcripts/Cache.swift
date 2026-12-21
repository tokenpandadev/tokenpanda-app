// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
// The transcript store's state kept across starts (0.1.21, VM run of the signed 0.1.21, finding 5: every start read the
// whole month again, 7.5 to 7.9 s of one core at 150,162 lines). Per transcript file: its path, device and inode, the
// read position, whether a long line was being skipped, a SHA-256 of every byte before the read position, and the
// records read from it with their message ids. Totals alone cannot stand in for the records: the windows roll with the
// clock and a reply is counted once across files. At the next start a file is taken from the cache only when it is the
// same file (path, device, inode), at least as long, and its bytes before the read position hash the same; it is then
// read on from there, exactly as the running app reads a file that grew. Anything else (a file changed, cut, replaced
// or new, a cache that is broken, of another format, or too large) is read from the start.
import Foundation
import CryptoKit
import Prices

/// Where the store keeps its state, and how a file is written there: the app hands its data folder and the owner only
/// write (0600 in the 0700 folder, spec 25.71).
public struct TranscriptCache: Sendable {
    public var url: URL
    public var write: @Sendable (URL, Data) throws -> Void
    /// The cache is written after the first pass, then at most this often while records come in.
    public var every: TimeInterval
    /// A cache file larger than this is not read: a month of heavy use is a few MB.
    public static let maxSize = 256 << 20

    public init(url: URL, every: TimeInterval = 300, write: @escaping @Sendable (URL, Data) throws -> Void) {
        self.url = url; self.every = every; self.write = write
    }
}

/// The cache file: "TPTC", the format version, the entries, and a SHA-256 of all that before it.
enum CacheFormat {
    static let magic = Array("TPTC".utf8)
    /// Moves with any change of the parser, the record or this layout: a cache of another version is read as none.
    /// TranscriptParserPinTests pins the parser's output; when it has to change, this goes up with it (R9-5).
    static let version: UInt32 = 1

    struct Entry: Equatable {
        var path: String
        var device: UInt64
        var inode: UInt64
        var offset: UInt64
        var skipping: Bool
        var digest: [UInt8]
        var ids: [String]
        var records: [UsageRecord]
    }

    static func encode(_ entries: [Entry]) -> Data {
        var w = Writer()
        w.bytes(magic); w.u32(version); w.u64(UInt64(entries.count))
        for e in entries {
            w.string(e.path); w.u64(e.device); w.u64(e.inode); w.u64(e.offset); w.u8(e.skipping ? 1 : 0)
            w.u64(UInt64(e.digest.count)); w.bytes(e.digest)
            // the names of a file's records, each once: a file is one session and a few models
            var names: [String] = [], index: [String: UInt32] = [:]
            func ref(_ s: String) -> UInt32 {
                if let i = index[s] { return i }
                let i = UInt32(names.count); names.append(s); index[s] = i; return i
            }
            let refs = e.records.map { (ref($0.model), ref($0.project), ref($0.session)) }
            w.u64(UInt64(names.count)); names.forEach { w.string($0) }
            w.u64(UInt64(e.records.count))
            for (i, r) in e.records.enumerated() {
                w.string(e.ids[i])
                w.u64(r.timestamp.timeIntervalSinceReferenceDate.bitPattern)
                w.u32(refs[i].0); w.u32(refs[i].1); w.u32(refs[i].2); w.u8(r.isAgent ? 1 : 0)
                for n in [r.usage.input, r.usage.output, r.usage.cacheRead, r.usage.cacheWrite] { w.int(n) }
                for n in [r.usage.cacheWrite5m, r.usage.cacheWrite1h] { w.u8(n == nil ? 0 : 1); w.int(n ?? 0) }
            }
        }
        var out = Data(w.out)
        out.append(contentsOf: SHA256.hash(data: out))
        return out
    }

    /// The entries, or nil for anything but a whole, unchanged file of this version.
    static func decode(_ data: Data) -> [Entry]? {
        let all = [UInt8](data)
        guard all.count > 32 else { return nil }
        let body = all[0..<(all.count - 32)]
        guard Array(SHA256.hash(data: body)) == Array(all[(all.count - 32)...]) else { return nil }
        var r = Reader(bytes: Array(body))
        guard r.bytes(4) == magic, r.u32() == version, let count = r.count() else { return nil }
        var out: [Entry] = []
        for _ in 0..<count {
            guard let e = entry(&r) else { return nil }
            out.append(e)
        }
        return r.atEnd ? out : nil
    }

    static func entry(_ r: inout Reader) -> Entry? {
        guard let path = r.string(), let device = r.u64(), let inode = r.u64(), let offset = r.u64(), let skip = r.u8(),
              let dn = r.count(), let digest = r.bytes(dn), let nn = r.count() else { return nil }
        var names: [String] = []
        for _ in 0..<nn { guard let s = r.string() else { return nil }; names.append(s) }
        guard let rn = r.count() else { return nil }
        var ids: [String] = [], records: [UsageRecord] = []
        for _ in 0..<rn {
            guard let id = r.string(), let t = r.u64(), let m = r.u32(), let p = r.u32(), let s = r.u32(),
                  let agent = r.u8(),
                  Int(m) < names.count, Int(p) < names.count, Int(s) < names.count,
                  let i = r.int(), let o = r.int(), let cr = r.int(), let cw = r.int(),
                  let f5 = r.u8(), let v5 = r.int(), let f1 = r.u8(), let v1 = r.int() else { return nil }
            let usage = Usage(input: i, output: o, cacheRead: cr, cacheWrite: cw, cacheWrite5m: f5 == 1 ? v5 : nil,
                              cacheWrite1h: f1 == 1 ? v1 : nil)
            ids.append(id)
            let at = Date(timeIntervalSinceReferenceDate: Double(bitPattern: t))
            records.append(UsageRecord(timestamp: at, model: names[Int(m)], project: names[Int(p)],
                                       session: names[Int(s)], isAgent: agent == 1, usage: usage))
        }
        return Entry(path: path, device: device, inode: inode, offset: offset, skipping: skip == 1, digest: digest,
                     ids: ids, records: records)
    }

    struct Writer {
        var out: [UInt8] = []
        mutating func u8(_ v: UInt8) { out.append(v) }
        mutating func u32(_ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { out.append(contentsOf: $0) } }
        mutating func u64(_ v: UInt64) { withUnsafeBytes(of: v.littleEndian) { out.append(contentsOf: $0) } }
        mutating func int(_ v: Int) { u64(UInt64(bitPattern: Int64(v))) }
        mutating func bytes(_ b: [UInt8]) { out.append(contentsOf: b) }
        mutating func string(_ s: String) { let b = Array(s.utf8); u64(UInt64(b.count)); bytes(b) }
    }

    /// Reads with a bound check on every step: a short or broken file gives nil, never a trap.
    struct Reader {
        let bytes: [UInt8]
        var at = 0
        var atEnd: Bool { at == bytes.count }
        mutating func bytes(_ n: Int) -> [UInt8]? {
            guard n >= 0, n <= bytes.count - at else { return nil }
            defer { at += n }
            return Array(bytes[at..<(at + n)])
        }
        mutating func u8() -> UInt8? {
            guard at < bytes.count else { return nil }
            defer { at += 1 }
            return bytes[at]
        }
        /// A little endian number of n bytes, read in place.
        mutating func number(_ n: Int) -> UInt64? {
            guard bytes.count - at >= n else { return nil }
            var v: UInt64 = 0
            for k in 0..<n { v |= UInt64(bytes[at + k]) << (8 * k) }
            at += n
            return v
        }
        mutating func u32() -> UInt32? { number(4).map { UInt32($0) } }
        mutating func u64() -> UInt64? { number(8) }
        mutating func int() -> Int? { u64().map { Int(Int64(bitPattern: $0)) } }
        /// A count or a length, no larger than the bytes left: a broken count never asks for a huge array.
        mutating func count() -> Int? {
            guard let v = u64(), v <= UInt64(bytes.count - at) else { return nil }
            return Int(v)
        }
        mutating func string() -> String? {
            guard let n = count() else { return nil }
            defer { at += n }
            return String(bytes: bytes[at..<(at + n)], encoding: .utf8)
        }
    }
}

extension TranscriptStore {
    /// At the first pass: each file found that the cache holds as the same file, at least as long and with the same
    /// bytes before its read position, starts from the cache's state; the pass then reads on from there.
    func seed(_ found: [TranscriptFile]) {
        guard let c = cache, let data = Self.readCache(c.url), let entries = CacheFormat.decode(data) else { return }
        var byPath: [String: CacheFormat.Entry] = [:]
        for e in entries where byPath[e.path] == nil { byPath[e.path] = e }
        for f in found where files[f.id] == nil {
            guard let e = byPath[f.url.path], e.device == f.id.device, e.inode == f.id.inode, e.offset <= f.size,
                  e.ids.count == e.records.count, let hasher = Self.prefixHash(f.url, upTo: e.offset),
                  Array(hasher.finalize()) == e.digest else { continue }
            files[f.id] = FileState(url: f.url, offset: e.offset, ids: Set(e.ids), records: e.records,
                                    recordIds: e.ids.map(\.hashValue), messageIds: e.ids, skipping: e.skipping,
                                    hasher: hasher)
            version += 1
            cacheSeeded += 1
        }
    }

    /// Writes the cache after the first pass, then when records moved and the last write is `every` old.
    func saveCacheIfDue(now: Date) {
        guard let c = cache, version != cacheSavedVersion else { return }
        if let last = cacheSavedAt, now.timeIntervalSince(last) < c.every, now >= last { return }
        cacheSavedVersion = version
        cacheSavedAt = now
        try? c.write(c.url, cacheData())
    }

    /// The cache's bytes for the files held now.
    func cacheData() -> Data {
        let entries = files.compactMap { id, st -> CacheFormat.Entry? in
            guard let url = st.url else { return nil }
            return CacheFormat.Entry(path: url.path, device: id.device, inode: id.inode, offset: st.offset,
                                     skipping: st.skipping, digest: Array(st.hasher.finalize()), ids: st.messageIds,
                                     records: st.records)
        }.sorted { $0.path < $1.path }
        return CacheFormat.encode(entries)
    }

    /// The cache file's bytes: a regular file, not a link, at most TranscriptCache.maxSize; nil otherwise.
    static func readCache(_ url: URL) -> Data? {
        // O_NONBLOCK: a FIFO there opens at once instead of waiting for a writer, and is then refused as not a
        // regular file; the descriptor goes back to blocking reads for the file itself (pentest F-134)
        let fd = open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        var st = stat()
        guard fstat(fd, &st) == 0, (st.st_mode & S_IFMT) == S_IFREG, st.st_size <= TranscriptCache.maxSize,
              fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) & ~O_NONBLOCK) == 0 else {
            return nil
        }
        var out = Data(count: Int(st.st_size))
        var got = 0
        let ok = out.withUnsafeMutableBytes { buf -> Bool in
            guard let base = buf.baseAddress else { return buf.isEmpty }
            while got < buf.count {
                let n = Darwin.read(fd, base + got, buf.count - got)
                if n < 0, errno == EINTR { continue }
                if n <= 0 { return false }
                got += n
            }
            return true
        }
        return ok ? out : nil
    }

    /// The SHA-256 state over the file's first n bytes, read in pieces; nil when the file cannot be read that far.
    static func prefixHash(_ url: URL, upTo n: UInt64) -> SHA256? {
        let fd = open(url.path, O_RDONLY)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        var h = SHA256()
        var left = n
        let chunk = 1 << 20
        var piece = [UInt8](repeating: 0, count: chunk)
        while left > 0 {
            let want = Int(min(UInt64(chunk), left))
            let got = piece.withUnsafeMutableBytes { Darwin.read(fd, $0.baseAddress, want) }
            if got < 0, errno == EINTR { continue }
            guard got > 0 else { return nil }
            piece.withUnsafeBytes { h.update(bufferPointer: UnsafeRawBufferPointer(rebasing: $0[0..<got])) }
            left -= UInt64(got)
        }
        return h
    }
}
