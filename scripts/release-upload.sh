#!/bin/sh
# SPDX-FileCopyrightText: 2026 tokenpanda
# SPDX-License-Identifier: MIT
# Puts the notarised build into the draft release that the tag's workflow (.github/workflows/release.yml) opened: the
# zip, its SHA-256 and the SBOM from build/. Before anything goes, it checks what is in the zip: the app inside is this
# version, carries a stapled notarisation ticket and passes Gatekeeper as a notarised Developer ID app; the SHA-256 and
# the SBOM's hash are the zip's; the SBOM's commit is the tag's. Only a draft is touched; a published release, or no
# answer from GitHub, replaces nothing. Run after scripts/notarise.sh, on the maintainer's Mac.
#   scripts/release-upload.sh <version>
set -eu
cd "$(dirname "$0")/.."
V="${1:?usage: scripts/release-upload.sh <version>}"
TAG="v$V"
ZIP="build/tokenpanda-$V.zip"
SBOM="build/tokenpanda-$V.cdx.json"
set -- "$ZIP" "$ZIP.sha256" "$SBOM"
for f in "$@"; do [ -f "$f" ] || { echo "missing $f: run scripts/build-app.sh and scripts/notarise.sh first"; exit 1; }; done

( cd build && shasum -a 256 -c "tokenpanda-$V.zip.sha256" ) >/dev/null || { echo "the SHA-256 does not match the zip"; exit 1; }
zipsha=$(shasum -a 256 "$ZIP" | cut -d ' ' -f 1)
sbomsha=$(python3 -I -c 'import json,sys; c=json.load(open(sys.argv[1]))["metadata"]["component"]; print(c.get("hashes", [{}])[0].get("content", ""))' "$SBOM")
[ "$sbomsha" = "$zipsha" ] || { echo "the SBOM names another zip ($sbomsha); run scripts/sbom.sh $V"; exit 1; }
sbomcommit=$(python3 -I -c 'import json,sys; c=json.load(open(sys.argv[1]))["metadata"]["component"]; print(next((p["value"] for p in c["properties"] if p["name"] == "git:commit"), ""))' "$SBOM")
tagcommit=$(git rev-parse -q --verify "refs/tags/$TAG^{commit}") || { echo "no tag $TAG here"; exit 1; }
[ "$sbomcommit" = "$tagcommit" ] || { echo "the build is from $sbomcommit, the tag $TAG is $tagcommit"; exit 1; }
# the repo cask, which the tap copies, must name this version and this zip, or brew refuses every install; read at any
# indent, and a second version or sha256 line makes the value two lines, which never matches
[ -f Casks/tokenpanda.rb ] || { echo "Casks/tokenpanda.rb is missing: the tap copies it, so nothing goes up"; exit 1; }
caskver=$(sed -n 's/^[[:space:]]*version "\(.*\)"$/\1/p' Casks/tokenpanda.rb)
casksha=$(sed -n 's/^[[:space:]]*sha256 "\(.*\)"$/\1/p' Casks/tokenpanda.rb)
[ "$caskver" = "$V" ] && [ "$casksha" = "$zipsha" ] \
  || { echo "Casks/tokenpanda.rb names $caskver and $casksha, not $V and the zip's $zipsha: set both and commit"; exit 1; }

# the app as a user gets it: unpacked from the zip that goes up
CHECK=$(mktemp -d "${TMPDIR:-/tmp}/tokenpanda-upload.XXXXXX")
trap 'rm -rf "$CHECK"' EXIT
ditto -x -k "$ZIP" "$CHECK"
APP="$CHECK/tokenpanda.app"
[ -d "$APP" ] || { echo "the zip holds no tokenpanda.app"; exit 1; }
inside=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$APP/Contents/Info.plist")
[ "$inside" = "$V" ] || { echo "the zip holds tokenpanda $inside, not $V"; exit 1; }
xcrun stapler validate "$APP" >/dev/null 2>&1 || { echo "the app in the zip has no stapled notarisation ticket: run scripts/notarise.sh $V"; exit 1; }
verdict=$(spctl --assess --type execute --verbose=2 "$APP" 2>&1 || true)
case "$verdict" in *"source=Notarized Developer ID"*) ;; *) echo "Gatekeeper does not accept the app in the zip as notarised: $verdict"; exit 1 ;; esac

if ! draft=$(gh release view "$TAG" --json isDraft --jq .isDraft 2>"$CHECK/gh.err"); then
  echo "gh could not read the release $TAG, so nothing is uploaded:"; cat "$CHECK/gh.err"; exit 1
fi
[ "$draft" = true ] || { echo "$TAG is published already; nothing is replaced"; exit 1; }
# delete-guard: gh release view says the release is a draft; published or no answer replaces nothing test: test_upload_clobbers_only_a_draft
gh release upload "$TAG" --clobber "$@"
echo "uploaded to the draft $TAG: $*"
