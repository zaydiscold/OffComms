#!/bin/bash
set -euo pipefail
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
umask 077
stage=$(mktemp -d /private/var/tmp/turnoff.XXXXXXXX)
app=/Applications/TurnOff.app
driver=/Library/Audio/Plug-Ins/HAL/TurnOff.driver
done_install=0
added_app=0
added_driver=0

finish() {
    if [[ $done_install != 1 ]]; then
        if [[ $added_driver == 1 ]]; then mv "$driver" "$stage/rejected.driver"; fi
        if [[ $added_app == 1 ]]; then mv "$app" "$stage/rejected.app"; fi
        if [[ -d "$stage/saved.driver" ]]; then mv "$stage/saved.driver" "$driver"; fi
        if [[ -d "$stage/saved.app" ]]; then mv "$stage/saved.app" "$app"; fi
    fi
    rm -rf "$stage"
}
trap finish EXIT
# Verify the staged bytes against the digest compiled into the signed installer.
cat < "$1" > "$stage/payload.zip"
hash=$(shasum -a 256 "$stage/payload.zip")
[[ ${hash%% *} == "$2" ]] || exit 2
umask 022
ditto -x -k "$stage/payload.zip" "$stage/files"
for item in TurnOff.app TurnOff.driver; do
    codesign --verify --strict "$stage/files/$item"
    chown -R root:wheel "$stage/files/$item"
    chmod -R go-w "$stage/files/$item"
done
for target in "$app" "$driver"; do
    [[ ! -L "$target" ]] || exit 3
    if [[ -e "$target" ]]; then
        [[ -d "$target" && ! -L "$target/Contents" && -f "$target/Contents/Info.plist" ]] || exit 3
        [[ "$(plutil -extract CFBundleName raw "$target/Contents/Info.plist")" == TurnOff ]] || exit 3
    fi
done
if [[ -d "$app" ]]; then mv "$app" "$stage/saved.app"; fi
if [[ -d "$driver" ]]; then mv "$driver" "$stage/saved.driver"; fi
mv "$stage/files/TurnOff.app" "$app"
added_app=1
mv "$stage/files/TurnOff.driver" "$driver"
added_driver=1
codesign --verify --strict "$app"
codesign --verify --strict "$driver"
done_install=1
# The install dialog discloses this interruption before requesting authorization.
killall -TERM coreaudiod || true
