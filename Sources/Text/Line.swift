// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
// A line of the popover is a run of pieces. Everything the app draws is a line of these.

public enum Action: Sendable, Hashable {
    case tab(Int)
    case section(Int)
    case toggle(String)
    case install
    case uninstall
    case quit
    case openNotificationSettings   // the "Notifications are off" note: opens System Settings, Notifications
    case pickReopenApp              // the "Open sessions in" pop-up: a menu of Terminal, iTerm and Ghostty
    case copyReport                 // "Copy a problem report": plain text on the clipboard, nothing sent
}

public struct BarCell: Sendable, Hashable {
    public var glyph: Character
    public var color: RGBA
    public var solid: Bool   // a full block: paint the cell ground in the fill colour too, so SF Mono's hairline closes
}

public struct BarRender: Sendable, Hashable {
    public var width: Int
    public var cells: [BarCell]
    public var track: [Range<Int>]   // cell ranges that carry the track ground
    public var trackColor: RGBA
    public var plain: Bool           // no track (a row bar)
    public var tick: Int?            // the cell the mark stands on, for the tests and the labels

    public var glyphs: String { String(cells.map(\.glyph)) }
}

public struct Piece: Sendable {
    public var text: String
    public var style: Style
    public var cells: Int
    public var wide: Bool          // each glyph sits in a 2 cell box (the memory grid glyphs)
    public var action: Action?
    public var tip: String?
    public var tipLeft: Bool
    public var bar: BarRender?
    public var checked: Bool?      // a tab or a checkbox: its selected or checked state; nil for a plain button
    public var label: String?      // the spoken name of the control this piece belongs to, when it differs from its text
    public var value: String?      // a pop-up's chosen item, said as its value

    public init(_ text: String, _ style: Style = .text, cells: Int? = nil, wide: Bool = false,
                action: Action? = nil, tip: String? = nil, tipLeft: Bool = false, bar: BarRender? = nil,
                checked: Bool? = nil, label: String? = nil, value: String? = nil) {
        self.value = value
        self.text = text; self.style = style; self.wide = wide; self.action = action
        self.tip = tip; self.tipLeft = tipLeft; self.bar = bar; self.checked = checked; self.label = label
        self.cells = cells ?? (wide ? text.count * 2 : Cells.width(text))
    }

    public static func bar(_ b: BarRender) -> Piece { Piece(b.glyphs, .text, cells: b.width, bar: b) }
}

public struct Line: Sendable {
    public var pieces: [Piece]
    public var hover: Bool          // highlights across the full width under the pointer
    public var label: String?       // the accessibility label of the line, when it differs from its text
    public var help: String?        // the accessibility help of the line's control: the dim line under a checkbox
    public var hidden: Bool         // not an element of its own: decoration, or already said by the line that labels its group
    public var image: Bool          // spoken as an image with a description (the memory grid)
    public var focusable = false    // a key figure (Weekly, 5h, CPU, GPU, memory, battery): the keyboard ring stops on it too
    /// This line and the next are one row for hover and tooltip: an open session's name line and its bar line (0.1.19).
    public var joinsNext = false
    /// The line's place in a list whose rows reorder (the process rows): its VoiceOver element is kept by this place,
    /// so the element under the cursor stays where it is while the rows move (0.1.21, F-129). nil keeps it by its text.
    public var place: String?

    public init(_ pieces: [Piece] = [], hover: Bool = false, label: String? = nil, help: String? = nil, hidden: Bool = false, image: Bool = false) {
        self.pieces = pieces; self.hover = hover; self.label = label; self.help = help; self.hidden = hidden; self.image = image
    }

    /// The same line, hidden from VoiceOver.
    public var silent: Line { var l = self; l.hidden = true; return l }

    /// The line as plain text: bars become their glyph runs. Used by the golden tests.
    public var plain: String { pieces.map(\.text).joined() }
    /// A row of tabs: the tab strip or the section switch. A tooltip never covers one.
    public var isTabRow: Bool {
        pieces.contains { p in
            switch p.action {
            case .tab?, .section?: return true
            default: return false
            }
        }
    }
    public var cells: Int { pieces.reduce(0) { $0 + $1.cells } }
}

/// What a control is to VoiceOver and the keyboard.
public enum ControlKind: Sendable, Equatable {
    case tab        // a tab of the tab strip or the section switch, with its selected state
    case checkbox   // a setting, with its checked state
    case button     // Install, Remove, Quit, the Login Items note
    case figure     // a figure with a readout: focusable, shows its tooltip, does nothing on Space
    case popUp      // a pop-up menu, with its value: the "Open sessions in" row
}

/// One control of the panel: the pieces of a line that share an action, or a figure with a tooltip.
/// The keyboard focus moves through these in reading order; VoiceOver gets one element for each.
public struct Control: Sendable, Equatable {
    public var kind: ControlKind
    public var action: Action?
    public var label: String
    public var checked: Bool?
    public var value: String? = nil   // a pop-up's chosen item
    public var help: String?
    public var line: Int
    public var startCell: Int
    public var cells: Int
    /// Stable across renders for the same control: the action, or the figure's line text, and its ordinal among equals.
    public var key: String
    /// The place of its line in a list that reorders (Line.place); nil for every other control.
    public var place: String?
    /// The key its VoiceOver element is kept by: the place when it has one, so the element stays put while the rows
    /// move; else the control's own key. The keyboard focus follows `key` either way.
    public var elementKey: String { place.map { "place:" + $0 } ?? key }

    public static func == (a: Control, b: Control) -> Bool {
        a.kind == b.kind && a.action == b.action && a.label == b.label && a.checked == b.checked && a.value == b.value && a.help == b.help
            && a.line == b.line && a.startCell == b.startCell && a.cells == b.cells && a.key == b.key
            && a.place == b.place
    }
}

public enum Controls {
    /// The controls of the lines in reading order: top to bottom, left to right.
    public static func extract(_ lines: [Line]) -> [Control] {
        var walk = ControlWalk()
        for (li, line) in lines.enumerated() { walk.add(line, at: li) }
        return walk.out
    }

    /// A control's kind from its action: a toggle without a checked state is a plain button.
    static func kind(of a: Action, hasState: Bool) -> ControlKind {
        switch a {
        case .tab, .section: return .tab
        case .toggle: return hasState ? .checkbox : .button
        case .install, .uninstall, .quit, .openNotificationSettings, .copyReport: return .button
        case .pickReopenApp: return .popUp
        }
    }
}

/// One pass of Controls.extract over the lines: the controls so far, and how often each key's base was seen, so equal
/// controls get their ordinal. Split from extract in 0.1.21 (code quality); the controls, keys and order as before.
struct ControlWalk {
    var out: [Control] = []
    var seen: [String: Int] = [:]

    mutating func key(_ base: String) -> String {
        let n = seen[base, default: 0]; seen[base] = n + 1
        return "\(base)#\(n)"
    }

    /// The controls of one line: each run of pieces with one action, each figure with a tooltip, and the key figure
    /// of a focusable line that has no control of its own.
    mutating func add(_ line: Line, at li: Int) {
        let before = out.count
        var cell = 0
        var i = 0
        let ps = line.pieces
        while i < ps.count {
            if let a = ps[i].action {
                let run = addAction(a, line, at: li, from: i, cell: cell)
                cell += run.cells
                i = run.next
                continue
            }
            if let tip = ps[i].tip { addFigure(tip, line, at: li, cell: cell, cells: ps[i].cells) }
            cell += ps[i].cells
            i += 1
        }
        if line.focusable, !line.hidden, out.count == before { addKeyFigure(line, at: li) }
    }

    /// The pieces from i on that share the action, as one control. Returns its cells and the piece after it.
    mutating func addAction(_ a: Action, _ line: Line, at li: Int, from i: Int, cell: Int) -> (cells: Int, next: Int) {
        let ps = line.pieces, p = ps[i]
        var j = i, cells = 0, text = ""
        while j < ps.count, ps[j].action == a { cells += ps[j].cells; text += ps[j].text; j += 1 }
        let label = p.label ?? line.label ?? text.trimmingCharacters(in: .whitespaces)
        let kind = Controls.kind(of: a, hasState: p.checked != nil)
        var c = Control(kind: kind, action: a, label: label, checked: p.checked, help: p.tip ?? line.help,
                        line: li, startCell: cell, cells: cells, key: key("\(a)"))
        c.value = p.value
        out.append(c)
        return (cells, j)
    }

    /// A figure with a tooltip: focusable, said by its line's label, kept by its place when the line has one.
    mutating func addFigure(_ tip: String, _ line: Line, at li: Int, cell: Int, cells: Int) {
        let label = line.label ?? line.plain.trimmingCharacters(in: .whitespaces)
        let name = label.split(separator: ",").first.map(String.init) ?? label
        var c = Control(kind: .figure, action: nil, label: label, checked: nil, help: line.help ?? tip,
                        line: li, startCell: cell, cells: cells, key: key("figure|" + name))
        c.place = line.place
        out.append(c)
    }

    /// A key figure with no control of its own: one focusable figure over the whole line, said by its label.
    mutating func addKeyFigure(_ line: Line, at li: Int) {
        let label = line.label ?? line.plain.trimmingCharacters(in: .whitespaces)
        let title = line.plain.filter { !$0.isNumber }.trimmingCharacters(in: .whitespaces)
        out.append(Control(kind: .figure, action: nil, label: label, checked: nil, help: line.help,
                           line: li, startCell: 0, cells: line.cells, key: key("figure|" + title)))
    }
}
