// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import AppKit

/// An alert that takes the keyboard without a click. The hidden icon hint comes 5 s or more after launch, when the
/// cooperative NSApp.activate() of macOS 14 and later is not granted: a plain alert then never becomes the key window,
/// and Return, Esc and Tab go to the app in front (0.1.20, H32). A non-activating panel becomes the key window without
/// its app being made active, so the alert takes the keys while the other app stays in front.
@MainActor public enum KeyAlert {
    /// Sets the alert's window up to become key without an activation; call before showing it.
    /// Return stays on the first button; with two buttons Esc goes to the last, which closes without acting (OK).
    public static func prepare(_ alert: NSAlert) {
        if alert.buttons.count > 1, let last = alert.buttons.last { last.keyEquivalent = "\u{1b}" }
        alert.layout()
        if let panel = alert.window as? NSPanel { panel.styleMask.insert(.nonactivatingPanel) }
    }

    /// An alert with its title, text and buttons: the named button first when there is one, then OK.
    public static func make(title: String, text: String, button: String?) -> NSAlert {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        if let button { alert.addButton(withTitle: button) }
        alert.addButton(withTitle: "OK")
        return alert
    }

    /// Shows the alert modal with the keyboard on it. With one button (macOS 14 and 15 show OK alone) Esc has no button of
    /// its own, so while the alert is up Esc closes it as that button does (0.1.20, F-119; Return only before).
    /// present makes the window key and runs it modal, KeyAlert.present when nil; the tests pass their own (0.1.21,
    /// spec 25.54).
    public static func run(_ alert: NSAlert, present: ((NSAlert) -> NSApplication.ModalResponse)? = nil)
        -> NSApplication.ModalResponse {
        prepare(alert)
        let window = alert.window
        let monitor = needsEscape(alert) ? NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            // the window's number is read when a key comes: it has one only once the window is shown
            let number = MainActor.assumeIsolated { window.windowNumber }
            guard let answer = escapeAnswer(event, number) else { return event }
            MainActor.assumeIsolated { NSApp.stopModal(withCode: answer) }
            return nil
        } : nil
        defer { if let monitor { NSEvent.removeMonitor(monitor) } }
        return present?(alert) ?? Self.present(alert)
    }

    /// What run does last: the window key and in front, then modal until a button or Esc answers.
    public static func present(_ alert: NSAlert) -> NSApplication.ModalResponse {
        alert.window.makeKeyAndOrderFront(nil)
        return alert.runModal()
    }

    /// An alert with one button gets Esc from run(); with two, Esc is the last button's key (prepare).
    static func needsEscape(_ alert: NSAlert) -> Bool { alert.buttons.count == 1 }

    /// The answer Esc gives in this alert's window: the one button's, as OK does. Nil for any other key, another
    /// window, or Esc with Shift, Control, Option or Command; Caps Lock and Fn do not count.
    nonisolated static func escapeAnswer(_ event: NSEvent, _ window: Int) -> NSApplication.ModalResponse? {
        guard event.type == .keyDown, event.keyCode == 53, event.windowNumber == window,
              event.modifierFlags.isDisjoint(with: [.shift, .control, .option, .command]) else { return nil }
        return .alertFirstButtonReturn
    }
}
