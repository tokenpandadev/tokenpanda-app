#!/bin/zsh
# SPDX-FileCopyrightText: 2026 tokenpanda
# SPDX-License-Identifier: MIT
# View switch budgets (docs/budgets.md): measures every view's switch at realistic and heavy data, in a release build, and
# writes the raw log the table is read from. Never launches the app, never reads the real ~/Library, ~/.claude or defaults:
# the heavy month is a throwaway home in a scratch folder under <repo>-wt, and the run's home and temp folder are in it.
#   scripts/budgets-measure.sh <log file> [scratch folder]
# Wait for a quiet Mac first (load average under 20, no other swift-build), and note the load the log prints.
set -u
LOG=${1:?usage: budgets-measure.sh <log file> [scratch folder]}
cd "${0:h}/.." || exit 2
# build folders live next to the repo, never in /tmp, which macOS empties (rule A113): <repo>-wt, or TOKENPANDA_WT
WT=${TOKENPANDA_WT:-$(pwd -P)-wt}
mkdir -p "$WT" || exit 2
S=${2:-$(mktemp -d "$WT/budgets.XXXXXX")}
# a scratch folder made here goes on every exit, failures too (it holds a full release build); one given is kept
[ "${2:-}" ] || trap 'rm -rf "$S"' EXIT
mkdir -p "$S/home" "$S/tmp" "$S/build"
python3 -I scripts/transcript-load.py "$S/home" || exit 2        # 863 files, about 150,000 assistant lines
# the build's own exit decides, never tail's (lesson 2026-12-13, build-output-not-piped)
swift build --build-tests -c release -Xswiftc -enable-testing -Xswiftc -DDEBUG --scratch-path "$S/build" > "$S/build.log" 2>&1 \
  || { tail -20 "$S/build.log"; exit 1; }
tail -3 "$S/build.log"
dirty=$(git status --porcelain -- Sources Package.swift | wc -l | tr -d ' ')
# cfprefsd ignores CFFIXED_USER_HOME (lesson 2026-11-03): the real preferences are read before and after and must match
prefs_before=$(defaults read dev.tokenpanda.app 2>/dev/null | shasum)
env -u CLAUDE_CONFIG_DIR CFFIXED_USER_HOME="$S/home" TMPDIR="$S/tmp/" \
  TP_BUDGET_LOG="$LOG" TP_BUDGET_HEAVY_HOME="$S/home" TP_BUDGET_COMMIT=$(git rev-parse --short HEAD) \
  TP_BUDGET_DIRTY="$dirty changed files under Sources and Package.swift at the start" \
  TP_BUDGET_LOAD_START="$(sysctl -n vm.loadavg)" TP_BUDGET_BUILD="release build (-c release, optimised; -DDEBUG only so the test target compiles with its Fixtures)" \
  perl -e 'alarm 900; exec @ARGV' swift test --skip-build -c release -Xswiftc -enable-testing -Xswiftc -DDEBUG --scratch-path "$S/build" --filter ViewSwitchBenchTests > "$S/test.log" 2>&1 \
  && test_rc=0 || test_rc=$?
tail -15 "$S/test.log"
print "load average at end $(sysctl -n vm.loadavg)" >> "$LOG"
prefs_after=$(defaults read dev.tokenpanda.app 2>/dev/null | shasum)
[ "$prefs_before" = "$prefs_after" ] || { print "the real preferences of dev.tokenpanda.app changed during the run"; exit 1; }
[ "$test_rc" = 0 ] || { print "the bench tests failed (exit $test_rc)"; exit 1; }
# the release gate's speed budget reads the last line: every figure of the table as one JSON object
python3 -I scripts/budgets-json.py "$LOG" || exit 1
