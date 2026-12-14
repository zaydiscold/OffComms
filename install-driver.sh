#!/bin/bash
# Installs only TurnOff. No default input changes or forced audio restarts.
set -euo pipefail
cd "$(dirname "$0")"
source_driver=build/TurnOff.driver
target=/Library/Audio/Plug-Ins/HAL/TurnOff.driver
if [[ -e /Library/Audio/Plug-Ins/HAL/OffComms.driver ]]; then
    echo 'Move OffComms.driver out of the HAL folder before installing TurnOff. Both use the same microphone ID.' >&2
    exit 1
fi
if [[ -e "$target" ]]; then
    if diff -qr "$source_driver" "$target" >/dev/null; then echo 'Driver already installed.'; exit 0; fi
    echo "A different TurnOff driver exists. Remove it with uninstall-driver.sh before updating." >&2
    exit 1
fi
codesign --verify --strict "$source_driver"
[[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$source_driver/Contents/Info.plist")" == wtf.zayd.offcomms.microphone.driver ]]
stage="$(sudo mktemp -d /Library/Audio/Plug-Ins/.turnoff.XXXXXX)"
trap 'sudo rm -rf "$stage"' EXIT
sudo ditto "$source_driver" "$stage/TurnOff.driver"
sudo chown -R root:wheel "$stage/TurnOff.driver"
sudo chmod -R go-w "$stage/TurnOff.driver"
sudo codesign --verify --strict "$stage/TurnOff.driver"
sudo mv "$stage/TurnOff.driver" "$target"
echo 'Installed TurnOff. If unavailable, restart your Mac when convenient.'
