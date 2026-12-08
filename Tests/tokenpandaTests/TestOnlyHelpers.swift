// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Foundation
import AppKit
@testable import Text
@testable import Feed
@testable import UI

/// Helpers only the tests use, moved out of the app in 0.1.21 (code quality, spec 25.43): the app never called them.

extension LaunchOptions {
    /// The options to start the reopened session with, from the process arguments (argv[0] first). Nil when the session
    /// cannot be reopened from them, or when argv[0] is not claude. The app calls keptNoting, which also names what it
    /// left out.
    static func kept(fromArguments argv: [String]) -> [String]? { keptNoting(fromArguments: argv)?.options }
}

extension ConfigFolders {
    /// Every folder with transcripts to count: the install targets and ~/.config/claude or the CLAUDE_CONFIG_DIR folder
    /// when
    /// it holds only a projects folder. The app takes both lists from one listing (scan).
    static func transcriptFolders(home: URL, environment: [String: String]) -> [URL] {
        folders(home: home, environment: environment, projectsCount: true)
    }
}

extension LineView {
    /// The element under a point in the view's own coordinates, from the same list accessibilityHitTest walks.
    func element(atViewPoint p: NSPoint) -> PanelElement? { hitList.first { $0.rect.contains(p) } }
}

extension Tokens {
    /// The light draft's ground behind the glass, for the snapshots.
    static let stageLight = DesignTokens.Light.stage
}
