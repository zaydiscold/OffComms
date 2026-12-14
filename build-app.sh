#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
./Core/build.sh
app="build/TurnOff.app"
rm -rf "$app"
mkdir -p "$app/Contents"/{MacOS,Resources}
icon="$app/Contents/Resources/TurnOff.icns"
if [[ ! -f "$icon" || ! -f build/TurnOff.iconset/icon_128x128.png || Tools/Icon.swift -nt "$icon" ]]; then
    mkdir -p build/TurnOff.iconset
    xcrun swift Tools/Icon.swift build/TurnOff.iconset
    iconutil -c icns build/TurnOff.iconset -o "$icon"
fi
cp build/TurnOff.iconset/icon_128x128.png "$app/Contents/Resources/Tile.png"
cp Info.plist "$app/Contents/"
cp Audio/THIRD-PARTY.txt "$app/Contents/Resources/"
cp LICENSE turnoff "$app/Contents/Resources/"
cp turnoff "$app/Contents/Resources/offcomms"
architectures=("$(uname -m)")
if [[ ${TURNOFF_RELEASE:-0} == 1 ]]; then architectures=(arm64 x86_64); fi
slices=()
for arch in "${architectures[@]}"; do
    xcrun swiftc -import-objc-header Core/Status.h build/libstatus.a -parse-as-library -target "$arch-apple-macosx14.2" -swift-version 5 -warnings-as-errors -O -whole-module-optimization App/*.swift Audio/*.swift -o "build/TurnOff-$arch"
    slices+=("build/TurnOff-$arch")
done
xcrun lipo -create "${slices[@]}" -output "$app/Contents/MacOS/TurnOff"
timestamp=--timestamp=none
if [[ ${TURNOFF_RELEASE:-0} == 1 ]]; then
    [[ ${TURNOFF_SIGN_ID:-} == "Developer ID Application:"* ]] || { echo "Choose the full Developer ID Application identity." >&2; exit 1; }
    timestamp=--timestamp
fi
codesign --force --options runtime "$timestamp" --entitlements TurnOff.entitlements --sign "${TURNOFF_SIGN_ID:--}" "$app"
codesign --verify --strict "$app"
