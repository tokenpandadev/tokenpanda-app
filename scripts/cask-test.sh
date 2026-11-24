#!/bin/zsh
# SPDX-FileCopyrightText: 2026 tokenpanda
# SPDX-License-Identifier: MIT
# The cask in Casks/tokenpanda.rb against the app it installs: Ruby syntax, a release version and checksum, the
# download named by the version, Apple silicon, the bundle id the app really has, and the zap paths the app writes.
set -u
cd "$(dirname "$0")/.."
C=Casks/tokenpanda.rb
fails=0
need() { grep -Eq -- "$1" "$C" || { print "cask: missing $2"; fails=$((fails + 1)); }; }
ruby -c "$C" >/dev/null || { print "cask: Ruby syntax"; fails=$((fails + 1)); }
need '^  version "[0-9]+\.[0-9]+\.[0-9]+"$' 'a release version'
need '^  sha256 "[0-9a-f]{64}"$' 'a SHA-256'
need 'releases/download/v#\{version\}/tokenpanda-#\{version\}\.zip"' 'the download named by the version'
need 'depends_on arch: :arm64' 'Apple silicon only'
bid=$(sed -n 's/^BUNDLE_ID="\(.*\)"$/\1/p' scripts/build-app.sh)
[ -n "$bid" ] || { print "cask: no bundle id in scripts/build-app.sh"; fails=$((fails + 1)); }
need "uninstall quit: \"$bid\"" "quit of $bid"
need "Application Support/$bid/remove.sh" 'the zap script at the app'"'"'s remove.sh'
need "\"~/Library/Application Support/$bid\"" 'the data folder in trash'
need "\"~/Library/Preferences/$bid.plist\"" 'the preferences in trash'
need 'must_succeed: true' 'a zap that stops when remove.sh fails'
grep -q 'remove.sh' Sources/Feed/Hook.swift || { print "cask: Sources/Feed/Hook.swift writes no remove.sh"; fails=$((fails + 1)); }
grep -En 'RELEASE_|TODO|\{\{' "$C" && { print "cask: a template marker is left"; fails=$((fails + 1)); }
[ $fails -eq 0 ] && print "cask test: passed" || exit 1
