#!/usr/bin/env bash
set -euo pipefail

# Required environment variables:
#   NOTARY_APPLE_ID         - Apple ID email
#   NOTARY_TEAM_ID          - Developer team ID
#   NOTARY_PASSWORD         - App-specific password

PROJECT="Greyscale.xcodeproj"
SCHEME="Greyscale"
BUILD_DIR="$(pwd)/build"
ARCHIVE_PATH="$BUILD_DIR/Greyscale.xcarchive"
EXPORT_DIR="$BUILD_DIR/export"
EXPORT_OPTIONS="scripts/ExportOptions.plist"

rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR"

echo "==> Archiving"
xcodebuild -project "$PROJECT" -scheme "$SCHEME" \
  -configuration Release \
  -archivePath "$ARCHIVE_PATH" \
  archive

echo "==> Exporting"
xcodebuild -exportArchive \
  -archivePath "$ARCHIVE_PATH" \
  -exportPath "$EXPORT_DIR" \
  -exportOptionsPlist "$EXPORT_OPTIONS"

APP="$EXPORT_DIR/Greyscale.app"
[[ -d "$APP" ]] || { echo "Export failed: $APP missing"; exit 1; }

echo "==> Zipping for notarization"
ZIP="$BUILD_DIR/Greyscale.zip"
ditto -c -k --keepParent "$APP" "$ZIP"

echo "==> Submitting to notary"
xcrun notarytool submit "$ZIP" \
  --apple-id "$NOTARY_APPLE_ID" \
  --team-id "$NOTARY_TEAM_ID" \
  --password "$NOTARY_PASSWORD" \
  --wait

echo "==> Stapling"
xcrun stapler staple "$APP"

echo "==> Building DMG"
DMG="$BUILD_DIR/Greyscale.dmg"
hdiutil create -volname "Greyscale" -srcfolder "$APP" -ov -format UDZO "$DMG"

echo "==> Done: $DMG"
