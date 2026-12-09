// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
// The VoiceOver elements of the panel's lines. Split from LineView.swift in 0.1.21 (code quality): one function per
// kind
// of element, each within the limits, the elements and their order as before.
import AppKit
import Text

extension LineView {
    /// What one rebuild gathers: the elements kept by key, the view's children in order, the controls whose value
    /// moved.
    struct AccessBuild {
        var used: [String: PanelElement] = [:]
        var children: [PanelElement] = []
        var changed: [PanelElement] = []

        mutating func add(_ e: PanelElement, key: String, child: Bool) {
            used[key] = e
            if child { children.append(e) }
        }
    }

    /// Elements are kept by key between renders, so VoiceOver's cursor stays where it was while the figures move.
    func element(_ key: String) -> PanelElement {
        if let e = elements[key] { return e }
        let e = PanelElement()
        e.view = self
        elements[key] = e
        return e
    }

    func rebuildAccessibility() {
        var build = AccessBuild()
        let byLine = Dictionary(grouping: controls.indices, by: { controls[$0].line })
        for (li, line) in lines.enumerated() {
            let width = bounds.width - 2 * padSide
            let lineRect = NSRect(x: padSide, y: lineY(li), width: width, height: LineView.lineHeight)
            let idx = byLine[li] ?? []
            let actionable = idx.filter { controls[$0].kind != .figure }
            if actionable.isEmpty {
                addText(line, at: li, controls: idx, rect: lineRect, into: &build)
            } else {
                addControls(actionable, rect: lineRect, into: &build)
            }
        }
        finish(build)
    }

    /// A line of text; a figure's readout is its help, and the keyboard can focus it. A hidden line is decoration (the
    /// rule, grid cells) or said already by the line that labels its group.
    func addText(_ line: Line, at li: Int, controls idx: [Int], rect: NSRect, into build: inout AccessBuild) {
        if line.hidden { return }
        let text = line.label ?? line.plain.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return }
        // keyed by its place and its visible words without figures, not by the spoken label: the Mac figures change
        // every 2 s, and a new element each time made VoiceOver lose its place and jump on
        let words = line.plain.filter { !$0.isNumber }.trimmingCharacters(in: .whitespaces)
        let stable = line.image ? "image" : String(words.prefix(24))
        let key = idx.first.map { "c|" + controls[$0].elementKey } ?? "t|\(li)|\(stable)"
        let e = element(key)
        e.setAccessibilityRole(line.image ? .image : .staticText)
        e.setAccessibilityLabel(text)
        let help = idx.first.flatMap { controls[$0].help } ?? line.help
        e.setAccessibilityHelp(help?.isEmpty == true ? nil : help)
        e.setAccessibilityParent(self)
        e.rect = rect
        e.control = idx.first
        build.add(e, key: key, child: true)
    }

    /// The controls of one line, inside a tab group when they are a strip of tabs.
    func addControls(_ actionable: [Int], rect: NSRect, into build: inout AccessBuild) {
        let group = tabGroup(actionable, rect: rect, into: &build)
        let parent: NSObject = group ?? self
        var kids: [PanelElement] = []
        for ci in actionable {
            let e = controlElement(ci, parent: parent, into: &build)
            if group == nil { build.children.append(e) } else { kids.append(e) }
        }
        group?.setAccessibilityChildren(kids)
    }

    /// The tab strip and the section switch: a tab group around their tabs. nil for any other line of controls.
    func tabGroup(_ actionable: [Int], rect: NSRect, into build: inout AccessBuild) -> PanelElement? {
        guard actionable.count > 1, actionable.allSatisfy({ controls[$0].kind == .tab }) else { return nil }
        let first = controls[actionable[0]]
        let key = "g|" + first.key
        let g = element(key)
        g.setAccessibilityRole(.tabGroup)
        if case .section = first.action {
            g.setAccessibilityLabel("Token sections")
        } else {
            g.setAccessibilityLabel("Tabs")
        }
        g.setAccessibilityParent(self)
        g.rect = rect
        g.control = nil
        build.add(g, key: key, child: true)
        return g
    }

    func controlElement(_ ci: Int, parent: NSObject, into build: inout AccessBuild) -> PanelElement {
        let c = controls[ci]
        let key = "c|" + c.elementKey
        let e = element(key)
        let before = e.accessibilityValue() as? NSNumber
        setRole(of: c, on: e)
        e.setAccessibilityLabel(c.label)
        e.setAccessibilityHelp(c.help?.isEmpty == true ? nil : c.help)
        e.setAccessibilityParent(parent)
        e.rect = controlRect(c)
        e.control = ci
        if let b = before, let now = e.accessibilityValue() as? NSNumber, b != now { build.changed.append(e) }
        build.add(e, key: key, child: false)
        return e
    }

    /// The role, subrole and value of a control's kind.
    func setRole(of c: Control, on e: PanelElement) {
        switch c.kind {
        case .tab:
            e.setAccessibilityRole(.radioButton)
            e.setAccessibilitySubrole(.tabButtonSubrole)
            e.setAccessibilityValue(NSNumber(value: c.checked == true ? 1 : 0))
        case .checkbox:
            e.setAccessibilityRole(.checkBox)
            e.setAccessibilitySubrole(nil)
            e.setAccessibilityValue(NSNumber(value: c.checked == true ? 1 : 0))
        case .button, .figure:
            e.setAccessibilityRole(.button)
            e.setAccessibilitySubrole(nil)
            e.setAccessibilityValue(nil)
        case .popUp:
            e.setAccessibilityRole(.popUpButton)
            e.setAccessibilitySubrole(nil)
            e.setAccessibilityValue(c.value)
        }
    }

    /// The elements kept, the focused one, the list the pointer walks, the view's children, then the value notices.
    func finish(_ build: AccessBuild) {
        elements = build.used
        focusedElement = focus.flatMap { accessibilityElement(forControl: $0) }
        hitList = build.children.flatMap { e -> [PanelElement] in
            let kids = (e.accessibilityChildren() as? [PanelElement]) ?? []
            return kids + [e]   // a tab before its group, so the pointer lands on the tab
        }
        setAccessibilityChildren(build.children)
        for e in build.changed { NSAccessibility.post(element: e, notification: .valueChanged) }
    }
}
