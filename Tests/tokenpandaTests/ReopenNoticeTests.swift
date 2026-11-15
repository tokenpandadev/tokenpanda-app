// SPDX-FileCopyrightText: 2026 tokenpanda
// SPDX-License-Identifier: MIT
import Testing
import Foundation
import Feed

/// The restart offer and the end notice say when Reopen starts a session without permission checks (decision 15.11.2026).
struct ReopenNoticeTests {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    func entry(_ name: String, _ options: [String]?) -> RestoreRecord.Entry {
        RestoreRecord.Entry(id: UUID().uuidString.lowercased(), folder: "/tmp/\(name)", transcript: nil, lastSeen: t0, name: name, options: options)
    }

    @Test func whichOptionsSkipTheChecks() {
        #expect(LaunchOptions.skipsPermissions(["--dangerously-skip-permissions"]))
        #expect(LaunchOptions.skipsPermissions(["--model", "opus", "--permission-mode", "bypassPermissions"]))
        #expect(LaunchOptions.skipsPermissions(["--permission-mode=bypassPermissions"]))
        #expect(!LaunchOptions.skipsPermissions(["--allow-dangerously-skip-permissions"]))
        #expect(!LaunchOptions.skipsPermissions(["--permission-mode", "plan"]))
        #expect(!LaunchOptions.skipsPermissions(["--permission-mode"]))
        #expect(!LaunchOptions.skipsPermissions([]))
        #expect(!LaunchOptions.skipsPermissions(nil))
    }

    @Test func theOfferSaysItOnlyWhenOneSkips() {
        #expect(ReopenNotice.offerNote([entry("a", ["--model", "opus"]), entry("b", nil)]) == nil)
        #expect(ReopenNotice.offerNote([entry("a", ["--dangerously-skip-permissions"])]) == "It runs without permission checks again, as before.")
        #expect(ReopenNotice.offerNote([entry("a", ["--dangerously-skip-permissions"]), entry("b", ["--permission-mode", "bypassPermissions"])])
                == "They run without permission checks again, as before.")
        #expect(ReopenNotice.offerNote([entry("a", ["--dangerously-skip-permissions"]), entry("b", [])])
                == "a runs without permission checks again, as before.")
        #expect(ReopenNotice.offerNote([entry("a", ["--dangerously-skip-permissions"]), entry("b", ["--dangerously-skip-permissions"]), entry("c", nil)])
                == "a and b run without permission checks again, as before.")
    }

    @Test func theEndNoticeSaysIt() {
        #expect(ReopenNotice.endedBody(at: "14:05", window: "Its Terminal window", options: ["--dangerously-skip-permissions"])
                == "At 14:05. Its Terminal window is still open. Reopen starts it again as it was started, without permission checks as before.")
        #expect(ReopenNotice.endedBody(at: "14:05", window: "Its window", options: nil)
                == "At 14:05. Its window is still open. Reopen starts it again as it was started.")
    }
}
