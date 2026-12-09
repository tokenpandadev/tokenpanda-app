// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
// The process rows of the Mac tab, split from Grammar.macTab in 0.1.21.

extension Grammar {
    /// Processes by CPU, its rows or why there are none. Split from macTab in 0.1.21 (code quality), in a
    /// file of its own so Grammar.swift does not grow.
    static func processRows(_ m: MacTab) -> [Line] {
        // no title over nothing while the first sample is pending (0.1.19)
        if m.sampling && m.processes.isEmpty && m.processError == nil { return [] }
        var out = [blank, L(sp(" "), sp("Processes by CPU", .bold))]
        if let e = m.processError {
            out.append(L(sp(" "), sp("Cannot read the process list", .dim)))
            out += dimLines(e, indent: 1)
        }
        let fw = figureCells(m.processes)
        // each row's VoiceOver element is kept by its place: the rows reorder by CPU under the cursor (F-129)
        for (i, r) in m.processes.enumerated() {
            var line = row(r, figureCells: fw)
            line.place = "process \(i)"
            out.append(line)
        }
        return out
    }
}
