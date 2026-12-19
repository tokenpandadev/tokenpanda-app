// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
// The walk over a session's command line that keeps the options a Reopen starts it with. Split from Launch.swift in
// 0.1.21 (code quality): one step per option, each within the limits, the same options kept and dropped as before.
import Foundation

extension LaunchOptions {
    /// The options to start the reopened session with, from the process arguments (argv[0] first), and the names of the
    /// options left out because their value was inline JSON, for the log. Nil when the session cannot be reopened from
    /// them, or when argv[0] is not claude. An option stays only when its value is a path (or any other text that is
    /// not
    /// JSON); a variadic one keeps its values that are not JSON.
    public static func keptNoting(fromArguments argv: [String]) -> (options: [String], dropped: [String])? {
        guard let start = optionsStart(argv) else { return nil }
        var walk = OptionWalk(argv: argv, i: start)
        while walk.i < argv.count {
            guard walk.step() else { return nil }
        }
        return (walk.out, walk.dropped)
    }

    /// Where the options begin: after claude, or after node and the CLI script for the npm install. nil for any other
    /// program.
    static func optionsStart(_ argv: [String]) -> Int? {
        guard let first = argv.first else { return nil }
        let program = (first as NSString).lastPathComponent
        if program == "node", argv.count > 1, argv[1].contains("claude") { return 2 }
        return program == "claude" ? 1 : nil
    }

    struct OptionWalk {
        let argv: [String]
        var i: Int
        var out: [String] = []
        var dropped: [String] = []
        var optionsEnded = false

        /// One argument and the values it takes. false for an option that makes the session not resumable.
        mutating func step() -> Bool {
            let a = argv[i]
            i += 1
            if optionsEnded || !a.hasPrefix("-") || a == "-" { return true }   // a start prompt or a subcommand word
            if a == "--" { optionsEnded = true; return true }
            let name = a.hasPrefix("--") ? String(a.split(separator: "=", maxSplits: 1)[0]) : a
            let inline = a.hasPrefix("--") && a.contains("=")
            if notResumable.contains(name) { return false }
            if inline, let eq = a.firstIndex(of: "="), isInlineJSON(String(a[a.index(after: eq)...])) {
                dropped.append(name)                                           // --settings={...}, known or not
                return true
            }
            take(a, name: name, inline: inline)
            return true
        }

        /// A known option with its values, a dropped one without them, an unknown one alone.
        mutating func take(_ a: String, name: String, inline: Bool) {
            if let k = keep[name] {
                let v = inline ? [] : values(k)
                let paths = v.filter { !isInlineJSON($0) }
                if paths.count < v.count { dropped.append(name) }
                if !v.isEmpty, paths.isEmpty { return }        // its only value was JSON: the option goes
                out.append(a); out += paths
            } else if let k = drop[name] {
                if !inline { _ = values(k) }
            } else if a.hasPrefix("--") {
                out.append(a)                                                  // unknown: kept alone
            }
        }

        /// The values that follow an option.
        mutating func values(_ kind: Kind) -> [String] {
            var v: [String] = []
            switch kind {
            case .flag: break
            case .value: if i < argv.count { v.append(argv[i]); i += 1 }
            case .optional: if i < argv.count, !argv[i].hasPrefix("-") { v.append(argv[i]); i += 1 }
            case .variadic: while i < argv.count, !argv[i].hasPrefix("-") { v.append(argv[i]); i += 1 }
            }
            return v
        }
    }
}

/// Whether a session's process runs, given its status line file's time (Launch reads; the tests give their own).
public typealias RunningCheck = (LiveSession, Date?) -> Bool
