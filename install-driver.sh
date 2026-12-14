#!/bin/bash
# Installs only OffComms. No default input changes or forced audio restarts.
set -euo pipefail
cd "$(dirname "$0")"
source_driver=build/OffComms.driver
target=/Library/Audio/Plug-Ins/HAL/OffComms.driver
if [[ -e "$target" ]]; then
    if diff -qr "$source_driver" "$target" >/dev/null; then echo 'Driver already installed.'; exit 0; fi
    echo "A different OffComms driver exists. Remove it with uninstall-driver.sh before updating." >&2
    exit 1
fi
codesign --verify --strict "$source_driver"
[[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$source_driver/Contents/Info.plist")" == wtf.zayd.offcomms.microphone.driver ]]
stage="$(sudo mktemp -d /Library/Audio/Plug-Ins/.offcomms.XXXXXX)"
trap 'sudo rm -rf "$stage"' EXIT
sudo ditto "$source_driver" "$stage/OffComms.driver"
sudo chown -R root:wheel "$stage/OffComms.driver"
sudo chmod -R go-w "$stage/OffComms.driver"
sudo codesign --verify --strict "$stage/OffComms.driver"
sudo mv "$stage/OffComms.driver" "$target"
echo 'Installed OffComms. If unavailable, restart your Mac when convenient.'
