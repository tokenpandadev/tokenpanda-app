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

    /// Shows the alert modal with the keyboard on it. With one button (macOS 14 and 15 show OK alone) Esc has no button of
    /// its own, so while the alert is up Esc closes it as that button does (0.1.20, F-119; Return only before).
    public static func run(_ alert: NSAlert) -> NSApplication.ModalResponse {
        prepare(alert)
        alert.window.makeKeyAndOrderFront(nil)
        let window = alert.window.windowNumber
        let monitor = alert.buttons.count == 1 ? NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard escapeCloses(event, window) else { return event }
            MainActor.assumeIsolated { NSApp.stopModal(withCode: .alertFirstButtonReturn) }
            return nil
        } : nil
        defer { if let monitor { NSEvent.removeMonitor(monitor) } }
        return alert.runModal()
    }

    /// Esc with no modifier, pressed in this alert's window.
    nonisolated static func escapeCloses(_ event: NSEvent, _ window: Int) -> Bool {
        event.type == .keyDown && event.keyCode == 53 && event.windowNumber == window
            && event.modifierFlags.isDisjoint(with: .deviceIndependentFlagsMask)
    }
}
