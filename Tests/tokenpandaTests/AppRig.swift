// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Testing
import Foundation
import AppKit
import IOKit.pwr_mgt
import ServiceManagement
import Feed
import MacStats
import Text
import UI
@testable import tokenpanda

/// Every test of the app target that touches Settings or makes a Controller sits under this one suite, which runs its
/// tests one at a time: Settings.defaults is one value for the process, and Swift Testing runs suites in parallel
/// (spec 25.3). The rig counts the tests that hold it, so two at once would show.
@Suite(.serialized) @MainActor struct AppSuite {
    static var holding = 0
    static var overlapped = false

    @Test func theAppSuiteRunsSerially() async throws {
        try await Rig.with { _ in
            #expect(Self.holding == 1)
            try? await Task.sleep(for: .milliseconds(50))   // another test of the suite would start while this one waits
            #expect(Self.holding == 1)
            #expect(!Self.overlapped)
        }
    }
}

/// The settings in memory, as UserDefaults answers: a stored value, else the registered one.
@MainActor final class MemoryStore: SettingsStore {
    var values: [String: Any] = [:]
    var registered: [String: Any] = [:]
    var log: (String) -> Void = { _ in }
    var stringReads: [String] = []

    func object(forKey defaultName: String) -> Any? { values[defaultName] ?? registered[defaultName] }
    func bool(forKey defaultName: String) -> Bool { (object(forKey: defaultName) as? NSNumber)?.boolValue ?? false }
    func string(forKey defaultName: String) -> String? { stringReads.append(defaultName); return object(forKey: defaultName) as? String }
    func double(forKey defaultName: String) -> Double { (object(forKey: defaultName) as? NSNumber)?.doubleValue ?? 0 }
    func set(_ value: Any?, forKey defaultName: String) { values[defaultName] = value }
    func removeObject(forKey defaultName: String) { values[defaultName] = nil }
    func register(defaults registrationDictionary: [String: Any]) {
        log("register")
        registered.merge(registrationDictionary) { _, new in new }
    }
}

/// The notifier, recording: every call in order, every post with its words.
@MainActor final class FakeNotifier: AppNotifier {
    struct Post: Equatable { var title: String; var body: String; var id: String; var category: String? }
    var onReopen: (() -> Void)?
    var onReopenEnded: ((String) -> Void)?
    var onOpenPanel: (() -> Void)?
    var note: String?
    var noteReads = 0   // each render reads the note once
    var noteForSettings: String? { noteReads += 1; return note }
    var calls: [String] = []
    var posts: [Post] = []
    var delivers = true
    var mayReadNow = true
    var duringAuthorize: (() -> Void)?
    var log: (String) -> Void = { _ in }

    func post(title: String, body: String, id: String, category: String?) {
        calls.append("post"); posts.append(Post(title: title, body: body, id: id, category: category))
    }
    func postAsking(title: String, body: String, id: String, category: String?) {
        calls.append("postAsking"); posts.append(Post(title: title, body: body, id: id, category: category))
    }
    func deliver(title: String, body: String, id: String) async -> Bool {
        calls.append("deliver")
        if delivers { posts.append(Post(title: title, body: body, id: id, category: nil)) }
        return delivers
    }
    func authorize() async { calls.append("authorize"); duringAuthorize?() }
    func mayRead(now: Date) -> Bool { mayReadNow }
    func requestIfNeeded() { calls.append("requestIfNeeded") }
    var askedIfOpen: [Bool] = []   // each refreshState's askIfOpen, in order
    func refreshState(askIfOpen: Bool, onChange: (() -> Void)?) {
        calls.append("refreshState"); askedIfOpen.append(askIfOpen); log("refreshState")
    }
}

/// The login item service, as LoginSwitchTests has it.
final class FakeLogin: LoginService {
    var status: SMAppService.Status
    var calls: [String] = []
    var refuse = false
    var after: SMAppService.Status?
    init(_ status: SMAppService.Status) { self.status = status }
    func register() throws { try change("register") }
    func unregister() throws { try change("unregister") }
    func change(_ what: String) throws {
        calls.append(what)
        if refuse { throw CocoaError(.featureUnsupported) }
        if let a = after { status = a }
    }
}

/// A count read and written from any thread, for the sampler's readers.
final class ReadCount: @unchecked Sendable {
    private let lock = NSLock()
    private var n = 0
    func add() { lock.lock(); n += 1; lock.unlock() }
    var value: Int { lock.lock(); defer { lock.unlock() }; return n }
}

/// A throwaway home and data folder under TestTemp.root, an in memory store in Settings.defaults, and a fake for every
/// system reach. done() puts the old store back.
@MainActor final class Rig {
    let root: URL
    var home: URL { root.appendingPathComponent("home", isDirectory: true) }
    var data: URL { root.appendingPathComponent("data", isDirectory: true) }
    var temp: URL { root.appendingPathComponent("tmp", isDirectory: true) }
    var claude: URL { home.appendingPathComponent(".claude", isDirectory: true) }
    let store = MemoryStore()
    let notifier = FakeNotifier()
    let login = FakeLogin(.notRegistered)
    let pasteboard = NSPasteboard(name: NSPasteboard.Name("dev.tokenpanda.test.\(UUID().uuidString)"))
    let powerReads = ReadCount()
    let healthReads = ReadCount()
    var log: [String] = []
    var environment: [String: String] = [:]
    var held: [String] = []           // the keep awake assertions held now, by name
    var made: [String] = []           // every make, by name
    var refuseAwake = false
    var mostHeld = 0                  // the most assertions held at one time
    var nextAssertion: UInt32 = 1
    var boot: Date?
    var running: Set<Int32> = []
    var parents: [Int32: Int32] = [:]
    var arguments: [Int32: [String]] = [:]
    var argumentReads: [Int32] = []
    var window: TerminalApp?
    var installedApps: Set<TerminalApp> = [.terminal]
    var network = true
    var shown = false
    var closes = 0, opens = 0, activates = 0, terminates = 0, loginItemsOpened = 0
    var urls: [URL] = []
    var announced: [String] = []
    var reopened: [[URL]] = []
    var timers: [Bool] = []
    var refuseCopy = false            // the clipboard refuses the report
    var onStep: ((String) -> Void)?   // called with each fake's name as it is called, after it is logged
    var controllers: [Controller] = []
    private let previous: any SettingsStore

    init() {
        root = TestTemp.root.appendingPathComponent("app-\(UUID().uuidString)", isDirectory: true)
        previous = Settings.defaults
        if AppSuite.holding != 0 { AppSuite.overlapped = true }
        AppSuite.holding += 1
        for d in [home, data, temp] { try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true) }
        store.log = { [self] in step($0) }
        notifier.log = { [self] in step($0) }
        Settings.defaults = store
    }

    /// A test's body with a rig, cleaned up whatever happens in it: a failed try or #require too, so the store is put
    /// back and the folder watches stop. A defer cannot await the tasks still running, so the cleanup follows a catch.
    static func with(_ body: (Rig) async throws -> Void) async throws {
        let rig = Rig()
        var failure: (any Error)?
        do { try await body(rig) } catch { failure = error }
        await rig.done()
        if let failure { throw failure }
    }

    /// One fake was called: logged, then the test's look at the state.
    func step(_ name: String) {
        log.append(name)
        onStep?(name)
    }

    var places: AppPlaces { AppPlaces(home: home, environment: environment, dataDir: data) }

    var seams: AppSeams {
        var s = AppSeams(notifier: notifier, login: { [self] in login }, sampler: sampler())
        s.awake = AwakeHolder(make: { [self] name in makeAwake(name) }, release: { [self] id in releaseAwake(id) })
        s.openLoginItems = { [self] in loginItemsOpened += 1 }
        s.bootTime = { [self] in step("bootTime"); return boot }
        s.isRunning = { [self] in running.contains($0) }
        s.parent = { [self] in parents[$0] }
        s.arguments = { [self] in argumentReads.append($0); return arguments[$0] }
        s.sessionRuns = { [self] session, _ in running.contains(session.pid) }
        s.windowApp = { [self] _ in window }
        s.hasNetwork = { [self] in network }
        s.waits = Waits(restoreSettle: 0, restoreNetwork: 0, endedSettle: 0)
        s.terminate = { [self] in terminates += 1 }
        s.openURL = { [self] in urls.append($0) }
        s.activate = { [self] in activates += 1 }
        s.copyReport = { [self] in refuseCopy ? false : ReportClipboard.write($0, to: pasteboard) }
        s.openReopen = { [self] in reopened.append($0) }
        s.announce = { [self] _, said in announced.append(said) }
        s.installed = { [self] in installedApps.contains($0) }
        s.panelShown = { [self] in shown }
        s.closePanel = { [self] in closes += 1 }
        s.openPanel = { [self] in opens += 1 }
        s.timers = { [self] open in timers.append(open); step("timers \(open)") }
        return s
    }

    func makeAwake(_ name: String) -> IOPMAssertionID? {
        made.append(name)
        if refuseAwake { return nil }
        held.append(name)
        mostHeld = max(mostHeld, held.count)
        nextAssertion += 1
        return nextAssertion
    }

    func releaseAwake(_ id: IOPMAssertionID) { held.removeAll() }

    /// The sampler with a fixture battery and health tool: system_profiler never runs, the Mac's battery is never read.
    func sampler() -> MacSampler {
        let power = powerReads, health = healthReads
        let battery = BatterySample(percent: 80, charging: false, charged: false, onAC: false, minutesToFull: nil, minutesToEmpty: nil,
                                    adapterWatts: nil, watts: nil, cycles: 10, health: nil)
        let answer = Data(#"{"SPPowerDataType":[{"sppower_battery_health_info":{"sppower_battery_health":"Good"}}]}"#.utf8)
        return MacSampler(healthReader: { health.add(); return answer }, powerSource: { power.add(); return battery })
    }

    /// A Controller over the throwaway places and the fakes.
    func controller() -> Controller {
        let c = Controller(places: places, seams: seams)
        controllers.append(c)
        return c
    }

    /// A settings folder in the home, with a settings.json.
    @discardableResult
    func settingsFolder(_ name: String = ".claude", json: String = "{}\n") throws -> URL {
        let f = home.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: f, withIntermediateDirectories: true)
        try json.write(to: f.appendingPathComponent("settings.json"), atomically: true, encoding: .utf8)
        return f
    }

    /// Lets the tasks the Controller started run to their end.
    func settle() async {
        for _ in 0..<30 { await Task.yield() }
        try? await Task.sleep(for: .milliseconds(30))
        for _ in 0..<30 { await Task.yield() }
    }

    /// Waits until the condition holds, at most ten seconds: a loaded Mac running the suites in parallel can hold a
    /// task back for longer than the one second trailing scan or the 0.25 s announcement take alone.
    func until(_ condition: () -> Bool) async {
        for _ in 0..<1000 where !condition() { try? await Task.sleep(for: .milliseconds(10)) }
    }

    func done() async {
        await settle()
        for c in controllers { c.feedWatch?.stop(); c.feedWatch = nil }
        await settle()   // an event the watch handed over before it stopped
        pasteboard.releaseGlobally()
        Settings.defaults = previous
        AppSuite.holding -= 1
    }
}
