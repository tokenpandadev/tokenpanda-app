# SPDX-FileCopyrightText: 2026 tokenpanda
# SPDX-License-Identifier: MIT
"""A build in a script is never piped into a filter: the build's own exit decides (lesson 2026-12-13,
build-output-not-piped). Without pipefail, `swift build | tail` gives tail's exit, so a failed build went on with an
older binary. Each build now writes a log and stops on its own failure.
    python3 -I scripts/tests/test_build_pipes.py   (or pytest)"""
import atexit, os, re, shutil, subprocess, tempfile
from pathlib import Path

_made = []
SCRIPTS = Path(__file__).resolve().parent.parent


def _tmp():
    d = tempfile.mkdtemp()
    _made.append(d)
    return Path(d)


atexit.register(lambda: [shutil.rmtree(d, ignore_errors=True) for d in _made])

PIPED = re.compile(r"(swift (build|test)|codesign|dsymutil|strip|ditto|shasum)[^|#\n]*\|\s*(tail|head|tee|grep -v)")


def test_no_script_pipes_a_build_or_a_signing_step_into_a_filter():
    found = []
    for p in sorted(SCRIPTS.glob("*.sh")):
        for n, line in enumerate(p.read_text().splitlines(), 1):
            if not line.lstrip().startswith("#") and PIPED.search(line):
                found.append(f"{p.name}:{n}: {line.strip()}")
    assert not found, "\n".join(found)


def test_the_transcript_load_test_stops_when_its_build_fails():
    r = _tmp()
    (r / "scripts").mkdir()
    shutil.copy(SCRIPTS / "transcript-load-test.sh", r / "scripts" / "transcript-load-test.sh")
    stubs = r / "stubs"
    stubs.mkdir()
    (stubs / "swift").write_text("#!/bin/sh\necho 'error: compile failed'\nexit 1\n")
    (stubs / "python3").write_text("#!/bin/sh\necho python ran >> \"$MARK\"\n")
    for f in stubs.iterdir():
        f.chmod(0o755)
    env = dict(os.environ, PATH=f"{stubs}:/usr/bin:/bin", TMPDIR=str(r), MARK=str(r / "mark"), TOKENPANDA_WT=str(r / "wt"))
    res = subprocess.run(["/bin/zsh", str(r / "scripts" / "transcript-load-test.sh"), "1", "6"], capture_output=True,
                         text=True, env=env, cwd=r)
    assert res.returncode == 1, res.stdout + res.stderr
    assert "compile failed" in res.stdout, res.stdout
    assert not (r / "mark").exists()
    assert list((r / "wt").iterdir()) == []   # the build folder was made there, outside /tmp, and is gone (rule A113)


def test_the_budgets_run_removes_its_scratch_folder_when_the_build_fails():
    r = _tmp()
    (r / "scripts").mkdir()
    shutil.copy(SCRIPTS / "budgets-measure.sh", r / "scripts" / "budgets-measure.sh")
    stubs = r / "stubs"
    stubs.mkdir()
    (stubs / "swift").write_text("#!/bin/sh\necho 'error: compile failed'\nexit 1\n")
    (stubs / "python3").write_text("#!/bin/sh\nexit 0\n")
    for f in stubs.iterdir():
        f.chmod(0o755)
    env = dict(os.environ, PATH=f"{stubs}:/usr/bin:/bin", TMPDIR=str(r), TOKENPANDA_WT=str(r / "wt"))
    res = subprocess.run(["/bin/zsh", str(r / "scripts" / "budgets-measure.sh"), str(r / "log")], capture_output=True,
                         text=True, env=env, cwd=r)
    assert res.returncode == 1 and "compile failed" in res.stdout, res.stdout + res.stderr
    assert list((r / "wt").iterdir()) == []   # the scratch folder with its build went on the failure too


def test_no_script_makes_a_build_folder_in_tmp():
    """Build folders go under <repo>-wt (rule A113): a swift build or test in a script never takes a scratch path in a
    temp folder, and the scripts that build make their folders under $WT."""
    for name in ("budgets-measure.sh", "preflight.sh", "transcript-load-test.sh"):
        text = (SCRIPTS / name).read_text()
        assert "WT=" in text and "mktemp -d /tmp" not in text and 'mktemp -d "${TMPDIR' not in text, name
        assert 'SCRATCH="${TMPDIR' not in text, name


if __name__ == "__main__":
    for name, fn in sorted(globals().items()):
        if name.startswith("test_"):
            fn()
            print("ok", name)
