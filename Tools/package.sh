#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ ${1:-} == --local ]]; then
    export TURNOFF_RELEASE=0
    arches=("$(uname -m)")
    sign=(--sign - --timestamp=none)
else
    : "${TURNOFF_SIGN_ID:?Choose your Developer ID Application signing identity}"
    export TURNOFF_RELEASE=1
    arches=(arm64 x86_64)
    sign=(--sign "$TURNOFF_SIGN_ID" --timestamp)
fi
if [[ ${1:-} != --wrap ]]; then
    ./Audio/build-driver.sh
    ./build-app.sh
fi
app="build/Install TurnOff.app"
rm -rf "$app" build/payload
mkdir -p "$app/Contents"/{Resources,MacOS} build/payload
cp build/TurnOff.app/Contents/Resources/TurnOff.icns "$app/Contents/Resources/"
for item in TurnOff.app TurnOff.driver; do
    codesign --verify --strict "build/$item"
    ditto "build/$item" "build/payload/$item"
done
archive="$app/Contents/Resources/TurnOff.zip"
ditto -c -k --norsrc build/payload "$archive"
digest=$(shasum -a 256 "$archive" | cut -d' ' -f1)
{
    echo "let payloadDigest = \"$digest\""
    echo 'let installScript = #"""'
    cat Tools/install.sh
    echo '"""#'
} > build/InstallPayload.swift
cp Info.plist "$app/Contents/Info.plist"
plist="$app/Contents/Info.plist"
plutil -replace CFBundleIdentifier -string wtf.zayd.turnoff.installer "$plist"
plutil -replace CFBundleName -string 'Install TurnOff' "$plist"
plutil -replace CFBundleExecutable -string InstallTurnOff "$plist"
for key in LSUIElement NSMicrophoneUsageDescription NSAudioCaptureUsageDescription NSAppTransportSecurity; do plutil -remove "$key" "$plist"; done
slices=()
for arch in "${arches[@]}"; do
    xcrun swiftc -target "$arch-apple-macosx14.2" -parse-as-library -warnings-as-errors -O Tools/Install.swift build/InstallPayload.swift -o "build/setup-$arch"
    slices+=("build/setup-$arch")
done
xcrun lipo -create "${slices[@]}" -output "$app/Contents/MacOS/InstallTurnOff"
codesign --force --options runtime "${sign[@]}" "$app"
"$app/Contents/MacOS/InstallTurnOff" --verify
ditto -c -k --keepParent --norsrc "$app" build/TurnOff.zip
