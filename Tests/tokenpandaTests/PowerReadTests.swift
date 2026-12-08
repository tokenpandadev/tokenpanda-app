// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Testing
import Foundation
import IOKit.ps
@testable import MacStats

/// 0.1.21 (spec 25.45 d): the battery from IOKit's dictionaries, as readPower reads them, fed here without the Mac's
/// battery. The IOKit calls themselves stay untested by design: a test never reads the real battery.
struct PowerReadTests {
    static func source(_ type: String = kIOPSInternalBatteryType, percent: Any? = 57,
                       state: String = kIOPSBatteryPowerValue, charging: Any? = false, charged: Any? = false,
                       toFull: Any? = nil, toEmpty: Any? = nil) -> [String: Any] {
        var d: [String: Any] = [kIOPSTypeKey: type, kIOPSPowerSourceStateKey: state]
        if let percent { d[kIOPSCurrentCapacityKey] = percent }
        if let charging { d[kIOPSIsChargingKey] = charging }
        if let charged { d[kIOPSIsChargedKey] = charged }
        if let toFull { d[kIOPSTimeToFullChargeKey] = toFull }
        if let toEmpty { d[kIOPSTimeToEmptyKey] = toEmpty }
        return d
    }

    @Test func anInternalBatteryReadsItsFigures() throws {
        let onAC = Self.source(state: kIOPSACPowerValue, charging: true, toFull: 42, toEmpty: 0)
        let b = try #require(MacSampler.battery(from: onAC))
        #expect(b.percent == 57 && b.charging && !b.charged && b.onAC)
        #expect(b.minutesToFull == 42 && b.minutesToEmpty == nil)
        #expect(b.adapterWatts == nil && b.watts == nil && b.cycles == nil && b.health == nil)
        let off = try #require(MacSampler.battery(from: Self.source(charged: true, toEmpty: 300)))
        #expect(!off.onAC && !off.charging && off.charged && off.minutesToEmpty == 300 && off.minutesToFull == nil)
    }

    @Test func notABatteryOrNoPercentReadsNothing() {
        #expect(MacSampler.battery(from: Self.source("UPS")) == nil)
        #expect(MacSampler.battery(from: Self.source(percent: nil)) == nil)
        #expect(MacSampler.battery(from: Self.source(percent: "57")) == nil)
        #expect(MacSampler.battery(from: [:]) == nil)
    }

    @Test func missingOrOddFlagsReadFalse() throws {
        let b = try #require(MacSampler.battery(from: Self.source(charging: nil, charged: "yes")))
        #expect(!b.charging && !b.charged)
    }

    @Test func zeroAndTheUnknownMarkAreNoMinutes() {
        #expect(MacSampler.minutes(1) == 1)
        #expect(MacSampler.minutes(65534) == 65534)
        #expect(MacSampler.minutes(0) == nil && MacSampler.minutes(65535) == nil && MacSampler.minutes(-5) == nil)
        #expect(MacSampler.minutes(nil) == nil && MacSampler.minutes("12") == nil)
    }

    @Test func theLastInternalBatteryAmongTheSourcesIsTaken() {
        #expect(MacSampler.battery([]) == nil)
        #expect(MacSampler.battery([Self.source("UPS")]) == nil)
        let sources = [Self.source(percent: 10), Self.source("UPS", percent: 90), Self.source(percent: 70)]
        let two = MacSampler.battery(sources)
        #expect(two?.percent == 70)
    }

    @Test func theAdapterGivesItsWattsOrNothing() {
        #expect(MacSampler.adapterWatts([kIOPSPowerAdapterWattsKey: 96]) == 96)
        #expect(MacSampler.adapterWatts([:]) == nil)
        #expect(MacSampler.adapterWatts(nil) == nil)
    }

    @Test func theRegistryGivesCyclesAndSignedWatts() throws {
        var b = try #require(MacSampler.battery(from: Self.source()))
        // a discharge: the amperage sits as an unsigned 64 bit value; its low 32 bits are -1500 mA
        let amperage = Int(UInt32(bitPattern: -1500))
        MacSampler.registry(["CycleCount": 312, "Voltage": 12_000, "Amperage": amperage], into: &b)
        #expect(b.cycles == 312)
        #expect(b.watts == -18)
        var c = try #require(MacSampler.battery(from: Self.source()))
        MacSampler.registry(["Voltage": 12_500, "Amperage": 2000], into: &c)
        #expect(c.cycles == nil && c.watts == 25)
        var d = try #require(MacSampler.battery(from: Self.source()))
        MacSampler.registry(["Voltage": 12_500], into: &d)
        #expect(d.watts == nil)
        MacSampler.registry(["Amperage": 2000], into: &d)
        #expect(d.watts == nil)
    }
}
