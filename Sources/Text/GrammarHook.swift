// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
// The status line entry's rows on the Settings tab, moved out of Grammar.swift in 0.1.21 so that file does not
// grow.

extension Grammar {
    /// Said where the click is when Install lowers the user's own refreshInterval: their command then runs that often.
    static let refreshLine = "your status line then refreshes every 5 s"

    /// The status line entry: one click installs it, one click removes it and puts the previous entry back.
    /// With several settings folders installed in some and not in others, both rows show: Install adds the missing
    /// ones. blocked: a settings.json may still hold the entry but cannot be read now; Remove stays offered with that
    /// line under it instead of the last error when that error met the same folder (errorIsTheBlock), so the cause is
    /// said once; an error from another folder shows under it. Install shows only while a folder is left it can write
    /// to (installable; F-108, F-109).
    public static func hookRow(installed: Bool, someInstalled: Bool = false, error: String?,
                               slowerRefresh: Bool = false, targets: [String] = ["~/.claude"],
                               scriptMissing: Bool = false, removeScriptError: String? = nil,
                               blocked: String? = nil, installable: Bool = true,
                               errorIsTheBlock: Bool = true) -> [Line] {
        var out: [Line] = []
        if !installed && installable {
            out += installRows(targets: targets, scriptMissing: scriptMissing, slowerRefresh: slowerRefresh)
        }
        if installed || someInstalled || blocked != nil {
            let label = "Remove the status line entry", help = "puts back what statusLine held before"
            // the dim line is the button's help, said with it, and no VoiceOver stop of its own (F-125)
            out.append(Line([sp(" "), Piece(label, .text, action: .uninstall)], hover: true, label: label, help: help))
            out.append(L(sp("     "), sp(help, .dim)).silent)
        }
        for note in (errorIsTheBlock ? [blocked ?? error] : [blocked, error]).compactMap({ $0 }) {
            out += dimLines(note, indent: 5)
        }
        if let e = removeScriptError { out += dimLines(removeScriptNote + e, indent: 5) }
        return out
    }

    static func installRows(targets: [String], scriptMissing: Bool, slowerRefresh: Bool) -> [Line] {
        let label = "Install the status line entry"
        var out = [Line([sp(" "), Piece(label, .text, action: .install)], hover: true, label: label)]
        let target = targets.count <= 1 ? "one entry in \(targets.first ?? "~/.claude")/settings.json"
                                        : "one entry in each of " + targets.joined(separator: ", ")
        out += dimLines(target, indent: 5)
        if scriptMissing { out += dimLines("the hook script is gone, Install puts it back", indent: 5) }
        if slowerRefresh { out.append(L(sp("     "), sp(refreshLine, .dim))) }
        return out
    }

    /// The line under Remove when a settings.json may still hold the entry but tokenpanda cannot read it, before any
    /// click: the first folder on the way that it cannot open (F-109), or the file's own cause (F-108), with the
    /// settings folder when there are several.
    public static func hookBlockedLine(target: String?, cause: String, closedFolder: String?) -> String {
        let why = closedFolder.map { "cannot open \($0), on the way to settings.json; allow access, then click Remove" }
            ?? cause + "; fix the file, then click Remove"
        return (target.map { $0 + ": " } ?? "") + why
    }

    /// Said when remove.sh cannot be written: the zap runs it to put the previous status line back.
    public static let removeScriptNote =
        "Could not write remove.sh, so brew uninstall --zap cannot put your status line back: "
}
