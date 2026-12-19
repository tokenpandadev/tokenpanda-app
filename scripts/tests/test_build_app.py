# SPDX-FileCopyrightText: 2026 tokenpanda
# SPDX-License-Identifier: MIT
"""scripts/build-app.sh stops when the release build fails, so it never packages an older binary (audit F-88), and
refuses a Developer ID build from a changed tree, so the signed code is always a commit (review 23.11).
Runs a copy of the script in a temp repo with a stand-in swift that fails and an old binary already in place.
    python3 -I scripts/tests/test_build_app.py   (or pytest)"""
import atexit, os, shutil, subprocess, tempfile
from pathlib import Path

_made = []


def _tmp():
    d = tempfile.mkdtemp()
    _made.append(d)
    return Path(d)


atexit.register(lambda: [shutil.rmtree(d, ignore_errors=True) for d in _made])

SCRIPT = Path(__file__).resolve().parent.parent / "build-app.sh"


def test_build_app_stops_when_the_build_fails():
    r = _tmp()
    (r / "scripts").mkdir()
    shutil.copy(SCRIPT, r / "scripts" / "build-app.sh")
    (r / "Package.swift").write_text("platforms: [.macOS(.v14)]\n")
    old = r / ".build" / "release" / "tokenpanda"
    old.parent.mkdir(parents=True)
    old.write_text("#!/bin/sh\n")
    old.chmod(0o755)
    stubs = r / "stubs"
    stubs.mkdir()
    (stubs / "swift").write_text("#!/bin/sh\necho 'error: compile failed'\nexit 1\n")
    (stubs / "xcrun").write_text("#!/bin/sh\necho 27.0\n")
    for f in stubs.iterdir():
        f.chmod(0o755)
    env = dict(os.environ, PATH=f"{stubs}:/usr/bin:/bin", TMPDIR=str(r))
    res = subprocess.run(["/bin/sh", str(r / "scripts" / "build-app.sh"), "9.9.9"], capture_output=True, text=True, env=env)
    assert res.returncode != 0, res.stdout + res.stderr
    assert "release build failed" in res.stdout, res.stdout
    assert not (r / "build").exists()


def test_a_developer_id_build_needs_a_committed_tree():
    r = _tmp()
    (r / "scripts").mkdir()
    shutil.copy(SCRIPT, r / "scripts" / "build-app.sh")
    git = ["git", "-c", "user.name=t", "-c", "user.email=t@t"]
    subprocess.run(git + ["init", "-q"], cwd=r, check=True)
    # the fixture repo is its own before anything is committed (lesson 2026-12-18)
    top = subprocess.run(["git", "rev-parse", "--show-toplevel"], cwd=r, capture_output=True, text=True).stdout.strip()
    assert (r / ".git" / "config").is_file() and top == os.path.realpath(r), f"not a fixture repo: {r} ({top})"
    subprocess.run(git + ["commit", "-q", "--allow-empty", "-m", "x"], cwd=r, check=True)
    (r / "changed.swift").write_text("x")
    stubs = r / "stubs"
    stubs.mkdir()
    (stubs / "swift").write_text("#!/bin/sh\necho swift ran >> \"$LOG\"\n")
    (stubs / "swift").chmod(0o755)
    env = dict(os.environ, PATH=f"{stubs}:/usr/bin:/bin", TMPDIR=str(r), LOG=str(r / "log"),
               TOKENPANDA_SIGN_ID="Developer ID Application: Test (TEAM)")
    res = subprocess.run(["/bin/sh", str(r / "scripts" / "build-app.sh"), "9.9.9"], capture_output=True, text=True,
                         env=env, cwd=r)
    assert res.returncode == 1 and "needs a committed tree" in res.stdout, res.stdout + res.stderr
    assert not (r / "log").exists()


def test_the_shipped_binary_is_stripped_before_signing_and_the_dsym_stays_out():
    """app_bundle.py symbols: no local symbols in the app; the dSYM is made first and kept in build/, outside the app."""
    s = SCRIPT.read_text()
    dsym = s.index('xcrun dsymutil "$BIN" -o "$DSYM"')
    strip = s.index('xcrun strip -S -x "$APP/Contents/MacOS/$NAME"')
    sign = s.index("codesign --force")
    assert dsym < strip < sign
    assert 'DSYM="$BUILD/$NAME-$VERSION.dSYM"' in s and "-debug-info-format dwarf" in s
    assert "ditto -c -k --norsrc --noextattr --keepParent \"$APP\" \"$ZIP\"" in s


if __name__ == "__main__":
    for name, fn in sorted(globals().items()):
        if name.startswith("test_"):
            fn()
            print("ok", name)
