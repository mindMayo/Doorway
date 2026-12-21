#!/bin/bash
# Builds Doorway.app (needs Xcode or the Command Line Tools). Usage: ./build.sh [install]
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release --arch arm64
BINDIR="$(swift build -c release --arch arm64 --show-bin-path)"
APP="build/Doorway.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BINDIR/Doorway" "$APP/Contents/MacOS/Doorway"
cp Resources/Info.plist "$APP/Contents/Info.plist"

# Resource bundles from dependencies (e.g. the shortcut recorder's strings)
for b in "$BINDIR"/*.bundle; do [ -e "$b" ] && cp -R "$b" "$APP/Contents/Resources/"; done

# Menu bar glyph and app icon
cp Resources/MenuBarIcon.png Resources/MenuBarIcon@2x.png "$APP/Contents/Resources/"
if [ -d Resources/AppIcon.iconset ]; then
  iconutil -c icns Resources/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"
elif [ -f Resources/AppIcon.icns ]; then
  cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
else
  echo "Warning: no app icon found (need Resources/AppIcon.iconset or Resources/AppIcon.icns)" >&2
fi

# Embed Sparkle.framework (auto-update). SPM resolves it as a binary artifact rather than
# linking/embedding it the way Xcode would, so it has to be copied in by hand; the executable's
# rpath (set in Package.swift) points at Contents/Frameworks, which is where it has to land.
mkdir -p "$APP/Contents/Frameworks"
SPARKLE_FW="$(find .build -type d -name "Sparkle.framework" -not -path "*/XPCServices/*" | head -1)"
if [ -z "$SPARKLE_FW" ]; then
  echo "Error: couldn't find Sparkle.framework under .build — did 'swift build' resolve the Sparkle package?" >&2
  exit 1
fi
rm -rf "$APP/Contents/Frameworks/Sparkle.framework"
cp -R "$SPARKLE_FW" "$APP/Contents/Frameworks/Sparkle.framework"

# Signing: a stable identity keeps Calendar and notification permissions across rebuilds.
# Uses $SIGN_IDENTITY, else a "Doorway Local" certificate if you created one, else ad-hoc.
SIGN="${SIGN_IDENTITY:-}"
if [ -z "$SIGN" ] && security find-identity -v -p codesigning | grep -q "Doorway Local"; then SIGN="Doorway Local"; fi
codesign --force --deep --sign "${SIGN:--}" "$APP"
echo "Built $APP (signed with: ${SIGN:-ad-hoc})"

if [ "${1:-}" = "install" ]; then
  pkill -x Doorway 2>/dev/null || true
  rm -rf /Applications/Doorway.app
  cp -R "$APP" /Applications/
  echo "Installed to /Applications/Doorway.app"
fi
