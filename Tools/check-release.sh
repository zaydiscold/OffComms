#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
disk=build/TurnOff.dmg
mounted=$(mktemp -d)
trap 'hdiutil detach "$mounted" -quiet || true; rmdir "$mounted" || true' EXIT
hdiutil attach -quiet -readonly -nobrowse -mountpoint "$mounted" "$disk"
[[ "$(readlink "$mounted/Applications")" == /Applications ]]
[[ "$(readlink "$mounted/Audio Drivers")" == /Library/Audio/Plug-Ins/HAL ]]
for item in "$disk" "$mounted/TurnOff.app" "$mounted/TurnOff.driver"; do
    codesign --verify --strict --verbose=2 "$item"
    info=$(codesign --display --verbose=4 "$item" 2>&1)
    grep -q '^Authority=Developer ID Application:' <<<"$info" || { echo "$item needs Developer ID signing" >&2; exit 1; }
    grep -q '^Timestamp=' <<<"$info" || { echo "$item needs a secure timestamp" >&2; exit 1; }
    team=$(sed -n 's/^TeamIdentifier=//p' <<<"$info")
    [[ -n "$team" && "$team" == "${expectedTeam:-$team}" ]] || { echo "Signing team mismatch" >&2; exit 1; }
    expectedTeam=$team
    if [[ "$item" != "$disk" ]]; then
        grep -q '(runtime)' <<<"$info" || { echo "$item needs hardened runtime" >&2; exit 1; }
        binary=$(plutil -extract CFBundleExecutable raw "$item/Contents/Info.plist")
        archs=$(xcrun lipo -archs "$item/Contents/MacOS/$binary")
        [[ " $archs " == *" x86_64 "* && " $archs " == *" arm64 "* ]] || { echo "Missing architecture in $binary" >&2; exit 1; }
        diff -qr "build/$(basename "$item")" "$item"
    fi
done
[[ "$(plutil -extract LSMinimumSystemVersion raw "$mounted/TurnOff.app/Contents/Info.plist")" == 14.2 ]]
cmp turnoff "$mounted/TurnOff.app/Contents/Resources/turnoff"
cmp turnoff "$mounted/TurnOff.app/Contents/Resources/offcomms"
[[ "$(plutil -extract CFBundleIdentifier raw "$mounted/TurnOff.app/Contents/Info.plist")" == wtf.zayd.offcomms ]]
[[ "$(plutil -extract CFBundleIdentifier raw "$mounted/TurnOff.driver/Contents/Info.plist")" == wtf.zayd.offcomms.microphone.driver ]]
if [[ ${1:-} != --before-notary ]]; then
    xcrun stapler validate "$disk"
    spctl --assess --type open --context context:primary-signature --verbose=4 "$disk"
    spctl --assess --type execute --verbose=4 "$mounted/TurnOff.app"
fi
(cd build && shasum -a 256 TurnOff.dmg)
if [[ ${1:-} == --check-cask ]]; then
    version=$(plutil -extract CFBundleShortVersionString raw "$mounted/TurnOff.app/Contents/Info.plist")
    hash=$(shasum -a 256 "$disk" | cut -d' ' -f1)
    grep -Fqx "  version \"$version\"" Casks/turnoff.rb || { echo 'Cask version mismatch' >&2; exit 1; }
    grep -Fqx "  sha256 \"$hash\"" Casks/turnoff.rb || { echo 'Cask checksum mismatch' >&2; exit 1; }
fi
