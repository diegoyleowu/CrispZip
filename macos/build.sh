#!/bin/zsh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="清压.app"
BUILD_DIR="$ROOT/build"
APP_BUNDLE="$BUILD_DIR/$APP_NAME"
INSTALL_PATH="/Applications/$APP_NAME"

rm -rf "$BUILD_DIR"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"

echo "[1/4] Generating AppIcon.icns..."
ICONSET="$BUILD_DIR/AppIcon.iconset"
swift "$ROOT/make_icon.swift" "$ICONSET"
iconutil -c icns "$ICONSET" -o "$APP_BUNDLE/Contents/Resources/AppIcon.icns"

echo "[2/4] Compiling Universal Swift binary (arm64 + x86_64, macOS 13.0+)..."
swiftc -O -swift-version 5 \
  -target arm64-apple-macos13.0 \
  -framework Cocoa \
  "$ROOT/Sources/main.swift" \
  -o "$BUILD_DIR/CrispZip-arm64"

swiftc -O -swift-version 5 \
  -target x86_64-apple-macos13.0 \
  -framework Cocoa \
  "$ROOT/Sources/main.swift" \
  -o "$BUILD_DIR/CrispZip-x86_64"

lipo -create "$BUILD_DIR/CrispZip-arm64" "$BUILD_DIR/CrispZip-x86_64" \
  -output "$APP_BUNDLE/Contents/MacOS/CrispZip"

echo "[3/4] Assembling bundle..."
cp "$ROOT/Info.plist" "$APP_BUNDLE/Contents/Info.plist"
codesign --force --deep --sign - "$APP_BUNDLE" >/dev/null 2>&1 || true

echo "[4/4] Installing to $INSTALL_PATH..."
rm -rf "$INSTALL_PATH"
cp -R "$APP_BUNDLE" "$INSTALL_PATH"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$INSTALL_PATH" >/dev/null 2>&1 || true

file "$INSTALL_PATH/Contents/MacOS/CrispZip"
otool -l "$INSTALL_PATH/Contents/MacOS/CrispZip" | grep -E "minos|architecture"
ls -lh "$INSTALL_PATH/Contents/MacOS/CrispZip"
echo "BUILD_AND_INSTALL_OK: $INSTALL_PATH"
