// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
// Remove in Settings keeps the status line saved at install, as remove.sh's keepsaved does for the zap: when
// settings.json no longer holds tokenpanda's entry (another command, no status line, or the file gone), the saved entry
// cannot be put back, and deleting it with the data folder's backup would lose the user's own status line.
import Foundation

/// The saved status line could not be copied beside settings.json; Remove stops and the saved file stays.
public struct KeepSavedError: LocalizedError, CustomStringConvertible {
    public let settings: String, saved: String, cause: any Error
    public var description: String {
        "could not keep the status line you had before Install beside \(settings), it stays in \(saved); "
            + "make its folder writable and click Remove again"
    }
    public var errorDescription: String? { description }
}

extension Hook {
    /// The statusLine to put back: the saved one (nil when there was none), else the fallback command and refresh.
    func restored(current: [String: Any]?, previousCommand: String?, previousRefresh: Double?) -> [String: Any]? {
        if let backup = readBackup() { return backup }
        guard let previousCommand, var sl = current else { return nil }
        sl["command"] = previousCommand
        if let r = previousRefresh, r.isFinite {
            if let whole = Int(exactly: r) { sl["refreshInterval"] = whole } else { sl["refreshInterval"] = r }
        }
        return sl
    }

    /// The copy's name beside settings.json, the same remove.sh writes.
    static let keptName = "statusline-before-tokenpanda"

    /// Copies the saved status line beside settings.json, owner only, never over a file already there: an equal copy
    /// there (under the plain name, or one with a number after it) is named instead, else a new name with the process
    /// id. Nothing when there is no saved file, it holds no status line, or the folder of settings.json is gone.
    /// Returns the copy kept, or throws when it cannot be made, before anything is deleted.
    @discardableResult
    func keepSaved() throws -> URL? {
        guard let saved = SafeFile.read(backupPath) else { return nil }
        // a file that reads without a status line had none before Install; one that does not read is copied as it is
        if let obj = (try? JSONSerialization.jsonObject(with: saved)) as? [String: Any], obj["statusLine"] == nil {
            return nil
        }
        let folder = settingsURL.deletingLastPathComponent()
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: folder.path, isDirectory: &isFolder), isFolder.boolValue else {
            return nil
        }
        var target = folder.appendingPathComponent(Self.keptName + ".json")
        if Self.exists(target) {
            if let equal = Self.equalCopy(of: saved, in: folder, first: target) { return equal }
            target = folder.appendingPathComponent("\(Self.keptName)-\(getpid()).json")
        }
        do { try Self.createNew(target, saved) } catch {
            throw KeepSavedError(settings: settingsURL.path, saved: backupPath.path, cause: error)
        }
        return target
    }

    /// Anything at the path, a link to nothing included.
    static func exists(_ url: URL) -> Bool { var st = stat(); return lstat(url.path, &st) == 0 }

    /// The plain name first, then each numbered copy: a regular file, not a link, with the same bytes.
    static func equalCopy(of saved: Data, in folder: URL, first: URL) -> URL? {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        let numbered = names.filter { $0.hasPrefix(keptName + "-") && $0.hasSuffix(".json") }.sorted()
        for url in [first] + numbered.map({ folder.appendingPathComponent($0) }) {
            var st = stat()
            guard lstat(url.path, &st) == 0, (st.st_mode & S_IFMT) == S_IFREG else { continue }
            if (try? Data(contentsOf: url)) == saved { return url }
        }
        return nil
    }

    /// A new file, 0600, never over one already there or through a link; a part written is taken back on failure.
    static func createNew(_ url: URL, _ data: Data) throws {
        let fd = open(url.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0o600)
        guard fd >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        var ok = false
        defer { close(fd); if !ok { unlink(url.path) } }
        guard fchmod(fd, 0o600) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        try writeAll(fd, data)
        ok = true
    }

    /// Every byte to the descriptor, through short writes and interrupts.
    static func writeAll(_ fd: Int32, _ data: Data) throws {
        try data.withUnsafeBytes { buf in
            guard let base = buf.baseAddress else { return }
            var done = 0
            while done < buf.count {
                let n = write(fd, base + done, buf.count - done)
                if n < 0 { if errno == EINTR { continue }; throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
                done += n
            }
        }
    }
}
