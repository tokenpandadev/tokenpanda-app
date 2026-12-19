// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Testing
import Foundation
import AppKit
import Text
import UI
@testable import tokenpanda

/// What the hidden icon window's seam saw at each window: the alert, the panel closes and whether the key monitor
/// was still there.
@MainActor private final class AlertsSeen {
    var alerts: [NSAlert] = []
    var closesThen: [Int] = []
    var monitorThen: [Bool] = []
    weak var controller: Controller?
}

extension AppSuite {
    /// The Controller's key repeat wiring and the hidden icon window's path (spec 25.52, 25.54).
    @Suite @MainActor struct AppKeysTests {
        static func space(repeat held: Bool) -> NSEvent? {
            NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
                             context: nil, characters: " ", charactersIgnoringModifiers: " ", isARepeat: held,
                             keyCode: 49)
        }

        @Test func theControllerHandsTheKeyRepeatToThePanel() async throws {
            try await Rig.with { rig in
                let c = rig.controller()
                Settings.register()
                c.tab = 2
                c.lineView.lines = Grammar.popover(ScreenBuilder.screen(c.input))
                var acted: [Action] = []
                c.lineView.onAction = { acted.append($0) }
                let held = try #require(Self.space(repeat: true)), press = try #require(Self.space(repeat: false))
                // a fresh Settings tab, no focus: a held Space is not taken
                #expect(c.lineView.focus == nil && !c.lineView.controls.isEmpty)
                #expect(!c.handleKey(held))
                // the ring on a checkbox: a held Space flips it once, its repeats are taken and do nothing
                let toggle = Action.toggle(Settings.macFiguresInBar)
                c.lineView.focus(on: toggle, visible: true)
                #expect(c.handleKey(press))
                for _ in 0..<5 { #expect(c.handleKey(held)) }
                #expect(acted == [toggle])
            }
        }

        /// The real path of a key (lesson 2026-12-13): the event goes through the app's sendEvent to the key monitor
        /// the open panel installs, as a key pressed in the panel does, not to handleKey by hand.
        @Test func keysReachThePanelThroughTheAppsKeyMonitor() async throws {
            try await Rig.with { rig in
                let c = rig.controller()
                Settings.register()
                func key(_ code: UInt16, _ chars: String) throws -> NSEvent {
                    try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                                                  windowNumber: 0, context: nil, characters: chars,
                                                  charactersIgnoringModifiers: chars, isARepeat: false, keyCode: code))
                }
                c.installKeyMonitor()
                NSApplication.shared.sendEvent(try key(48, "\t"))
                #expect(c.tab == 1)
                NSApplication.shared.sendEvent(try key(53, "\u{1b}"))
                #expect(rig.closes == 1)
                c.dropKeyMonitor()
                #expect(c.keyMonitor == nil)
            }
        }

        /// A Controller whose hidden icon window answers with the first button and records what it saw.
        fileprivate static func controller(_ rig: Rig, _ seen: AlertsSeen) -> Controller {
            var seams = rig.seams
            seams.presentAlert = { alert in
                seen.alerts.append(alert)
                seen.closesThen.append(rig.closes)
                seen.monitorThen.append(seen.controller?.keyMonitor != nil)
                return .alertFirstButtonReturn
            }
            let c = Controller(places: rig.places, seams: seams)
            seen.controller = c
            rig.controllers.append(c)
            return c
        }

        @Test func theHiddenIconWindowGoesThroughKeyAlertWithThePanelClosed() async throws {
            try await Rig.with { rig in
                let seen = AlertsSeen()
                let c = Self.controller(rig, seen)
                // the panel shows, with its key monitor
                rig.shown = true
                c.keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { $0 }
                let hint = Grammar.hiddenIconHint(switchInSettings: true, notch: false)
                c.showHiddenIconHint(title: hint.title, text: hint.text, button: hint.button)
                // closed and the monitor gone before the window came
                #expect(seen.closesThen == [1] && seen.monitorThen == [false] && c.keyMonitor == nil)
                let alert = try #require(seen.alerts.first)
                #expect(alert.window.styleMask.contains(.nonactivatingPanel))
                #expect(alert.messageText == "tokenpanda is running")
                #expect(alert.buttons.map(\.title) == ["Open Menu Bar Settings", "OK"])
                #expect(alert.buttons.map(\.keyEquivalent) == ["\r", "\u{1b}"])
                #expect(rig.activates == 1)
                let menuBar = "x-apple.systempreferences:com.apple.ControlCenter-Settings.extension"
                #expect(rig.urls.map(\.absoluteString) == [menuBar])
            }
        }

        @Test func theOneButtonWindowOpensNothingAndClosesNoHiddenPanel() async throws {
            try await Rig.with { rig in
                let seen = AlertsSeen()
                let c = Self.controller(rig, seen)
                // macOS 14 and 15: OK alone, Return on it; its answer opens nothing; no panel, nothing to close
                let hint = Grammar.hiddenIconHint(switchInSettings: false, notch: true)
                c.showHiddenIconHint(title: hint.title, text: hint.text, button: hint.button)
                let one = try #require(seen.alerts.first)
                #expect(one.buttons.map(\.title) == ["OK"] && one.buttons.first?.keyEquivalent == "\r")
                #expect(one.window.styleMask.contains(.nonactivatingPanel))
                #expect(rig.closes == 0 && rig.urls.isEmpty && rig.activates == 1)
            }
        }
    }
}
