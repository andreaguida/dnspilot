#!/bin/bash
# Compila DNS Pilot.app sul tuo Mac.
# Servono Xcode oppure i Command Line Tools (si installano con: xcode-select --install).
# Uso: bash build.sh
# Per distribuirla senza compilare, usa GitHub Actions: vedi DISTRIBUZIONE.md
set -e
cd "$(dirname "$0")"

if ! xcrun --find swiftc >/dev/null 2>&1; then
  echo "Servono gli strumenti di sviluppo Apple. Installali con:  xcode-select --install"
  exit 1
fi

APP="build/DNS Pilot.app"
rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/engine"

echo "Compilo DNS Pilot…"
built=""
for arch in arm64 x86_64; do
  if xcrun swiftc -O -parse-as-library -module-name DNSPilot \
       -target "$arch-apple-macos13.0" Sources/*.swift \
       -o "build/DNSPilot-$arch" 2> "build/errori-$arch.txt"; then
    built="$built build/DNSPilot-$arch"
  fi
done

host=$(uname -m)
if ! echo "$built" | grep -q "$host"; then
  cat "build/errori-$host.txt"
  echo
  echo "Compilazione non riuscita: copia gli errori qui sopra e incollali a Claude."
  exit 1
fi

lipo -create $built -output "$APP/Contents/MacOS/DNS Pilot"
cp Info.plist "$APP/Contents/Info.plist"
for lang in en it; do
  mkdir -p "$APP/Contents/Resources/$lang.lproj"
  printf '"CFBundleDisplayName" = "DNS Pilot";\n' > "$APP/Contents/Resources/$lang.lproj/InfoPlist.strings"
done
cp Resources/AppIcon.icns Resources/AppIcon-Light.png Resources/AppIcon-Dark.png Resources/MenuBarIcon.png "$APP/Contents/Resources/"
cp engine/dnspilot engine/dnspilot.conf engine/resolvers.conf "$APP/Contents/Resources/engine/"
chmod 755 "$APP/Contents/Resources/engine/dnspilot"
codesign --force --deep --sign - "$APP" >/dev/null
echo "Fatto: $APP"
echo

# In GitHub Actions (o senza terminale) ci si ferma qui
if [ -n "$CI" ] || [ ! -t 0 ]; then exit 0; fi

printf "Copio DNS Pilot nella cartella Applicazioni e la apro? [S/n] "
read -r answer
case "$answer" in
  n|N) open build ;;
  *)
    osascript -e 'tell application id "it.andreaguida.dnspilot.app" to quit' >/dev/null 2>&1 || true
    sleep 1
    rm -rf "/Applications/DNS Pilot.app"
    ditto "$APP" "/Applications/DNS Pilot.app"
    open "/Applications/DNS Pilot.app"
    echo "DNS Pilot è in Applicazioni: cerca l'aeroplanino nella barra dei menu."
    ;;
esac
