#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="InkLeaf"
BUILD_DIR="$ROOT_DIR/build"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"
SCRATCH_PATH="${INKLEAF_SCRATCH_PATH:-$ROOT_DIR/.build}"
EXTRA_SWIFT_FLAGS=()

if [[ "${INKLEAF_DISABLE_SANDBOX:-0}" == "1" ]]; then
  EXTRA_SWIFT_FLAGS+=(--disable-sandbox)
fi

echo "Building $APP_NAME (release)..."
cd "$ROOT_DIR"

if [[ "${INKLEAF_UNIVERSAL:-0}" == "1" ]]; then
  echo "Building Universal binary (arm64 + x86_64)..."
  swift build -c release --product "$APP_NAME" --arch arm64 --arch x86_64 --scratch-path "$SCRATCH_PATH" "${EXTRA_SWIFT_FLAGS[@]}"
  BIN_PATH="$(swift build -c release --arch arm64 --arch x86_64 --scratch-path "$SCRATCH_PATH" "${EXTRA_SWIFT_FLAGS[@]}" --show-bin-path)/$APP_NAME"
else
  swift build -c release --product "$APP_NAME" --scratch-path "$SCRATCH_PATH" "${EXTRA_SWIFT_FLAGS[@]}"
  BIN_PATH="$(swift build -c release --scratch-path "$SCRATCH_PATH" "${EXTRA_SWIFT_FLAGS[@]}" --show-bin-path)/$APP_NAME"
fi

rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"

cp "$BIN_PATH" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
chmod +x "$APP_BUNDLE/Contents/MacOS/$APP_NAME"

sed 's/\$(EXECUTABLE_NAME)/InkLeaf/g' "$ROOT_DIR/Resources/Info.plist" > "$APP_BUNDLE/Contents/Info.plist"
printf 'APPL????' > "$APP_BUNDLE/Contents/PkgInfo"

if [[ -f "$ROOT_DIR/Resources/AppIcon.icns" ]]; then
  cp "$ROOT_DIR/Resources/AppIcon.icns" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
fi

# Ad-hoc sign so macOS sees a valid sealed bundle (replace '-' with Developer ID identity for notarized distribution)
SIGN_IDENTITY="${INKLEAF_SIGN_IDENTITY:--}"
codesign --force --deep --sign "$SIGN_IDENTITY" "$APP_BUNDLE"

echo "Built $APP_BUNDLE"
lipo -info "$APP_BUNDLE/Contents/MacOS/$APP_NAME" || true
echo "Run with: open \"$APP_BUNDLE\""
