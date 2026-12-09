#!/usr/bin/env bash
# Builds DeskState.app into ./build.
#
#   CONFIG=debug ./scripts/build-app.sh        debug build (default: release)
#   UNIVERSAL=1 ./scripts/build-app.sh         arm64 + x86_64
#   SIGN_IDENTITY="Developer ID Application: …" ./scripts/build-app.sh
#   SIGN_IDENTITY=- ./scripts/build-app.sh     ad-hoc signature
#
# The version comes from the VERSION file; the build number from BUILD_NUMBER, or the number of
# commits. Release archives are made by scripts/release.sh.
#
# Without SIGN_IDENTITY the first "Apple Development" identity in your keychain is used, or an
# ad-hoc signature if there is none. Ad-hoc builds lose the Accessibility permission every time
# they are rebuilt, because macOS ties the grant to the signature.
set -euo pipefail

cd "$(dirname "$0")/.."

CONFIG="${CONFIG:-release}"
APP="${APP_DIR:-build}/DeskState.app"

ARCH_FLAGS=()
if [[ "${UNIVERSAL:-0}" == "1" ]]; then
  ARCH_FLAGS=(--arch arm64 --arch x86_64)
fi

echo "› Building ($CONFIG)…"
swift build -c "$CONFIG" ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"}
BIN_DIR="$(swift build -c "$CONFIG" ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"} --show-bin-path)"

echo "› Assembling $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/DeskState" "$APP/Contents/MacOS/DeskState"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
# Sparkle, for in-app updates. ditto keeps the framework's symlinks.
mkdir -p "$APP/Contents/Frameworks"
ditto "$BIN_DIR/Sparkle.framework" "$APP/Contents/Frameworks/Sparkle.framework"
rm -rf "$APP/Contents/Frameworks/Sparkle.framework/"{Headers,PrivateHeaders,Modules} \
  "$APP/Contents/Frameworks/Sparkle.framework/Versions/B/"{Headers,PrivateHeaders,Modules}

VERSION="$(tr -d '[:space:]' < VERSION)"
BUILD_NUMBER="${BUILD_NUMBER:-$(git rev-list --count HEAD 2>/dev/null || echo 1)}"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD_NUMBER" "$APP/Contents/Info.plist"
echo "› Version $VERSION ($BUILD_NUMBER)"

IDENTITY="${SIGN_IDENTITY:-}"
if [[ -z "$IDENTITY" ]]; then
  IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | awk -F'"' '/Apple Development/ { print $2; exit }')"
fi
if [[ -z "$IDENTITY" ]]; then
  IDENTITY="-"
  echo "› Signing ad-hoc (no Apple Development identity found)"
else
  echo "› Signing with: $IDENTITY"
fi

# Notarization needs a secure timestamp; local builds skip it so they work offline.
TIMESTAMP="--timestamp=none"
# The identity may be given by name or by its SHA-1 hash.
if security find-identity -v -p codesigning 2>/dev/null | grep -F -- "$IDENTITY" | grep -q '"Developer ID'; then
  TIMESTAMP="--timestamp"
fi

# Inside out, as Sparkle documents: its helpers, then the framework, then the app. --deep would
# drop the entitlements of Sparkle's Downloader service.
SPARKLE="$APP/Contents/Frameworks/Sparkle.framework"
sign() { codesign --force --options runtime "$TIMESTAMP" --sign "$IDENTITY" "$@"; }
sign "$SPARKLE/Versions/B/XPCServices/Installer.xpc"
sign --preserve-metadata=entitlements "$SPARKLE/Versions/B/XPCServices/Downloader.xpc"
sign "$SPARKLE/Versions/B/Autoupdate"
sign "$SPARKLE/Versions/B/Updater.app"
sign "$SPARKLE"
sign --entitlements Resources/DeskState.entitlements "$APP"

echo "✓ Built $APP"
