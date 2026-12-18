#!/bin/zsh
# Builds the app (tests included), then packs it into build/OmniLens-<version>.dmg with an Applications shortcut.
# Needs create-dmg: brew install create-dmg
set -euo pipefail
cd "${0:A:h}"

./build.sh
version=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Info.plist)
src=build/dmg
rm -rf "$src" "build/OmniLens-$version.dmg"
mkdir -p "$src"
cp -R build/OmniLens.app "$src/"

create-dmg \
  --volname "OmniLens" \
  --volicon build/OmniLens.app/Contents/Resources/AppIcon.icns \
  --window-size 540 360 \
  --icon-size 128 \
  --icon "OmniLens.app" 140 170 \
  --hide-extension "OmniLens.app" \
  --app-drop-link 400 170 \
  "build/OmniLens-$version.dmg" "$src"
echo "built $PWD/build/OmniLens-$version.dmg"
