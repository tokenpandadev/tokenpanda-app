# SPDX-FileCopyrightText: 2026 tokenpanda
# SPDX-License-Identifier: MIT
"""The failure cases of the two release steps that touch GitHub: scripts/release-upload.sh, the only delete (upload
--clobber replaces same-named files on a release), and the workflow's "Draft release" step, read from
.github/workflows/release.yml and run with bash -e as GitHub runs it. Both run against a stub gh that records its
calls; nothing reaches GitHub.
    python3 -I scripts/tests/test_release_upload.py   (or pytest)"""
import atexit, json, os, shutil, subprocess, tempfile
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


PLIST = """<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict><key>CFBundleShortVersionString</key><string>%s</string></dict></plist>
"""
XCRUN = """#!/bin/sh
echo "xcrun $*" >> "$GH_LOG"
[ "$1 $2" = "stapler validate" ] && exit "${STUB_STAPLE:-0}"
exit 0
"""
SPCTL = """#!/bin/sh
echo "${STUB_SPCTL:-tokenpanda.app: accepted
source=Notarized Developer ID}" >&2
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


def upload(view, good_sum=True, inside="9.9.9", sbom_hash=None, sbom_commit=None, cask_ver="9.9.9", cask_sha=None,
           cask=None, **stubs):
    # a copy of the script in a throwaway repo, so its cd lands in the temp folder and never in build/ here
    d = _tmp()
    _stub(d)
    for name, text in (("xcrun", XCRUN), ("spctl", SPCTL)):
        (d / "bin" / name).write_text(text); (d / "bin" / name).chmod(0o755)
    (d / "scripts").mkdir()
    shutil.copy(UPLOAD, d / "scripts" / "release-upload.sh")
    _git(d, "init", "-q"); _git(d, "commit", "-q", "--allow-empty", "-m", "x"); _git(d, "tag", "v9.9.9")
    commit = _git(d, "rev-parse", "HEAD")
    app = d / "stage" / "tokenpanda.app" / "Contents"
    app.mkdir(parents=True)
    (app / "Info.plist").write_text(PLIST % inside)
    z = d / "build" / "tokenpanda-9.9.9.zip"
    subprocess.run(["ditto", "-c", "-k", "--keepParent", str(d / "stage" / "tokenpanda.app"), str(z)], check=True)
    digest = subprocess.run(["shasum", "-a", "256", z.name], cwd=d / "build", capture_output=True, text=True).stdout
    (d / "build" / "tokenpanda-9.9.9.zip.sha256").write_text(digest if good_sum else "0" * 64 + "  " + z.name + "\n")
    sbom = {"metadata": {"component": {"hashes": [{"alg": "SHA-256", "content": sbom_hash or digest.split()[0]}],
                                       "properties": [{"name": "git:commit", "value": sbom_commit or commit}]}}}
    (d / "build" / "tokenpanda-9.9.9.cdx.json").write_text(json.dumps(sbom))
    (d / "Casks").mkdir()
    # cask: None writes the usual two space cask; "missing" writes none; any other text is the cask, with {ver} and
    # {sha} filled in
    text = cask if cask is not None else 'cask "tokenpanda" do\n  version "{ver}"\n  sha256 "{sha}"\nend\n'
    if text != "missing":
        (d / "Casks" / "tokenpanda.rb").write_text(text.format(ver=cask_ver, sha=cask_sha or digest.split()[0]))
    env = dict(os.environ, PATH=str(d / "bin") + ":" + os.environ["PATH"], GH_LOG=str(d / "gh.log"), STUB_VIEW=view,
               **stubs)
    res = subprocess.run(["sh", str(d / "scripts" / "release-upload.sh"), "9.9.9"], cwd=d, env=env,
                         capture_output=True, text=True)
    log = (d / "gh.log").read_text() if (d / "gh.log").exists() else ""
    return res, log


def test_upload_refuses_a_zip_without_a_stapled_ticket():
    res, log = upload("draft", STUB_STAPLE="1")
    assert res.returncode == 1 and "no stapled notarisation ticket" in res.stdout
    assert "release " not in log


def test_upload_refuses_an_app_gatekeeper_does_not_accept_as_notarised():
    res, log = upload("draft", STUB_SPCTL="tokenpanda.app: rejected\nsource=no usable signature")
    assert res.returncode == 1 and "not accept" in res.stdout
    assert "release " not in log


def test_upload_refuses_a_zip_of_another_version():
    res, log = upload("draft", inside="9.9.8")
    assert res.returncode == 1 and "not 9.9.9" in res.stdout
    assert "release " not in log


def test_upload_refuses_an_sbom_of_another_zip():
    res, log = upload("draft", sbom_hash="1" * 64)
    assert res.returncode == 1 and "SBOM names another zip" in res.stdout
    assert "release " not in log


def test_upload_refuses_a_build_from_another_commit_than_the_tag():
    res, log = upload("draft", sbom_commit="2" * 40)
    assert res.returncode == 1 and "the tag v9.9.9 is" in res.stdout
    assert "release " not in log


def test_upload_refuses_a_cask_of_another_zip_or_version():
    for kw in ({"cask_sha": "3" * 64}, {"cask_ver": "9.9.8"}):
        res, log = upload("draft", **kw)
        assert res.returncode == 1 and "Casks/tokenpanda.rb names" in res.stdout
        assert "release " not in log


def test_upload_refuses_a_missing_cask():
    res, log = upload("draft", cask="missing")
    assert res.returncode == 1 and "Casks/tokenpanda.rb is missing" in res.stdout
    assert "release " not in log


def test_upload_reads_a_reindented_cask():
    # four spaces and a tab: the right values pass, a wrong sha256 at the same indent is refused
    for indent in ("    ", "\t"):
        cask = 'cask "tokenpanda" do\n' + indent + 'version "{ver}"\n' + indent + 'sha256 "{sha}"\nend\n'
        res, log = upload("draft", cask=cask)
        assert res.returncode == 0, res.stdout + res.stderr
        assert "release upload v9.9.9 --clobber" in log
        res, log = upload("draft", cask=cask, cask_sha="3" * 64)
        assert res.returncode == 1 and "Casks/tokenpanda.rb names" in res.stdout
        assert "release " not in log


def test_upload_refuses_a_cask_with_two_versions():
    twice = 'cask "tokenpanda" do\n  version "{ver}"\n  version "{ver}"\n  sha256 "{sha}"\nend\n'
    shas = 'cask "tokenpanda" do\n  version "{ver}"\n  sha256 "{sha}"\n  sha256 "{sha}"\nend\n'
    for cask in (twice, shas):
        res, log = upload("draft", cask=cask)
        assert res.returncode == 1 and "Casks/tokenpanda.rb names" in res.stdout
        assert "release " not in log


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
    assert res.returncode == 1 and "--clobber" not in log and "could not read the release" in res.stdout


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
