#!/bin/bash
# Builds the helper and launcher, and dist/Audiopsychosis-<version>.zip, ready for Vortex.
# Needs: Go (see helper/go.mod), mingw-w64, zip, and your companion-config.json (see README).
set -euo pipefail
cd "$(dirname "$0")"
version=$(sed -n 's/^\/\* Audiopsychosis \([0-9.]*\) .*/\1/p' launcher/plugin.c)
if [ ! -f companion-config.json ]; then
  echo "companion-config.json is missing: copy companion-config.example.json and put your client ID in it." >&2; exit 1
fi
rm -rf build; mkdir -p build dist
CC=${CC:-x86_64-w64-mingw32-gcc}
(cd helper && CGO_ENABLED=1 GOOS=windows GOARCH=amd64 CC="$CC" go build -trimpath -buildvcs=false -ldflags "-s -w -H windowsgui" -o ../build/Audiopsychosis.exe .)
$CC -shared -O2 -s -static -o build/Audiopsychosis.dll launcher/plugin.c

cp -r mod build/package
cet=build/package/bin/x64/plugins/cyber_engine_tweaks/mods/Audiopsychosis
mkdir -p build/package/red4ext/plugins/Audiopsychosis
cp build/Audiopsychosis.exe companion-config.json ROADMAP.md "$cet/"
cp build/Audiopsychosis.dll build/package/red4ext/plugins/Audiopsychosis/
rm -f "dist/Audiopsychosis-$version.zip"
(cd build/package && zip -qr "../../dist/Audiopsychosis-$version.zip" bin r6 red4ext)
echo "dist/Audiopsychosis-$version.zip"
