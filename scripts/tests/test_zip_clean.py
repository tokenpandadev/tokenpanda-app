# SPDX-FileCopyrightText: 2026 tokenpanda
# SPDX-License-Identifier: MIT
"""The release zip holds no ._ or __MACOSX entry (V21-1): with them plain unzip reported "a sealed resource is missing
or invalid" for the app, while ditto and brew skipped them. build-app.sh and notarise.sh zip with
ditto --norsrc --noextattr and stop when zipinfo still lists such an entry.
    python3 -I scripts/tests/test_zip_clean.py   (or pytest)"""
import atexit, re, shutil, subprocess, tempfile
from pathlib import Path

SCRIPTS = Path(__file__).resolve().parent.parent
_made = []


def _tmp():
    d = tempfile.mkdtemp()
    _made.append(d)
    return Path(d)


atexit.register(lambda: [shutil.rmtree(d, ignore_errors=True) for d in _made])

DITTO = re.compile(r"^\s*ditto\s+(.*)$")
FLAGS = ("-c", "-k", "--norsrc", "--noextattr", "--keepParent")


def test_both_scripts_zip_without_resource_forks_or_extended_attributes():
    for name in ("build-app.sh", "notarise.sh"):
        lines = [m.group(1).split() for m in map(DITTO.match, (SCRIPTS / name).read_text().splitlines()) if m]
        assert lines, f"{name}: no ditto line"
        for args in lines:
            missing = [f for f in FLAGS if f not in args]
            assert not missing, f"{name}: ditto without {missing}"


def test_both_scripts_stop_on_a_dot_underscore_or_macosx_entry():
    for name in ("build-app.sh", "notarise.sh"):
        text = (SCRIPTS / name).read_text()
        assert 'zipinfo -1 "$ZIP"' in text, f"{name}: no zipinfo check"
        # the if right after zipinfo matches both entries and its own body exits 1 before its fi
        after = text.split('zipinfo -1 "$ZIP"', 1)[1]
        block = after.split("\nfi\n", 1)[0]
        assert block.lstrip(")\n").startswith("if "), f"{name}: no check right after zipinfo"
        assert "\\._" in block and "__MACOSX" in block, f"{name}: the check misses ._ or __MACOSX"
        assert block.rstrip().endswith("exit 1"), f"{name}: the check does not stop the script"


def test_the_flags_leave_no_dot_underscore_entry():
    r = _tmp()
    app = r / "x.app"
    (app / "Contents").mkdir(parents=True)
    f = app / "Contents" / "Info.plist"
    f.write_text("<plist/>")
    subprocess.run(["xattr", "-w", "dev.tokenpanda.test", "1", str(f)], check=True)
    for flags, want in ((["-c", "-k", "--keepParent"], True), (["-c", "-k", "--norsrc", "--noextattr", "--keepParent"], False)):
        z = r / f"x-{len(flags)}.zip"
        subprocess.run(["ditto", *flags, str(app), str(z)], check=True)
        names = subprocess.run(["zipinfo", "-1", str(z)], check=True, capture_output=True, text=True).stdout.split()
        has = any(n.split("/")[-1].startswith("._") or n.startswith("__MACOSX") for n in names)
        assert has == want, (flags, names)


if __name__ == "__main__":
    for name, fn in sorted(globals().items()):
        if name.startswith("test_") and callable(fn):
            fn()
    print("ok")
