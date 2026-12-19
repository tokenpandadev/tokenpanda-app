#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 tokenpanda
# SPDX-License-Identifier: MIT
"""Prints the view switch figures of a budgets-measure.sh log as one JSON line, for the release gate's speed budget.
Each table row "<view> | <realistic> | <heavy>" gives "<view>, realistic ms" and "<view>, heavy ms".
  python3 -I scripts/budgets-json.py <log file>
Exits 1 when the log holds no row."""
import json, re, sys

ROW = re.compile(r"^(?P<view>[A-Za-z][^|]*?) \| (?P<real>\d+(?:\.\d+)?) \| (?P<heavy>\d+(?:\.\d+)?)$")


def figures(text):
    out = {}
    for line in text.splitlines():
        m = ROW.match(line.strip())
        if m:
            out[m["view"] + ", realistic ms"] = float(m["real"])
            out[m["view"] + ", heavy ms"] = float(m["heavy"])
    return out


if __name__ == "__main__":
    nums = figures(open(sys.argv[1], encoding="utf-8").read())
    if not nums:
        sys.exit("no view switch rows in " + sys.argv[1])
    print(json.dumps(nums, sort_keys=True))
