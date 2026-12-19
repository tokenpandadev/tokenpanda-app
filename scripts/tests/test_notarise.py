# SPDX-FileCopyrightText: 2026 tokenpanda
# SPDX-License-Identifier: MIT
"""The failure paths of scripts/notarise.sh, run on a copy in a throwaway folder with stub codesign, xcrun and spctl
that record their calls; nothing reaches Apple and no keychain is read. Each refusal must leave the zip and its
SHA-256 as they were.
    python3 -I scripts/tests/test_notarise.py   (or pytest)"""
import atexit, json, os, shutil, subprocess, tempfile
from pathlib import Path

_made = []


def _tmp():
    # every temp folder this test makes goes when the run ends, so nothing is left behind
    d = tempfile.mkdtemp()
    _made.append(d)
    return Path(d)


atexit.register(lambda: [shutil.rmtree(d, ignore_errors=True) for d in _made])

SCRIPT = Path(__file__).resolve().parent.parent / "notarise.sh"
PLIST = """<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict><key>CFBundleShortVersionString</key><string>%s</string></dict></plist>
"""
CODESIGN = """#!/bin/sh
echo "codesign $*" >> "$LOG"
case "$1" in -dv) echo "Authority=${STUB_AUTH:-Developer ID Application: Test (TEAM)}" >&2 ;; esac
exit 0
"""
XCRUN = """#!/bin/sh
echo "xcrun $*" >> "$LOG"
case "$1 $2" in
  "notarytool submit"|"notarytool wait")
    [ -n "${STUB_STATUS:-}" ] && printf '{"id":"sub-1","status":"%s","message":"x"}' "$STUB_STATUS"
    [ "${STUB_STATUS:-}" = Accepted ]; exit $? ;;
esac
exit 0
"""
SPCTL = """#!/bin/sh
echo "spctl $*" >> "$LOG"
echo "${STUB_SPCTL:-build/tokenpanda.app: accepted
source=Notarized Developer ID}" >&2
"""
SBOM = """#!/bin/sh
echo "sbom $*" >> "$LOG"
"""
REMOVE = """#!/bin/sh
rm -f "$1"
"""


def _git(d, *args):
    env = dict(os.environ, GIT_AUTHOR_NAME="t", GIT_AUTHOR_EMAIL="t@t", GIT_COMMITTER_NAME="t", GIT_COMMITTER_EMAIL="t@t")
    if args[0] != "init":
        _own_repo(d)
    return subprocess.run(["git", *args], cwd=d, env=env, capture_output=True, text=True, check=True).stdout.strip()


def _own_repo(d):
    """A fixture repo is its own: .git/config in it and git's top level is the folder itself, else no write or commit
    (lesson 2026-12-18: a fixture whose init failed let git walk up and commit into the real repo)."""
    top = subprocess.run(["git", "rev-parse", "--show-toplevel"], cwd=d, capture_output=True, text=True).stdout.strip()
    assert (Path(d) / ".git" / "config").is_file() and top == os.path.realpath(d), f"not a fixture repo: {d} ({top})"


def run(*args, version="9.9.9", dirty=False, built_from=None, **stubs):
    d = _tmp()
    (d / ".gitignore").write_text("build/\nbin/\nscripts/\nlog\n")
    _git(d, "init", "-q"); _git(d, "add", ".gitignore"); _git(d, "commit", "-q", "-m", "x")
    if dirty:
        (d / "changed.swift").write_text("x")
    for name, text in (("codesign", CODESIGN), ("xcrun", XCRUN), ("spctl", SPCTL)):
        (d / "bin").mkdir(exist_ok=True)
        (d / "bin" / name).write_text(text); (d / "bin" / name).chmod(0o755)
    (d / "scripts").mkdir()
    shutil.copy(SCRIPT, d / "scripts" / "notarise.sh")
    for name, text in (("sbom.sh", SBOM), ("remove-built.sh", REMOVE)):
        (d / "scripts" / name).write_text(text); (d / "scripts" / name).chmod(0o755)
    app = d / "build" / "tokenpanda.app" / "Contents"
    app.mkdir(parents=True)
    (app / "Info.plist").write_text(PLIST % version)
    (d / "build" / "tokenpanda-9.9.9.zip").write_bytes(b"first zip")
    (d / "build" / "tokenpanda-9.9.9.zip.sha256").write_text("first sum\n")
    sbom = {"metadata": {"component": {"properties": [{"name": "git:commit", "value": built_from or _git(d, "rev-parse", "HEAD")}]}}}
    (d / "build" / "tokenpanda-9.9.9.cdx.json").write_text(json.dumps(sbom))
    env = dict(os.environ, PATH=str(d / "bin") + ":" + os.environ["PATH"], LOG=str(d / "log"), **stubs)
    res = subprocess.run(["sh", str(d / "scripts" / "notarise.sh"), "9.9.9", *args], cwd=d, env=env,
                         capture_output=True, text=True)
    log = (d / "log").read_text() if (d / "log").exists() else ""
    untouched = ((d / "build" / "tokenpanda-9.9.9.zip").read_bytes() == b"first zip"
                 and (d / "build" / "tokenpanda-9.9.9.zip.sha256").read_text() == "first sum\n")
    return res, log, untouched


def test_an_ad_hoc_build_is_never_sent():
    res, log, untouched = run(STUB_AUTH="(unavailable)")
    assert res.returncode == 1 and "not signed with Developer ID" in res.stdout
    assert "notarytool" not in log and untouched


def test_a_build_of_another_version_is_never_sent():
    res, log, untouched = run(version="9.9.8")
    assert res.returncode == 1 and "is 9.9.8, not 9.9.9" in res.stdout
    assert "notarytool" not in log and untouched


def test_a_changed_tree_is_never_sent():
    res, log, untouched = run(dirty=True)
    assert res.returncode == 1 and "not from the current, committed tree" in res.stdout
    assert "notarytool" not in log and untouched


def test_a_build_of_another_commit_is_never_sent():
    res, log, untouched = run(built_from="3" * 40)
    assert res.returncode == 1 and "not from the current, committed tree" in res.stdout
    assert "notarytool" not in log and untouched


def test_invalid_fetches_apples_log_and_changes_nothing():
    res, log, untouched = run(STUB_STATUS="Invalid")
    assert res.returncode == 1 and "sub-1: Invalid" in res.stdout
    assert "notarytool log sub-1" in log and "stapler" not in log and untouched


def test_no_answer_changes_nothing():
    res, log, untouched = run()
    assert res.returncode == 1 and "no answer" in res.stdout
    assert "stapler" not in log and untouched


def test_in_progress_says_how_to_wait_without_sending_again():
    res, log, untouched = run(STUB_STATUS="In Progress")
    assert res.returncode == 1 and "scripts/notarise.sh 9.9.9 sub-1" in res.stdout
    assert "stapler" not in log and untouched


def test_a_resume_waits_and_never_sends_again():
    res, log, untouched = run("sub-1", STUB_STATUS="Accepted")
    assert res.returncode == 0, res.stdout + res.stderr
    assert "notarytool wait sub-1" in log and "notarytool submit" not in log


def test_a_gatekeeper_rejection_changes_nothing():
    res, log, untouched = run(STUB_STATUS="Accepted", STUB_SPCTL="build/tokenpanda.app: rejected")
    assert res.returncode == 1 and "does not report a notarised" in res.stdout
    assert "sbom" not in log and untouched


def test_accepted_staples_then_writes_a_new_zip_sum_and_sbom():
    res, log, untouched = run(STUB_STATUS="Accepted")
    assert res.returncode == 0, res.stdout + res.stderr
    assert "notarytool submit build/tokenpanda-9.9.9.zip" in log
    assert log.index("stapler staple") < log.index("spctl") < log.index("sbom 9.9.9")
    assert not untouched


if __name__ == "__main__":
    for name, fn in sorted(globals().items()):
        if name.startswith("test_"):
            fn()
            print("ok", name)
