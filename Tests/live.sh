#!/bin/bash
# Only run after installing the driver. Do not join a call during this test.
set -euo pipefail
cd "$(dirname "$0")/.."
./Core/build.sh
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cat >"$tmp/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>wtf.zayd.offcomms.live-test</string>
<key>NSMicrophoneUsageDescription</key><string>Read synthetic test tones from the OffComms virtual microphone.</string>
</dict></plist>
PLIST
args=()
case "${1:-live}" in
  live) files=(Tests/Live.swift) ;;
  integration) files=(Tests/Integration.swift App/{Monitor,Discovery,Inputs,Hex,Decision,Profiles}.swift) ;;
  active)
    files=(Tests/Active.swift App/{Monitor,Discovery,Inputs,Hex,Decision,Profiles}.swift)
    app="$tmp/Reader.app"
    mkdir -p "$app/Contents/MacOS"
    sed 's/offcomms.live-test/offcomms.test-reader/;s|</dict>|<key>CFBundleExecutable</key><string>Reader</string><key>CFBundlePackageType</key><string>APPL</string></dict>|' "$tmp/Info.plist" > "$app/Contents/Info.plist"
    xcrun clang -std=c11 -O2 -Wall -Wextra -Werror -framework CoreAudio -framework CoreFoundation Tests/Reader.c -o "$app/Contents/MacOS/Reader"
    codesign --force -s - --timestamp=none "$app"
    args=("$app/Contents/MacOS/Reader")
    ;;
  *) echo "Usage: $0 [live|integration|active]" >&2; exit 2 ;;
esac
xcrun swiftc -import-objc-header Core/Status.h build/libstatus.a -swift-version 5 -O -parse-as-library Audio/*.swift Tests/Probe.swift "${files[@]}" \
  -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __info_plist -Xlinker "$tmp/Info.plist" -o "$tmp/live"
if [[ ${#args[@]} -gt 0 ]]; then "$tmp/live" "${args[@]}"; else "$tmp/live"; fi
