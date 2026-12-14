#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
./Core/build.sh
app="build/OffComms.app"
rm -rf "$app"
mkdir -p "$app/Contents"/{MacOS,Resources}
icon="$app/Contents/Resources/OffComms.icns"
if [[ ! -f "$icon" || ! -f build/OffComms.iconset/icon_128x128.png || Tools/Icon.swift -nt "$icon" ]]; then
    mkdir -p build/OffComms.iconset
    xcrun swift Tools/Icon.swift build/OffComms.iconset
    iconutil -c icns build/OffComms.iconset -o "$icon"
fi
cp build/OffComms.iconset/icon_128x128.png "$app/Contents/Resources/Tile.png"
cp Info.plist "$app/Contents/"
cp Audio/THIRD-PARTY.txt "$app/Contents/Resources/"
cp LICENSE offcomms "$app/Contents/Resources/"
architectures=("$(uname -m)")
if [[ ${OFFCOMMS_RELEASE:-0} == 1 ]]; then architectures=(arm64 x86_64); fi
slices=()
for arch in "${architectures[@]}"; do
    xcrun swiftc -import-objc-header Core/Status.h build/libstatus.a -parse-as-library -target "$arch-apple-macosx14.2" -swift-version 5 -warnings-as-errors -O -whole-module-optimization App/*.swift Audio/*.swift -o "build/OffComms-$arch"
    slices+=("build/OffComms-$arch")
done
xcrun lipo -create "${slices[@]}" -output "$app/Contents/MacOS/OffComms"
timestamp=--timestamp=none
if [[ ${OFFCOMMS_RELEASE:-0} == 1 ]]; then
    [[ ${OFFCOMMS_SIGN_ID:-} == "Developer ID Application:"* ]] || { echo "Choose the full Developer ID Application identity." >&2; exit 1; }
    timestamp=--timestamp
fi
codesign --force --options runtime "$timestamp" --entitlements OffComms.entitlements --sign "${OFFCOMMS_SIGN_ID:--}" "$app"
codesign --verify --strict "$app"
