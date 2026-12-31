#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
repo=${1:?Pass the GitHub owner/repository}
zip=${2:?Pass the final notarized ZIP}
[[ "$repo" =~ ^[a-zA-Z0-9_-]+/[a-zA-Z0-9_.-]+$ ]] || exit 2
version=$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)
file="IconDrawer-$version-arm64.zip"
[[ "$(basename "$zip")" == "$file" && -s "$zip" ]] || exit 2
hash=$(shasum -a 256 "$zip" | cut -d ' ' -f 1)
cat <<CASK
cask "icondrawer" do
  version "$version"
  sha256 "$hash"

  url "https://github.com/$repo/releases/download/v#{version}/IconDrawer-#{version}-arm64.zip"
  name "IconDrawer"
  desc "Temporarily reveal selected menu bar apps"
  homepage "https://github.com/$repo"

  depends_on arch: :arm64
  depends_on macos: :golden_gate

  app "IconDrawer.app"
end
CASK
