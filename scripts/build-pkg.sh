#!/bin/zsh
# Builds the PopMic driver installer package.
#
# Usage:
#   scripts/build-pkg.sh
#
# Installs MiRemoteV2ch.driver into /Library/Audio/Plug-Ins/HAL/ with admin
# privileges, then restarts Core Audio.
#
# BlackHole is a separate open-source project and is not redistributed here.
# If a user prefers BlackHole 2ch, install it from https://existential.audio/blackhole/
set -euo pipefail

ROOT="${0:A:h:h}"
BUILD_DIR="$ROOT/build"
PKG_ROOT="$BUILD_DIR/pkg-root"
SCRIPTS_DIR="$BUILD_DIR/pkg-scripts"
OUTPUT="$BUILD_DIR/PopMicDrivers.pkg"
DRIVER="$BUILD_DIR/MiRemoteV2ch.driver"

if [[ ! -d "$DRIVER" ]]; then
    echo "ERROR: MiRemoteV2ch.driver not found at $DRIVER" >&2
    echo "Run scripts/build-driver.sh first, or copy an existing driver there." >&2
    exit 1
fi

rm -rf "$PKG_ROOT" "$SCRIPTS_DIR"
mkdir -p "$PKG_ROOT/Library/Audio/Plug-Ins/HAL" "$SCRIPTS_DIR"

cp -R "$DRIVER" "$PKG_ROOT/Library/Audio/Plug-Ins/HAL/"

cat > "$SCRIPTS_DIR/postinstall" <<'POSTINSTALL'
#!/bin/sh
set -e
killall coreaudiod 2>/dev/null || true
exit 0
POSTINSTALL
chmod +x "$SCRIPTS_DIR/postinstall"

# Version metadata lives in Resources/Info.plist only; both installers read it.
VERSION=$(plutil -extract CFBundleShortVersionString raw -o - "$ROOT/Resources/Info.plist")

pkgbuild \
    --root "$PKG_ROOT" \
    --scripts "$SCRIPTS_DIR" \
    --identifier "com.popmic.drivers" \
    --version "$VERSION" \
    --install-location "/" \
    "$OUTPUT"

echo "Package built: $OUTPUT"
echo "Installs MiRemoteV2ch.driver. Reopen input methods afterward."
