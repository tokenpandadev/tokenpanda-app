# SPDX-FileCopyrightText: 2026 tokenpanda
# SPDX-License-Identifier: MIT
"""The failure cases of scripts/remove-built.sh, the only delete of build-app.sh. Each case runs on a copy of the
script in a temp repo, never on the real build folder.
    python3 -I scripts/tests/test_remove_built.py   (or pytest)"""
import atexit, os, shutil, subprocess, sys, tempfile, time
from pathlib import Path


_made = []


def _tmp():
    # every temp folder this test makes goes when the run ends, so nothing is left behind
    d = tempfile.mkdtemp()
    _made.append(d)
    return Path(d)


atexit.register(lambda: [shutil.rmtree(d, ignore_errors=True) for d in _made])

SCRIPT = Path(__file__).resolve().parent.parent / "remove-built.sh"


def repo():
    r = _tmp()
    (r / "scripts").mkdir()
    shutil.copy(SCRIPT, r / "scripts" / "remove-built.sh")
    (r / "build").mkdir()
    return r


def run(r, arg, env=None):
    return subprocess.run(["/bin/sh", str(r / "scripts" / "remove-built.sh"), arg], capture_output=True, text=True, env=env)


def test_remove_built_keeps_a_running_app():
    r = repo()
    macos = r / "build" / "x.app" / "Contents" / "MacOS"
    macos.mkdir(parents=True)
    exe = macos / "x"
    # a real binary, as the built app is (a copied system binary is stopped by macOS, so build one)
    subprocess.run(["cc", "-x", "c", "-", "-o", str(exe)], input="#include <unistd.h>\nint main(void){sleep(30);return 0;}\n",
                   text=True, check=True)
    p = subprocess.Popen([str(exe), "30"])
    try:
        time.sleep(0.3)
        res = run(r, "build/x.app")
        assert res.returncode == 1 and "running" in res.stdout
        assert exe.exists()
    finally:
        p.kill(); p.wait()
    assert run(r, "build/x.app").returncode == 0
    assert not (r / "build" / "x.app").exists()


def test_remove_built_keeps_an_app_started_by_a_relative_path():
    r = repo()
    macos = r / "build" / "x.app" / "Contents" / "MacOS"
    macos.mkdir(parents=True)
    exe = macos / "x"
    subprocess.run(["cc", "-x", "c", "-", "-o", str(exe)], input="#include <unistd.h>\nint main(void){sleep(30);return 0;}\n",
                   text=True, check=True)
    # started from the repo root as build/x.app/Contents/MacOS/x: no absolute path in its command line
    p = subprocess.Popen(["build/x.app/Contents/MacOS/x"], cwd=r)
    try:
        time.sleep(0.3)
        res = run(r, "build/x.app")
        assert res.returncode == 1 and ("running" in res.stdout or "runs from" in res.stdout)
        assert exe.exists()
        # a short PATH without /usr/sbin still finds lsof (verifier NF-2)
        res = run(r, "build/x.app", env={"PATH": "/usr/bin:/bin"})
        assert res.returncode == 1 and "runs from" in res.stdout, res.stdout
        assert exe.exists()
    finally:
        p.kill(); p.wait()


def test_remove_built_refuses_when_pgrep_cannot_read_the_path():
    # a bracket in the folder name is a broken pattern for pgrep (exit 2): doubt, so nothing is deleted
    base = _tmp() / "odd[name"
    base.mkdir()
    (base / "scripts").mkdir()
    shutil.copy(SCRIPT, base / "scripts" / "remove-built.sh")
    (base / "build" / "x.app").mkdir(parents=True)
    res = run(base, "build/x.app")
    assert res.returncode == 1 and "cannot tell" in res.stdout, res.stdout
    assert (base / "build" / "x.app").exists()


def test_remove_built_refuses_paths_outside_build():
    r = repo()
    (r / "keep.txt").write_text("x")
    (r / "build" / "a").mkdir()
    (r / "build" / "a" / "b").write_text("x")
    for arg in ["", "keep.txt", "build/", "build/../keep.txt", "build/a/b", "/tmp", "../x"]:
        assert run(r, arg).returncode == 1, arg
    assert (r / "keep.txt").exists() and (r / "build" / "a" / "b").exists()


def test_remove_built_refuses_a_link():
    r = repo()
    outside = _tmp()
    (outside / "keep.zip").write_text("x")
    (r / "build" / "t.zip").symlink_to(outside / "keep.zip")
    assert run(r, "build/t.zip").returncode == 1
    assert (outside / "keep.zip").exists()


def test_remove_built_removes_the_zip():
    r = repo()
    (r / "build" / "t-1.zip").write_text("x")
    assert run(r, "build/t-1.zip").returncode == 0
    assert not (r / "build" / "t-1.zip").exists()
    assert run(r, "build/missing.zip").returncode == 0


if __name__ == "__main__":
    for name, fn in sorted(globals().items()):
        if name.startswith("test_"):
            fn()
            print("ok", name)
