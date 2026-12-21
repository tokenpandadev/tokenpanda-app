// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Testing
import Foundation
import AppKit
import Text
import MacStats
@testable import UI

/// The 0.1.21 keyboard and VoiceOver fixes (spec 25.47 to 25.53): the process rows' elements kept by place, the focus
/// change VoiceOver follows, a click without a move, the first arrow after a reopen, a key repeat with no focus, and
/// Remove's help.
@MainActor
struct KeysAndVoiceOverTests {
    static func macLines(_ names: [String]) -> [Line] {
        var input = Fixtures.input(tab: 1)
        input.mac?.processes = names.enumerated().map { i, name in
            ProcessSample(pid: Int32(600 + i), name: name, cpuPercent: Double(names.count - i) * 3,
                          footprint: 64 * 1_048_576)
        }
        return Grammar.popover(ScreenBuilder.screen(input))
    }

    static func settings() throws -> [Line] { Grammar.popover(try PanelSnapshotTests.screen("settings")) }

    /// The process rows' elements among the view's children, in order.
    static func processElements(_ v: LineView, _ names: Set<String>) -> [PanelElement] {
        ((v.accessibilityChildren() as? [PanelElement]) ?? []).filter { e in
            let name = (e.accessibilityLabel() ?? "").split(separator: ",").first.map(String.init) ?? ""
            return names.contains(name)
        }
    }

    // MARK: 25.47 F-129 and G3

    @Test func theProcessRowsKeepTheirElementsInPlaceWhileTheyReorder() throws {
        let all: Set = ["alpha", "beta", "gamma"]
        let v = PanelReviewTwoTests.view(Self.macLines(["alpha", "beta", "gamma"]))
        let before = Self.processElements(v, all)
        #expect(before.count == 3)
        let beta = try #require(v.controls.firstIndex { $0.label.hasPrefix("beta,") })
        v.setFocus(beta, visible: true, announce: false)
        // the rows reorder by CPU under the cursor: the same element at each place, now saying the process there
        v.lines = Self.macLines(["gamma", "alpha", "beta"])
        let after = Self.processElements(v, all)
        #expect(after.count == 3)
        for i in 0..<3 { #expect(after[i] === before[i]) }
        let names = after.map { $0.accessibilityLabel()?.split(separator: ",").first.map(String.init) }
        #expect(names == ["gamma", "alpha", "beta"])
        // the keyboard focus still follows its process, and the focused element is the one at its new place
        let f = try #require(v.focus)
        #expect(v.controls[f].label.hasPrefix("beta,") && v.focusVisible)
        #expect((v.accessibilityFocusedUIElement as? PanelElement) === after[2])
        // a process leaves: only the last place's element goes
        v.lines = Self.macLines(["beta", "alpha"])
        let fewer = Self.processElements(v, all)
        #expect(fewer.count == 2 && fewer[0] === before[0] && fewer[1] === before[1])
    }

    @Test func aRowOutsideAListKeepsItsElementByItsText() {
        // the model rows of the Claude tab have no place: their keys are as before
        let controls = Controls.extract(PanelReviewTwoTests.claude)
        #expect(controls.allSatisfy { $0.place == nil && $0.elementKey == $0.key })
        let mac = Controls.extract(Self.macLines(["alpha", "beta"]))
        #expect(mac.compactMap(\.place) == ["process 0", "process 1"])
        #expect(mac.filter { $0.place != nil }.map(\.elementKey) == ["place:process 0", "place:process 1"])
    }

    // MARK: 25.48 G5

    @Test func theFocusChangeNamesTheElementVoiceOverFollows() throws {
        let v = PanelReviewTwoTests.view(try Self.settings())
        let window = NSWindow(contentRect: v.frame, styleMask: [.borderless], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = v
        #expect(window.makeFirstResponder(v))
        var posted: [PanelElement] = []
        v.postFocus = { posted.append($0) }
        for step in 1...3 {
            #expect(v.moveFocus(.down))
            let f = try #require(v.focus)
            let e = try #require(v.accessibilityElement(forControl: f))
            #expect(posted.count == step && posted.last === e)
            #expect(e.isAccessibilityFocused())
            #expect((v.accessibilityFocusedUIElement as? PanelElement) === e)
            if f > 0, let earlier = v.accessibilityElement(forControl: f - 1) {
                #expect(!earlier.isAccessibilityFocused())
            }
        }
    }

    /// A21-1: after a reopen the ring is hidden, and no element says it has the focus, so the first arrow, which only
    /// shows the ring, is a real focus change for VoiceOver: the element says it is focused from then on and the change
    /// is posted for it (VM run 091dcc6 N2: VoiceOver stayed where it was on the first arrow).
    @Test func theFirstArrowAfterAReopenIsAFocusChangeVoiceOverFollows() throws {
        let v = PanelReviewTwoTests.view(try Self.settings())
        let window = NSWindow(contentRect: v.frame, styleMask: [.borderless], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = v
        #expect(window.makeFirstResponder(v))
        var posted: [PanelElement] = []
        v.postFocus = { posted.append($0) }
        let login = try #require(v.controls.firstIndex { $0.label == "Open at login" })
        v.setFocus(login, visible: true, announce: false)
        let shown = try #require(v.accessibilityElement(forControl: login))
        #expect(shown.isAccessibilityFocused())
        v.panelClosed()
        v.lines = try Self.settings()   // the panel opens again, the focus kept, its ring hidden
        let e = try #require(v.accessibilityElement(forControl: login))
        #expect(v.focus == login && !v.focusVisible)
        #expect(!e.isAccessibilityFocused())
        #expect((v.accessibilityFocusedUIElement as? PanelElement) !== e)
        #expect(v.moveFocus(.down))
        #expect(v.focusVisible && v.focus == login)
        #expect(posted.count == 1 && posted.last === e)
        #expect(e.isAccessibilityFocused())
        #expect((v.accessibilityFocusedUIElement as? PanelElement) === e)
        // a click hides the ring again: no element says it is focused until the keyboard shows it
        let away = NSPoint(x: v.padSide, y: v.lineY(v.lines.count - 1) + 8)
        v.pointerDown(at: away); v.pointerUp(at: away)
        #expect(!v.focusVisible && !e.isAccessibilityFocused())
    }

    // MARK: 25.49 CR5-2

    @Test func aClickWithoutAMoveGivesThePointersRowBackAtOnce() throws {
        let v = PanelReviewTwoTests.view(PanelReviewTwoTests.claude)
        let name = try #require(v.lines.firstIndex { $0.joinsNext })
        let p = NSPoint(x: v.padSide + 3 * v.cellWidth, y: v.lineY(name) + 8)
        let fresh = PanelReviewTwoTests.view(PanelReviewTwoTests.claude)
        fresh.pointerMoved(to: p)
        let rowTip = try #require(fresh.hoverTip)
        // the keyboard on a figure elsewhere, its tooltip open
        let fig = try #require(v.controls.firstIndex {
            $0.kind == .figure && v.tipPiece(of: $0) != nil && $0.line != rowTip.line
        })
        v.setFocus(fig, visible: true, announce: false)
        #expect(v.hoverTip?.line != rowTip.line)
        // a click on the session row, no move and no render after it: the row and its tooltip show at once
        v.pointerDown(at: p); v.pointerUp(at: p)
        #expect(!v.focusVisible)
        #expect(v.hoverLine == fresh.hoverLine && v.hoverTip?.line == rowTip.line && v.hoverTip?.piece == rowTip.piece)
    }

    // MARK: 25.50 CR5-3

    @Test func theFirstArrowAfterAReopenOnlyShowsTheRing() throws {
        let v = PanelReviewTwoTests.view(try Self.settings())
        let login = try #require(v.controls.firstIndex { $0.label == "Open at login" })
        for (first, then) in [(LineView.FocusKey.down, 1), (.up, -1)] {
            v.setFocus(login, visible: true, announce: false)
            v.panelClosed()
            v.lines = try Self.settings()   // the panel opens again
            #expect(!v.focusVisible && v.focus == login)
            #expect(v.moveFocus(first))
            #expect(v.focusVisible && v.focus == login)   // shown where it is, not moved
            #expect(v.moveFocus(first))
            #expect(v.focus == login + then)
        }
        // Right and Left the same, along the line the focus is on: the ring on the Claude tab, the panel closed and
        // opened, the first Right shows it there, the next Right moves on to the Mac tab
        let claude = try #require(v.controls.firstIndex { $0.label == "Claude" })
        v.setFocus(claude, visible: true, announce: false)
        v.panelClosed()
        v.lines = try Self.settings()
        #expect(v.moveFocus(.right) && v.focusVisible && v.focus == claude)
        #expect(v.moveFocus(.right) && v.focus == claude + 1 && v.controls[claude + 1].label.hasPrefix("Mac"))
        // after a click the arrows step as before
        v.setFocus(login, visible: true, announce: false)
        let r = v.controlRect(v.controls[login])
        let away = NSPoint(x: r.midX, y: v.lineY(v.lines.count - 1) + 8)
        v.pointerDown(at: away); v.pointerUp(at: away)
        #expect(!v.focusVisible)
        #expect(v.moveFocus(.down) && v.focusVisible && v.focus == login + 1)
        // and a reopen with no focus before starts at the top, as before
        let top = PanelReviewTwoTests.view(try Self.settings())
        top.panelClosed()
        #expect(top.moveFocus(.down) && top.focus == 0)
    }

    // MARK: 25.52 CR6-1

    @Test func aHeldSpaceWithNoFocusIsLeftToTheCaller() throws {
        let v = PanelReviewTwoTests.view(try Self.settings())
        #expect(!v.controls.isEmpty && v.focus == nil)
        for code: UInt16 in [49, 36, 76] {
            #expect(!v.handleKey(code, isRepeat: true))
            #expect(!v.handleKey(code, isRepeat: false))
        }
        #expect(v.focus == nil && !v.focusVisible)
    }

    // MARK: 25.53 F-125

    @Test func theRemoveButtonSaysItsDimLineAsHelp() throws {
        let lines = try Self.settings()
        let remove = try #require(Controls.extract(lines).first { $0.action == .uninstall })
        #expect(remove.help == "puts back what statusLine held before")
        // the dim line is still drawn under it, and is no VoiceOver stop of its own
        #expect(lines.contains { $0.plain == "     puts back what statusLine held before" && $0.hidden })
        let v = PanelReviewTwoTests.view(lines)
        let said = ((v.accessibilityChildren() as? [PanelElement]) ?? []).compactMap { $0.accessibilityLabel() }
        #expect(!said.contains { $0.contains("puts back what statusLine held before") })
        let index = try #require(v.controls.firstIndex { $0.action == .uninstall })
        let e = try #require(v.accessibilityElement(forControl: index))
        #expect(e.accessibilityHelp() == "puts back what statusLine held before")
    }
}
