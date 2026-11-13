# SPDX-FileCopyrightText: 2026 tokenpanda
# SPDX-License-Identifier: MIT
"""The failure cases of prune.prune, the only delete of the wireframe build.
    python3 -I design/wireframes/tests/test_prune.py   (or pytest)"""
import atexit, shutil, sys, tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
from prune import prune  # noqa: E402


_made = []


def _tmp():
    # every temp folder this test makes goes when the run ends, so nothing is left behind
    d = tempfile.mkdtemp()
    _made.append(d)
    return Path(d)


atexit.register(lambda: [shutil.rmtree(d, ignore_errors=True) for d in _made])


def folder(*names):
    d = _tmp()
    for n in names:
        (d / n).write_text("x")
    return d


def test_prune_deletes_nothing_when_the_build_wrote_nothing():
    d = folder("a.html", "b.html")
    assert prune(d, "*.html", []) == []
    assert sorted(p.name for p in d.iterdir()) == ["a.html", "b.html"]


def test_prune_removes_only_stale_files_of_the_pattern():
    d = folder("a.html", "old.html", "notes.txt")
    (d / "sub").mkdir()
    (d / "sub" / "x.html").write_text("x")
    assert prune(d, "*.html", ["a.html"]) == ["old.html"]
    assert sorted(p.name for p in d.iterdir()) == ["a.html", "notes.txt", "sub"]
    assert (d / "sub" / "x.html").exists()


def test_prune_leaves_links_alone():
    d = folder("a.mmd")
    outside = folder("keep.mmd")
    (d / "link.mmd").symlink_to(outside / "keep.mmd")
    assert prune(d, "*.mmd", ["a.mmd"]) == []
    assert (outside / "keep.mmd").exists()


if __name__ == "__main__":
    for name, fn in sorted(globals().items()):
        if name.startswith("test_"):
            fn()
            print("ok", name)
