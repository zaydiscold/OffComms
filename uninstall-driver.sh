#!/bin/bash
set -euo pipefail
target=/Library/Audio/Plug-Ins/HAL/OffComms.driver
[[ -d "$target" ]] || exit 0
[[ ! -L "$target" && "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$target/Contents/Info.plist")" == wtf.zayd.offcomms.microphone.driver ]]
sudo rm -rf "$target"
echo 'Removed the OffComms driver. Restart your Mac to unload it if it still appears.'
