// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
// The hidden icon check and its window. Moved from Controller.swift in 0.1.21 (code quality), the check and the window
// as before.
import AppKit
import Text
import UI

extension Controller {
    static let hiddenHintKey = "hiddenItemHintShown"

    /// Is the status item on screen? Not when macOS keeps it switched off, the notch covers it or a menu bar manager
    /// keeps it out of view. While the menu bar itself is away (a full screen app), ask again later.
    /// Right after login the item can read as not shown for a moment although it is in the bar (0.1.21, VM run d2590e3,
    /// spec 25.94): a first "not shown" is looked at once more 5 s later, and the window comes only when both say so.
    func checkItemShows(tries: Int, again: Bool = false) {
        // a locked screen, a session switched away (Fast User Switching) or a sleeping display hides the menu bar too:
        // no verdict until the user is back at an awake, unlocked screen
        guard Self.menuBarInView() else {
            guard tries > 0 else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [weak self] in
                self?.checkItemShows(tries: tries - 1)   // the bar is back: two looks again
            }
            return
        }
        let shows = itemShows()
        guard shows || again else {
            log.notice("status item not shown (\(self.itemShowsReason(), privacy: .public)), looking again in 5 s")
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
                self?.checkItemShows(tries: tries, again: true)
            }
            return
        }
        Settings.defaults.set(true, forKey: Self.hiddenHintKey)   // once: shown now, or seen and never needed
        guard !shows else {
            if again { log.notice("status item shown at the second look, no menu bar hint needed") }
            else { log.info("status item visible, no menu bar hint needed") }
            return
        }
        log.notice("status item not shown (\(self.itemShowsReason(), privacy: .public)), showing the menu bar hint")
        var switchInSettings = false
        if #available(macOS 26, *) { switchInSettings = true }
        // the notch of the screen whose menu bar holds the item; with the item on no screen, none when no screen has
        // one, and both causes when one does (a MacBook with an external display): a Mac mini or an iMac has a full
        // bar, no notch
        let notch = Grammar.notch(itemScreen: item.button?.window?.screen.map { $0.safeAreaInsets.top > 0 },
                                  anyScreen: NSScreen.screens.contains { $0.safeAreaInsets.top > 0 })
        let hint = Grammar.hiddenIconHint(switchInSettings: switchInSettings, notch: notch)
        showHiddenIconHint(title: hint.title, text: hint.text, button: hint.button)
    }

    /// The menu bar is there to be seen: shown, the screen awake and unlocked, the session on the console.
    static func menuBarInView() -> Bool {
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        let locked = session?["CGSSessionScreenIsLocked"] as? Bool ?? false
        let onConsole = session?[kCGSessionOnConsoleKey as String] as? Bool ?? false
        let asleep = CGDisplayIsAsleep(CGMainDisplayID()) != 0
        return NSMenu.menuBarVisible() && !locked && onConsole && !asleep
    }

    /// The status item's window is visible and its middle lies on a screen.
    func itemShows() -> Bool {
        guard let w = item.button?.window, w.occlusionState.contains(.visible) else { return false }
        let mid = NSPoint(x: w.frame.midX, y: w.frame.midY)
        return NSScreen.screens.contains { $0.frame.contains(mid) }
    }

    /// Which test of itemShows failed, for the log: no window, not visible, or off every screen.
    func itemShowsReason() -> String {
        guard let w = item.button?.window else { return "no window" }
        guard w.occlusionState.contains(.visible) else { return "window not visible" }
        return "window off every screen"
    }

    /// The hidden icon window. The panel closes and its key monitor goes first, so a Return meant for the window never
    /// presses a control of the panel (0.1.21, spec 25.54); the window takes the keyboard without a click (H32).
    func showHiddenIconHint(title: String, text: String, button: String?) {
        if panelShown { closePanel() }
        dropKeyMonitor()
        let alert = KeyAlert.make(title: title, text: text, button: button)
        seams.activate()
        let answer = KeyAlert.run(alert, present: seams.presentAlert)
        let menuBar = "x-apple.systempreferences:com.apple.ControlCenter-Settings.extension"
        guard button != nil, answer == .alertFirstButtonReturn, let url = URL(string: menuBar) else { return }
        seams.openURL(url)
    }

    /// The panel's key monitor comes when the panel opens: every key down the app gets goes to handleKey first, the one
    /// place that routes Esc, Tab, Command Q and the panel's keys.
    func installKeyMonitor() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard let self else { return e }
            return self.handleKey(e) ? nil : e
        }
    }

    /// The panel's key monitor goes: when the panel closes, and before the hidden icon window.
    func dropKeyMonitor() {
        if let m = keyMonitor { NSEvent.removeMonitor(m); keyMonitor = nil }
    }
}
