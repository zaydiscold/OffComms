#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
tmp=$(mktemp -d build/rust.XXXXXX)
trap 'rm -rf "$tmp"' EXIT
compile() {
    MACOSX_DEPLOYMENT_TARGET=14.2 rustc --edition=2021 -Dwarnings -C opt-level=3 -C panic=abort --crate-type=staticlib Core/status.rs "$@"
}
if [[ ${OFFCOMMS_RELEASE:-0} == 1 ]]; then
    for target in aarch64 x86_64; do
        compile --target "$target-apple-darwin" -o "$tmp/$target.a"
    done
    xcrun lipo -create "$tmp/aarch64.a" "$tmp/x86_64.a" -output "$tmp/libstatus.a"
else
    compile -o "$tmp/libstatus.a"
fi
mv "$tmp/libstatus.a" build/libstatus.a
