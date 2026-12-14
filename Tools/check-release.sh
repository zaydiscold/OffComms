#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
disk=build/OffComms.dmg
mounted=$(mktemp -d)
trap 'hdiutil detach "$mounted" -quiet || true; rmdir "$mounted" || true' EXIT
hdiutil attach -quiet -readonly -nobrowse -mountpoint "$mounted" "$disk"
[[ "$(readlink "$mounted/Applications")" == /Applications ]]
[[ "$(readlink "$mounted/Audio Drivers")" == /Library/Audio/Plug-Ins/HAL ]]
for item in "$disk" "$mounted/OffComms.app" "$mounted/OffComms.driver"; do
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
[[ "$(plutil -extract LSMinimumSystemVersion raw "$mounted/OffComms.app/Contents/Info.plist")" == 14.2 ]]
cmp offcomms "$mounted/OffComms.app/Contents/Resources/offcomms"
if [[ ${1:-} != --before-notary ]]; then
    xcrun stapler validate "$disk"
    spctl --assess --type open --context context:primary-signature --verbose=4 "$disk"
    spctl --assess --type execute --verbose=4 "$mounted/OffComms.app"
fi
(cd build && shasum -a 256 OffComms.dmg)
