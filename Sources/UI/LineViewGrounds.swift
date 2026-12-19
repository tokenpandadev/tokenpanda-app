// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
// The grounds of a line. Split from LineView.swift in 0.1.21 (code quality), drawn as before.
import AppKit
import Text

extension LineView {
    /// One run of pieces with the same ground, from start to end.
    struct GroundRun {
        var start: CGFloat, end: CGFloat, color: RGBA
    }

    /// The grounds of a line, one rect per run of pieces with the same ground on whole device pixels: the selected tab
    /// with the warning dot is three pieces on one flat block, without seams at their joins (0.1.19).
    func drawGrounds(_ line: Line, y: CGFloat) {
        var gx = padSide
        var run: GroundRun?
        func flushGround() {
            if let r = run {
                r.color.ink(isLight).setFill()
                let a = snap(r.start), b = snap(r.end)
                NSRect(x: a, y: y, width: b - a, height: LineView.lineHeight).fill()
            }
            run = nil
        }
        for p in line.pieces {
            let w = CGFloat(p.cells) * cellWidth
            if let bg = p.style.bg {
                if let r = run, r.color == bg, abs(r.end - gx) < 0.01 {
                    run?.end = gx + w
                } else {
                    flushGround(); run = GroundRun(start: gx, end: gx + w, color: bg)
                }
            } else { flushGround() }
            gx += w
        }
        flushGround()
    }
}
