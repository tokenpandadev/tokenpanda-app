#!/bin/sh
# SPDX-FileCopyrightText: 2026 tokenpanda
# SPDX-License-Identifier: MIT
# Puts the notarised build into the draft release that the tag's workflow (.github/workflows/release.yml) opened: the
# zip, its SHA-256 and the SBOM from build/. Only a draft is touched; a published release, or no answer from GitHub,
# replaces nothing. Run after scripts/notarise.sh, on the maintainer's Mac.
#   scripts/release-upload.sh <version>
set -eu
cd "$(dirname "$0")/.."
V="${1:?usage: scripts/release-upload.sh <version>}"
TAG="v$V"
set -- "build/tokenpanda-$V.zip" "build/tokenpanda-$V.zip.sha256" "build/tokenpanda-$V.cdx.json"
for f in "$@"; do [ -f "$f" ] || { echo "missing $f: run scripts/build-app.sh and scripts/notarise.sh first"; exit 1; }; done
# the zip must be the stapled one: notarise.sh rewrote the SHA-256 from it
( cd build && shasum -a 256 -c "tokenpanda-$V.zip.sha256" ) >/dev/null || { echo "the SHA-256 does not match the zip"; exit 1; }
draft=$(gh release view "$TAG" --json isDraft --jq .isDraft 2>/dev/null) || { echo "no draft release $TAG on GitHub: push the tag first"; exit 1; }
[ "$draft" = true ] || { echo "$TAG is published already; nothing is replaced"; exit 1; }
# delete-guard: gh release view says the release is a draft; published or no answer replaces nothing test: test_upload_clobbers_only_a_draft
gh release upload "$TAG" --clobber "$@"
echo "uploaded to the draft $TAG: $*"
