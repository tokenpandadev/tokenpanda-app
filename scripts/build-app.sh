#!/bin/sh
# SPDX-FileCopyrightText: 2026 tokenpanda
# SPDX-License-Identifier: MIT
# Builds the .app bundle from the release binary: Info.plist with LSUIElement, the app icon and the privacy manifest as resources,
# a signature, then a zip with its SHA-256 and the CycloneDX SBOM (scripts/sbom.sh). No Xcode; no network unless signed
# with Developer ID, whose secure timestamp comes from Apple's timestamp server.
# The signature is ad hoc unless TOKENPANDA_SIGN_ID names a Developer ID Application identity in the keychain; a release
# is built that way on the maintainer's Mac and then notarised with scripts/notarise.sh. CI and tests build ad hoc.
# A Developer ID build must come from a committed tree, so the SBOM's commit is the code that was signed.
#   scripts/build-app.sh [version]
#   TOKENPANDA_SIGN_ID="Developer ID Application: <name> (<team>)" scripts/build-app.sh <version>
set -eu
cd "$(dirname "$0")/.."
VERSION="${1:-0.1.21}"
NAME="tokenpanda"
BUNDLE_ID="dev.tokenpanda.app"
BUILD="build"
APP="$BUILD/$NAME.app"

# Debug information goes into a dSYM that stays on the build Mac and never ships: the binary is built with DWARF,
# dsymutil writes build/tokenpanda-<version>.dSYM (build/ is gitignored; the zip, the upload and the SBOM leave it
# out), then the copy in the bundle is stripped of its debug map and its local symbols (strip -S -x) before it is
# signed. So the shipped binary names no object file or build folder (audit F-18) and no internal function, and a crash
# report is read with the dSYM. dsymutil finds the debug map it needs, so it no longer warns (audit F-64).
# The SDK stamp: SwiftPM links without the SDK's version, so the binary would say SDK 14.0 (the deployment target) and
# macOS would treat the app as built for macOS 14. The stamp is set to the SDK the code is compiled against.
SIGN_ID="${TOKENPANDA_SIGN_ID:--}"
if [ "$SIGN_ID" != "-" ] && [ -n "$(git status --porcelain)" ]; then
  echo "a Developer ID build needs a committed tree; git status shows changes"; exit 1
fi
SDK_VERSION=$(xcrun --sdk macosx --show-sdk-version)
MIN_MACOS=$(sed -n 's/.*\.macOS(\.v\([0-9]*\)).*/\1/p' Package.swift).0
# the build's own exit decides, never the filter's: a failed build must not package an older binary (audit F-88)
LOG=$(mktemp "${TMPDIR:-/tmp}/tokenpanda-build.XXXXXX")
if swift build -c release -debug-info-format dwarf -Xlinker -platform_version -Xlinker macos -Xlinker "$MIN_MACOS" \
    -Xlinker "$SDK_VERSION" > "$LOG" 2>&1; then rc=0; else rc=$?; fi
grep -v "ld: warning: search path" "$LOG" || true
rm -f "$LOG"
[ "$rc" -eq 0 ] || { echo "release build failed (exit $rc)"; exit "$rc"; }
BIN=".build/release/$NAME"
[ -x "$BIN" ] || { echo "release binary missing"; exit 1; }

DSYM="$BUILD/$NAME-$VERSION.dSYM"
scripts/remove-built.sh "$DSYM"
xcrun dsymutil "$BIN" -o "$DSYM"
scripts/remove-built.sh "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/$NAME"
# before the signature, which covers the stripped binary
xcrun strip -S -x "$APP/Contents/MacOS/$NAME"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp Resources/PrivacyInfo.xcprivacy "$APP/Contents/Resources/PrivacyInfo.xcprivacy"
cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleExecutable</key><string>$NAME</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>CFBundleName</key><string>$NAME</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHumanReadableCopyright</key><string>Copyright (c) 2026 tokenpanda</string>
  <key>NSSupportsAutomaticTermination</key><false/>
</dict>
</plist>
EOF
printf 'APPL????' > "$APP/Contents/PkgInfo"
if [ "$SIGN_ID" = "-" ]; then
  codesign --force --options runtime --sign - --identifier "$BUNDLE_ID" "$APP"
else
  # Developer ID: hardened runtime and a secure timestamp, both required by notarisation; no entitlements
  codesign --force --options runtime --timestamp --sign "$SIGN_ID" --identifier "$BUNDLE_ID" "$APP"
fi
codesign --verify --verbose=2 "$APP"

ZIP="$BUILD/$NAME-$VERSION.zip"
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
echo "built $APP and $ZIP; symbols kept in $DSYM, never shipped"

# the software bill of materials of this release, next to the zip: build/tokenpanda-<version>.cdx.json
scripts/sbom.sh "$VERSION"
