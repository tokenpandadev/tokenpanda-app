// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Testing
import Foundation
import AppKit
import Feed
import UI
@testable import tokenpanda

extension AppSuite {
    /// CR-2: a change of the Mac's time zone redraws the panel in the new zone at once (Controller, the
    /// NSSystemTimeZoneDidChange observer; CHANGELOG 0.1.20). A fake clock and zone through the seams: the system's own
    /// zone is never changed.
    @Suite @MainActor struct AppZoneTests {
        @Test func aTimeZoneChangeRedrawsThePanelInTheNewZone() async throws {
            try await Rig.with { rig in
                guard let zurich = TimeZone(identifier: "Europe/Zurich"), let tokyo = TimeZone(identifier: "Asia/Tokyo") else {
                    Issue.record("no time zones"); return
                }
                var zone = zurich
                let now = Fixtures.date(2026, 10, 12, 14, 0)
                var seams = rig.seams
                seams.now = { now }
                seams.timeZone = { zone }
                let c = Controller(places: rig.places, seams: seams)
                rig.controllers.append(c)
                c.observeTimeZone()   // as makeItemAndPanel does at launch, without the status item
                Settings.register()
                c.feedState = try #require(Fixtures.input().feed)
                rig.shown = true
                c.render()
                let before = try #require(c.lastScreen)
                #expect(c.input.now == now && c.input.timeZone == zurich && c.input.calendar.timeZone == zurich)
                // the same instant drawn in Tokyo reads other clock times: the screens differ
                zone = tokyo
                let expected = ScreenBuilder.screen(c.input)
                #expect(expected != before)
                #expect(c.lastScreen == before)   // nothing redraws on its own
                NotificationCenter.default.post(name: .NSSystemTimeZoneDidChange, object: nil)
                await rig.until { c.lastScreen != before }
                #expect(c.lastScreen == expected)
                #expect(c.lastScreen?.headerLine == expected.headerLine)
            }
        }
    }
}
