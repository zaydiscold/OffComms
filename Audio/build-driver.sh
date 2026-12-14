#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
driver=build/TurnOff.driver
rm -rf "$driver"
mkdir -p "$driver/Contents/MacOS"
cp Audio/Driver/Info.plist "$driver/Contents/"
xcrun clang -std=c11 -O2 -Wall -Wextra -Werror -bundle \
    -arch arm64 -arch x86_64 -mmacosx-version-min=14.0 \
    -framework CoreAudio -framework CoreFoundation \
    Audio/Driver/TurnOffDriver.c -o "$driver/Contents/MacOS/TurnOffDriver"
timestamp=--timestamp=none
if [[ ${TURNOFF_RELEASE:-0} == 1 ]]; then
    [[ ${TURNOFF_SIGN_ID:-} == "Developer ID Application:"* ]] || { echo "Choose the full Developer ID Application identity." >&2; exit 1; }
    timestamp=--timestamp
fi
codesign --force --options runtime "$timestamp" --sign "${TURNOFF_SIGN_ID:--}" "$driver"
codesign --verify --strict "$driver"
