# SPDX-FileCopyrightText: 2026 tokenpanda
# SPDX-License-Identifier: MIT
"""The failure cases of the two release steps that touch GitHub: scripts/release-upload.sh, the only delete (upload
--clobber replaces same-named files on a release), and the workflow's "Draft release" step, read from
.github/workflows/release.yml and run with bash -e as GitHub runs it. Both run against a stub gh that records its
calls; nothing reaches GitHub.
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

ROOT = Path(__file__).resolve().parent.parent.parent
WORKFLOW = ROOT / ".github" / "workflows" / "release.yml"
UPLOAD = ROOT / "scripts" / "release-upload.sh"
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


def _stub(d):
    (d / "bin").mkdir(); (d / "build").mkdir()
    (d / "bin" / "gh").write_text(STUB); (d / "bin" / "gh").chmod(0o755)


def run(view):
    d = _tmp()
    _stub(d)
    (d / "build" / "notes.md").write_text("notes")
    (d / "step.sh").write_text(step())
    env = dict(os.environ, PATH=str(d / "bin") + ":" + os.environ["PATH"], GH_LOG=str(d / "gh.log"), STUB_VIEW=view,
               V="9.9.9", GITHUB_REF_NAME="v9.9.9")
    res = subprocess.run(["bash", "-e", str(d / "step.sh")], cwd=d, env=env, capture_output=True, text=True)
    log = (d / "gh.log").read_text() if (d / "gh.log").exists() else ""
    return res, log


def upload(view, good_sum=True):
    # a copy of the script in a throwaway repo layout, so its cd lands in the temp folder and never in build/ here
    d = _tmp()
    _stub(d)
    (d / "scripts").mkdir()
    shutil.copy(UPLOAD, d / "scripts" / "release-upload.sh")
    z = d / "build" / "tokenpanda-9.9.9.zip"
    z.write_bytes(b"zip")
    digest = subprocess.run(["shasum", "-a", "256", z.name], cwd=d / "build", capture_output=True, text=True).stdout
    (d / "build" / "tokenpanda-9.9.9.zip.sha256").write_text(digest if good_sum else "0" * 64 + "  " + z.name + "\n")
    (d / "build" / "tokenpanda-9.9.9.cdx.json").write_text("{}")
    env = dict(os.environ, PATH=str(d / "bin") + ":" + os.environ["PATH"], GH_LOG=str(d / "gh.log"), STUB_VIEW=view)
    res = subprocess.run(["sh", str(d / "scripts" / "release-upload.sh"), "9.9.9"], cwd=d, env=env,
                         capture_output=True, text=True)
    log = (d / "gh.log").read_text() if (d / "gh.log").exists() else ""
    return res, log


def test_upload_clobbers_only_a_draft():
    res, log = upload("draft")
    assert res.returncode == 0, res.stdout + res.stderr
    assert "release upload v9.9.9 --clobber build/tokenpanda-9.9.9.zip" in log


def test_upload_replaces_nothing_on_a_published_release():
    res, log = upload("published")
    assert res.returncode == 1 and "published already" in res.stdout
    assert "--clobber" not in log


def test_upload_replaces_nothing_when_view_fails():
    res, log = upload("error")
    assert res.returncode == 1 and "--clobber" not in log


def test_upload_refuses_a_zip_that_does_not_match_its_sum():
    res, log = upload("draft", good_sum=False)
    assert res.returncode == 1 and "does not match" in res.stdout
    assert log == ""


def test_workflow_step_never_uploads_files():
    for view in ("draft", "published", "error"):
        res, log = run(view)
        assert "release upload" not in log and "--clobber" not in log


def test_workflow_step_edits_only_a_draft():
    res, log = run("draft")
    assert res.returncode == 0, res.stderr
    assert "release edit v9.9.9 --notes-file build/notes.md" in log


def test_workflow_step_stops_on_a_published_release():
    res, log = run("published")
    assert res.returncode == 1 and "published already" in res.stdout
    assert "release edit" not in log and "release create" not in log


def test_workflow_step_opens_a_draft_when_view_fails():
    res, log = run("error")
    assert "release create v9.9.9 --draft" in log


if __name__ == "__main__":
    for name, fn in sorted(globals().items()):
        if name.startswith("test_"):
            fn()
            print("ok", name)
