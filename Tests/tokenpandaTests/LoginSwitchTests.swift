// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Testing
import Foundation
import ServiceManagement
import Feed

/// The Open at login row's click against a stand-in for the system's login item service (audit F-80): no real login
/// item is touched.
struct LoginSwitchTests {
    final class FakeService: LoginService {
        var status: SMAppService.Status
        var calls: [String] = []
        var refuse = false
        init(_ status: SMAppService.Status) { self.status = status }
        func register() throws { calls.append("register"); if refuse { throw CocoaError(.featureUnsupported) } }
        func unregister() throws { calls.append("unregister"); if refuse { throw CocoaError(.featureUnsupported) } }
    }

    @Test func offTurnsOnAndOnTurnsOff() {
        for st in [SMAppService.Status.notRegistered, .notFound] {
            let s = FakeService(st)
            #expect(LoginSwitch.click(s) { Issue.record("settings opened") } == nil)
            #expect(s.calls == ["register"])
        }
        let on = FakeService(.enabled)
        #expect(LoginSwitch.click(on) { Issue.record("settings opened") } == nil)
        #expect(on.calls == ["unregister"])
    }

    @Test func waitingForApprovalOpensLoginItemsAndChangesNothing() {
        let s = FakeService(.requiresApproval)
        var opened = 0
        #expect(LoginSwitch.click(s) { opened += 1 } == nil)
        #expect(opened == 1)
        #expect(s.calls.isEmpty)
    }

    @Test func aRefusalIsReturnedWithItsDirection() {
        let off = FakeService(.notRegistered); off.refuse = true
        #expect(LoginSwitch.click(off) {}?.on == true)
        let on = FakeService(.enabled); on.refuse = true
        #expect(LoginSwitch.click(on) {}?.on == false)
    }
}
