#!/bin/bash
# Build Notch.app with Swift Package Manager only (no Xcode project).
# Usage: Scripts/build-app.sh [--install] [--debug]
#   --debug   assemble from the debug build (fast, for QA); default is release
set -euo pipefail
CONFIG=release
for a in "$@"; do [ "$a" = "--debug" ] && CONFIG=debug; done
cd "$(dirname "$0")/.."
ROOT="$(pwd)"
APP_NAME="Notch"
BUILD_DIR="$ROOT/build"
APP="$BUILD_DIR/$APP_NAME.app"
RES_SRC="$ROOT/Sources/NotchReader/Resources"

echo "==> swift build -c $CONFIG"
swift build -c "$CONFIG" --product NotchReader 2>&1 | grep -Ev '^\[|warning: .*unsafeFlags' || true
BIN="$(swift build -c "$CONFIG" --product NotchReader --show-bin-path)/NotchReader"
test -x "$BIN" || { echo "build failed: $BIN missing"; exit 1; }

echo "==> assembling $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/$APP_NAME"
cp "$RES_SRC/Info.plist" "$APP/Contents/Info.plist"
cp "$RES_SRC/SampleScript.txt" "$APP/Contents/Resources/SampleScript.txt"
if [ ! -f "$RES_SRC/AppIcon.icns" ]; then
  echo "==> generating icon"
  swift "$ROOT/Scripts/make-icon.swift" "$RES_SRC/AppIcon.icns"
fi
cp "$RES_SRC/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
printf 'APPL????' > "$APP/Contents/PkgInfo"

echo "==> codesign (ad-hoc)"
codesign --force --deep --sign - "$APP"
codesign --verify --verbose=2 "$APP" 2>&1 | tail -1
echo "Built: $APP"

if [ "${1:-}" = "--install" ] || [ "${2:-}" = "--install" ]; then
  DEST="$HOME/Applications/$APP_NAME.app"
  mkdir -p "$HOME/Applications"
  echo "==> installing to $DEST"
  pkill -x "$APP_NAME" 2>/dev/null || true
  sleep 0.5
  rm -rf "$DEST"
  cp -R "$APP" "$DEST"
  open "$DEST"
  echo "Installed and launched: $DEST"
fi
