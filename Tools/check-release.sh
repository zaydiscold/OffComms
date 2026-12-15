#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
zip=${1:-build/TurnOff.zip}
ditto -x -k "$zip" "$tmp"
[[ "$(ls -A "$tmp")" == 'Install TurnOff.app' ]]
installer="$tmp/Install TurnOff.app"
"$installer/Contents/MacOS/InstallTurnOff" --verify
xcrun stapler validate "$installer"
ditto -x -k "$installer/Contents/Resources/TurnOff.zip" "$tmp/files"
app="$tmp/files/TurnOff.app"
driver="$tmp/files/TurnOff.driver"
for bundle in "$installer" "$app" "$driver"; do
    codesign --verify --strict "$bundle"
    info=$(codesign -dv --verbose=4 "$bundle" 2>&1)
    grep -q '^Authority=Developer ID Application:' <<<"$info"
    grep -q '^Timestamp=' <<<"$info"
    grep -q '(runtime)' <<<"$info"
    team=$(sed -n 's/^TeamIdentifier=//p' <<<"$info")
    [[ -n "$team" && "$team" == "${expectedTeam:-$team}" ]]
    expectedTeam=$team
    binary=$(plutil -extract CFBundleExecutable raw "$bundle/Contents/Info.plist")
    archs=$(xcrun lipo -archs "$bundle/Contents/MacOS/$binary")
    [[ " $archs " == *" x86_64 "* && " $archs " == *" arm64 "* ]]
done
spctl --assess --type execute --verbose=4 "$installer"
spctl --assess --type execute --verbose=4 "$app"
[[ "$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")" == wtf.zayd.turnoff ]]
[[ "$(plutil -extract CFBundleIdentifier raw "$driver/Contents/Info.plist")" == wtf.zayd.turnoff.microphone.driver ]]
[[ "$(plutil -extract LSMinimumSystemVersion raw "$app/Contents/Info.plist")" == 14.2 ]]
cmp turnoff "$app/Contents/Resources/turnoff"
version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
hash=$(shasum -a 256 "$zip" | cut -d' ' -f1)
grep -Fqx "  version \"$version\"" Casks/turnoff.rb || { echo 'Cask version mismatch' >&2; exit 1; }
grep -Fqx "  sha256 \"$hash\"" Casks/turnoff.rb || { echo 'Cask checksum mismatch' >&2; exit 1; }
echo "Verified TurnOff $version ($hash)"
