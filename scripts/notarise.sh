#!/bin/sh
# SPDX-FileCopyrightText: 2026 tokenpanda
# SPDX-License-Identifier: MIT
# Notarises a Developer ID build made by scripts/build-app.sh: sends build/tokenpanda-<version>.zip to Apple's notary
# service, waits for the answer, staples the ticket to build/tokenpanda.app, checks that Gatekeeper accepts it, then
# zips the stapled app again and rewrites the SHA-256 and the SBOM, whose hash is the zip's. Runs on the maintainer's
# Mac only: it needs the Apple login saved with `xcrun notarytool store-credentials <profile>` (the profile name comes from TOKENPANDA_NOTARY_PROFILE, default
# tokenpanda) and never reads or prints it.
#   scripts/notarise.sh <version>
#   scripts/notarise.sh <version> <submission id>   waits for a submission already sent, instead of sending again
set -eu
cd "$(dirname "$0")/.."
VERSION="${1:?usage: scripts/notarise.sh <version> [submission id]}"
RESUME="${2:-}"
PROFILE="${TOKENPANDA_NOTARY_PROFILE:-tokenpanda}"
BUILD="build"
APP="$BUILD/tokenpanda.app"
ZIP="$BUILD/tokenpanda-$VERSION.zip"

[ -d "$APP" ] && [ -f "$ZIP" ] || { echo "no build for $VERSION: run scripts/build-app.sh $VERSION first"; exit 1; }
built=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$APP/Contents/Info.plist")
[ "$built" = "$VERSION" ] || { echo "build/tokenpanda.app is $built, not $VERSION"; exit 1; }
# an ad hoc build would only come back Invalid after the upload; stop before anything leaves the Mac
codesign -dv --verbose=2 "$APP" 2>&1 | grep -q "^Authority=Developer ID Application:" \
  || { echo "build/tokenpanda.app is not signed with Developer ID: set TOKENPANDA_SIGN_ID and build again"; exit 1; }
codesign --verify --strict --verbose=2 "$APP"
# the SBOM is written again below from the current commit, so the tree must still be the one the build came from
SBOM="$BUILD/tokenpanda-$VERSION.cdx.json"
built_from=$(python3 -I -c 'import json,sys; c=json.load(open(sys.argv[1]))["metadata"]["component"]; print(next((p["value"] for p in c["properties"] if p["name"] == "git:commit"), ""))' "$SBOM" 2>/dev/null || true)
[ -z "$(git status --porcelain)" ] && [ "$built_from" = "$(git rev-parse HEAD)" ] \
  || { echo "the build is not from the current, committed tree (built from ${built_from:-unknown}): build again"; exit 1; }

OUT=$(mktemp "${TMPDIR:-/tmp}/tokenpanda-notary.XXXXXX")
trap 'rm -f "$OUT"' EXIT
# the zip that build-app.sh wrote is the one sent; --wait returns once Apple has answered (most finish in minutes)
if [ -n "$RESUME" ]; then
  if xcrun notarytool wait "$RESUME" --keychain-profile "$PROFILE" --timeout 2h --output-format json > "$OUT"; then
    rc=0; else rc=$?; fi
elif xcrun notarytool submit "$ZIP" --keychain-profile "$PROFILE" --wait --timeout 2h --output-format json > "$OUT"; then
  rc=0; else rc=$?; fi
id=$(plutil -extract id raw -o - "$OUT" 2>/dev/null || true)
nstatus=$(plutil -extract status raw -o - "$OUT" 2>/dev/null || true)
echo "notary submission ${id:-unknown}: ${nstatus:-no answer} (exit $rc)"
if [ "$nstatus" = "In Progress" ] && [ -n "$id" ]; then
  # Apple has the zip; sending it again would count as a second submission, so the rerun waits for this one
  echo "still in progress at Apple; to wait for it without sending again: scripts/notarise.sh $VERSION $id"
  exit 1
fi
if [ "$nstatus" != "Accepted" ]; then
  # Apple's log names each problem by file; it holds no secret
  [ -z "$id" ] || xcrun notarytool log "$id" --keychain-profile "$PROFILE" || true
  exit 1
fi

xcrun stapler staple "$APP"
xcrun stapler validate "$APP"
# Gatekeeper's own verdict on the stapled app, as a download would get it
spctl --assess --type execute --verbose=2 "$APP" 2>&1 | tee "$OUT"
grep -q "source=Notarized Developer ID" "$OUT" || { echo "Gatekeeper does not report a notarised Developer ID app"; exit 1; }

# the stapled app is what ships: zip it again, same way as build-app.sh, and rewrite its SHA-256
scripts/remove-built.sh "$ZIP"
# no resource forks or extended attributes in the zip (V21-1): plain unzip writes their ._ entries into the app as
# files, and codesign --verify on that unzipped app then says "a sealed resource is missing or invalid"; ditto and
# brew put them back as attributes. The script stops when one is there all the same.
ditto -c -k --norsrc --noextattr --keepParent "$APP" "$ZIP"
ENTRIES=$(zipinfo -1 "$ZIP")
if printf '%s\n' "$ENTRIES" | grep -qE '(^|/)(\._|__MACOSX(/|$))'; then
  echo "the zip holds ._ or __MACOSX entries; an app unzipped with plain unzip fails codesign --verify: $ZIP" >&2
  exit 1
fi
( cd "$BUILD" && shasum -a 256 "$(basename "$ZIP")" > "$(basename "$ZIP").sha256" )
cat "$ZIP.sha256"
# the SBOM records the zip's hash, so it is written again for the zip that ships
scripts/sbom.sh "$VERSION"
echo "notarised and stapled $APP, zipped $ZIP"
