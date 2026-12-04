#!/bin/zsh
# Builds and packages PopMic.app with an ad-hoc signature.
#
# TCC (Bluetooth / Input Monitoring / Accessibility) tracks permissions per
# signed bundle. Running the raw binary from .build/ is why no authorization
# entry appears in System Settings — always launch the .app.
set -euo pipefail

ROOT="${0:A:h:h}"
cd "$ROOT"

CONFIG="${1:-release}"
APP="$ROOT/PopMic.app"

echo "Building ($CONFIG)..."
xcrun swift build --disable-keychain --disable-sandbox -c "$CONFIG"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$ROOT/.build/$CONFIG/PopMic" "$APP/Contents/MacOS/"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/"

# Ad-hoc sign so TCC can bind permissions to the bundle.
codesign --force --deep --sign - "$APP" >/dev/null 2>&1

echo "Packaged: $APP"
codesign -dv "$APP" 2>&1 | head -3
