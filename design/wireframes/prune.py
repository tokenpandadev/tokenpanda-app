# SPDX-FileCopyrightText: 2026 tokenpanda
# SPDX-License-Identifier: MIT
"""Removes stale generated files from one folder after a build wrote the current ones.

prune(folder, pattern, keep) asks the build what it just wrote (keep, file names) before it deletes: only files in
folder itself that match pattern and are not in keep go. An empty keep means the build wrote nothing (a failed or
empty run), so nothing is deleted. Tests: tests/test_prune.py."""
from pathlib import Path


def prune(folder, pattern, keep):
    keep = set(keep)
    if not keep:
        return []
    gone = []
    for old in sorted(Path(folder).glob(pattern)):
        if old.is_file() and not old.is_symlink() and old.name not in keep:
            old.unlink()  # delete-guard: the file names this build just wrote (nothing when none) test: test_prune_deletes_nothing_when_the_build_wrote_nothing
            gone.append(old.name)
    return gone
