// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Testing
import UserNotifications
import Foundation
import AppKit
import Text
@testable import Feed
import Pace
@testable import UI

/// 0.1.9: VoiceOver roles and the keyboard, text that fits the panel, the key hint contrast, several settings folders,
/// the hook script check, the zap safe remove and the smaller fixes.
struct AccessTests {
    func tempDir() throws -> URL {
        let url = TestTemp.root.appendingPathComponent("tokenpanda-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    func screen(_ name: String) throws -> Screen {
        let input = try #require(Fixtures.all().first { $0.0 == name }?.1)
        return ScreenBuilder.screen(input)
    }

    // MARK: controls

    @Test func settingsControlsAreCheckboxesAndButtonsWithTheirState() throws {
        let lines = Grammar.popover(try screen("settings"))
        let c = Controls.extract(lines)
        // the tab strip: three tabs, Settings selected
        let tabs = c.filter { $0.kind == .tab }
        #expect(tabs.map(\.label) == ["Claude", "Mac", "Settings"])
        #expect(tabs.map(\.checked) == [false, false, true])
        // every setting is one checkbox (the box and the label together), with its state and its help
        let boxes = c.filter { $0.kind == .checkbox }
        #expect(boxes.map(\.label) == ["Open at login", "Mac figures in the bar", "Nudge at 80% and before the 5h end", "List price equivalent",
                                       "Keep the Mac awake while Claude works", "also while a session waits for you", "Reopen sessions after a restart"])
        #expect(boxes.map(\.checked) == [true, false, true, true, true, false, true])
        #expect(boxes.first { $0.label == "List price equivalent" }?.help == "tokens at list prices, not the plan price")
        #expect(boxes.allSatisfy { $0.cells == 4 + $0.label.count })
        // the plain buttons: Install and Quit, in reading order after the boxes
        let buttons = c.filter { $0.kind == .button }
        #expect(buttons.map(\.label) == ["Remove the status line entry", "Copy a problem report", "Quit, command Q"])
        #expect(buttons.map(\.action) == [.uninstall, .copyReport, .quit])
        #expect(buttons.first { $0.action == .copyReport }?.help == Grammar.reportHelp)
        // keys are stable: the same screen gives the same keys
        #expect(Controls.extract(lines).map(\.key) == c.map(\.key))
    }

    @Test func theWarningTabIsOneControlWithItsSpokenName() {
        let c = Controls.extract(Grammar.header(line: "Live from Claude Code", tab: 0, warn: true))
        #expect(c.map(\.label) == ["Claude", "Mac, warning", "Settings"])
        #expect(c[1].cells == 7)   // " Mac ", the dot, " "
    }

    @Test func claudeTabControlsIncludeSectionsAndFigures() throws {
        let c = Controls.extract(Grammar.popover(try screen("claude-overpace")))
        #expect(c.filter { $0.action.map { if case .section = $0 { return true } else { return false } } ?? false }.map(\.label)
                == ["Models", "Projects", "Sessions"])
        // a session figure and the model rows: focusable, their readout is the help
        let figures = c.filter { $0.kind == .figure }
        #expect(figures.count >= 6)
        #expect(figures.allSatisfy { $0.action == nil })
        // the key figures come first: the window sections, said whole, for the Down key too
        #expect(figures.first?.label.hasPrefix("Weekly, all models.") == true)
        #expect(figures.contains { $0.label.hasPrefix("5h window.") })
        #expect(figures.contains { $0.label.hasPrefix("Week of ") })
        let session = figures.first { $0.help != nil }
        #expect(session?.label == "workspace, Fable 5.1, context 405.6 thousand of 1 million, 41% used")
    }

    @Test func openSessionsShowTheSessionNameThenTheFolder() throws {
        var input = try #require(Fixtures.all().first { $0.0 == "claude-overpace" }?.1)
        let ids = input.feed.sessions.map(\.snapshot.sessionId)
        try #require(!ids.isEmpty)
        input.sessionNames = [ids[0]: "Release notes"]
        let plain = Grammar.popover(ScreenBuilder.screen(input)).map(\.plain)
        #expect(plain.contains { $0.hasPrefix(" Release notes  ") })
        input.sessionNames = [ids[0]: String(repeating: "Docs, tests and the release notes ", count: 3)]
        let long = Grammar.popover(ScreenBuilder.screen(input)).map(\.plain).first { $0.hasPrefix(" Docs") }
        #expect(long.map { $0.count <= Grammar.popCells + 1 } == true)
    }

    @Test func downReachesTheMacFigures() throws {
        let c = Controls.extract(Grammar.popover(try screen("mac")))
        let labels = c.filter { $0.kind == .figure }.map(\.label)
        for p in ["CPU ", "GPU ", "Memory ", "Battery "] { #expect(labels.contains { $0.hasPrefix(p) }, "\(p)") }
    }

    // MARK: the view: VoiceOver elements, press, keyboard focus

    @Test @MainActor func viewExposesRolesValuesAndPress() throws {
        let v = LineView()
        var pressed: [Action] = []
        v.onAction = { pressed.append($0) }
        v.lines = Grammar.popover(try screen("settings"))
        let kids = try #require(v.accessibilityChildren() as? [NSAccessibilityElement])
        // the tab strip is a tab group of three tabs
        let group = try #require(kids.first { $0.accessibilityRole() == .tabGroup })
        let tabs = try #require(group.accessibilityChildren() as? [NSAccessibilityElement])
        #expect(tabs.map { $0.accessibilityRole() } == [.radioButton, .radioButton, .radioButton])
        #expect(tabs.map { $0.accessibilitySubrole() } == [.tabButtonSubrole, .tabButtonSubrole, .tabButtonSubrole])
        #expect(tabs.map { ($0.accessibilityValue() as? NSNumber)?.intValue } == [0, 0, 1])
        // a checkbox with its state, label and help
        let boxes = kids.filter { $0.accessibilityRole() == .checkBox }
        #expect(boxes.count == 7)
        let price = try #require(boxes.first { $0.accessibilityLabel() == "List price equivalent" })
        #expect((price.accessibilityValue() as? NSNumber)?.intValue == 1)
        #expect(price.accessibilityHelp() == "tokens at list prices, not the plan price")
        // pressing runs the same action as a click
        #expect(price.accessibilityPerformPress())
        #expect(tabs[0].accessibilityPerformPress())
        let quit = try #require(kids.first { $0.accessibilityLabel() == "Quit, command Q" })
        #expect(quit.accessibilityRole() == .button)
        #expect(pressed == [.toggle("listPriceEquivalent"), .tab(0)])
        // text lines stay text, in reading order after the controls above them
        #expect(kids.contains { $0.accessibilityRole() == .staticText && $0.accessibilityLabel() == "This app makes no network calls. Usage comes from Claude Code's own status feed on this Mac." })
    }

    @Test @MainActor func elementsSurviveARenderSoTheCursorStays() throws {
        let v = LineView()
        let s = try screen("settings")
        v.lines = Grammar.popover(s)
        let before = try #require((v.accessibilityChildren() as? [NSAccessibilityElement])?.first { $0.accessibilityLabel() == "Mac figures in the bar" })
        var t = s.settings; t.macInBar = true
        var s2 = s; s2.settings = t
        v.lines = Grammar.popover(s2)
        let after = try #require((v.accessibilityChildren() as? [NSAccessibilityElement])?.first { $0.accessibilityLabel() == "Mac figures in the bar" })
        #expect(before === after)
        #expect((after.accessibilityValue() as? NSNumber)?.intValue == 1)
    }

    @Test func theNudgeRowNamesThe5hEndOnlyWhenThePlanHasIt() throws {
        var input = try #require(Fixtures.all().first { $0.0 == "settings" }?.1)
        #expect(Grammar.popover(ScreenBuilder.screen(input)).contains { $0.plain.contains("Nudge at 80% and before the 5h end") })
        input.feed.limits?.windows.removeValue(forKey: "five_hour")   // Ultra: weekly only
        let lines = Grammar.popover(ScreenBuilder.screen(input))
        #expect(lines.contains { $0.plain.hasSuffix("Nudge at 80%") })
        #expect(!lines.contains { $0.plain.contains("5h end") })
    }

    @Test @MainActor func macFiguresKeepTheirElementsWhenTheNumbersMove() throws {
        // CPU, memory and battery change every 2 s; VoiceOver's cursor must stay on the same element
        let v = LineView()
        let s = try screen("mac")
        v.lines = Grammar.popover(s)
        func find(_ p: String) -> NSAccessibilityElement? {
            (v.accessibilityChildren() as? [NSAccessibilityElement])?.first { ($0.accessibilityLabel() ?? "").hasPrefix(p) }
        }
        let cpu = try #require(find("CPU ")), mem = try #require(find("Memory ")), bat = try #require(find("Battery "))
        var m = s.mac; m.cpu += 7; m.cpuLine = "user 31%  system 9%  10 cores"
        if var b = m.battery { b.percent -= 3; m.battery = b }
        if var mm = m.memory { mm.usedCells = min(mm.usedCells + 9, 190); mm.usedLine = "27.1 of 36 GB (75%)"; m.memory = mm }
        var s2 = s; s2.mac = m
        v.lines = Grammar.popover(s2)
        #expect(find("CPU ") === cpu)
        #expect(find("Memory ") === mem)
        #expect(find("Battery ") === bat)
        #expect(cpu.accessibilityLabel()?.contains("user 31%") == true)
    }

    @Test @MainActor func keyboardFocusMovesInReadingOrderAndPresses() throws {
        let v = LineView()
        var pressed: [Action] = []
        v.onAction = { pressed.append($0) }
        v.lines = Grammar.popover(try screen("settings"))
        #expect(v.focus == nil && !v.focusVisible)
        // Space with nothing focused is left to the caller
        #expect(!v.moveFocus(.press))
        // down: the first control, the Claude tab; right along the strip; left back; right at the end stays
        #expect(v.moveFocus(.down))
        #expect(v.focus == 0 && v.focusVisible && v.controls[0].label == "Claude")
        #expect(v.moveFocus(.right) && v.controls[v.focus!].label == "Mac")
        #expect(v.moveFocus(.right) && v.controls[v.focus!].label == "Settings")
        #expect(v.moveFocus(.right) && v.controls[v.focus!].label == "Settings")
        #expect(v.moveFocus(.left) && v.controls[v.focus!].label == "Mac")
        // down from the strip goes into the tab, row by row; Space presses the focused checkbox
        _ = v.moveFocus(.right)
        #expect(v.moveFocus(.down) && v.controls[v.focus!].label == "Open at login")
        #expect(v.moveFocus(.down) && v.controls[v.focus!].label == "Mac figures in the bar")
        #expect(v.moveFocus(.press))
        #expect(pressed == [.toggle("macFiguresInBar")])
        // the focus follows its control through a render
        let key = v.controls[v.focus!].key
        v.lines = Grammar.popover(try screen("settings"))
        #expect(v.controls[v.focus!].key == key)
        // up from the top stays on the first control; the key map
        for _ in 0..<20 { _ = v.moveFocus(.up) }
        #expect(v.focus == 0)
        #expect(LineView.focusKey(forKeyCode: 49) == .press && LineView.focusKey(forKeyCode: 36) == .press && LineView.focusKey(forKeyCode: 76) == .press)
        #expect(LineView.focusKey(forKeyCode: 125) == .down && LineView.focusKey(forKeyCode: 126) == .up)
        #expect(LineView.focusKey(forKeyCode: 123) == .left && LineView.focusKey(forKeyCode: 124) == .right)
        #expect(LineView.focusKey(forKeyCode: 0) == nil)
        // focus(on:) puts it on the selected tab after Tab
        v.focus(on: .tab(2), visible: true)
        #expect(v.controls[v.focus!].label == "Settings")
    }

    @Test @MainActor func aControlThatGoesKeepsThePlaceInTheOrder() throws {
        let v = LineView()
        v.lines = Grammar.popover(try screen("claude-install-failed"))
        let install = try #require(v.controls.firstIndex { $0.action == .install })
        #expect(v.controls[install].kind == .button)
        v.focus(on: .install, visible: true)
        // after Install the button is gone: the focus stays at that place, on a control that exists
        v.lines = Grammar.popover(try screen("claude-overpace"))
        #expect(v.focus != nil && v.focus! < v.controls.count)
    }

    @Test func aLongTooltipBreaksOverLinesInsteadOfBeingCut() {
        let tip = "USD 38.20 list price equivalent  1240 added  310 removed  effort high"
        let rows = LineView.tipLines(tip, width: 47)
        #expect(rows.count == 2)
        #expect(rows.allSatisfy { $0.count <= 47 })
        #expect(rows.joined(separator: "  ") == tip)
        #expect(LineView.tipLines("short", width: 47) == ["short"])
    }

    // MARK: text that fits

    @Test func noLineInAnyFixtureRunsPastThePanel() throws {
        for (name, input) in Fixtures.all() {
            for tab in 0..<3 {
                var i = input; i.tab = tab
                for line in Grammar.popover(ScreenBuilder.screen(i)) {
                    #expect(line.cells <= Grammar.popCells + 1, "\(name) tab \(tab): \(line.plain)")
                }
            }
        }
    }

    @Test func wrapKeepsEveryWordAndFitsTheWidth() {
        #expect(Format.wrap("awake  2 sessions working", 42) == ["awake  2 sessions working"])
        let w = Format.wrap("Could not install the entry: cannot read settings.json: settings.json is not valid JSON", 46)
        #expect(w.allSatisfy { $0.count <= 46 })
        #expect(w.joined(separator: " ") == "Could not install the entry: cannot read settings.json: settings.json is not valid JSON")
        #expect(Format.wrap(String(repeating: "x", count: 50), 20) == [String(repeating: "x", count: 20), String(repeating: "x", count: 20), String(repeating: "x", count: 10)])
    }

    @Test func installErrorShowsOnTheClaudeTabWithItsReason() throws {
        let lines = Grammar.popover(try screen("claude-install-failed")).map(\.plain)
        let at = try #require(lines.firstIndex { $0.contains("Install the status line entry") })
        let text = lines[(at + 1)...].prefix { !$0.isEmpty }.map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: " ")
        #expect(text == "Could not install the entry: settings.json is not valid JSON")
    }

    @Test func settingsNotesFit() {
        let lines = Grammar.settingsTab(SettingsTab(macInBar: false, nudges: true, listPrice: true, nudgeNote: "Notifications are off in System Settings",
                                                    restoreSessions: true))
        let plain = lines.map(\.plain)
        // the note under Nudge, and under Reopen while that is on: one line each, whole
        #expect(plain.filter { $0 == "     Notifications are off in System Settings" }.count == 2)
        // and each is a button that opens the setting, said with what it does
        let links = Controls.extract(lines).filter { $0.action == .openNotificationSettings }
        #expect(links.count == 2)
        #expect(links.allSatisfy { $0.kind == .button && $0.label == "Notifications are off in System Settings, open System Settings" })
        // said once: as the link, not again as the help of Nudge or Reopen; drawn in the accent like a link
        let boxes = Controls.extract(lines).filter { $0.kind == .checkbox }
        #expect(!boxes.contains { ($0.help ?? "").contains("Notifications are off") })
        #expect(lines.flatMap(\.pieces).filter { $0.action == .openNotificationSettings }.allSatisfy { $0.style == .accent })
        // any other note stays help text, not a control
        let quiet = Grammar.settingsTab(SettingsTab(macInBar: false, nudges: true, listPrice: true, nudgeNote: "Notifications need the app bundle"))
        #expect(!Controls.extract(quiet).contains { $0.action == .openNotificationSettings })
        // the open question (S2d) is help text too, whole on one line, under Nudge and under Reopen while that is on
        let open = Grammar.settingsTab(SettingsTab(macInBar: false, nudges: true, listPrice: true, nudgeNote: Grammar.notificationsAsked,
                                                   restoreSessions: true))
        #expect(!Controls.extract(open).contains { $0.action == .openNotificationSettings })
        #expect(open.map(\.plain).filter { $0 == "     Notifications wait for your answer" }.count == 2)
        #expect(Controls.extract(open).filter { $0.kind == .checkbox && $0.help == Grammar.notificationsAsked }.count == 1)
        #expect(plain.contains("     one entry in ~/.claude/settings.json"))
        #expect(plain.contains("     a closed lid on battery still sleeps"))
    }

    @Test func thePanelIsNeverTallerThanTheScreen() {
        #expect(PanelSize.height(content: 600, visible: 1000) == 600)       // fits: as tall as the lines
        #expect(PanelSize.height(content: 700, visible: 600) == 540)        // a small screen: capped, it scrolls
        #expect(PanelSize.height(content: 700, visible: 150) == 200)        // never under the minimum
        #expect(PanelSize.height(content: 150, visible: 150) == 150)        // short lines stay short
        #expect(PanelSize.height(content: 700, visible: nil) == 700)        // no screen known: the lines
    }

    @Test func notificationPermissionFollowsWhatSystemSettingsSaysNow() {
        #expect(NotificationPermission.from(.authorized) == .allowed)
        #expect(NotificationPermission.from(.provisional) == .allowed)
        #expect(NotificationPermission.from(.denied) == .denied)
        #expect(NotificationPermission.from(.notDetermined) == .undecided)   // never asked, or reset: asked again
    }

    @Test func thePrivacySentenceIsOneElement() throws {
        let lines = Grammar.popover(try screen("settings"))
        let at = try #require(lines.firstIndex { $0.plain.contains("This app makes no network calls") })
        #expect(lines[at].label == "This app makes no network calls. Usage comes from Claude Code's own status feed on this Mac.")
        #expect(lines[at + 1].hidden)
        // the Claude tab before Install says it too
        let nohook = Grammar.popover(try screen("claude-nohook"))
        let n = try #require(nohook.firstIndex { $0.plain.contains("This app makes no network calls") })
        #expect(nohook[n].label == lines[at].label)
        #expect(nohook[n + 1].hidden)
    }

    @Test func versionLineInSettings() throws {
        var v = Fixtures.input(tab: 2); v.version = "0.1.19"
        #expect(Grammar.popover(ScreenBuilder.screen(v)).map(\.plain).contains(" tokenpanda 0.1.19"))
        // the Settings fixture takes the bundle's version, never a number of its own (0.1.19; it said 0.1.15 in every
        // later build): in the tests there is no tokenpanda bundle, so no version line
        let plain = Grammar.popover(try screen("settings")).map(\.plain)
        #expect(Fixtures.bundleVersion == nil)
        #expect(!plain.contains { $0.contains("tokenpanda 0.1.15") })
        #expect(!plain.contains { $0.hasPrefix(" tokenpanda ") })
        var i = Fixtures.input(tab: 2); i.version = nil
        #expect(!Grammar.popover(ScreenBuilder.screen(i)).map(\.plain).contains { $0.contains("tokenpanda 0") })
    }

    // MARK: first call, week label, spoken weekday

    @Test func firstCallSaysWaitingForTheFirstReply() throws {
        let input = try #require(Fixtures.all().first { $0.0 == "claude-firstreply" }?.1)
        #expect(ScreenBuilder.limitsView(input) == .firstReply)
        let plain = Grammar.limits(.firstReply).map(\.plain)
        #expect(plain.filter { $0 == " waiting for the first reply" }.count == 2)
        #expect(!plain.contains { $0.contains("open Claude Code once") })
        // no session open at all: still "open Claude Code once"
        var none = input; none.feed.sessions = []
        #expect(ScreenBuilder.limitsView(none) == .noSession)
    }

    @Test func aSundayEveningResetLabelsTheNewWeekByItsMonday() throws {
        let input = try #require(Fixtures.all().first { $0.0 == "claude-week-rolled" }?.1)
        let weeks = ScreenBuilder.weekViews(input)
        #expect(weeks.map(\.date) == ["28 Sep", "5 Oct", "12 Oct", "19 Oct"])
        #expect(weeks.last?.note == "no reply yet")
        #expect(Set(weeks.map(\.date)).count == weeks.count)
    }

    @Test func theItemSaysTheWeekdayInFull() {
        let label = ScreenBuilder.item(Fixtures.input(weekly: 61)).label
        #expect(label.contains("resets Sunday 18:00"))
        #expect(!label.contains("sun "))
    }

    // MARK: key hint contrast

    func lin(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
    func lum(_ c: RGBA) -> Double { 0.2126 * lin(c.r) + 0.7152 * lin(c.g) + 0.0722 * lin(c.b) }
    func over(_ top: RGBA, _ ground: RGBA) -> RGBA {
        RGBA(r: top.r * top.a + ground.r * (1 - top.a), g: top.g * top.a + ground.g * (1 - top.a), b: top.b * top.a + ground.b * (1 - top.a))
    }
    func ratio(_ a: RGBA, _ b: RGBA) -> Double { let x = lum(a), y = lum(b); return (max(x, y) + 0.05) / (min(x, y) + 0.05) }

    @Test func keyHintsPassAAEvenOverAWhiteDesktop() {
        // the tint over the draft's dark stage, and over pure white: the brightest ground the glass can have, since the
        // material under the tint only darkens what is behind it
        let dark = over(Tokens.tint, Tokens.stage), bright = over(Tokens.tint, Tokens.white)
        #expect(ratio(Tokens.quiet, dark) >= 4.5)
        #expect(ratio(Tokens.quiet, bright) >= 4.5)
        // still below the default text, so the foot stays quieter than the figures
        #expect(lum(Tokens.quiet) < lum(Tokens.text))
    }

    @Test func everyTextTokenPassesAAEvenOverAWhiteDesktop() {
        let dark = over(Tokens.tint, Tokens.stage), bright = over(Tokens.tint, Tokens.white)
        // every colour drawn as text: figures, titles, the dim lines, the foot, the accent glyphs, the hit mark, a hovered tab
        let text: [(String, RGBA)] = [("text", Tokens.text), ("bold", Tokens.bold), ("dim", Tokens.dim), ("quiet", Tokens.quiet),
                                      ("accent", Tokens.accent), ("warning", Tokens.warning), ("white", Tokens.white)]
        for (name, c) in text {
            #expect(ratio(c, dark) >= 4.5, "\(name) over the dark stage")
            #expect(ratio(c, bright) >= 4.5, "\(name) over white")
        }
        // the hues and the coral fill bars only, never text: 3 to 1 for graphics (WCAG 1.4.11)
        // and the free memory cells (audit R-2, 0.1.14)
        for c in [Tokens.magenta, Tokens.yellow, Tokens.cyan, Tokens.green, Tokens.blue, Tokens.blue2, Tokens.procWhite, Tokens.coral, Tokens.dimmer] {
            #expect(ratio(c, bright) >= 3)
        }
        // the free cells stay quieter than the dim lines
        #expect(lum(Tokens.dimmer) < lum(Tokens.dim))
        // the dim lines stay below the default text, so the figures lead
        #expect(lum(Tokens.dim) < lum(Tokens.text))
    }

    // MARK: light mode (0.1.11)

    @Test func everyLightTokenPassesAAOverBlackAndWhiteDesktops() {
        // the light tint over white, and over black: the darkest ground the light glass can have
        let bright = over(Tokens.tintLight, Tokens.white), darkest = over(Tokens.tintLight, RGBA(hex: 0x000000))
        let text: [(String, RGBA)] = [("text", Tokens.text), ("bold", Tokens.bold), ("dim", Tokens.dim), ("quiet", Tokens.quiet),
                                      ("accent", Tokens.accent), ("warning", Tokens.warning)]
        for (name, c) in text {
            #expect(ratio(Tokens.light(c), bright) >= 4.5, "\(name) light over white")
            #expect(ratio(Tokens.light(c), darkest) >= 4.5, "\(name) light over black")
        }
        // ink on the selected tab and on the selected sub tab
        #expect(ratio(Tokens.light(Tokens.inkOnAccent), Tokens.light(Tokens.accent)) >= 4.5)
        #expect(ratio(Tokens.light(Tokens.inkOnBold), Tokens.light(Tokens.bold)) >= 4.5)
        // the hues, the coral fill and the free memory cells are graphics: 3 to 1 (WCAG 1.4.11)
        for c in [Tokens.magenta, Tokens.yellow, Tokens.cyan, Tokens.green, Tokens.blue, Tokens.blue2, Tokens.procWhite, Tokens.coral, Tokens.dimmer] {
            #expect(ratio(Tokens.light(c), bright) >= 3)
            #expect(ratio(Tokens.light(c), darkest) >= 3)
        }
        // the same order as dark: figures lead, the dim lines sit below them
        #expect(lum(Tokens.light(Tokens.dim)) > lum(Tokens.light(Tokens.text)))
        // the bar track shows over both desktops, and the fill stands apart from it (graphics, 3 to 1)
        let track = Tokens.light(Tokens.track)
        #expect(ratio(track, bright) >= 1.5 && ratio(track, darkest) >= 1.5)
        #expect(ratio(Tokens.light(Tokens.accent), track) >= 3)
        // the tooltip text reads on its box
        #expect(ratio(Tokens.light(Tokens.text), Tokens.light(Tokens.box)) >= 4.5)
    }

    @Test func everyTokenHasALightPartner() {
        let all = [Tokens.text, Tokens.bold, Tokens.dim, Tokens.dimmer, Tokens.quiet, Tokens.accent, Tokens.track, Tokens.trackStale,
                   Tokens.coral, Tokens.warning, Tokens.box, Tokens.selection, Tokens.inkOnAccent, Tokens.inkOnBold, Tokens.white,
                   Tokens.tint, Tokens.stage, Tokens.magenta, Tokens.yellow, Tokens.cyan, Tokens.green, Tokens.blue, Tokens.blue2, Tokens.procWhite]
        for c in all { #expect(Tokens.light(c) != c) }
        // alpha survives the swap: the stale track stays faint
        #expect(Tokens.light(Tokens.trackStale).a == Tokens.trackStale.a)
    }

    // MARK: several settings folders, the script check, the zap safe remove

    @Test func configFoldersFindsTheUsualPlacesAndTheEnvironment() throws {
        let home = try tempDir()
        let fm = FileManager.default
        // nothing there yet: ~/.claude
        #expect(ConfigFolders.find(home: home, environment: [:]).map(\.lastPathComponent) == [".claude"])
        try fm.createDirectory(at: home.appendingPathComponent(".claude"), withIntermediateDirectories: true)
        try fm.createDirectory(at: home.appendingPathComponent(".claude-work"), withIntermediateDirectories: true)
        try "{}".write(to: home.appendingPathComponent(".claude-work/settings.json"), atomically: true, encoding: .utf8)
        try fm.createDirectory(at: home.appendingPathComponent(".claude-backup/projects"), withIntermediateDirectories: true)   // a copy with transcripts only
        try fm.createDirectory(at: home.appendingPathComponent(".claude-empty"), withIntermediateDirectories: true)   // neither settings nor projects
        try fm.createDirectory(at: home.appendingPathComponent("elsewhere/cc"), withIntermediateDirectories: true)
        let env = ["CLAUDE_CONFIG_DIR": home.appendingPathComponent("elsewhere/cc").path]
        let found = ConfigFolders.find(home: home, environment: env)
        // Install goes only where settings live: the backup copy with transcripts only is left out
        #expect(found.map { ConfigFolders.display($0, home: home) } == ["~/.claude", "~/elsewhere/cc", "~/.claude-work"])
        let ids = found.map { ConfigFolders.id(for: $0, home: home) }
        #expect(ids[0] == nil && ids[1]?.hasPrefix("elsewhere-cc-") == true && ids[2]?.hasPrefix("claude-work-") == true)
        // nor are its transcripts counted: they are copies of ~/.claude's (second audit, F-70)
        #expect(ConfigFolders.transcriptFolders(home: home, environment: env).map { ConfigFolders.display($0, home: home) }
                == ["~/.claude", "~/elsewhere/cc", "~/.claude-work"])
        // only a CLAUDE_CONFIG_DIR folder: ~/.claude is not created for it
        let home2 = try tempDir()
        try fm.createDirectory(at: home2.appendingPathComponent("cfg"), withIntermediateDirectories: true)
        #expect(ConfigFolders.find(home: home2, environment: ["CLAUDE_CONFIG_DIR": home2.appendingPathComponent("cfg").path]).map(\.lastPathComponent) == ["cfg"])
    }

    @Test func installAndRemoveInEverySettingsFolder() throws {
        let home = try tempDir(), data = try tempDir()
        let fm = FileManager.default
        let a = home.appendingPathComponent(".claude"), b = home.appendingPathComponent(".claude-work")
        for d in [a, b] { try fm.createDirectory(at: d, withIntermediateDirectories: true) }
        // each folder has its own status line before
        try "{\"statusLine\":{\"type\":\"command\",\"command\":\"echo A\"}}".write(to: a.appendingPathComponent("settings.json"), atomically: true, encoding: .utf8)
        try "{\"statusLine\":{\"type\":\"command\",\"command\":\"echo B\"},\"model\":\"x\"}".write(to: b.appendingPathComponent("settings.json"), atomically: true, encoding: .utf8)
        let set = HookSet(folders: [a, b], dataDir: data, home: home)
        #expect(set.targets == ["~/.claude", "~/.claude-work"])
        #expect(!set.status().installed && !set.status().anyInstalled)
        let done = try set.install()
        #expect(done.count == 2)
        let st = set.status()
        #expect(st.installed && st.anyInstalled && st.targets == ["~/.claude", "~/.claude-work"])
        // two scripts, each chaining its own folder's command, writing to the one sessions folder
        let scriptA = try String(contentsOf: data.appendingPathComponent("hook.sh"), encoding: .utf8)
        let scriptB = try String(contentsOf: set.hooks[1].hookPath, encoding: .utf8)
        #expect(scriptA.contains("PREV='echo A'") && scriptB.contains("PREV='echo B'"))
        #expect(scriptA.contains(data.appendingPathComponent("sessions").path) && scriptB.contains(data.appendingPathComponent("sessions").path))
        // Remove puts both back and the sessions folder goes with the last one
        try set.uninstall(previousCommand: { _ in nil }, previousRefresh: { _ in nil })
        let oa = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: a.appendingPathComponent("settings.json"))) as? [String: Any])
        let ob = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: b.appendingPathComponent("settings.json"))) as? [String: Any])
        #expect((oa["statusLine"] as? [String: Any])?["command"] as? String == "echo A")
        #expect((ob["statusLine"] as? [String: Any])?["command"] as? String == "echo B")
        #expect(ob["model"] as? String == "x")
        #expect(!fm.fileExists(atPath: data.appendingPathComponent("sessions").path))
        #expect(!fm.fileExists(atPath: set.hooks[1].hookPath.path))
    }

    @Test func aNewFolderLeavesTheOthersInstalledAndInstallAddsIt() throws {
        let home = try tempDir(), data = try tempDir()
        let a = home.appendingPathComponent(".claude"), b = home.appendingPathComponent(".claude-work")
        try FileManager.default.createDirectory(at: a, withIntermediateDirectories: true)
        _ = try HookSet(folders: [a], dataDir: data, home: home).install()
        try FileManager.default.createDirectory(at: b, withIntermediateDirectories: true)
        let both = HookSet(folders: [a, b], dataDir: data, home: home)
        let st = both.status()
        #expect(!st.installed && st.anyInstalled)
        let s = ScreenBuilder.screen(Fixtures.input(hook: st, tab: 2)).settings
        #expect(s.hookSomeInstalled && !s.hookInstalled)
        let plain = Grammar.settingsTab(s).map(\.plain)
        #expect(plain.contains(" Install the status line entry") && plain.contains(" Remove the status line entry"))
        #expect(try both.install().count == 1)
        #expect(both.status().installed)
    }

    @Test func removeDeletesTheSettingsFileInstallCreated() throws {
        let dir = try tempDir()
        let settings = dir.appendingPathComponent("cfg/settings.json")
        let hook = Hook(settingsURL: settings, dataDir: dir)
        _ = try hook.install()
        #expect(FileManager.default.fileExists(atPath: settings.path))
        try hook.uninstall(previousCommand: nil)
        #expect(!FileManager.default.fileExists(atPath: settings.path))
        // a file that existed before stays, even when it ends up empty
        try "{}".write(to: settings, atomically: true, encoding: .utf8)
        _ = try hook.install()
        try hook.uninstall(previousCommand: nil)
        #expect(try String(contentsOf: settings, encoding: .utf8).contains("{"))
    }

    @Test func afterAZapTheStatusSaysTheScriptIsGoneAndInstallPutsItBack() throws {
        let dir = try tempDir()
        let settings = dir.appendingPathComponent("settings.json")
        try "{\"statusLine\":{\"type\":\"command\",\"command\":\"echo mine\"}}".write(to: settings, atomically: true, encoding: .utf8)
        let hook = Hook(settingsURL: settings, dataDir: dir)
        _ = try hook.install()
        // brew zap without the remove: the data folder with hook.sh and the backup is gone, settings.json still points at it
        try FileManager.default.removeItem(at: hook.hookPath)
        try FileManager.default.removeItem(at: hook.backupPath)
        let st = hook.status()
        #expect(!st.installed && st.scriptMissing)
        let lines = Grammar.settingsTab(ScreenBuilder.screen(Fixtures.input(hook: st, tab: 2)).settings).map(\.plain)
        #expect(lines.contains("     the hook script is gone, Install puts it"))
        // Install again: the script is back, chaining the command the app kept in its preferences
        let again = try hook.install(previousFallback: "echo mine")
        #expect(again.installed && again.previousCommand == "echo mine")
        #expect(try String(contentsOf: hook.hookPath, encoding: .utf8).contains("PREV='echo mine'"))
        #expect(hook.status().installed)
    }

    @Test func theCaskZapRunsTheAppsRemoveAndNotOnUpgrade() throws {
        let here = URL(fileURLWithPath: #filePath)
        let cask = try String(contentsOf: here.deletingLastPathComponent().appendingPathComponent("../../Casks/tokenpanda.rb").standardizedFileURL, encoding: .utf8)
        let zap = try #require(cask.range(of: "zap ")).lowerBound
        let flag = try #require(cask.range(of: "dev.tokenpanda.app/remove.sh")).lowerBound
        #expect(flag > zap)   // inside the zap stanza
        let uninstall = try #require(cask.range(of: "uninstall quit:"))
        #expect(!cask[uninstall.lowerBound..<zap].contains("remove.sh"))
        // the zap runs the script with /bin/sh, not the app binary, which Homebrew before 7.0.10 has deleted by then
        #expect(!cask[zap...].contains("MacOS/tokenpanda"))
    }

    // MARK: the .tmp leak

    @Test func scanDeletesTmpFilesACancelledHookLeft() async throws {
        let dir = try tempDir()
        let sessions = dir.appendingPathComponent("sessions")
        try FileManager.default.createDirectory(at: sessions, withIntermediateDirectories: true)
        let now = Date()
        let old = sessions.appendingPathComponent("abc.json.tmp"), fresh = sessions.appendingPathComponent("def.json.tmp")
        for u in [old, fresh] { try "{".write(to: u, atomically: false, encoding: .utf8) }
        try FileManager.default.setAttributes([.modificationDate: now.addingTimeInterval(-120)], ofItemAtPath: old.path)
        _ = await FeedReader(dataDir: dir).scan(now: now)
        #expect(!FileManager.default.fileExists(atPath: old.path))
        #expect(FileManager.default.fileExists(atPath: fresh.path))   // a hook run may be writing it right now
    }

    // MARK: 0.1.9 check: id collision, remove without the app

    @Test func dashAndUnderscoreFoldersNeverShareAScriptOrBackup() throws {
        let home = try tempDir(), data = try tempDir()
        let fm = FileManager.default
        let dash = home.appendingPathComponent(".claude-work"), under = home.appendingPathComponent(".claude_work")
        for d in [dash, under] { try fm.createDirectory(at: d, withIntermediateDirectories: true) }
        try "{\"model\":\"x\"}".write(to: dash.appendingPathComponent("settings.json"), atomically: true, encoding: .utf8)
        try "{\"statusLine\":{\"type\":\"command\",\"command\":\"under.sh\"}}".write(to: under.appendingPathComponent("settings.json"), atomically: true, encoding: .utf8)
        let set = HookSet(folders: [dash, under], dataDir: data, home: home)
        #expect(Set(set.hooks.map(\.hookPath)).count == 2 && Set(set.hooks.map(\.backupPath)).count == 2)
        // the id is stable: the same folder gives the same name every time
        #expect(ConfigFolders.id(for: dash, home: home) == ConfigFolders.id(for: dash, home: home))
        _ = try set.install()
        let sDash = try String(contentsOf: set.hooks[0].hookPath, encoding: .utf8), sUnder = try String(contentsOf: set.hooks[1].hookPath, encoding: .utf8)
        #expect(sDash.contains("PREV=''") && sUnder.contains("PREV='under.sh'"))
        try set.uninstall(previousCommand: { _ in nil }, previousRefresh: { _ in nil })
        let od = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: dash.appendingPathComponent("settings.json"))) as? [String: Any])
        let ou = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: under.appendingPathComponent("settings.json"))) as? [String: Any])
        #expect(od["statusLine"] == nil && od["model"] as? String == "x")
        #expect((ou["statusLine"] as? [String: Any])?["command"] as? String == "under.sh")
    }

    func runSh(_ path: URL) throws -> Int32 {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = [path.path]
        p.standardOutput = FileHandle.nullDevice
        try p.run(); p.waitUntilExit()
        return p.terminationStatus
    }

    @Test func removeScriptPutsEverythingBackWithoutTheApp() throws {
        let home = try tempDir(), data = try tempDir().appendingPathComponent("Application Support/dev.tokenpanda.app")
        let fm = FileManager.default
        let a = home.appendingPathComponent(".claude"), b = home.appendingPathComponent(".claude_work"), c = home.appendingPathComponent("it's here")
        for d in [a, b, c] { try fm.createDirectory(at: d, withIntermediateDirectories: true) }
        try "{\"statusLine\":{\"type\":\"command\",\"command\":\"echo A\",\"padding\":2,\"refreshInterval\":60},\"model\":\"x\"}".write(to: a.appendingPathComponent("settings.json"), atomically: true, encoding: .utf8)
        try "{\"other\":1}".write(to: b.appendingPathComponent("settings.json"), atomically: true, encoding: .utf8)
        // c has no settings.json: Install creates it, the script deletes it again
        let set = HookSet(folders: [a, b, c], dataDir: data, home: home)
        _ = try set.install()
        let script = try #require(set.removeScriptPath)
        #expect(fm.isExecutableFile(atPath: script.path))
        // zap on an old Homebrew: the app is gone, the data folder is still there, the script runs
        #expect(try runSh(script) == 0)
        let oa = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: a.appendingPathComponent("settings.json"))) as? [String: Any])
        let sl = try #require(oa["statusLine"] as? [String: Any])
        #expect(sl["command"] as? String == "echo A" && sl["padding"] as? Int == 2 && sl["refreshInterval"] as? Int == 60 && oa["model"] as? String == "x")
        let ob = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: b.appendingPathComponent("settings.json"))) as? [String: Any])
        #expect(ob["statusLine"] == nil && ob["other"] as? Int == 1)
        #expect(!fm.fileExists(atPath: c.appendingPathComponent("settings.json").path))
        // a statusLine the user changed since is left alone; running it twice changes nothing
        try "{\"statusLine\":{\"type\":\"command\",\"command\":\"mine.sh\"}}".write(to: b.appendingPathComponent("settings.json"), atomically: true, encoding: .utf8)
        #expect(try runSh(script) == 0)
        #expect(try String(contentsOf: b.appendingPathComponent("settings.json"), encoding: .utf8).contains("mine.sh"))
        // after Remove in the app, nothing is ours: the script goes
        _ = try set.install()
        try set.uninstall(previousCommand: { _ in nil }, previousRefresh: { _ in nil })
        #expect(!fm.fileExists(atPath: script.path))
    }

    @Test func aDanglingLinkStaysALinkAfterRemoveInTheAppAndInTheScript() throws {
        // settings.json is a link into a dotfiles folder whose file does not exist yet: Install writes that file;
        // Remove (the app's and remove.sh) deletes it again and keeps the link, as the user had it (audit F-5, 04.11)
        let fm = FileManager.default
        for viaScript in [false, true] {
            let home = try tempDir(), data = try tempDir().appendingPathComponent("Application Support/dev.tokenpanda.app")
            let claude = home.appendingPathComponent(".claude"), dots = home.appendingPathComponent("dotfiles")
            for d in [claude, dots] { try fm.createDirectory(at: d, withIntermediateDirectories: true) }
            let link = claude.appendingPathComponent("settings.json"), target = dots.appendingPathComponent("claude.json")
            try fm.createSymbolicLink(atPath: link.path, withDestinationPath: target.path)
            let set = HookSet(folders: [claude], dataDir: data, home: home)
            _ = try set.install()
            #expect(fm.fileExists(atPath: target.path))
            if viaScript { #expect(try runSh(try #require(set.removeScriptPath)) == 0) }
            else { try set.uninstall(previousCommand: { _ in nil }, previousRefresh: { _ in nil }) }
            #expect(!fm.fileExists(atPath: target.path), viaScript ? "script" : "app")
            let type = try fm.attributesOfItem(atPath: link.path)[.type] as? FileAttributeType
            #expect(type == .typeSymbolicLink, viaScript ? "script" : "app")
            #expect(try fm.destinationOfSymbolicLink(atPath: link.path) == target.path)
        }
    }

    // MARK: 0.1.9 check: what VoiceOver reads instead of glyph names

    @MainActor func spokenTree(_ name: String, tab: Int? = nil) throws -> [(NSAccessibility.Role?, String, String?)] {
        let input = try #require(Fixtures.all().first { $0.0 == name }?.1)
        var i = input; if let tab { i.tab = tab }
        let v = LineView()
        v.lines = Grammar.popover(ScreenBuilder.screen(i))
        func walk(_ es: [NSAccessibilityElement]) -> [(NSAccessibility.Role?, String, String?)] {
            es.flatMap { e in [(e.accessibilityRole(), e.accessibilityLabel() ?? "", e.accessibilityHelp())] + walk((e.accessibilityChildren() as? [NSAccessibilityElement]) ?? []) }
        }
        return walk((v.accessibilityChildren() as? [NSAccessibilityElement]) ?? [])
    }

    static let glyphs: [Character] = ["\u{2588}", "\u{2589}", "\u{258A}", "\u{258B}", "\u{258C}", "\u{258D}", "\u{258E}", "\u{258F}", "\u{2590}",
                                      "\u{2594}", "\u{26C1}", "\u{26F6}", "\u{26DD}", "\u{2595}", "\u{2502}"]

    @Test @MainActor func noElementIsReadAsGlyphNames() throws {
        for (name, input) in Fixtures.all() {
            for tab in 0..<3 {
                var i = input; i.tab = tab
                let v = LineView()
                v.lines = Grammar.popover(ScreenBuilder.screen(i))
                func walk(_ es: [NSAccessibilityElement]) -> [String] {
                    es.flatMap { [$0.accessibilityLabel() ?? ""] + walk(($0.accessibilityChildren() as? [NSAccessibilityElement]) ?? []) }
                }
                for label in walk((v.accessibilityChildren() as? [NSAccessibilityElement]) ?? []) {
                    #expect(!label.contains { Self.glyphs.contains($0) }, "\(name) tab \(tab): \(label)")
                }
            }
        }
    }

    @Test @MainActor func sectionsWeeksAndTheGridSayTheStyleGuidesLabels() throws {
        let claude = try spokenTree("claude-overpace").map(\.1)
        #expect(claude.contains("Weekly, all models. 61% used. Resets Sunday 18:00, in 3 days 3 hours. Over pace, limit Sunday 01:20 at this rate. 0.5% an hour left."))
        #expect(claude.contains("Week of 28 September, 100%, hit the limit Thursday 16:10"))
        #expect(claude.contains("Week of 12 October, 61%, so far"))
        #expect(claude.contains("Fable 5.1, 1.02 billion tokens, 49% of 7 days"))
        #expect(claude.contains("list price equivalent, 7 days, 1,140 US dollars"))
        // the section's other lines are not read a second time
        #expect(!claude.contains { $0.hasPrefix("Resets Sun") || $0 == "0.5% an hour left" })
        let mac = try spokenTree("mac")
        let grid = try #require(mac.first { $0.0 == .image })
        #expect(grid.1 == "Memory 25.5 of 36 gigabytes, 71%, free 10.5 gigabytes, swap 0.9 gigabytes, pressure normal")
        #expect(mac.filter { $0.0 == .image }.count == 1)
        #expect(mac.contains { $0.1.hasPrefix("CPU ") && $0.1.contains("% , ") == false && $0.1.contains("cores") })
        #expect(mac.contains { $0.1.hasPrefix("Battery ") && $0.1.contains("health normal") && $0.1.contains("cycles") })
        // a process row says its figure once, and no help repeats it
        let row = try #require(mac.first { $0.1.contains("% CPU") })
        #expect(row.2 == nil)
    }

    @Test @MainActor func checkboxHelpIsSaidOnceAndTheRuleIsSilent() throws {
        let t = try spokenTree("settings")
        let price = try #require(t.first { $0.1 == "List price equivalent" })
        #expect(price.2 == "tokens at list prices, not the plan price")
        #expect(!t.contains { $0.0 == .staticText && $0.1 == "tokens at list prices, not the plan price" })
        #expect(!t.contains { $0.1.contains("\u{2594}") })
    }

    @Test @MainActor func thePointerLandsOnTheElementUnderIt() throws {
        let v = LineView()
        v.lines = Grammar.popover(try screen("settings"))
        // the Settings tab: line 2 of the header, its cells from the controls
        let tab = try #require(v.controls.first { $0.label == "Settings" })
        let r = v.controlRect(tab)
        let e = try #require(v.element(atViewPoint: NSPoint(x: r.midX, y: r.midY)))
        #expect(e.accessibilityLabel() == "Settings" && e.accessibilityRole() == .radioButton)
        let box = try #require(v.controls.first { $0.label == "List price equivalent" })
        let rb = v.controlRect(box)
        #expect(v.element(atViewPoint: NSPoint(x: rb.midX, y: rb.midY))?.accessibilityRole() == .checkBox)
    }

    @Test @MainActor func wrappedTextIsReadOnceAndWhole() throws {
        let t = try spokenTree("claude-install-failed").map(\.1)
        #expect(t.contains("Could not install the entry: settings.json is not valid JSON"))
        #expect(!t.contains { $0.hasPrefix("settings.json: settings.json") || $0 == "object" })
    }

    @Test @MainActor func aSessionsNameAndModelAreSaidOnce() throws {
        let t = try spokenTree("claude-overpace").map(\.1)
        #expect(t.contains("workspace, Fable 5.1, context 405.6 thousand of 1 million, 41% used"))
        #expect(!t.contains("workspace  Fable 5.1"))
        // a session that has not replied keeps its name line: it has no figure line to carry it
        #expect(try spokenTree("claude-firstreply").map(\.1).contains("workspace  Fable 5.1"))
    }

    @Test func theRemoveScriptIsWrittenForAnEntryAnOlderVersionInstalled() throws {
        let home = try tempDir(), data = try tempDir()
        let a = home.appendingPathComponent(".claude")
        try FileManager.default.createDirectory(at: a, withIntermediateDirectories: true)
        let set = HookSet(folders: [a], dataDir: data, home: home)
        _ = try set.install()
        // as 0.1.8 left it: the entry and hook.sh, no remove.sh
        let script = try #require(set.removeScriptPath)
        try FileManager.default.removeItem(at: script)
        set.writeRemoveScript()   // what launch does
        #expect(FileManager.default.isExecutableFile(atPath: script.path))
        // with no entry of ours, launch writes nothing
        try set.uninstall(previousCommand: { _ in nil }, previousRefresh: { _ in nil })
        set.writeRemoveScript()
        #expect(!FileManager.default.fileExists(atPath: script.path))
    }
}

/// 0.1.15: the hidden icon window by version and screen, the notification reads in order and VoiceOver in a capped
/// panel (audit F-1, F-4, F-5).
extension AccessTests {
    @Test func theHiddenIconHintOffersTheSwitchOnlyWhereThereIsOne() {
        for notch in [true, false, nil] as [Bool?] {
            // macOS 26: the Menu Bar pane switches an app's icon off and on; the button opens it
            let now = Grammar.hiddenIconHint(switchInSettings: true, notch: notch)
            #expect(now.text.contains("System Settings, Menu Bar"))
            #expect(now.button == "Open Menu Bar Settings")
            // macOS 14 and 15: Control Center switches only Apple's items, so no pane is named and no button offered
            let old = Grammar.hiddenIconHint(switchInSettings: false, notch: notch)
            #expect(!old.text.contains("System Settings"))
            #expect(old.button == nil)
            // the notch only on a Mac with one, both causes when not known (0.1.14 named it on every Mac); a full bar
            // and a menu bar manager on every Mac, which the check catches too (0.1.15, audit F-1)
            for h in [now, old] {
                #expect(h.title == "tokenpanda is running")
                #expect(h.text.contains("notch") == (notch != false))
                #expect(h.text.contains("left out") == (notch == nil || (h.button != nil && notch == false)))
                #expect(h.text.contains("menu bar is full"))
                #expect(h.text.contains("Bartender or Ice"))
                #expect(!h.text.contains("\u{2014}") && !h.text.contains("\u{2013}") && !h.text.contains("\u{00B7}") && !h.text.contains("\u{7C}"))
            }
        }
        // the six texts, word for word as spec section 20.3 has them
        // swiftlint:disable line_length
        #expect(Grammar.hiddenIconHint(switchInSettings: true, notch: true).text == "Its icon is not visible in the menu bar. It may be switched off in System Settings, Menu Bar, hidden behind the notch when the menu bar is full, or kept out of view by an app that hides menu bar icons, such as Bartender or Ice.")
        #expect(Grammar.hiddenIconHint(switchInSettings: true, notch: false).text == "Its icon is not visible in the menu bar. It may be switched off in System Settings, Menu Bar, left out when the menu bar is full, or kept out of view by an app that hides menu bar icons, such as Bartender or Ice.")
        #expect(Grammar.hiddenIconHint(switchInSettings: true, notch: nil).text == "Its icon is not visible in the menu bar. It may be switched off in System Settings, Menu Bar, left out or hidden behind the notch when the menu bar is full, or kept out of view by an app that hides menu bar icons, such as Bartender or Ice.")
        #expect(Grammar.hiddenIconHint(switchInSettings: false, notch: true).text == "Its icon is not visible in the menu bar, most likely because the menu bar is full and the icon is hidden behind the notch. Quitting another menu bar app makes room for it. An app that hides menu bar icons, such as Bartender or Ice, can also keep it out of view.")
        #expect(Grammar.hiddenIconHint(switchInSettings: false, notch: false).text == "Its icon is not visible in the menu bar, most likely because the menu bar is full. Quitting another menu bar app makes room for it. An app that hides menu bar icons, such as Bartender or Ice, can also keep it out of view.")
        #expect(Grammar.hiddenIconHint(switchInSettings: false, notch: nil).text == "Its icon is not visible in the menu bar, most likely because the menu bar is full and the icon is left out or hidden behind the notch. Quitting another menu bar app makes room for it. An app that hides menu bar icons, such as Bartender or Ice, can also keep it out of view.")
        // swiftlint:enable line_length
    }

    @Test func theNotchFollowsTheScreenThatHoldsTheItem() {
        // spec 20.3.0: the item's screen decides when known; a MacBook with an external display decides by the item
        #expect(Grammar.notch(itemScreen: true, anyScreen: true) == true)
        #expect(Grammar.notch(itemScreen: false, anyScreen: true) == false)    // the item on the external display
        // the item on no screen: no notch anywhere is a Mac mini or an iMac; a notch somewhere cannot tell
        #expect(Grammar.notch(itemScreen: nil, anyScreen: false) == false)
        #expect(Grammar.notch(itemScreen: nil, anyScreen: true) == nil)
    }

    // MARK: the order of notification reads and answers (0.1.15, audit F-4)

    /// Replies the test hands out by hand, in any order.
    @MainActor final class Replies {
        var reads: [CheckedContinuation<NotificationPermission, Never>] = []
        var asks: [CheckedContinuation<NotificationPromptReply, Never>] = []
        func read() async -> NotificationPermission { await withCheckedContinuation { reads.append($0) } }
        func ask() async -> NotificationPromptReply { await withCheckedContinuation { asks.append($0) } }
        /// Lets the started tasks run until they wait; bounded, so a wrong order fails instead of hanging.
        func settle(_ done: () -> Bool) async -> Bool {
            for _ in 0..<1000 where !done() { await Task.yield() }
            return done()
        }
    }

    @Test @MainActor func aStaleNotificationReadNeverWritesOverANewerOne() async throws {
        let r = Replies()
        let reader = PermissionReader(state: .denied, read: { await r.read() }, ask: { await r.ask() })
        let older = Task { await reader.refresh() }
        #expect(await r.settle { r.reads.count == 1 })
        let newer = Task { await reader.refresh() }
        #expect(await r.settle { r.reads.count == 2 })
        // the newer read answers first: notifications on in System Settings
        r.reads[1].resume(returning: .allowed)
        #expect(await newer.value)
        #expect(reader.state == .allowed)
        // the older one, sent before the switch, comes last: dropped
        r.reads[0].resume(returning: .denied)
        #expect(await older.value == false)
        #expect(reader.state == .allowed)
    }

    @Test @MainActor func aReadDuringThePromptIsDroppedOnceTheAnswerLands() async throws {
        let r = Replies()
        let reader = PermissionReader(read: { await r.read() }, ask: { await r.ask() })
        let auth = Task { await reader.authorize() }
        #expect(await r.settle { r.reads.count == 1 })
        r.reads[0].resume(returning: .undecided)
        #expect(await r.settle { r.asks.count == 1 })
        // the popover opens while the prompt is up: a read starts
        let during = Task { await reader.refresh() }
        #expect(await r.settle { r.reads.count == 2 })
        r.asks[0].resume(returning: .allowed)
        await auth.value
        #expect(reader.state == .allowed)
        // its reply started before the answer: dropped
        r.reads[1].resume(returning: .undecided)
        #expect(await during.value == false)
        #expect(reader.state == .allowed)
        // asked once only: a user who decided is not asked again
        let again = Task { await reader.authorize() }
        #expect(await r.settle { r.reads.count == 3 })
        r.reads[2].resume(returning: .denied)
        await again.value
        #expect(reader.state == .denied && r.asks.count == 1)
    }

    @Test @MainActor func aChangeInSystemSettingsIsReportedOnce() async {
        @MainActor final class SystemSettings { var permission = NotificationPermission.denied }
        let system = SystemSettings()
        let reader = PermissionReader(state: .denied, read: { system.permission }, ask: { .notAllowed })
        #expect(await reader.refresh() == false)        // nothing moved: the note stays, no render
        system.permission = .allowed                    // turned on in System Settings
        #expect(await reader.refresh())
        #expect(reader.state == .allowed)
        #expect(await reader.refresh() == false)        // said once
        system.permission = .denied                     // and off again
        #expect(await reader.refresh())
        #expect(reader.state == .denied)
    }

    /// S2d (VM runs 77b46cf, dbeccb6, 383bc78): a fresh home showed "Notifications are off in System Settings" while
    /// the system held no decision for the app. The prompt's answer alone never makes the state denied: after a "no"
    /// the system is read again and decides; and the app asks once a launch, so a nudge every pass never asks again.
    @Test @MainActor func anUnansweredPromptIsNotADenial() async {
        @MainActor final class Center {
            var permission = NotificationPermission.undecided   // never asked: notDetermined
            var asks = 0
            var answer = NotificationPromptReply.notAllowed
            var decides: NotificationPermission? = nil          // what the user picks while the prompt is up
        }
        let center = Center()
        let reader = PermissionReader(read: { center.permission },
                                      ask: { center.asks += 1; if let d = center.decides { center.permission = d }; return center.answer })
        await reader.authorize()
        #expect(center.asks == 1)
        #expect(reader.state == .undecided)              // the system holds no decision: no "off" note
        await reader.authorize()
        #expect(center.asks == 1)                        // asked once this launch
        // the user allows later in the banner's Options: the next read takes it
        center.permission = .allowed
        #expect(await reader.refresh())
        #expect(reader.state == .allowed)
        // Don't Allow in the prompt: the read after the answer says denied
        let no = Center(); no.decides = .denied
        let r2 = PermissionReader(read: { no.permission }, ask: { no.asks += 1; if let d = no.decides { no.permission = d }; return no.answer })
        await r2.authorize()
        #expect(no.asks == 1 && r2.state == .denied)
        // Allow: allowed at once
        let yes = Center(); yes.answer = .allowed; yes.decides = .allowed
        let r3 = PermissionReader(read: { yes.permission }, ask: { yes.asks += 1; if let d = yes.decides { yes.permission = d }; return yes.answer })
        await r3.authorize()
        #expect(yes.asks == 1 && r3.state == .allowed)
    }

    // MARK: a nudge is spent only when it was posted (0.1.15, flow test 04.10)

    @MainActor final class Marks { var stored: [String: Double] = [:] }

    func offer(_ key: String = NudgeRules.weeklyKey, window: Double, title: String = "Weekly at 85%") -> NudgeOffer {
        NudgeOffer(key: key, window: window, title: title, body: "", id: "weekly-\(Int(window))")
    }

    @Test @MainActor func aNudgeHeldBackWhileNotificationsAreOffComesOnceTheyAreOn() async throws {
        let marks = Marks()
        let ledger = NudgeLedger(mark: { marks.stored[$0] }, setMark: { marks.stored[$0] = $1 })
        let window = 1_762_250_000.0, key = NudgeRules.weeklyKey
        var posted: [String] = []
        // notifications off, the weekly at 85%: not posted, not spent (20.6.1)
        let started = ledger.offer(offer(window: window), ask: {}, stillDue: { _ in true }, post: { false })
        let off = try #require(started)
        #expect(await off.value == false)
        #expect(marks.stored[key] == nil && ledger.isDue(key, window: window))
        // turned on in the same window: the next check posts, with the figure of that moment, and spends it (20.6.2)
        let now = offer(window: window, title: "Weekly at 87%")
        let startedOn = ledger.offer(now, ask: {}, stillDue: { _ in true }, post: { posted.append(now.title); return true })
        let on = try #require(startedOn)
        #expect(await on.value)
        #expect(posted == ["Weekly at 87%"] && marks.stored[key] == window)
        // every later check in that window posts nothing
        let again = ledger.offer(now, ask: {}, stillDue: { _ in true }, post: { posted.append("again"); return true })
        #expect(again == nil)
        #expect(posted.count == 1)
        // the next window has its own nudge; a mark from an earlier version counts as given (20.6.4)
        #expect(ledger.isDue(key, window: window + 7 * 24 * 3600))
        marks.stored[NudgeRules.fiveHourKey] = 42
        #expect(!ledger.isDue(NudgeRules.fiveHourKey, window: 42))
    }

    @Test @MainActor func aSecondCheckWhileAPostIsOnItsWayDoesNotPostAgain() async throws {
        let marks = Marks()
        let ledger = NudgeLedger(mark: { marks.stored[$0] }, setMark: { marks.stored[$0] = $1 })
        let key = NudgeRules.fiveHourKey
        var answer: CheckedContinuation<Bool, Never>?
        var calls = 0
        let started = ledger.offer(offer(key, window: 1), ask: {}, stillDue: { _ in true }, post: {
            calls += 1
            return await withCheckedContinuation { answer = $0 }
        })
        let first = try #require(started)
        for _ in 0..<1000 where answer == nil { await Task.yield() }
        // the post is on its way: the next feed pass checks again (20.6.3); the mark is already set (20.6.6)
        let second = ledger.offer(offer(key, window: 1), ask: {}, stillDue: { _ in true }, post: { calls += 1; return true })
        #expect(second == nil)
        #expect(!ledger.isDue(key, window: 1) && marks.stored[key] == 1)
        // a reset moved by seconds while it is on its way is the same window (25.51); the next window, 5 hours on, is
        // not blocked by the pending one (20.6.5)
        #expect(!ledger.isDue(key, window: 4))
        #expect(ledger.isDue(key, window: 1 + 5 * 3600))
        try #require(answer).resume(returning: false)   // the centre refused it: the mark is taken back
        #expect(await first.value == false)
        #expect(calls == 1 && marks.stored[key] == nil && ledger.isDue(key, window: 1))
    }

    @Test @MainActor func aPromptAnsweredAfterTheWindowEndedPostsNothing() async throws {
        // spec 20.6.5: the first prompt left up past the 5h window's end, then answered
        let marks = Marks()
        let ledger = NudgeLedger(mark: { marks.stored[$0] }, setMark: { marks.stored[$0] = $1 })
        let key = NudgeRules.fiveHourKey
        var prompt: CheckedContinuation<Void, Never>?
        @MainActor final class Clock { var windowOver = false }
        let clock = Clock()
        var posted = 0
        let started = ledger.offer(offer(key, window: 10, title: "5h window ends in 15 min"),
                                   ask: { await withCheckedContinuation { prompt = $0 } },
                                   stillDue: { _ in !clock.windowOver }, post: { posted += 1; return true })
        let task = try #require(started)
        for _ in 0..<1000 where prompt == nil { await Task.yield() }
        clock.windowOver = true
        try #require(prompt).resume()
        #expect(await task.value == false)
        #expect(posted == 0 && marks.stored[key] == nil)
    }

    @Test func theNudgeRuleAsTheSpecHasIt() throws {
        // spec 20.6.8, on a fixed clock
        let now = Date(timeIntervalSince1970: 1_762_000_000)
        func limits(weekly: Double, weeklyReset: TimeInterval = 86_400, five: Double = 30, fiveReset: TimeInterval = 600,
                    asOf: TimeInterval = -2) -> Limits {
            var l = Limits(asOf: now.addingTimeInterval(asOf))
            l.windows = ["seven_day": .init(used: weekly, resetsAt: now.addingTimeInterval(weeklyReset)),
                         "five_hour": .init(used: five, resetsAt: now.addingTimeInterval(fiveReset))]
            return l
        }
        let both = NudgeRules.due(limits: limits(weekly: 85), now: now, enabled: true)
        #expect(both.map(\.key) == [NudgeRules.weeklyKey, NudgeRules.fiveHourKey])
        #expect(both.first?.title == "Weekly at 85%" && both.last?.title == "5h window ends in 15 min" && both.last?.body == "30% used.")
        #expect(both.first?.window == now.addingTimeInterval(86_400).timeIntervalSince1970)
        #expect(NudgeRules.due(limits: limits(weekly: 85), now: now, enabled: false).isEmpty)                    // Nudge off
        #expect(NudgeRules.due(limits: nil, now: now, enabled: true).isEmpty)
        #expect(NudgeRules.due(limits: limits(weekly: 85, asOf: -3601), now: now, enabled: true).isEmpty)       // stale feed
        #expect(NudgeRules.due(limits: limits(weekly: 85, asOf: -3600), now: now, enabled: true).count == 2)    // an hour old is fresh
        #expect(NudgeRules.due(limits: limits(weekly: 79.9), now: now, enabled: true).map(\.key) == [NudgeRules.fiveHourKey])
        #expect(NudgeRules.due(limits: limits(weekly: 80), now: now, enabled: true).first?.key == NudgeRules.weeklyKey)
        // the 5h nudge only inside its last 15 minutes, never after the reset
        #expect(NudgeRules.due(limits: limits(weekly: 10, fiveReset: 15 * 60 + 1), now: now, enabled: true).isEmpty)
        #expect(NudgeRules.due(limits: limits(weekly: 10, fiveReset: 15 * 60), now: now, enabled: true).count == 1)
        #expect(NudgeRules.due(limits: limits(weekly: 10, fiveReset: 0), now: now, enabled: true).isEmpty)
        // the weekly only before its reset; a hidden or retired window never
        #expect(NudgeRules.due(limits: limits(weekly: 90, weeklyReset: 0, fiveReset: 3600), now: now, enabled: true).isEmpty)
        var hidden = limits(weekly: 90, fiveReset: 3600); hidden.hidden = ["seven_day"]
        #expect(NudgeRules.due(limits: hidden, now: now, enabled: true).isEmpty)
        var retired = limits(weekly: 90, fiveReset: 3600); retired.windows["seven_day"]?.retired = true
        #expect(NudgeRules.due(limits: retired, now: now, enabled: true).isEmpty)
    }

    @Test @MainActor func whileOffThePermissionIsReadAtMostOnceAMinute() async {
        // spec 20.6.7: feed passes every few seconds must not read System Settings each time while it is off
        let t0 = Date(timeIntervalSince1970: 1_762_000_000)
        let reader = PermissionReader(read: { .denied }, ask: { .notAllowed })
        #expect(reader.mayRead(now: t0))                            // never read yet
        await reader.authorize(now: t0)
        #expect(reader.state == .denied)
        #expect(!reader.mayRead(now: t0.addingTimeInterval(5)))
        #expect(!reader.mayRead(now: t0.addingTimeInterval(59)))
        #expect(reader.mayRead(now: t0.addingTimeInterval(60)))
        // an open of the panel reads anyway, and counts as the last read
        await reader.refresh(now: t0.addingTimeInterval(70))
        #expect(!reader.mayRead(now: t0.addingTimeInterval(100)))
        // allowed or undecided: every pass may read
        let on = PermissionReader(state: .allowed, read: { .allowed }, ask: { .allowed })
        await on.refresh(now: t0)
        #expect(on.mayRead(now: t0.addingTimeInterval(1)))
    }

    @Test func theEarlyProjectionIsSpokenWithItsStatus() throws {
        // spec 20.7.1: VoiceOver says "On pace, too early to project"
        let start = Date(timeIntervalSince1970: 1_762_000_000)
        let r = try #require(PaceModel.reading(used: 2, start: start, reset: start.addingTimeInterval(168 * 3600), now: start.addingTimeInterval(30)))
        let p = PaceLines(reset: r.resetText, countdown: r.countdown, status: r.status.rawValue, projection: r.projection,
                          allowance: r.allowance, over: false, elapsed: r.elapsedShare)
        let label = Grammar.windowLabel(WindowView(title: "Weekly (all models)", used: 2, mode: .live(p)))
        #expect(label.contains("On pace, too early to project"))
        let drawn = Grammar.windowSection(WindowView(title: "Weekly (all models)", used: 2, mode: .live(p))).map(\.plain)
        #expect(drawn.contains { $0.contains("On pace  too early to project") })
    }

    // MARK: VoiceOver in a capped panel (0.1.15, audit F-5)

    @Test @MainActor func aLineVoiceOverFocusesScrollsIntoView() throws {
        let v = LineView()
        v.lines = Grammar.popover(try screen("settings"))
        v.frame = NSRect(x: 0, y: 0, width: LineView.width, height: v.contentHeight)
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: LineView.width, height: 200))
        scroll.documentView = v
        scroll.contentView.scroll(to: .zero)
        #expect(v.contentHeight > 400)
        let texts = ((v.accessibilityChildren() as? [PanelElement]) ?? []).filter { $0.control == nil && $0.accessibilityRole() == .staticText }
        let far = try #require(texts.last)
        let near = try #require(texts.first { $0.rect.maxY < 150 })
        #expect(far.rect.minY > 200)
        // every element lets VoiceOver set its focus, text lines too
        #expect(far.isAccessibilitySelectorAllowed(#selector(NSAccessibilityElement.setAccessibilityFocused(_:))))
        // a line in view does not move the panel (20.5.2)
        near.setAccessibilityFocused(true)
        #expect(scroll.contentView.bounds.origin.y == 0)
        // a line below the visible part is scrolled into view, with no keyboard focus moved (20.5.1)
        far.setAccessibilityFocused(true)
        #expect(scroll.contentView.bounds.origin.y > 0)
        #expect(scroll.contentView.bounds.contains(far.rect))
        #expect(v.focus == nil && !v.focusVisible)
        // a control far down takes the keyboard focus and its ring, scrolled into view, as before
        scroll.contentView.scroll(to: .zero)
        let control = try #require(v.controls.indices.last)
        let e = try #require(v.accessibilityElement(forControl: control))
        e.setAccessibilityFocused(true)
        #expect(v.focus == control && v.focusVisible)
        #expect(scroll.contentView.bounds.contains(v.controlRect(v.controls[control])))
    }
}

/// 0.1.20: the hidden icon window comes 5 s or more after launch, when macOS 14 and later do not grant the activation;
/// its window must become key without it, so Return, Esc and Tab reach it without a click (flow test H32).
extension AccessTests {
    @Test @MainActor func theHiddenIconAlertTakesTheKeyboardWithoutAClick() throws {
        let hint = Grammar.hiddenIconHint(switchInSettings: true, notch: false)
        // as the Controller makes it
        let alert = KeyAlert.make(title: hint.title, text: hint.text, button: hint.button)
        KeyAlert.prepare(alert)
        #expect(alert.window.styleMask.contains(.nonactivatingPanel))
        #expect(alert.window.canBecomeKey)
        // texts and buttons as they were; Return on the first button, Esc on OK
        #expect(alert.messageText == "tokenpanda is running")
        #expect(alert.buttons.map(\.title) == ["Open Menu Bar Settings", "OK"])
        #expect(alert.buttons[0].keyEquivalent == "\r")
        #expect(alert.buttons[1].keyEquivalent == "\u{1b}")
        // macOS 14 and 15: OK alone keeps Return
        let one = NSAlert()
        one.addButton(withTitle: "OK")
        KeyAlert.prepare(one)
        #expect(one.buttons[0].keyEquivalent == "\r")
        #expect(one.window.styleMask.contains(.nonactivatingPanel))
        // and Esc closes it there, in its own window only, with no modifier (F-119)
        func key(_ code: UInt16, _ chars: String, _ window: NSWindow, _ flags: NSEvent.ModifierFlags = []) -> NSEvent? {
            NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: window.windowNumber,
                             context: nil, characters: chars, charactersIgnoringModifiers: chars, isARepeat: false, keyCode: code)
        }
        let other = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 10, height: 10), styleMask: [], backing: .buffered, defer: false)
        other.isReleasedWhenClosed = false
        #expect(one.window.windowNumber != other.windowNumber)
        let esc = try #require(key(53, "\u{1b}", one.window))
        let w = one.window.windowNumber
        #expect(KeyAlert.needsEscape(one) && !KeyAlert.needsEscape(alert))
        #expect(KeyAlert.escapeAnswer(esc, w) == .alertFirstButtonReturn)
        #expect(KeyAlert.escapeAnswer(try #require(key(53, "\u{1b}", one.window, .capsLock)), w) == .alertFirstButtonReturn)
        #expect(KeyAlert.escapeAnswer(try #require(key(53, "\u{1b}", one.window, .function)), w) == .alertFirstButtonReturn)
        #expect(KeyAlert.escapeAnswer(try #require(key(36, "\r", one.window)), w) == nil)
        for m: NSEvent.ModifierFlags in [.command, .option, .control, .shift] {
            #expect(KeyAlert.escapeAnswer(try #require(key(53, "\u{1b}", one.window, m)), w) == nil)
        }
        #expect(KeyAlert.escapeAnswer(try #require(key(53, "\u{1b}", other)), w) == nil)
    }
}
