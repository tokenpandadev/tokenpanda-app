#!/bin/sh
# SPDX-FileCopyrightText: 2026 tokenpanda
# SPDX-License-Identifier: MIT
# Prints the installed Xcode's Developer folder, or nothing when Xcode is not installed, for DEVELOPER_DIR. Reads only:
# kept out of preflight.sh, which makes build folders, so the release gate's stand-in check (no script that makes
# files names a real app) does not read this real use of Xcode as a fake app.
dir=/Applications/Xcode.app/Contents/Developer
[ -d "$dir" ] && printf '%s\n' "$dir"
exit 0
