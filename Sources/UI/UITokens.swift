// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import AppKit
import Text

/// The panel's and the menu bar item's type sizes and the few drawing measures that are not cells of the text grid.
/// Colours live in Text's Tokens; these need AppKit. Values with a token come from DesignTokens (design/system/tokens.json).
public enum UITokens {
    /// The panel's text: one monospaced size, regular and bold.
    public static let panelFontSize = CGFloat(DesignTokens.Font.sizeBody)
    /// The menu bar item's percent, a point larger than its glyphs.
    public static let itemDigitsSize = CGFloat(DesignTokens.Font.sizeItem)
    public static let itemGlyphSize: CGFloat = 12

    /// The panel view's first frame height, before the lines set the real one.
    public static let initialHeight: CGFloat = 100
    /// The rule's height when the font gives none.
    public static let ruleFallbackHeight: CGFloat = 1.5
    /// The keyboard focus ring sits this far outside the control (the style guide's ring: 1 pt line, 1 pt outside).
    public static let focusRingOutset = CGFloat(DesignTokens.Size.focusOffset)

    /// The snapshot of the menu bar item: the dark strip it sits on, its height and the item's inset.
    public static let stripHeight: CGFloat = 24
    public static let stripInsetX: CGFloat = 12
    public static let stripInsetY: CGFloat = 1
    /// The dark menu bar token, drawn opaque.
    public static let stripGround = DesignTokens.Chrome.menubarDarkGround.with(alpha: 1).ns
}
