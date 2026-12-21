# SPDX-FileCopyrightText: 2026 tokenpanda
# SPDX-License-Identifier: MIT
"""docs/quality/measure.py finds a function's body after its parameter list, not at the first brace on the line: a
closure default argument (`= { _ in nil }`) made installEach read as 1 line, complexity 1 (code review of 0.1.21,
round 7, R7-2).
    python3 -I scripts/tests/test_measure.py   (or pytest)"""
import json, shutil, subprocess, sys, tempfile
from pathlib import Path

MEASURE = Path(__file__).resolve().parent.parent.parent / "docs" / "quality" / "measure.py"
BODY = "        if a { b() }\n        if c { d() }\n        if e { f() }\n        return nil\n"


def _funcs(source):
    d = Path(tempfile.mkdtemp())
    try:
        (d / "Sources").mkdir()
        (d / "Sources" / "X.swift").write_text(source)
        subprocess.run([sys.executable, "-I", str(MEASURE), str(d), str(d / "out.json")], check=True)
        return {f["name"]: f for f in json.loads((d / "out.json").read_text())["funcs"]}
    finally:
        shutil.rmtree(d, ignore_errors=True)


def test_a_closure_default_argument_does_not_hide_the_body():
    f = _funcs("struct S {\n    func plain(x: Int) -> Int? {\n" + BODY + "    }\n"
               "    func withClosure(f: (Int) -> Int? = { _ in nil }) -> Int? {\n" + BODY + "    }\n}\n")
    assert f["func plain"]["len"] == f["func withClosure"]["len"] == 6
    assert f["func plain"]["cc"] == f["func withClosure"]["cc"] == 4


def test_a_function_without_a_body_is_skipped():
    assert "func need" not in _funcs("protocol P {\n    func need(x: Int) -> Int\n}\n")


def test_a_brace_after_a_requirement_is_not_its_body():
    f = _funcs("protocol P {\n    func need(x: Int) -> Int\n    func more()\n}\n"
               "extension S: P {}\nstruct S {\n    func real() {\n" + BODY + "    }\n}\n")
    assert "func need" not in f and "func more" not in f
    assert f["func real"]["len"] == 6 and f["func real"]["cc"] == 4


def test_a_local_named_initial_is_not_an_init():
    f = _funcs("struct S {\n    func a() {\n        let initial = 3\n    }\n    func b() {\n" + BODY + "    }\n}\n")
    assert "init" not in f and f["func b"]["cc"] == 4


def test_a_return_type_on_the_next_line_still_finds_the_body():
    f = _funcs("struct S {\n    func a(x: Int)\n        -> Int? {\n" + BODY + "    }\n}\n")
    assert f["func a"]["len"] == 7


if __name__ == "__main__":
    test_a_closure_default_argument_does_not_hide_the_body()
    test_a_function_without_a_body_is_skipped()
    test_a_brace_after_a_requirement_is_not_its_body()
    test_a_local_named_initial_is_not_an_init()
    test_a_return_type_on_the_next_line_still_finds_the_body()
    print("ok")
