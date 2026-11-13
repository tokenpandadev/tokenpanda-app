// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import AppKit

/// The panel's and the menu bar item's type sizes and the few drawing measures that are not cells of the text grid.
/// Colours live in Text's Tokens; these need AppKit.
public enum UITokens {
    /// The panel's text: one monospaced size, regular and bold.
    public static let panelFontSize: CGFloat = 12
    /// The menu bar item's percent, a point larger than its glyphs.
    public static let itemDigitsSize: CGFloat = 13
    public static let itemGlyphSize: CGFloat = 12

    /// The panel view's first frame height, before the lines set the real one.
    public static let initialHeight: CGFloat = 100
    /// The rule's height when the font gives none.
    public static let ruleFallbackHeight: CGFloat = 1.5
    /// The keyboard focus ring sits this far outside the control (the style guide's ring: 1 pt line, 1 pt outside).
    public static let focusRingOutset: CGFloat = 1.5

    /// The snapshot of the menu bar item: the dark strip it sits on, its height and the item's inset.
    public static let stripHeight: CGFloat = 24
    public static let stripInsetX: CGFloat = 12
    public static let stripInsetY: CGFloat = 1
    public static let stripGround = NSColor(srgbRed: 28 / 255, green: 30 / 255, blue: 38 / 255, alpha: 1)
}
