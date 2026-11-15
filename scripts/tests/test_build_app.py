# SPDX-FileCopyrightText: 2026 tokenpanda
# SPDX-License-Identifier: MIT
"""scripts/build-app.sh stops when the release build fails, so it never packages an older binary (audit F-88).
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


if __name__ == "__main__":
    for name, fn in sorted(globals().items()):
        if name.startswith("test_"):
            fn()
            print("ok", name)
