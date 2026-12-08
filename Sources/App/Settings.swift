// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Foundation
import Feed
import Text
import UI

/// The store the settings live in: the app's own defaults domain in the app, a store in memory in the tests (0.1.21).
/// The calls the app makes, as UserDefaults has them.
@MainActor
protocol SettingsStore: AnyObject {
    func bool(forKey defaultName: String) -> Bool
    func string(forKey defaultName: String) -> String?
    func object(forKey defaultName: String) -> Any?
    func double(forKey defaultName: String) -> Double
    func set(_ value: Any?, forKey defaultName: String)
    func removeObject(forKey defaultName: String)
    func register(defaults registrationDictionary: [String: Any])
}

extension UserDefaults: SettingsStore {}

/// The UserDefaults keys of the spec, section 10. Nothing else is stored in preferences.
/// Open at login is not among them: its state is the system's, SMAppService.mainApp.status, read each time it is shown.
@MainActor
enum Settings {
    /// The app keeps the standard domain; a test swaps in its own store and puts this one back.
    static var defaults: any SettingsStore = UserDefaults.standard
    static let macFiguresInBar = "macFiguresInBar"
    static let nudges = "nudges"
    static let listPriceEquivalent = "listPriceEquivalent"
    static let keepAwake = "keepAwake"
    static let keepAwakeWhileOpen = "keepAwakeWhileOpen"
    static let restoreSessions = "restoreSessions"
    static let reopenApp = TerminalApp.settingKey               // "reopenApp": terminal, iterm or ghostty
    static let hookPreviousCommand = "hookPreviousCommand"
    static let hookPreviousRefresh = "hookPreviousRefresh"   // the user's refreshInterval Install lowered, for Remove without the backup
    static let nudgedWeeklyWindow = NudgeRules.weeklyKey       // "nudgedWeeklyWindow", as every version wrote it
    static let nudgedFiveHourWindow = NudgeRules.fiveHourKey   // "nudgedFiveHourWindow"

    /// The fallback keys per settings folder: the old names for ~/.claude, a suffix for every other folder.
    static func previousCommandKey(_ id: String?) -> String { id.map { hookPreviousCommand + "." + $0 } ?? hookPreviousCommand }
    static func previousRefreshKey(_ id: String?) -> String { id.map { hookPreviousRefresh + "." + $0 } ?? hookPreviousRefresh }

    static func register() {
        defaults.register(defaults: [macFiguresInBar: false, nudges: true, listPriceEquivalent: true, keepAwake: false, keepAwakeWhileOpen: false, restoreSessions: false,
                                     reopenApp: TerminalApp.settingDefault])
    }

    static func bool(_ key: String) -> Bool { defaults.bool(forKey: key) }
    static func set(_ key: String, _ value: Bool) { defaults.set(value, forKey: key) }
    static func toggle(_ key: String) { set(key, !bool(key)) }

    static func nudged(_ key: String) -> Double? {
        defaults.object(forKey: key) == nil ? nil : defaults.double(forKey: key)
    }
    /// nil takes the mark back (a post the centre refused).
    static func setNudged(_ key: String, _ epoch: Double?) {
        if let epoch { defaults.set(epoch, forKey: key) } else { defaults.removeObject(forKey: key) }
    }
}

enum Paths {
    static let bundleId = "dev.tokenpanda.app"
    static var dataDir: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent(bundleId, isDirectory: true)
    }
}
