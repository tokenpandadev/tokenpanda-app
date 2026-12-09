// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
// The panel's focus keys: the arrows, Space, Return and Enter. Moved from LineView.swift in 0.1.21 (code quality), the
// keys as before.
import AppKit
import Text

extension LineView {
    /// The focus keys: up and down through the tab's controls, left and right along a line. Returns whether it used
    /// the key.
    public func moveFocus(_ key: FocusKey) -> Bool {
        guard !controls.isEmpty else { return false }
        switch key {
        case .down, .up: return moveInOrder(down: key == .down)
        case .left, .right: return moveAlongLine(right: key == .right)
        case .press: return pressFocused()
        }
    }

    /// The panel opened again with the ring hidden: the first arrow shows it where the focus is, scrolled into view,
    /// and moves nothing (CR5-3). True when it did that.
    func showRingFirst() -> Bool {
        guard ringFirst, let f = focus, !focusVisible else { return false }
        setFocus(f, visible: true)
        return true
    }

    /// Up and Down through the tab's controls.
    func moveInOrder(down: Bool) -> Bool {
        if showRingFirst() { return true }
        // past the last control Down scrolls the panel on a line at a time, and before the first Up scrolls back to
        // the top, so in a panel shorter than its lines the keyboard reaches every line (0.1.19)
        if let f = focus, focusVisible {
            if down, f == controls.count - 1 { scrollLine(down: true); return true }
            if !down, f == 0 { scrollLine(down: false); return true }
        }
        let next: Int
        if let f = focus { next = down ? min(f + 1, controls.count - 1) : max(f - 1, 0) }
        else { next = down ? 0 : controls.count - 1 }
        setFocus(next, visible: true)
        return true
    }

    /// Left and Right along the line the focus is on (the tab strip, the section switch).
    func moveAlongLine(right: Bool) -> Bool {
        guard let f = focus else { return false }
        if showRingFirst() { return true }
        let n = right ? f + 1 : f - 1
        guard n >= 0, n < controls.count, controls[n].line == controls[f].line else { return true }
        setFocus(n, visible: true)
        return true
    }

    /// Space, Return or Enter on the focused control.
    func pressFocused() -> Bool {
        guard let f = focus else { return false }
        // after a click the first Space or Return only brings the ring back, as a keyboard move: the pointer's row and
        // tooltip give way (CR4-1), and nothing the user did not see focused is pressed (H25). The next one presses.
        if !focusVisible { setFocus(f, visible: true); return true }
        press(f)
        return true
    }

    public enum FocusKey: Sendable { case up, down, left, right, press }

    /// A key the panel's keyboard handles: true when it was taken. A held Space, Return or Enter presses once: its
    /// repeats are taken and do nothing, so holding it after a click cannot get past the first press that only shows
    /// the ring (CR5-1).
    public func handleKey(_ code: UInt16, isRepeat: Bool) -> Bool {
        guard let k = Self.focusKey(forKeyCode: code) else { return false }
        if k == .press && isRepeat { return focus != nil }
        return moveFocus(k)
    }

    /// The key codes the panel reads for the focus: arrows, Space, Return and Enter.
    public static func focusKey(forKeyCode code: UInt16) -> FocusKey? {
        switch code {
        case 126: return .up
        case 125: return .down
        case 123: return .left
        case 124: return .right
        case 49, 36, 76: return .press
        default: return nil
        }
    }
}
