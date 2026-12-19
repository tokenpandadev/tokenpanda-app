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
    /// settings.json points at our script but the script is gone (a zap, a deleted data folder): not installed, Install puts it back.
    public var scriptMissing: Bool
    /// With several settings folders: installed in at least one of them. Equal to installed for one folder.
    public var anyInstalled: Bool
    /// The settings folders Install writes to, as the user knows them: "~/.claude", "~/.claude-work".
    public var targets: [String]
    /// A settings.json that may still hold the entry but that tokenpanda cannot read now: Remove stays offered and the
    /// row says why before any click. Set by HookSet.status only.
    public var blocked: HookBlocked? = nil
    /// A folder is left that Install can write to. false when every folder without the entry is blocked.
    public var installable = true
    public init(installed: Bool, previousCommand: String?, hooksDisabled: Bool = false, slowerRefresh: Double? = nil,
                scriptMissing: Bool = false, anyInstalled: Bool? = nil, targets: [String] = ["~/.claude"]) {
        self.installed = installed; self.previousCommand = previousCommand; self.hooksDisabled = hooksDisabled; self.slowerRefresh = slowerRefresh
        self.scriptMissing = scriptMissing; self.anyInstalled = anyInstalled ?? installed; self.targets = targets
    }
}

/// Why Remove cannot take the entry out of one settings.json now.
public struct HookBlocked: Sendable, Equatable {
    /// The settings folder, "~/.claude-work", only when there are several.
    public var target: String?
    /// The system's cause, as Hook.unreadable says it: "settings.json is not valid JSON".
    public var cause: String
    /// The folder on the way to settings.json that tokenpanda may not open, as the user knows it: "~/closed".
    public var closedFolder: String?
    public init(target: String? = nil, cause: String, closedFolder: String? = nil) {
        self.target = target; self.cause = cause; self.closedFolder = closedFolder
    }
}

extension Hook {
    /// What keeps Remove from taking the entry out now though it may be there, or nil. As remove.sh reads it: a file
    /// that opens but does not parse counts only when its text names this hook's script, slashes escaped or not; a file
    /// tokenpanda cannot open counts while the hook script or the saved entry is there (mayBeOurs).
    func blocked(home: URL) -> HookBlocked? {
        guard mayBeOurs else { return nil }
        if let d = SafeFile.read(settingsURL) {
            let text = String(decoding: d, as: UTF8.self), p = hookPath.path
            guard text.contains(p) || text.contains(p.replacingOccurrences(of: "/", with: "\\/")) else { return nil }
        }
        return HookBlocked(cause: Self.unreadable(settingsURL),
                           closedFolder: Self.closedFolder(settingsURL).map { ConfigFolders.display($0, home: home) })
    }

    /// The first folder on the way to the file, following links (at most 32, as remove.sh), that the system does not
    /// let tokenpanda open. nil when every folder on the way opens.
    static func closedFolder(_ url: URL) -> URL? {
        var path = url.path
        for _ in 0..<32 {
            var dir = "/"
            for part in (path as NSString).pathComponents.dropFirst().dropLast() {
                dir = (dir as NSString).appendingPathComponent(part)
                if access(dir, X_OK) != 0 && errno == EACCES { return URL(fileURLWithPath: dir, isDirectory: true) }
            }
            guard let link = try? FileManager.default.destinationOfSymbolicLink(atPath: path) else { return nil }
            path = link.hasPrefix("/") ? link : ((path as NSString).deletingLastPathComponent as NSString).appendingPathComponent(link)
        }
        return nil
    }
}

extension HookSet {
    /// Fills in the first folder whose settings.json may hold the entry but cannot be read, named when there are several,
    /// and whether a folder without the entry is left that Install can write to.
    func markBlocked(_ st: inout HookStatus, _ each: [HookStatus]) {
        var first: HookBlocked? = nil
        var installable = false
        for (i, h) in hooks.enumerated() where !each[i].installed {
            if var b = h.blocked(home: home) {
                if first == nil { b.target = hooks.count > 1 ? targets[i] : nil; first = b }
            } else {
                installable = true
            }
        }
        st.blocked = first
        st.installable = installable
    }
}
