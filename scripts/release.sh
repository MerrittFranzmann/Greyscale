#!/usr/bin/env bash
set -euo pipefail

# Notarization uses a stored notarytool keychain profile (no secrets in env).
# Create it once with:
#   xcrun notarytool store-credentials "$NOTARY_PROFILE" \
#     --apple-id <your-apple-id> --team-id <your-team-id>
# Override the profile name by exporting NOTARY_PROFILE before running.
NOTARY_PROFILE="${NOTARY_PROFILE:-greyscale}"

PROJECT="Greyscale.xcodeproj"
SCHEME="Greyscale"
BUILD_DIR="$(pwd)/build"
ARCHIVE_PATH="$BUILD_DIR/Greyscale.xcarchive"
EXPORT_DIR="$BUILD_DIR/export"
EXPORT_OPTIONS="scripts/ExportOptions.plist"

rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR"

# The .xcodeproj is generated from project.yml and is gitignored.
if command -v xcodegen >/dev/null 2>&1; then
  echo "==> Generating Xcode project"
  xcodegen generate
fi

echo "==> Archiving"
xcodebuild -project "$PROJECT" -scheme "$SCHEME" \
  -configuration Release \
  -archivePath "$ARCHIVE_PATH" \
  -allowProvisioningUpdates \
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

echo "==> Submitting to notary (profile: $NOTARY_PROFILE)"
xcrun notarytool submit "$ZIP" \
  --keychain-profile "$NOTARY_PROFILE" \
  --wait

echo "==> Stapling"
xcrun stapler staple "$APP"

echo "==> Building DMG"
DMG="$BUILD_DIR/Greyscale.dmg"
hdiutil create -volname "Greyscale" -srcfolder "$APP" -ov -format UDZO "$DMG"

echo "==> Done: $DMG"
