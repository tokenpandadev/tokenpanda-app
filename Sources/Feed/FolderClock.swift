// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Foundation

/// When a feed scan looks in the home folder for a settings folder made since launch: at most once a minute, and at
/// each open of the panel (forced). Until 0.1.18 every scan listed the home folder, every 5 s and up to once a second
/// while sessions write (review).
public struct FolderClock: Sendable, Equatable {
    public static let every: TimeInterval = 60
    public private(set) var last: Date?
    public init() {}
    /// true when a look is due now, and counts it.
    public mutating func due(now: Date, force: Bool = false) -> Bool {
        if !force, let l = last, now.timeIntervalSince(l) < Self.every, now >= l { return false }
        last = now
        return true
    }
}
