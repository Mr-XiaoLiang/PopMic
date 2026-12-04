#!/bin/zsh
# Builds PopMic.app, signs it, and packages it into a distributable PKG.
#
# Usage:
#   scripts/package.sh            # build + app + pkg
#   scripts/package.sh --app-only # build + app only (no pkg)
set -euo pipefail

ROOT="${0:A:h:h}"
cd "$ROOT"

APP_ONLY=0
for arg in "$@"; do
    case "$arg" in
        --app-only) APP_ONLY=1 ;;
        *) echo "Unknown argument: $arg" >&2; exit 2 ;;
    esac
done

APP_BUILD="$ROOT/.build/release/PopMic"
APP="$ROOT/build/PopMic.app"
PKG="$ROOT/build/PopMic.pkg"
# Version metadata is maintained in one place only: Resources/Info.plist.
# CFBundleVersion encodes CFBundleShortVersionString as M_mm_pp, where the
# minor and patch components occupy two digits: 1.0.2 -> 10002.
INFO_PLIST="$ROOT/Resources/Info.plist"
VERSION=$(plutil -extract CFBundleShortVersionString raw -o - "$INFO_PLIST")
BUILD_NUMBER=$(plutil -extract CFBundleVersion raw -o - "$INFO_PLIST")

if [[ ! "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "ERROR: CFBundleShortVersionString must be major.minor.patch, got $VERSION" >&2
    exit 2
fi

V_MAJOR=${VERSION%%.*}
V_REST=${VERSION#*.}
V_MINOR=${V_REST%%.*}
V_PATCH=${V_REST#*.}
if (( 10#$V_MINOR > 99 || 10#$V_PATCH > 99 )); then
    echo "ERROR: minor and patch components must be 0-99 for build number encoding, got $VERSION" >&2
    exit 2
fi

EXPECTED_BUILD=$((10#$V_MAJOR * 10000 + 10#$V_MINOR * 100 + 10#$V_PATCH))

if [[ "$BUILD_NUMBER" != "$EXPECTED_BUILD" ]]; then
    echo "ERROR: CFBundleVersion $BUILD_NUMBER does not encode $VERSION (expected $EXPECTED_BUILD)." >&2
    exit 2
fi

IDENTIFIER="com.popmic.app"

echo "Building…"
xcrun swift build --disable-keychain --disable-sandbox -c release

echo "Packaging app…"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$APP_BUILD" "$APP/Contents/MacOS/"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/"

# Compile the Icon Composer .icon into Assets.car (Liquid Glass) plus a flat
# .icns fallback for macOS 15 and earlier. actool produces both.
ICON_OUT="$ROOT/build/icon-out"
rm -rf "$ICON_OUT"
mkdir -p "$ICON_OUT"
xcrun actool "$ROOT/Resources/AppIcon.icon" \
    --compile "$ICON_OUT" \
    --platform macosx \
    --minimum-deployment-target 14.0 \
    --app-icon AppIcon \
    --output-partial-info-plist "$ICON_OUT/partial.plist" >/dev/null
cp "$ICON_OUT/Assets.car" "$APP/Contents/Resources/"
cp "$ICON_OUT/AppIcon.icns" "$APP/Contents/Resources/"

cp "$ROOT/Resources/StatusIconTemplate.png" "$APP/Contents/Resources/"
cp "$ROOT/Resources/StatusIconTemplate@2x.png" "$APP/Contents/Resources/"
cp "$ROOT/Resources/StatusIconTemplate@3x.png" "$APP/Contents/Resources/"

# Prefer the stable self-signed identity so rebuilding does not reset TCC
# permissions. Self-signed certs are not "valid" per find-identity, so probe by
# actually signing; fall back to ad-hoc if that fails.
SIGN_IDENTITY="PopMic Self Signed"
if security find-certificate -c "$SIGN_IDENTITY" >/dev/null 2>&1 \
   && codesign --force --deep --sign "$SIGN_IDENTITY" "$APP" >/dev/null 2>&1; then
    echo "Signed with: $SIGN_IDENTITY"
else
    codesign --force --deep --sign - "$APP" >/dev/null 2>&1
    echo "Signed with: ad-hoc (run scripts/setup-signing.sh once to enable stable signing)"
fi
echo "App: $APP"

if [[ "$APP_ONLY" == "1" ]]; then
    exit 0
fi

echo "Building PKG…"
rm -rf "$ROOT/build/pkg-root" "$ROOT/build/pkg-scripts"
mkdir -p "$ROOT/build/pkg-root/Applications" "$ROOT/build/pkg-scripts"
cp -R "$APP" "$ROOT/build/pkg-root/Applications/"

cat > "$ROOT/build/pkg-scripts/postinstall" <<'POSTINSTALL'
#!/bin/sh
set -e
# Refresh Launch Services so the new icon is picked up.
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister \
  -f "/Applications/PopMic.app" 2>/dev/null || true
exit 0
POSTINSTALL
chmod +x "$ROOT/build/pkg-scripts/postinstall"

pkgbuild \
    --root "$ROOT/build/pkg-root" \
    --scripts "$ROOT/build/pkg-scripts" \
    --identifier "$IDENTIFIER" \
    --version "$VERSION" \
    --install-location "/" \
    "$PKG"

echo "PKG: $PKG"
