#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export TEST_ROOT="$tmp"
ditto -x -k build/TurnOff.zip "$tmp"
installer="$tmp/Install TurnOff.app"
"$installer/Contents/MacOS/InstallTurnOff" --verify
archive="$installer/Contents/Resources/TurnOff.zip"
digest=$(shasum -a 256 "$archive" | cut -d' ' -f1)
mkdir "$tmp/Applications" "$tmp/HAL"
sed -e 's|^app=.*|app="$TEST_ROOT/Applications/TurnOff.app"|' \
    -e 's|^driver=.*|driver="$TEST_ROOT/HAL/TurnOff.driver"|' \
    -e 's|^stage=.*|stage=$(mktemp -d "$TEST_ROOT/stage.XXXXXX")|' \
    -e '/^    chown /d' -e 's|^killall .*|touch "$TEST_ROOT/restarted"|' Tools/install.sh >"$tmp/test.sh"
! grep -Eq 'killall|/Library/|^app=/|^driver=/|chown' "$tmp/test.sh" || exit 1
test_install() { /bin/bash "$tmp/test.sh" "$archive" "$1"; }
if test_install bad; then exit 1; fi
[[ ! -e "$tmp/restarted" && -z "$(ls -A "$tmp/HAL")" ]]
test_install "$digest"
app="$tmp/Applications/TurnOff.app"
driver="$tmp/HAL/TurnOff.driver"
[[ -f "$tmp/restarted" && -d "$app" && -d "$driver" ]]
rm "$tmp/restarted"
touch "$app/marker" "$driver/marker"
sed '/^added_app=1$/a\
exit 41
' "$tmp/test.sh" > "$tmp/broken.sh"
result=0
/bin/bash "$tmp/broken.sh" "$archive" "$digest" || result=$?
[[ $result == 41 && -f "$app/marker" && -f "$driver/marker" && ! -e "$tmp/restarted" ]]
test_install "$digest"
[[ ! -f "$app/marker" && ! -f "$driver/marker" && -f "$tmp/restarted" ]]
echo 'PASS installer integrity check, clean install, rollback and reinstall'
