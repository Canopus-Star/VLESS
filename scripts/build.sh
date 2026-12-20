#!/bin/bash
# Build VLESS 代理 as a universal (arm64 + x86_64) macOS .app bundle.
# Requirements: macOS 14+, Xcode Command Line Tools (swiftc, lipo, sips, iconutil).
set -euo pipefail

cd "$(dirname "$0")/.."
ROOT="$(pwd)"

APP_NAME="VLESS代理"
EXECUTABLE="VLESSProxy"
DIST_DIR="$ROOT/dist"
BUILD_DIR="$ROOT/build"
OBJ_DIR="$BUILD_DIR/obj"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"

SWIFT_SOURCES=(
  "$ROOT/src/Models.swift"
  "$ROOT/src/Core.swift"
  "$ROOT/src/AppModel.swift"
  "$ROOT/src/Views.swift"
  "$ROOT/src/VLESSProxyApp.swift"
)

command -v swiftc >/dev/null 2>&1 || { echo "error: swiftc not found. Install Xcode Command Line Tools: xcode-select --install"; exit 1; }

mkdir -p "$BUILD_DIR" "$OBJ_DIR" "$DIST_DIR"

echo "==> [1/5] Building CLI helper (dev / self-test)"
swiftc -O -swift-version 5 -target arm64-apple-macos14.0 \
  "$ROOT/src/Models.swift" "$ROOT/src/Core.swift" "$ROOT/src/cli/main.swift" \
  -o "$BUILD_DIR/vlcli"

echo "==> [2/5] Compiling SwiftUI app"
compile_arch() {
  local arch="$1"
  local target="$arch-apple-macos14.0"
  local out="$OBJ_DIR/$arch"
  mkdir -p "$out"
  swiftc -O -swift-version 5 -target "$target" \
    -framework SwiftUI -framework AppKit -framework Combine \
    -o "$out/$EXECUTABLE" "${SWIFT_SOURCES[@]}"
}

UNIVERSAL_BIN="$BUILD_DIR/$EXECUTABLE"
if compile_arch arm64 && compile_arch x86_64; then
  lipo -create "$OBJ_DIR/arm64/$EXECUTABLE" "$OBJ_DIR/x86_64/$EXECUTABLE" -output "$UNIVERSAL_BIN"
  echo "    universal binary: $(lipo -archs "$UNIVERSAL_BIN")"
else
  echo "    warning: universal build failed (x86_64 slice unavailable?), falling back to arm64 only"
  cp "$OBJ_DIR/arm64/$EXECUTABLE" "$UNIVERSAL_BIN"
fi

echo "==> [3/5] Assembling .app bundle"
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"
cp "$UNIVERSAL_BIN" "$APP_BUNDLE/Contents/MacOS/$EXECUTABLE"
cp "$ROOT/resources/Info.plist" "$APP_BUNDLE/Contents/Info.plist"
cp "$ROOT/assets/AppIcon.icns" "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
printf 'APPL????' > "$APP_BUNDLE/Contents/PkgInfo"

echo "==> [4/5] Ad-hoc code signing"
codesign --force --deep --sign - "$APP_BUNDLE" >/dev/null 2>&1

echo "==> [5/5] Verifying"
codesign --verify --deep --strict "$APP_BUNDLE"
echo "    built: $APP_BUNDLE"
echo ""
echo "Next steps:"
echo "  ./scripts/install.sh   # copy to /Applications (or ~/Applications)"
echo "  or: open \"$APP_BUNDLE\""
