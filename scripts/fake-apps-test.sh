#!/bin/zsh
# SPDX-FileCopyrightText: 2026 tokenpanda
# SPDX-License-Identifier: MIT
# scripts/fake-apps.py skips the release gate's own run folder and still finds a stand-in anywhere else.
# A gate copy left behind (its run folder unchanged for 3 hours) is reported.
# The stand-in carries a made-up name and bundle id, so macOS has no real app to confuse it with.
set -e
cd "$(dirname "$0")/.."
T=$(mktemp -d "${TMPDIR:-/tmp}/tp-fakeapps-test.XXXXXX")
trap 'rm -r "$T"' EXIT
make_app() {
  mkdir -p "$1/Contents"
  printf '<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict><key>CFBundleIdentifier</key><string>dev.tokenpanda.standin-test</string></dict></plist>' > "$1/Contents/Info.plist"
}
make_app "$T/run/src/build/tp-standin-test.app"
export FAKE_APPS_ROOTS="$T" FAKE_APPS_REAL="tp-standin-test.app:dev.tokenpanda.standin-test"
RELEASE_GATE_SRC="$T/run/src" python3 -I scripts/fake-apps.py >/dev/null || { echo "FAIL: the run folder was not skipped"; exit 1; }
make_app "$T/other/tp-standin-test.app"
if RELEASE_GATE_SRC="$T/run/src" python3 -I scripts/fake-apps.py >/dev/null; then echo "FAIL: a stand-in outside the run folder was missed"; exit 1; fi
if python3 -I scripts/fake-apps.py >/dev/null; then echo "FAIL: without the gate variable the run folder must be scanned"; exit 1; fi
rm -r "$T/other" "$T/run"
make_app "$T/x-release-gate/20261113-1-abc/src/build/tp-standin-test.app"
python3 -I scripts/fake-apps.py >/dev/null || { echo "FAIL: another product's gate copy was not skipped"; exit 1; }
touch -t 202611130000 "$T/x-release-gate/20261113-1-abc"
if python3 -I scripts/fake-apps.py >/dev/null; then echo "FAIL: a gate copy left behind was not reported"; exit 1; fi
echo "fake-apps test: 5 cases passed"
