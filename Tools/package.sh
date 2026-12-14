#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
: "${TURNOFF_SIGN_ID:?Choose a Developer ID Application signing identity}"
export TURNOFF_RELEASE=1
./Audio/build-driver.sh
./build-app.sh
xcrun swift Tools/InstallerArt.swift
rm -f build/TurnOff.dmg
uvx --from dmgbuild==2.0.0 dmgbuild -s Tools/dmg.py TurnOff build/TurnOff.dmg
codesign --force --timestamp --sign "$TURNOFF_SIGN_ID" build/TurnOff.dmg
Tools/check-release.sh --before-notary
