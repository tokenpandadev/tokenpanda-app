#!/bin/sh
# SPDX-FileCopyrightText: 2026 tokenpanda
# SPDX-License-Identifier: MIT
# Removes one thing the build made before build-app.sh makes it again: the app bundle or the zip.
#   scripts/remove-built.sh <build/name>
# Asks first and deletes nothing on doubt: the path must sit directly in the repo's build folder (no .., no link),
# and no running process may come from inside it (a build app someone is trying out stays).
# Tests: scripts/tests/test_remove_built.py
set -eu
cd "$(dirname "$0")/.."
p="${1:-}"
case "$p" in
  build/*/*|build/|*..*|"") echo "remove-built: refused, not one item in build/: '$p'"; exit 1 ;;
  build/*) ;;
  *) echo "remove-built: refused, not in build/: '$p'"; exit 1 ;;
esac
[ -e "$p" ] || [ -L "$p" ] || exit 0
if [ -L "$p" ] || [ -L build ]; then echo "remove-built: refused, $p is a link"; exit 1; fi
for abs in "$(pwd -P)/$p" "$(pwd -L)/$p"; do
  if pgrep -f "$abs/" >/dev/null 2>&1; then echo "remove-built: refused, $abs is running; quit it first"; exit 1; fi
done
rm -rf "$p"  # delete-guard: the path is one item in build/, no link, nothing running from it test: test_remove_built_keeps_a_running_app
