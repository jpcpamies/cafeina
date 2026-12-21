#!/bin/bash
# Development build: compiles Cafeína.app for this Mac and installs it in /Applications.
# For a downloadable build, use scripts/release.sh.
set -euo pipefail
cd "$(dirname "$0")/.."

APP="build/Cafeína.app"
rm -rf build && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

swiftc -O src/main.swift -o "$APP/Contents/MacOS/Cafeina"
cp src/Info.plist "$APP/Contents/"

# Icon (Jordi's icon style: white tile, lilac→blue shape, glass details; see icon.swift)
TMP=$(mktemp -d)
mkdir "$TMP/AppIcon.iconset"
swiftc src/icon.swift -o "$TMP/icon"
"$TMP/icon" "$TMP/AppIcon.iconset"
iconutil -c icns "$TMP/AppIcon.iconset" -o "$APP/Contents/Resources/AppIcon.icns"
rm -rf "$TMP"

# Sign with the local self-signed identity (login keychain) so the signature's
# designated requirement stays the same across rebuilds. Falls back to ad hoc.
IDENTITY="Jordi Local Code Signing"
if security find-identity -p codesigning | grep -q "\"$IDENTITY\""; then
  codesign --force --sign "$IDENTITY" "$APP"
else
  echo "warning: '$IDENTITY' not found, signing ad-hoc" >&2
  codesign --force --sign - "$APP"
fi
rm -rf "/Applications/Cafeína.app"
cp -R "$APP" /Applications/
touch "/Applications/Cafeína.app"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "/Applications/Cafeína.app"
echo "Installed: /Applications/Cafeína.app"
