#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 tokenpanda
# SPDX-License-Identifier: MIT
"""App bundles under the temp folders that carry a real app's name or bundle id.
macOS registers any .app it sees; a test stand-in named like a real app made the Mac report that app as damaged (05.11.2026).
Read only. Exit 1 when one is found.
Inside the release gate RELEASE_GATE_SRC names the gate's own build copy (<run>/src); its run folder is skipped, since
the gate's app-bundle check builds tokenpanda there on purpose. Build copies of any product's release gate
(<tmp>/<product>-release-gate/<run>/src) are skipped as well while the run lives (its folder changed in the last 3
hours); an older copy left behind is reported. For the test only: FAKE_APPS_ROOTS (folders to scan,
separated by ":") and FAKE_APPS_REAL (names and bundle ids that count as real, separated by ":")."""
import glob, os, plistlib, re, subprocess, sys, time

GATE_RUN_LIVE = 3 * 3600  # seconds a gate run folder counts as running after its last change

def info(app):
    try:
        with open(os.path.join(app, "Contents", "Info.plist"), "rb") as f:
            return plistlib.load(f).get("CFBundleIdentifier", "")
    except Exception:
        return ""

home = os.path.expanduser("~")
real = [a for d in ("/Applications", "/Applications/Utilities", "/System/Applications",
                    "/System/Applications/Utilities", home + "/Applications") for a in glob.glob(d + "/*.app")]
names = {os.path.basename(a).lower() for a in real}
ids = {i.lower() for i in map(info, real) if i}
if os.environ.get("FAKE_APPS_REAL"):
    names = ids = {x.lower() for x in os.environ["FAKE_APPS_REAL"].split(":") if x}

roots = sorted({os.path.realpath(r) for r in ("/tmp", os.environ.get("TMPDIR", "/tmp"))})
if os.environ.get("FAKE_APPS_ROOTS"):
    roots = sorted({os.path.realpath(r) for r in os.environ["FAKE_APPS_ROOTS"].split(":") if r})
gate_src = os.environ.get("RELEASE_GATE_SRC")
skip = os.path.realpath(os.path.dirname(os.path.normpath(gate_src))) + os.sep if gate_src else None
found = subprocess.run(["find", *roots, "-maxdepth", "9", "-type", "d", "-name", "*.app", "-prune"],
                       capture_output=True, text=True).stdout.splitlines()
hits = []
for p in found:
    s = os.path.basename(p)
    # only real bundles count: Python's bytecode cache copies app paths as plain folders (Library/Caches/com.apple.python)
    if "/Library/Caches/com.apple.python/" in p or not os.path.isfile(os.path.join(p, "Contents", "Info.plist")):
        continue
    if skip and os.path.realpath(p).startswith(skip):
        continue
    # any product's release gate builds its app in <tmp>/<product>-release-gate/<run>/src on purpose (13.11.2026: the
    # Planner app's gate run beside ours)
    # only while that run lives: its run folder changed in the last 3 hours; a copy left behind is reported (code review
    # CR-6, 15.11.2026)
    m = re.search(r"^(.*/[^/]+-release-gate/[^/]+)/src/", os.path.realpath(p))
    if m and time.time() - os.path.getmtime(m.group(1)) < GATE_RUN_LIVE:
        continue
    bid = info(p).lower()
    if s.lower() in names or (bid and bid in ids):
        hits.append(f"{p} ({bid or 'no bundle id'})")
for h in sorted(hits):
    print("fake app under a temp folder:", h)
sys.exit(1 if hits else 0)
