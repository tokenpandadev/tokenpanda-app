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
VERSION="${1:-0.1.20}"
NAME="tokenpanda"
BUNDLE_ID="dev.tokenpanda.app"
BUILD="build"
APP="$BUILD/$NAME.app"

# No debug information at all: with it the binary's debug map lists every object file with the folder it was built in
# (audit F-18). Until 0.1.18 the linker's -S left the map out, and dsymutil then warned "no debug symbols in executable"
# at every release build (audit F-64); with -debug-info-format none there is nothing to map, so neither appears.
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
if swift build -c release -debug-info-format none -Xlinker -platform_version -Xlinker macos -Xlinker "$MIN_MACOS" \
    -Xlinker "$SDK_VERSION" > "$LOG" 2>&1; then rc=0; else rc=$?; fi
grep -v "ld: warning: search path" "$LOG" || true
rm -f "$LOG"
[ "$rc" -eq 0 ] || { echo "release build failed (exit $rc)"; exit "$rc"; }
BIN=".build/release/$NAME"
[ -x "$BIN" ] || { echo "release binary missing"; exit 1; }

scripts/remove-built.sh "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/$NAME"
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
ditto -c -k --keepParent "$APP" "$ZIP"
( cd "$BUILD" && shasum -a 256 "$(basename "$ZIP")" ) | tee "$ZIP.sha256"
echo "built $APP and $ZIP"

# the software bill of materials of this release, next to the zip: build/tokenpanda-<version>.cdx.json
scripts/sbom.sh "$VERSION"
