#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
flags=(-std=c11 -O1 -g -Wall -Wextra -Werror -fsanitize=thread -framework CoreAudio -framework CoreFoundation)
xcrun clang "${flags[@]}" Tests/Driver.c -o "$tmp/threadtest"
xcrun clang "${flags[@]}" -bundle Audio/Driver/OffCommsDriver.c -o "$tmp/threadbundle"
TSAN_OPTIONS=halt_on_error=1 "$tmp/threadtest" "$tmp/threadbundle"
