#!/bin/bash
# Creates local artifacts only. --notarize sends a signed ZIP to Apple for review.
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ ${1:-} != --notarize || $# != 2 ]]; then
  echo 'Usage: bash scripts/release.sh --notarize OWNER/REPO' >&2
  exit 2
fi
[[ "$2" =~ ^[a-zA-Z0-9_-]+/[a-zA-Z0-9_.-]+$ ]] || exit 2
: "${SIGN_IDENTITY:?Set SIGN_IDENTITY to a Developer ID Application identity}"
: "${NOTARY_PROFILE:?Set NOTARY_PROFILE to a notarytool Keychain profile name}"
[[ "$SIGN_IDENTITY" == "Developer ID Application: "* ]] || exit 2
[[ "$(uname -m)" == arm64 ]] || exit 2
security find-identity -v -p codesigning | grep -F "\"$SIGN_IDENTITY\"" >/dev/null
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
version=$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)
name="IconDrawer-$version-arm64.zip"
app="$stage/IconDrawer.app"
bash build.sh "$stage"
codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$app"
codesign --verify --strict --deep "$app"
ditto -c -k --keepParent "$app" "$stage/upload.zip"
xcrun notarytool submit "$stage/upload.zip" --keychain-profile "$NOTARY_PROFILE" --wait --output-format json > "$stage/result.json"
cat "$stage/result.json"
[[ "$(plutil -extract status raw "$stage/result.json")" == Accepted ]] || exit 1
xcrun stapler staple "$app"
xcrun stapler validate "$app"
spctl --assess --type execute --verbose "$app"
ditto -c -k --keepParent "$app" "$stage/$name"
ditto -x -k "$stage/$name" "$stage/verify"
codesign --verify --strict --deep "$stage/verify/IconDrawer.app"
xcrun stapler validate "$stage/verify/IconDrawer.app"
bash scripts/cask.sh "$2" "$stage/$name" > "$stage/icondrawer.rb"
ruby -c "$stage/icondrawer.rb"
mkdir -p dist
cp "$stage/$name" "$stage/icondrawer.rb" dist/
(cd dist && shasum -a 256 "$name" > "$name.sha256")
