// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
// Install of one settings folder, split into steps (code review of 0.1.21, round 7: the owner only folders of the
// pentest rerun at 29edd02 went into install, which was over the complexity limit).
import Foundation

extension Hook {
    /// Writes the script and the statusLine entry. Only ever called from an install row's click.
    /// An existing statusLine keeps its other keys (padding and the like); type and command change, and refreshInterval
    /// is set to 5 when there was none or a longer one: idle sessions must write within the 10 s open rule. Remove puts
    /// the user's own value back from the backup.
    /// previousFallback: the chained command the app kept in its preferences, used when the entry is ours but the
    /// backup is gone.
    public func install(previousFallback: String? = nil) throws -> HookStatus {
        // before anything is written: a link into a folder that does not exist fails here, with nothing left behind
        do { _ = try SettingsFile.writableTarget(settingsURL) } catch {
            throw HookError.cannotWriteSettings(SettingsFile.reason(error), cause: error)
        }
        let found = try settingsBeforeInstall()
        var settings = found.settings
        let existing = settings["statusLine"] as? [String: Any]
        let alreadyOurs = (existing?["command"] as? String).map(isOurs) ?? false
        let (before, previous) = chained(existing: existing, alreadyOurs: alreadyOurs,
                                         previousFallback: previousFallback)
        let script = HookScript.render(sessionsDir: sessionsDir.path, previousCommand: previous)
        // checked before anything is written too, so a change made by now leaves the script and the backup untouched
        try unchangedSinceRead(found.original)
        try keepSavedBeforeInstall(existing: existing, alreadyOurs: alreadyOurs)
        do {
            let backup: [String: Any]?? = alreadyOurs ? nil : .some(existing)
            try writeScriptAndBackup(script, backup: backup, createdSettings: found.created)
        } catch { throw HookError.cannotWriteScript(error.localizedDescription, cause: error) }
        settings["statusLine"] = ourEntry(over: existing)
        try writeSettings(settings, original: found.original)
        return HookStatus(installed: true, previousCommand: previous, slowerRefresh: Self.slower(before))
    }

    /// settings.json as Install finds it: its keys, its bytes, and whether Install creates it.
    struct SettingsFound {
        var settings: [String: Any] = [:]
        var original: Data?
        var created = true
    }

    func settingsBeforeInstall() throws -> SettingsFound {
        guard FileManager.default.fileExists(atPath: settingsURL.path) else { return SettingsFound() }
        guard let s = readSettingsText() else { throw HookError.cannotReadSettings(Self.unreadable(settingsURL)) }
        return SettingsFound(settings: s.settings, original: s.data, created: false)
    }

    /// The entry before the first install and the command the script chains: a reinstall chains what was there before
    /// the first install, kept in the backup, or the preferences' copy when the backup is gone; never our own script.
    func chained(existing: [String: Any]?, alreadyOurs: Bool, previousFallback: String?)
        -> (before: [String: Any]?, previous: String?) {
        let backup = readBackup()
        let before: [String: Any]? = alreadyOurs ? (backup ?? nil) : existing
        var previous = before?["command"] as? String
        if previous == nil, alreadyOurs, backup == nil { previous = previousFallback }
        if let p = previous, isOurs(p) { previous = nil }
        return (before, previous)
    }

    /// The data folder and sessions/ owner only before hook.sh and the backup are written (pentest rerun at 29edd02:
    /// until then they were the default mode during these writes), then hook.sh, then the backup when one is given.
    func writeScriptAndBackup(_ script: String, backup: [String: Any]??, createdSettings: Bool) throws {
        try OwnerOnly.createDirectory(dataDir)
        try OwnerOnly.createDirectory(sessionsDir)
        try script.write(to: hookPath, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: hookPath.path)
        if case .some(let statusLine) = backup { try writeBackup(statusLine, createdSettings: createdSettings) }
    }

    /// Our statusLine entry over the one there: its other keys stay, a shorter refresh interval of the user's own too.
    func ourEntry(over existing: [String: Any]?) -> [String: Any] {
        var sl = existing ?? [:]
        sl["type"] = "command"
        sl["command"] = hookCommand
        let n = (sl["refreshInterval"] as? NSNumber)?.doubleValue ?? 0
        if !(n >= 1 && n <= Double(Hook.refreshInterval)) { sl["refreshInterval"] = Hook.refreshInterval }
        return sl
    }
}
