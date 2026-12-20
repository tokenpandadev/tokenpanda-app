// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
// The status line entry's state, and what keeps Remove from reaching it (F-108, F-109). Moved out of Hook.swift in
// 0.1.21 so that file does not grow.
import Foundation

public struct HookStatus: Sendable, Equatable {
    public var installed: Bool
    public var previousCommand: String?   // a status line command that is not ours, when one exists
    public var hooksDisabled: Bool        // disableAllHooks is true: Claude Code runs no status line from this file
    /// The user's own refreshInterval when it is longer than 5 s: before install the one Install would lower,
    /// from install the one it lowered, for Remove to put back when the backup file is gone.
    public var slowerRefresh: Double?
    /// settings.json points at our script but the script is gone (a zap, a deleted data folder): not installed,
    /// Install puts it back.
    public var scriptMissing: Bool
    /// With several settings folders: installed in at least one of them. Equal to installed for one folder.
    public var anyInstalled: Bool
    /// The settings folders Install writes to, as the user knows them: "~/.claude", "~/.claude-work".
    public var targets: [String]
    /// A settings.json that may still hold the entry but that tokenpanda cannot read now: Remove stays offered and the
    /// row says why before any click. Set by HookSet.status only.
    public var blocked: HookBlocked?
    /// A folder is left that Install can write to. false when every folder without the entry is blocked.
    public var installable = true
    /// The settings folders without the entry that are blocked, as targets names them: Install cannot reach them, so
    /// its row does not name them (code review of 0.1.21, finding 1).
    public var unreachable: [String] = []

    /// One settings folder: anyInstalled is installed.
    public init(installed: Bool, previousCommand: String?, hooksDisabled: Bool = false, slowerRefresh: Double? = nil,
                scriptMissing: Bool = false, targets: [String] = ["~/.claude"]) {
        self.init(installed: installed, previousCommand: previousCommand, hooksDisabled: hooksDisabled,
                  slowerRefresh: slowerRefresh, scriptMissing: scriptMissing, anyInstalled: installed, targets: targets)
    }

    public init(installed: Bool, previousCommand: String?, hooksDisabled: Bool = false, slowerRefresh: Double? = nil,
                scriptMissing: Bool = false, anyInstalled: Bool, targets: [String] = ["~/.claude"]) {
        self.installed = installed; self.previousCommand = previousCommand; self.hooksDisabled = hooksDisabled
        self.slowerRefresh = slowerRefresh; self.scriptMissing = scriptMissing; self.anyInstalled = anyInstalled
        self.targets = targets
    }
}

/// Why Remove cannot take the entry out of one settings.json now.
public struct HookBlocked: Sendable, Equatable {
    /// The settings folder, "~/.claude-work", only when there are several.
    public var target: String?
    /// The system's cause, as Hook.unreadable says it: "settings.json is not valid JSON".
    public var cause: String
    /// The first folder on the way to settings.json that tokenpanda may not open, as the user knows it: "~/closed".
    public var closedFolder: String?
    /// The entry was seen in the file's bytes; false when the file could not be opened, so it may be there.
    public var entrySeen: Bool
    public init(target: String? = nil, cause: String, closedFolder: String? = nil, entrySeen: Bool = false) {
        self.target = target; self.cause = cause; self.closedFolder = closedFolder; self.entrySeen = entrySeen
    }
}

extension Hook {
    /// What keeps Remove from taking the entry out now though it may be there, or nil. Only while the hook script or
    /// the saved entry is there (mayBeOurs). A file that opens but does not parse counts only when its bytes hold this
    /// hook's command as remove.sh's nocmd looks for it: as is, with each backslash doubled, then with each slash
    /// escaped too. A file tokenpanda cannot open counts as it is, since nothing in it can be read.
    func blocked(home: URL) -> HookBlocked? {
        guard mayBeOurs else { return nil }
        let data = SafeFile.read(settingsURL)
        if let d = data, !Self.holds(d, command: hookCommand) { return nil }
        let closed = Self.closedFolder(settingsURL).map { ConfigFolders.display($0, home: home) }
        return HookBlocked(cause: Self.unreadable(settingsURL), closedFolder: closed, entrySeen: data != nil)
    }

    /// The command in a file's bytes, the three ways remove.sh greps for it.
    static func holds(_ data: Data, command: String) -> Bool {
        let doubled = command.replacingOccurrences(of: "\\", with: "\\\\")
        let escaped = doubled.replacingOccurrences(of: "/", with: "\\/")
        return [command, doubled, escaped].contains { data.range(of: Data($0.utf8)) != nil }
    }

    /// The first folder on the way to the file, following links (at most 32, as remove.sh), that the system does not
    /// let tokenpanda open. nil when every folder on the way opens. Walked a part at a time, as the user knows the
    /// path: a folder that does not open and is a link, and the file's own link, are followed and the walk goes on
    /// from the target, so a ~/.claude that links into a closed folder names that folder, not ~/.claude (code review
    /// of 0.1.21, finding 3; until then only the file's own link was followed).
    static func closedFolder(_ url: URL) -> URL? {
        var parts = Array((url.path as NSString).pathComponents.dropFirst())
        var dir = "/", links = 0
        while !parts.isEmpty {
            let part = parts.removeFirst()
            let path = (dir as NSString).appendingPathComponent(part)
            if !parts.isEmpty && (access(path, X_OK) == 0 || errno != EACCES) { dir = path; continue }
            if let link = try? FileManager.default.destinationOfSymbolicLink(atPath: path) {
                links += 1
                if links > 32 { return nil }
                let target = link.hasPrefix("/") ? link : (dir as NSString).appendingPathComponent(link)
                parts = Array((target as NSString).pathComponents.dropFirst()) + parts
                dir = "/"
                continue
            }
            return parts.isEmpty ? nil : URL(fileURLWithPath: path, isDirectory: true)
        }
        return nil
    }
}

extension HookSet {
    /// Each folder's block, in the order of hooks; nil for a folder with the entry installed or nothing blocked.
    public func blockedEach() -> [HookBlocked?] {
        hooks.map { $0.status().installed ? nil : $0.blocked(home: home) }
    }

    /// Fills in the first folder whose settings.json may hold the entry but cannot be read, named when there are
    /// several, and whether a folder without the entry is left that Install can write to.
    func markBlocked(_ st: inout HookStatus, _ each: [HookStatus]) {
        var first: HookBlocked?
        var installable = false
        st.unreachable = []
        for (i, h) in hooks.enumerated() where !each[i].installed {
            if var b = h.blocked(home: home) {
                if first == nil { b.target = hooks.count > 1 ? targets[i] : nil; first = b }
                st.unreachable.append(targets[i])
            } else {
                installable = true
            }
        }
        st.blocked = first
        st.installable = installable
    }
}
