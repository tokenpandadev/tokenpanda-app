# SPDX-FileCopyrightText: 2026 tokenpanda
# SPDX-License-Identifier: MIT
"""budgets-json.py turns the budget table into the JSON line the release gate reads."""
import json, subprocess, sys, tempfile, unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "scripts" / "budgets-json.py"


def run(text):
    with tempfile.TemporaryDirectory() as d:
        log = Path(d) / "budgets.txt"
        log.write_text(text, encoding="utf-8")
        return subprocess.run([sys.executable, "-I", str(SCRIPT), str(log)], capture_output=True, text=True)


class BudgetsJson(unittest.TestCase):
    def test_rows_become_two_figures_each(self):
        r = run("load average at start { 4.25 5.04 5.94 }\nClaude tab | 3.92 | 5.69\nMenu bar item | 0.12 | 0.11\n")
        self.assertEqual(r.returncode, 0)
        self.assertEqual(json.loads(r.stdout), {"Claude tab, realistic ms": 3.92, "Claude tab, heavy ms": 5.69,
                                                "Menu bar item, realistic ms": 0.12, "Menu bar item, heavy ms": 0.11})

    def test_a_log_without_rows_fails(self):
        self.assertEqual(run("the bench tests failed\n").returncode, 1)

    def test_the_measure_script_prints_the_line_last(self):
        lines = (ROOT / "scripts" / "budgets-measure.sh").read_text().strip().splitlines()
        self.assertIn("budgets-json.py", lines[-1])

    def test_the_baseline_has_every_view(self):
        base = json.loads((ROOT / "docs" / "perf" / "baseline.json").read_text())["metrics"]
        self.assertEqual(len(base), 12)


if __name__ == "__main__":
    unittest.main()
