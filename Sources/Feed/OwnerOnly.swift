// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
// The app's data folder and restore.json kept to its owner (pentest of 0.1.21 at dbeccb6, low): before, the folder was
// made with the default mode, so hook.sh, the backup and the sessions folder were open to read by other users, and
// restore.json was briefly the default mode before its 0600.
import Foundation

public enum OwnerOnly {
    /// Makes the folder, and any folder above it that is missing, with mode 0700, and sets 0700 on it also when it was
    /// there already (as the Reopen folder, Launch.swift).
    static func createDirectory(_ dir: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.path)
    }

    /// Writes the file with mode 0600 from the start: a temporary file in the same folder made 0600, then renamed over
    /// the file. The folder is made owner only first.
    public static func write(to url: URL, _ data: Data) throws {
        let dir = url.deletingLastPathComponent()
        try createDirectory(dir)
        let tmp = dir.appendingPathComponent(".tokenpanda-\(UUID().uuidString)")
        let fd = open(tmp.path, O_WRONLY | O_CREAT | O_EXCL, 0o600)
        guard fd >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        var ok = false
        defer { if !ok { unlink(tmp.path) } }
        var failure = writeAll(fd, data)
        if failure == 0, fsync(fd) != 0 { failure = errno }
        close(fd)
        if failure != 0 { throw POSIXError(POSIXErrorCode(rawValue: failure) ?? .EIO) }
        guard rename(tmp.path, url.path) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        ok = true
    }

    /// Writes all of data to fd, again after an interrupted call; 0, or the errno that stopped it.
    private static func writeAll(_ fd: Int32, _ data: Data) -> Int32 {
        data.withUnsafeBytes { buf in
            guard let base = buf.baseAddress else { return 0 }
            var off = 0
            while off < buf.count {
                let n = Darwin.write(fd, base + off, buf.count - off)
                if n < 0 { if errno == EINTR { continue }; return errno }
                off += n
            }
            return 0
        }
    }
}
