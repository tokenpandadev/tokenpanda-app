// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Foundation

// Which settings folders remove.sh keeps when the app cannot read their settings.json (audit NF2-1, 0.1.20).
// Split from Hook.swift so that file stays within its length rule.

extension Hook {
    /// The entry may still be ours though status() cannot tell: settings.json cannot be reached, opened or parsed while
    /// the hook script or the saved entry is there. remove.sh keeps such a folder, so a later zap stops on it instead of
    /// trashing them (audit NF2-1). With both gone there is nothing a zap can lose, and a folder never installed stays
    /// out (third recheck, decided 02.12.2026; F-102).
    public var mayBeOurs: Bool {
        guard hasOurFiles else { return false }
        return !settingsReachable() || (settingsIsFile() && readSettingsText() == nil)
    }

    /// The hook script or the saved entry of this folder is there. A folder other than ~/.claude names its files by a
    /// hash of its resolved path, which changes when a folder above a linked settings folder is closed to search: a file
    /// with the same readable part and any hash counts too (fourth recheck of NF2-1, 02.12.2026).
    var hasOurFiles: Bool {
        let fm = FileManager.default
        if fm.fileExists(atPath: hookPath.path) || fm.fileExists(atPath: backupPath.path) { return true }
        guard let id, let cut = id.lastIndex(of: "-") else { return false }
        let stem = String(id[..<cut]) + "-"
        let names = (try? fm.contentsOfDirectory(atPath: dataDir.path)) ?? []
        return names.contains { name in
            for (head, tail) in [("hook-", ".sh"), ("statusline-before-", ".json")] where name.hasPrefix(head + stem) && name.hasSuffix(tail) {
                let hash = name.dropFirst(head.count + stem.count).dropLast(tail.count)
                if hash.count == 16, hash.allSatisfy(\.isHexDigit) { return true }
            }
            return false
        }
    }
}
