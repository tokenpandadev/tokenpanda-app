# SPDX-FileCopyrightText: 2026 tokenpanda
# SPDX-License-Identifier: MIT
"""The failure cases of the release workflow's "Draft release" step, the only delete in release.yml (upload --clobber
replaces same-named files on a release). The step's own text is read from .github/workflows/release.yml and run with
bash -e, as GitHub runs it, against a stub gh that records its calls; nothing reaches GitHub.
    python3 -I scripts/tests/test_release_upload.py   (or pytest)"""
import atexit, os, shutil, subprocess, tempfile
from pathlib import Path


_made = []


def _tmp():
    # every temp folder this test makes goes when the run ends, so nothing is left behind
    d = tempfile.mkdtemp()
    _made.append(d)
    return Path(d)


atexit.register(lambda: [shutil.rmtree(d, ignore_errors=True) for d in _made])

WORKFLOW = Path(__file__).resolve().parent.parent.parent / ".github" / "workflows" / "release.yml"
STUB = """#!/bin/sh
echo "$*" >> "$GH_LOG"
case "$1 $2" in
  "release view") case "$STUB_VIEW" in draft) echo true ;; published) echo false ;; *) exit 1 ;; esac ;;
esac
exit 0
"""


def step():
    lines = WORKFLOW.read_text().splitlines()
    i = next(n for n, l in enumerate(lines) if l.strip() == "- name: Draft release")
    j = next(n for n in range(i, len(lines)) if lines[n].strip() == "run: |")
    indent = len(lines[j + 1]) - len(lines[j + 1].lstrip())
    body = []
    for l in lines[j + 1:]:
        if l.strip() and len(l) - len(l.lstrip()) < indent:
            break
        body.append(l[indent:])
    return "\n".join(body) + "\n"


def run(view):
    d = _tmp()
    (d / "bin").mkdir(); (d / "build").mkdir()
    (d / "bin" / "gh").write_text(STUB); (d / "bin" / "gh").chmod(0o755)
    (d / "bundle.jsonl").write_text("{}")
    (d / "step.sh").write_text(step())
    env = dict(os.environ, PATH=str(d / "bin") + ":" + os.environ["PATH"], GH_LOG=str(d / "gh.log"), STUB_VIEW=view,
               V="9.9.9", GITHUB_REF_NAME="v9.9.9", BUNDLE=str(d / "bundle.jsonl"))
    res = subprocess.run(["bash", "-e", str(d / "step.sh")], cwd=d, env=env, capture_output=True, text=True)
    log = (d / "gh.log").read_text() if (d / "gh.log").exists() else ""
    return res, log


def test_release_step_clobbers_only_a_draft():
    res, log = run("draft")
    assert res.returncode == 0, res.stderr
    assert "release upload v9.9.9 --clobber" in log


def test_release_step_replaces_nothing_on_a_published_release():
    res, log = run("published")
    assert res.returncode == 1 and "published already" in res.stdout
    assert "--clobber" not in log and "release create" not in log and "release edit" not in log


def test_release_step_replaces_nothing_when_view_fails():
    res, log = run("error")
    assert "--clobber" not in log
    assert "release create v9.9.9 --draft" in log


if __name__ == "__main__":
    for name, fn in sorted(globals().items()):
        if name.startswith("test_"):
            fn()
            print("ok", name)
