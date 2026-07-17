#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h:h}"
PLIST="$ROOT/Resources/Info.plist"
DIST="$ROOT/dist"

"$ROOT/Scripts/build-app.sh"

VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$PLIST")
ARCHIVE="$DIST/PureView-$VERSION-macOS.zip"
CHECKSUM="$ARCHIVE.sha256"

mkdir -p "$DIST"
rm -f "$ARCHIVE" "$CHECKSUM"
ditto -c -k --sequesterRsrc --keepParent "$ROOT/build/PureView.app" "$ARCHIVE"

(
    cd "$DIST"
    shasum -a 256 "${ARCHIVE:t}" > "${CHECKSUM:t}"
)

codesign --verify --deep --strict --verbose=2 "$ROOT/build/PureView.app"
echo "$ARCHIVE"
echo "$CHECKSUM"
