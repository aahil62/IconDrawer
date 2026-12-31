#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
destination="${1:-$PWD/build}"
mkdir -p "$destination"
temporary=$(mktemp -d)
trap 'rm -rf "$temporary"' EXIT
app="$temporary/IconDrawer.app"
mkdir -p "$app/Contents/MacOS"
icons="$temporary/IconDrawer.iconset"
mkdir -p "$icons" "$app/Contents/Resources"
for size in 16 32 128 256 512; do
  sips -z "$size" "$size" IconDrawer.png --out "$icons/icon_${size}x${size}.png" >/dev/null
  double=$((size * 2))
  sips -z "$double" "$double" IconDrawer.png --out "$icons/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$icons" -o "$app/Contents/Resources/IconDrawer.icns"
cp Info.plist "$app/Contents/"
export MACOSX_DEPLOYMENT_TARGET=27.0
xcrun swiftc -swift-version 6 $(ls Sources/*.swift | grep -v /main.swift) Tests/main.swift -o "$temporary/check"
"$temporary/check"
xcrun swiftc -swift-version 6 -O Sources/*.swift -o "$app/Contents/MacOS/IconDrawer"
codesign --force --options runtime --sign - "$app"
codesign --verify --strict "$app"
ditto --norsrc --noextattr "$app" "$destination/IconDrawer.app"
echo "Built $destination/IconDrawer.app"
