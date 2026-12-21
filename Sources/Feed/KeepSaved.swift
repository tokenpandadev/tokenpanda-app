// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
// Remove in Settings keeps the status line saved at install, as remove.sh's keepsaved does for the zap: when
// settings.json no longer holds tokenpanda's entry (another command, no status line, or the file gone), the saved entry
// cannot be put back, and deleting it with the data folder's backup would lose the user's own status line.
import Foundation

/// The saved status line could not be copied beside settings.json; Remove (or Install) stops and the saved file stays.
public struct KeepSavedError: LocalizedError, CustomStringConvertible {
    public let settings: String, saved: String, cause: any Error
    /// The button to click again: "Remove", or "Install" when Install would write over the saved file (R9b-2).
    public var button = "Remove"
    public var description: String {
        "could not keep the status line you had before Install beside \(settings), it stays in \(saved); "
            + "make its folder writable and click \(button) again"
    }
    public var errorDescription: String? { description }
}

extension Hook {
    /// The folder counts for Remove and for remove.sh: the entry is ours or may be, or the hook script or the status
    /// line saved at install is still there. A launch after the user changed settings.json keeps the folder in
    /// remove.sh while the saved status line is there, so the zap still keeps its copy (code review R9-1).
    public var counts: Bool {
        let st = status(), fm = FileManager.default
        return st.installed || st.scriptMissing || mayBeOurs
            || fm.fileExists(atPath: hookPath.path) || fm.fileExists(atPath: backupPath.path)
    }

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

    /// The largest saved file read for a copy; a larger one stops Remove as one that does not read.
    static let savedLimit = 64 << 20

    /// The copy's name beside settings.json, the same remove.sh writes.
    static let keptName = "statusline-before-tokenpanda"

    /// Copies the saved status line beside settings.json, owner only, never over a file already there: an equal copy
    /// there (under the plain name, or one with a number after it) is named instead, else a new name with the process
    /// id. Nothing when there is no saved file, it holds no status line, or the folder of settings.json is gone.
    /// Returns the copy kept, or throws when it cannot be made, before anything is deleted.
    @discardableResult
    func keepSaved() throws -> URL? {
        guard let saved = try savedToKeep() else { return nil }
        let folder = settingsURL.deletingLastPathComponent()
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: folder.path, isDirectory: &isFolder), isFolder.boolValue else {
            return nil
        }
        let plain = folder.appendingPathComponent(Self.keptName + ".json")
        if Self.exists(plain), let equal = Self.equalCopy(of: saved, in: folder, first: plain) { return equal }
        do { return try Self.createFree(Self.exists(plain) ? Self.numbered(in: folder) : [plain], saved) } catch {
            throw KeepSavedError(settings: settingsURL.path, saved: backupPath.path, cause: error)
        }
    }

    /// The numbered names in turn: -<pid>.json, then -<pid>-2.json and on, so a second copy in the same run (the same
    /// process id) takes the next free one (R9b-1).
    static func numbered(in folder: URL) -> [URL] {
        (1...100).map { folder.appendingPathComponent("\(keptName)-\(getpid())" + ($0 == 1 ? "" : "-\($0)") + ".json") }
    }

    /// The first of the names that can be made new; a name already taken goes on to the next, any other error stops.
    static func createFree(_ names: [URL], _ data: Data) throws -> URL {
        for (i, url) in names.enumerated() {
            do {
                try createNew(url, data)
                return url
            } catch let e as POSIXError where e.code == .EEXIST && i < names.count - 1 { continue }
        }
        throw POSIXError(.EEXIST)
    }

    /// Before Install writes the entry it finds over the saved file: a different status line saved there is kept
    /// beside settings.json first, so a second Install never loses the one from before the first (R9b-2).
    func keepSavedBeforeInstall(existing: [String: Any]?, alreadyOurs: Bool) throws {
        guard !alreadyOurs, FileManager.default.fileExists(atPath: backupPath.path) else { return }
        if case .some(let before) = readBackup(), NSDictionary(dictionary: before ?? [:]).isEqual(to: existing ?? [:]) {
            return
        }
        do { try keepSaved() } catch var e as KeepSavedError { e.button = "Install"; throw e }
    }

    /// The saved file's bytes when there is a status line in it to keep. Nothing there (or no regular file, as
    /// remove.sh's -f) is nothing to keep; one there that does not read throws, so Remove stops and it stays, as
    /// remove.sh stops; the app's own file is read past the 1 MB cap of its JSON reads (F-132).
    func savedToKeep() throws -> Data? {
        guard SafeFile.isRegularFile(backupPath.path) else { return nil }
        guard let saved = SafeFile.read(backupPath, maxBytes: Self.savedLimit) else {
            throw KeepSavedError(settings: settingsURL.path, saved: backupPath.path,
                                 cause: POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO))
        }
        // a file that reads without a status line had none before Install; one that does not parse is kept as it is
        if let obj = (try? JSONSerialization.jsonObject(with: saved)) as? [String: Any], obj["statusLine"] == nil {
            return nil
        }
        return saved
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
    static func createNew(_ url: URL, _ data: Data, write: (Int32, Data) throws -> Void = writeAll) throws {
        let fd = open(url.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0o600)
        guard fd >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        var ok = false
        defer { close(fd); if !ok { unlink(url.path) } }
        guard fchmod(fd, 0o600) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        try write(fd, data)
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
