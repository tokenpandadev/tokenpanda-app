// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Testing
import Foundation
import AppKit
import Text
@testable import UI
@testable import tokenpanda

/// CR3-2: the pointer a render keeps (F-123) read through the window, as in the app: the view in a borderless window
/// inside a scroll view, the pointer's place in the window given by a replaceable closure. The window is never shown.
@MainActor
struct PanelPointerTests {
    /// The Claude tab in a scroll view of the given height inside a borderless window that is never ordered in.
    static func framed(height: CGFloat) -> (LineView, NSScrollView, NSWindow) {
        let v = PanelReviewTwoTests.view(PanelReviewTwoTests.claude)
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: LineView.width, height: height))
        scroll.documentView = v
        let w = NSWindow(contentRect: scroll.frame, styleMask: [.borderless], backing: .buffered, defer: true)
        w.isReleasedWhenClosed = false
        w.contentView = scroll
        return (v, scroll, w)
    }

    /// A point on a line of the view, on its first cells.
    static func on(_ v: LineView, line: Int) -> NSPoint { NSPoint(x: v.padSide + 3 * v.cellWidth, y: v.lineY(line) + 8) }

    @Test func aRenderKeepsTheRowUnderThePointerOnlyWhereTheWindowSaysItIs() throws {
        let (v, _, w) = Self.framed(height: PanelReviewTwoTests.view(PanelReviewTwoTests.claude).contentHeight)
        let row = try #require(v.lines.firstIndex { $0.hover })
        let p = Self.on(v, line: row)
        // a hidden window: the default reads no pointer, so a render keeps no row
        #expect(!w.isVisible)
        v.pointerMoved(to: p)
        #expect(v.hoverLine == row)
        #expect(v.livePointer() == nil)
        v.lines = PanelReviewTwoTests.claude
        #expect(v.hoverLine == nil)
        // a shown window with the pointer still on the row: the row stays through the render
        var at: NSPoint? = v.convert(p, to: nil)
        v.windowPointer = { _ in at }
        v.pointerMoved(to: p)
        #expect(v.livePointer() == p)
        v.lines = PanelReviewTwoTests.claude
        #expect(v.hoverLine == row)
        // the pointer has left the visible part (no exit event came): the render drops the row
        at = NSPoint(x: -20, y: -20)
        #expect(v.livePointer() == nil)
        v.lines = PanelReviewTwoTests.claude
        #expect(v.hoverLine == nil)
        // the window hidden again (the panel closed), the pointer where it was: nothing kept
        v.pointerMoved(to: p)
        at = nil
        v.lines = PanelReviewTwoTests.claude
        #expect(v.hoverLine == nil && v.hoverTip == nil)
    }

    @Test func aScrolledPanelReadsThePointerAtItsScrolledPlace() throws {
        let rows = PanelReviewTwoTests.claude
        let hovers = rows.indices.filter { rows[$0].hover }
        let (top, low) = (try #require(hovers.first), try #require(hovers.last))
        #expect(low > top + 2)
        let shift = CGFloat(low - top) * LineView.lineHeight
        let (v, scroll, _) = Self.framed(height: Self.on(PanelReviewTwoTests.view(rows), line: top).y + 4 * LineView.lineHeight)
        #expect(v.frame.height > scroll.contentView.bounds.height + shift)   // capped: the panel scrolls
        // the pointer rests on the top row's place in the window
        let window = v.convert(Self.on(v, line: top), to: nil)
        v.windowPointer = { _ in window }
        v.pointerMoved(to: Self.on(v, line: top))
        v.lines = rows
        #expect(v.hoverLine == top)
        // the panel scrolls under the resting pointer: the same place in the window is now the lower row
        scroll.contentView.scroll(to: NSPoint(x: 0, y: shift))
        scroll.reflectScrolledClipView(scroll.contentView)
        #expect(v.visibleRect.minY == shift)
        #expect(v.livePointer() == Self.on(v, line: low))
        v.lines = rows
        #expect(v.hoverLine == low)
        // a place in the window above the clip view is outside the visible part
        let above = v.convert(NSPoint(x: Self.on(v, line: low).x, y: shift - 2), to: nil)
        v.windowPointer = { _ in above }
        #expect(v.livePointer() == nil)
    }

    @Test func aViewWithoutAWindowKeepsTheLastPoint() {
        let v = PanelReviewTwoTests.view(PanelReviewTwoTests.claude)
        let p = Self.on(v, line: 3)
        v.pointerMoved(to: p)
        #expect(v.window == nil && v.livePointer() == p)
    }
}

extension AppSuite {
    /// CR3-2: the Controller's close of the panel hands it to the panel's own close: no pointer, no row, the ring hidden.
    @Suite @MainActor struct AppPanelCloseTests {
        @Test func panelClosesRunsTheLineViewsPanelClosed() async throws {
            try await Rig.with { rig in
                let c = rig.controller()
                Settings.register()
                c.lineView.lines = PanelReviewTwoTests.claude
                let row = try #require(c.lineView.lines.firstIndex { $0.hover })
                c.lineView.setFocus(0, visible: true, announce: false)
                c.lineView.pointerMoved(to: PanelPointerTests.on(c.lineView, line: row))
                #expect(c.lineView.focusVisible && c.lineView.pointer != nil)
                #expect(c.lineView.hoverLine == row)
                var hides = 0
                c.panelCloses { hides += 1 }
                #expect(hides == 1)
                #expect(c.lineView.pointer == nil && c.lineView.hoverLine == nil && c.lineView.hoverTip == nil)
                #expect(!c.lineView.focusVisible && c.lineView.focus == 0 && c.lineView.ringFirst)
            }
        }
    }
}
