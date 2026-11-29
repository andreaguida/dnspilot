#!/bin/bash
# Crea il DMG da distribuire: l'app e un collegamento ad Applicazioni da trascinare.
set -euo pipefail
cd "$(dirname "$0")/.."
APP="build/DNS Pilot.app"
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$APP/Contents/Info.plist")
STAGE="build/dmg"
rm -rf "$STAGE" dist
mkdir -p "$STAGE" dist
ditto "$APP" "$STAGE/DNS Pilot.app"
ln -s /Applications "$STAGE/Applicazioni - Applications"
hdiutil create -volname "DNS Pilot $VERSION" -srcfolder "$STAGE" -ov -format UDZO "dist/DNS-Pilot-$VERSION.dmg"

# Se l'app è firmata con Developer ID, si firma anche il DMG
if [ -n "${MACOS_SIGN_IDENTITY:-}" ] && [ -n "${MACOS_CERT_P12:-}" ]; then
  codesign --force --timestamp --sign "$MACOS_SIGN_IDENTITY" "dist/DNS-Pilot-$VERSION.dmg"
fi
echo "Creato dist/DNS-Pilot-$VERSION.dmg"
