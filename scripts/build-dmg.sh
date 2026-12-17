#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="InkLeaf"
VERSION="${1:-1.0.0}"
BUILD_DIR="$ROOT_DIR/build"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
DMG_NAME="$APP_NAME-v$VERSION.dmg"
DMG_PATH="$BUILD_DIR/$DMG_NAME"
STAGING_DIR="$(mktemp -d "${TMPDIR:-/tmp}/inkleaf-dmg.XXXXXX")"

cleanup() {
  rm -rf "$STAGING_DIR"
}
trap cleanup EXIT

# 1. Build Release .app bundle
"$ROOT_DIR/scripts/build-app.sh"

# 2. Prepare clean drag-to-install DMG staging folder
cp -R "$APP_BUNDLE" "$STAGING_DIR/$APP_NAME.app"
ln -s /Applications "$STAGING_DIR/Applications"

# 3. Create compressed read-only UDZO disk image
rm -f "$DMG_PATH"
echo "Creating $DMG_PATH ..."
hdiutil create \
  -volname "$APP_NAME $VERSION" \
  -srcfolder "$STAGING_DIR" \
  -ov \
  -format UDZO \
  -imagekey zlib-level=9 \
  "$DMG_PATH"

echo ""
echo "=== Release DMG Ready ==="
ls -lh "$DMG_PATH"
shasum -a 256 "$DMG_PATH"
