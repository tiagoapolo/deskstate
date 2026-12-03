#!/usr/bin/env bash
# Builds a release of DeskState: a universal (Apple silicon + Intel) app, packed as a zip and a
# disk image in ./dist, with SHA-256 checksums.
#
#   ./scripts/release.sh
#       Ad-hoc signed. Runs anywhere, but people must allow it once in System Settings ›
#       Privacy & Security, and macOS asks for Accessibility again after every update.
#
#   SIGN_IDENTITY="Developer ID Application: Name (TEAMID)" NOTARY_PROFILE=deskstate ./scripts/release.sh
#       Signed with a Developer ID and notarized by Apple: opens with no warning. Store the
#       notary credentials once with:
#         xcrun notarytool store-credentials deskstate --apple-id you@example.com --team-id TEAMID
set -euo pipefail

cd "$(dirname "$0")/.."

VERSION="$(tr -d '[:space:]' < VERSION)"
NAME="DeskState-$VERSION"
DIST="dist"

# Releases are never signed with an Apple Development identity: that one only runs on your own Macs.
export SIGN_IDENTITY="${SIGN_IDENTITY:--}"
export APP_DIR="build/release"
APP="$APP_DIR/DeskState.app"
CONFIG=release UNIVERSAL=1 ./scripts/build-app.sh

echo "› Checking the app"
codesign --verify --deep --strict "$APP"
lipo -archs "$APP/Contents/MacOS/DeskState"

rm -rf "$DIST"
mkdir -p "$DIST"

notarize() {
  echo "› Notarizing $1"
  xcrun notarytool submit "$1" --keychain-profile "$NOTARY_PROFILE" --wait
}

if [[ -n "${NOTARY_PROFILE:-}" ]]; then
  ditto -c -k --keepParent "$APP" "$DIST/notarize.zip"
  notarize "$DIST/notarize.zip"
  rm "$DIST/notarize.zip"
  xcrun stapler staple "$APP"
fi

echo "› Packing $DIST/$NAME.zip"
ditto -c -k --sequesterRsrc --keepParent "$APP" "$DIST/$NAME.zip"

echo "› Packing $DIST/$NAME.dmg"
STAGE="$(mktemp -d)"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -quiet -volname "DeskState $VERSION" -srcfolder "$STAGE" -fs HFS+ -format UDZO "$DIST/$NAME.dmg"
rm -rf "$STAGE"
if [[ "$SIGN_IDENTITY" != "-" ]]; then
  codesign --sign "$SIGN_IDENTITY" --timestamp "$DIST/$NAME.dmg"
fi
if [[ -n "${NOTARY_PROFILE:-}" ]]; then
  notarize "$DIST/$NAME.dmg"
  xcrun stapler staple "$DIST/$NAME.dmg"
fi

(cd "$DIST" && shasum -a 256 "$NAME.zip" "$NAME.dmg" > SHA256SUMS.txt)
echo "✓ Release $VERSION in $DIST/"
ls -lh "$DIST"
