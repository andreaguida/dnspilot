#!/bin/bash
# Firma DNS Pilot con il certificato Developer ID e la fa notarizzare da Apple,
# così chi la scarica la apre senza avvisi di Gatekeeper.
# Variabili richieste (segreti di GitHub):
#   MACOS_CERT_P12        certificato "Developer ID Application" esportato in .p12, codificato in base64
#   MACOS_CERT_PASSWORD   password del file .p12
#   MACOS_SIGN_IDENTITY   es. "Developer ID Application: Andrea Guida (ABCDE12345)"
#   APPLE_ID              Apple ID dell'account sviluppatore
#   APPLE_TEAM_ID         Team ID (10 caratteri)
#   APPLE_APP_PASSWORD    password specifica per app generata su account.apple.com
set -euo pipefail
cd "$(dirname "$0")/.."
APP="build/DNS Pilot.app"
KEYCHAIN="$RUNNER_TEMP/firma.keychain-db"
KEYCHAIN_PASSWORD=$(uuidgen)

echo "$MACOS_CERT_P12" | base64 --decode > "$RUNNER_TEMP/cert.p12"
security create-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN"
security set-keychain-settings -lut 3600 "$KEYCHAIN"
security unlock-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN"
security import "$RUNNER_TEMP/cert.p12" -k "$KEYCHAIN" -P "$MACOS_CERT_PASSWORD" -T /usr/bin/codesign
security set-key-partition-list -S apple-tool:,apple: -s -k "$KEYCHAIN_PASSWORD" "$KEYCHAIN" >/dev/null
security list-keychains -d user -s "$KEYCHAIN" $(security list-keychains -d user | tr -d '"')

codesign --force --deep --options runtime --timestamp --sign "$MACOS_SIGN_IDENTITY" "$APP"
codesign --verify --deep --strict --verbose=2 "$APP"

ditto -c -k --keepParent "$APP" "$RUNNER_TEMP/notarizza.zip"
xcrun notarytool submit "$RUNNER_TEMP/notarizza.zip" \
  --apple-id "$APPLE_ID" --team-id "$APPLE_TEAM_ID" --password "$APPLE_APP_PASSWORD" --wait
xcrun stapler staple "$APP"
spctl --assess --type execute --verbose "$APP"
echo "App firmata e notarizzata."
