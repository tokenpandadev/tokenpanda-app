// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
// The longer actions of Controller.perform, split out in 0.1.21 (code quality) with the same behaviour.
import AppKit
import Feed
import Text

extension Controller {
    /// A switch on the Settings tab; Open at login goes to the system's own service.
    func clickToggle(_ key: String) {
        if key == Grammar.loginKey { clickLogin(); return }
        Settings.toggle(key)
        if key == Settings.nudges, Settings.bool(key) { notifier.requestIfNeeded() }
        if key == Settings.keepAwake || key == Settings.keepAwakeWhileOpen { updateAwake(now: Date()) }
        if key == Settings.restoreSessions { restoreSwitched(on: Settings.bool(key)) }
    }

    /// Reopen sessions after a restart switched on (record the open sessions) or off (forget them).
    func restoreSwitched(on: Bool) {
        if on { notifier.requestIfNeeded(); recordSessions(now: Date()); return }
        restore = nil; restoreSaved = []; restoreSavedAt = nil; launches = [:]; sessionWatch = SessionWatch()
        try? FileManager.default.removeItem(at: places.restoreFile)
    }

    /// Install the status line entry, keeping what each folder had before for Remove.
    /// Each folder it can reach gets the entry; a folder that fails is said under the row, and when that folder is
    /// blocked its line stands for the error (code review of 0.1.21, finding 1).
    func clickInstall() {
        let (done, error) = hook.installEach(previousFallback: {
            Settings.defaults.string(forKey: Settings.previousCommandKey($0.id))
        })
        for (h, st) in done {
            if let p = st.previousCommand { Settings.defaults.set(p, forKey: Settings.previousCommandKey(h.id)) }
            if let r = st.slowerRefresh { Settings.defaults.set(r, forKey: Settings.previousRefreshKey(h.id)) }
        }
        if !done.isEmpty || error == nil { startFeedWatch() }
        if let error { hookFailed("install", error); keepErrorBlock(error) } else { hookError = nil }
        noteRemoveScript(hook.writeRemoveScriptError())
        readHookStatus()
    }

    /// Remove the status line entry from every folder.
    func clickUninstall() {
        do {
            try Self.removeEverywhere(hook)
            hookError = nil
            feedWatch?.stop()   // nothing watches until Install; the watch never makes the folder again
        } catch {
            hookFailed("remove", error); keepErrorBlock(error)
        }
        noteRemoveScript(hook.writeRemoveScriptError())
        readHookStatus()
    }

    /// settings.json, the one statusLine key, read at launch and again only when a file's modification time moves or a
    /// script comes or goes, or while a settings.json is blocked: a folder opened again moves no time (VM run B5).
    func hookStatusMayHaveMoved() -> Bool {
        hook.stamp() != hookStamp || hookStatus.blocked != nil || hookErrorBlock != nil
    }

    /// Reads the status again. Install's or Remove's stored error goes once the block of the folder it failed in
    /// changes or clears, so no cause that is no longer true stays under the row (VM run B5); a block in another
    /// folder leaves it alone.
    func readHookStatus() {
        hookStamp = hook.stamp()
        hookStatus = hook.status()
        guard let kept = hookErrorBlock else { return }
        let now = hook.targets.firstIndex(of: kept.target).flatMap { hook.blockedEach()[$0] }
        if now != kept.block { hookError = nil; hookErrorBlock = nil }
    }

    /// The stored error met the folder the blocked line names: always with one folder, else only when its kept block
    /// is that folder's (code review of 0.1.21, finding 2).
    var errorIsTheBlock: Bool {
        guard hook.hooks.count > 1, let shown = hookStatus.blocked else { return true }
        return hookErrorBlock?.target == shown.target
    }

    /// The folder an Install or Remove error happened in and its block then: the named folder with several, else the
    /// one. nil when that folder was not blocked, so the error stays until the next click as before.
    func keepErrorBlock(_ error: Error) {
        var at = 0
        if case .inFolder(let t, _)? = error as? HookError, let i = hook.targets.firstIndex(of: t) { at = i }
        let each = hook.blockedEach()
        guard each.indices.contains(at), let b = each[at] else { hookErrorBlock = nil; return }
        hookErrorBlock = KeptBlock(target: hook.targets[at], block: b)
    }

    /// The panel closes and System Settings opens on this app's notifications.
    func openNotificationSettings() {
        closePanel()
        let id = Paths.bundleId
        if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(id)") {
            seams.openURL(url)
        }
    }
}

/// A block kept with the error that met it: the settings folder as the user knows it, and the block.
struct KeptBlock: Equatable {
    var target: String
    var block: HookBlocked
}
