// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Testing
import Foundation
@testable import Feed

/// Audit F-95 (0.1.20), the uninstall script: remove.sh, which brew's zap runs, writes settings.json only while the file
/// still holds the bytes it read. TOKENPANDA_TEST_OTHER_WRITER puts another writer's file in place right after the read.
/// Every file is made under TestTemp.root.
struct RemoveScriptRaceTests {
    struct Setup { let file: URL; let set: HookSet; let root: URL }

    func installed(_ text: String) throws -> Setup {
        let root = TestTemp.root.appendingPathComponent("removerace-\(UUID().uuidString)", isDirectory: true)
        let home = root.appendingPathComponent("home"), data = root.appendingPathComponent("data")
        let claude = home.appendingPathComponent(".claude")
        try FileManager.default.createDirectory(at: claude, withIntermediateDirectories: true)
        let file = claude.appendingPathComponent("settings.json")
        try Data(text.utf8).write(to: file)
        let set = HookSet(folders: [claude], dataDir: data, home: home)
        _ = try set.install()
        return Setup(file: file, set: set, root: root)
    }

    func zap(_ s: Setup, otherWriter: URL?) throws -> (status: Int32, out: String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = [try #require(s.set.removeScriptPath).path]
        var env = ProcessInfo.processInfo.environment
        env["TOKENPANDA_TEST_OTHER_WRITER"] = otherWriter?.path
        p.environment = env
        let pipe = Pipe()
        p.standardOutput = pipe; p.standardError = pipe
        try p.run()
        let out = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return (p.terminationStatus, String(decoding: out, as: UTF8.self))
    }

    @Test func aChangeAfterTheReadIsLeftAsItIs() throws {
        let s = try installed("{\"model\": \"a\"}\n")
        let entry = try String(contentsOf: s.file, encoding: .utf8)
        let theirs = entry.replacingOccurrences(of: "\"model\": \"a\"", with: "\"model\": \"b\"")
        #expect(theirs != entry)
        let other = s.root.appendingPathComponent("theirs.json")
        try Data(theirs.utf8).write(to: other)
        let r = try zap(s, otherWriter: other)
        #expect(r.status == 1)
        #expect(r.out.contains("its status line entry is still there"))
        #expect(try String(contentsOf: s.file, encoding: .utf8) == theirs)
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: s.file.deletingLastPathComponent().path)
        #expect(leftovers == ["settings.json"])
    }

    @Test func withoutAChangeTheEntryIsRemoved() throws {
        let s = try installed("{\"model\": \"a\"}\n")
        let r = try zap(s, otherWriter: nil)
        #expect(r.status == 0, "\(r.out)")
        let back = try #require((try JSONSerialization.jsonObject(with: Data(contentsOf: s.file))) as? [String: Any])
        #expect(back["statusLine"] == nil)
        #expect(back["model"] as? String == "a")
    }
}
