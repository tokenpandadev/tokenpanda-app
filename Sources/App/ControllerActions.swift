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
    func clickInstall() {
        do {
            let done = try hook.install(previousFallback: {
                Settings.defaults.string(forKey: Settings.previousCommandKey($0.id))
            })
            hookError = nil
            for (h, st) in done {
                if let p = st.previousCommand { Settings.defaults.set(p, forKey: Settings.previousCommandKey(h.id)) }
                if let r = st.slowerRefresh { Settings.defaults.set(r, forKey: Settings.previousRefreshKey(h.id)) }
            }
            startFeedWatch()
        } catch {
            hookFailed("install", error)
        }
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
            hookFailed("remove", error)
        }
        noteRemoveScript(hook.writeRemoveScriptError())
        readHookStatus()
    }

    /// settings.json, the one statusLine key, read at launch and again only when a file's modification time moves or a
    /// script comes or goes, or while a settings.json is blocked: a folder opened again moves no time (VM run B5).
    func hookStatusMayHaveMoved() -> Bool { hook.stamp() != hookStamp || hookStatus.blocked != nil }

    /// Reads the status again. Install's or Remove's stored error goes once the block it met changes or clears, so no
    /// cause that is no longer true stays under the row (VM run B5).
    func readHookStatus() {
        let before = hookStatus.blocked
        hookStamp = hook.stamp()
        hookStatus = hook.status()
        if before != nil, hookStatus.blocked != before { hookError = nil }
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
