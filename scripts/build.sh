#!/bin/bash
# Development build: compiles Cafeína.app for this Mac and installs it in /Applications.
# For a downloadable build, use scripts/release.sh.
# Usage: scripts/build.sh [--no-install]
set -euo pipefail
cd "$(dirname "$0")/.."

# The folder ends in .noindex so Spotlight and Launchpad never list this copy as a second Cafeína.
APP="build.noindex/Cafeína.app"
rm -rf "$APP" && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

# Sparkle (updates) is linked from Contents/Frameworks; scripts/sparkle.sh fetches it once.
SPARKLE=$(scripts/sparkle.sh)
swiftc -swift-version 5 -O -F "$SPARKLE" -framework Sparkle -Xlinker -rpath -Xlinker @executable_path/../Frameworks \
  src/main.swift -o "$APP/Contents/MacOS/Cafeina"
cp src/Info.plist "$APP/Contents/"
mkdir "$APP/Contents/Frameworks"
ditto "$SPARKLE/Sparkle.framework" "$APP/Contents/Frameworks/Sparkle.framework"
cp "$SPARKLE/LICENSE" "$APP/Contents/Resources/Sparkle-LICENSE.txt"

# Icon (the family's icon style: white tile, lilac→blue shape, glass details; see icon.swift)
TMP=$(mktemp -d)
mkdir "$TMP/AppIcon.iconset"
swiftc src/icon.swift -o "$TMP/icon"
"$TMP/icon" "$TMP/AppIcon.iconset"
iconutil -c icns "$TMP/AppIcon.iconset" -o "$APP/Contents/Resources/AppIcon.icns"
rm -rf "$TMP"

# Sign with the local self-signed identity (login keychain) so the signature's
# designated requirement stays the same across rebuilds. Another one can be named
# with CODESIGN_IDENTITY; without any, the app is signed ad hoc.
IDENTITY="${CODESIGN_IDENTITY:-Jordi Local Code Signing}"
if ! security find-identity -p codesigning | grep -q "\"$IDENTITY\""; then
  echo "warning: '$IDENTITY' not found, signing ad-hoc" >&2
  IDENTITY="-"
fi
# Inside out: Sparkle's helpers, then the framework, then the app (never --deep).
SPK="$APP/Contents/Frameworks/Sparkle.framework/Versions/B"
codesign --force --sign "$IDENTITY" "$SPK/XPCServices/Installer.xpc"
codesign --force --sign "$IDENTITY" --preserve-metadata=entitlements "$SPK/XPCServices/Downloader.xpc"
codesign --force --sign "$IDENTITY" "$SPK/Autoupdate"
codesign --force --sign "$IDENTITY" "$SPK/Updater.app"
codesign --force --sign "$IDENTITY" "$APP/Contents/Frameworks/Sparkle.framework"
codesign --force --sign "$IDENTITY" "$APP"
codesign --verify --strict "$APP"

if [ "${1:-}" = "--no-install" ]; then
  echo "Built: $APP"
  exit 0
fi
rm -rf "/Applications/Cafeína.app"
cp -R "$APP" /Applications/
touch "/Applications/Cafeína.app"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "/Applications/Cafeína.app"
echo "Installed: /Applications/Cafeína.app"
