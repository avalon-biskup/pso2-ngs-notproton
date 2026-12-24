#!/bin/sh
# Builds "PSO2 NGS Setup.app" in dist/
set -eu
cd "$(dirname "$0")"
swift build -c release --product PSO2Setup
app="dist/PSO2 NGS Setup.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" .build/icon.iconset
cp "$(swift build -c release --show-bin-path)/PSO2Setup" "$app/Contents/MacOS/"
cp Info.plist "$app/Contents/"
swift icon.swift .build/icon.iconset
iconutil -c icns .build/icon.iconset -o "$app/Contents/Resources/AppIcon.icns"
codesign --force --options runtime --sign "${SIGN_IDENTITY:--}" "$app"
echo "Built $PWD/$app"
