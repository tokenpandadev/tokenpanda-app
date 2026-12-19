// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Testing
import Foundation
import IOKit.pwr_mgt
@testable import tokenpanda

/// The real calls behind the Controller's seams that the app tests replace and that have no effect outside this test
/// (lesson 2026-12-17: a stubbed outside call gets one real test). Opening apps, URLs and the login item stay with the
/// VM run, since they act on the Mac.
@MainActor struct RealSeamsTests {
    @Test func theKeepAwakeAssertionIsMadeAndReleasedForReal() throws {
        let awake = AwakeHolder.iokit
        let id = try #require(awake.make("tokenpanda test"))
        var mine: Unmanaged<CFDictionary>?
        #expect(IOPMCopyAssertionsByProcess(&mine) == kIOReturnSuccess)
        let held = (mine?.takeRetainedValue() as? [NSNumber: [[String: Any]]])?[NSNumber(value: getpid())] ?? []
        #expect(held.contains { ($0["AssertName"] as? String) == "tokenpanda test" })
        awake.release(id)
    }

    @Test func terminalIsFoundAndLaunchdHasNoWindowApp() {
        #expect(ReopenApp.found(.terminal))
        #expect(ReopenApp.windowApp(of: 1) == nil)
    }
}
