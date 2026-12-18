#!/bin/zsh
# Builds build/OmniLens.app: release binary, Info.plist, app icon, ad-hoc signature.
set -euo pipefail
cd "${0:A:h}"

swift test
swift build -c release

app=build/OmniLens.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/OmniLens" "$app/Contents/MacOS/OmniLens"
cp Info.plist "$app/Contents/Info.plist"

icons=build/AppIcon.iconset
rm -rf "$icons"
mkdir -p "$icons"
swift tools/make-icon.swift build/icon-1024.png
for s in 16 32 128 256 512; do
  sips -z $s $s build/icon-1024.png --out "$icons/icon_${s}x${s}.png" >/dev/null
  sips -z $((s * 2)) $((s * 2)) build/icon-1024.png --out "$icons/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$icons" -o "$app/Contents/Resources/AppIcon.icns"

codesign --force --sign - "$app"
echo "built $PWD/$app"
