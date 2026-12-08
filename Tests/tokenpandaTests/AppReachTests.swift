// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Testing
@testable import tokenpanda

/// The app target is reachable from the tests (0.1.21): its pure rules are checked like every other module.
@Suite struct AppReachTests {
    @Test func theAppTargetIsReachable() {
        #expect(String(describing: Rules.self) == "Rules")
    }
}
