#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
: "${OFFCOMMS_SIGN_ID:?Choose a Developer ID Application signing identity}"
export OFFCOMMS_RELEASE=1
./Audio/build-driver.sh
./build-app.sh
xcrun swift Tools/InstallerArt.swift
rm -f build/OffComms.dmg
uvx --from dmgbuild==2.0.0 dmgbuild -s Tools/dmg.py OffComms build/OffComms.dmg
codesign --force --timestamp --sign "$OFFCOMMS_SIGN_ID" build/OffComms.dmg
Tools/check-release.sh --before-notary
