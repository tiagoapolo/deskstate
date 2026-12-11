#!/usr/bin/env bash
# Builds a release of DeskState: a universal (Apple silicon + Intel) app, packed as a zip and a
# disk image in ./dist, with SHA-256 checksums.
#
#   ./scripts/release.sh
#       Ad-hoc signed (for testing). People must allow it once in System Settings ›
#       Privacy & Security, and macOS asks for Accessibility again after every update.
#
#   SIGN_IDENTITY="Developer ID Application: Name (TEAMID)" NOTARY_PROFILE=deskstate ./scripts/release.sh
#       Signed with a Developer ID and notarized by Apple: opens with no warning. Store the
#       notary credentials once with:
#         xcrun notarytool store-credentials deskstate --apple-id you@example.com --team-id TEAMID
#       Also adds the release to docs/appcast.xml, the feed installed copies check for updates.
#       The zip is signed with the Sparkle EdDSA key in your keychain (made once with
#       .build/artifacts/sparkle/Sparkle/bin/generate_keys). Then:
#         1. Upload the zip, dmg and SHA256SUMS.txt to the GitHub release tagged v<VERSION>.
#         2. Commit docs/appcast.xml and push it to main. The website serves it, and installed
#            copies offer the update from then on.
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
# The size is set from the contents: without one, hdiutil makes some HFS+ images that fail verification.
SIZE_MB=$(( $(du -sm "$STAGE" | awk '{print $1}') + 20 ))
hdiutil create -quiet -volname "DeskState $VERSION" -srcfolder "$STAGE" -size "${SIZE_MB}m" -fs HFS+ -format UDZO "$DIST/$NAME.dmg"
hdiutil verify -quiet "$DIST/$NAME.dmg"
rm -rf "$STAGE"
if [[ "$SIGN_IDENTITY" != "-" ]]; then
  codesign --sign "$SIGN_IDENTITY" --timestamp "$DIST/$NAME.dmg"
fi
if [[ -n "${NOTARY_PROFILE:-}" ]]; then
  notarize "$DIST/$NAME.dmg"
  xcrun stapler staple "$DIST/$NAME.dmg"
fi

(cd "$DIST" && shasum -a 256 "$NAME.zip" "$NAME.dmg" > SHA256SUMS.txt)

# The appcast lists the notarized zip, with this version's CHANGELOG section as release notes.
# Ad-hoc builds aren't offered as updates: macOS would ask for Accessibility again each time.
if [[ -n "${NOTARY_PROFILE:-}" ]]; then
  echo "› Adding $VERSION to docs/appcast.xml"
  APPCAST="$(mktemp -d)"
  [[ -f docs/appcast.xml ]] && cp docs/appcast.xml "$APPCAST/appcast.xml"
  cp "$DIST/$NAME.zip" "$APPCAST/"
  awk -v v="## $VERSION" '$0 == v { on = 1; next } /^## / { on = 0 } on' CHANGELOG.md > "$APPCAST/$NAME.md"
  if [[ ! -s "$APPCAST/$NAME.md" ]]; then
    echo "✗ CHANGELOG.md has no section for $VERSION" >&2
    exit 1
  fi
  .build/artifacts/sparkle/Sparkle/bin/generate_appcast "$APPCAST" \
    --download-url-prefix "https://github.com/tiagoapolo/deskstate/releases/download/v$VERSION/" \
    --link "https://tiagoapolo.github.io/deskstate/" \
    --embed-release-notes --maximum-versions 0
  cp "$APPCAST/appcast.xml" docs/appcast.xml
  rm -rf "$APPCAST"
fi
echo "✓ Release $VERSION in $DIST/"
ls -lh "$DIST"
