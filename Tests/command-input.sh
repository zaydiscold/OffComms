#!/bin/bash
# Requires the installed OffComms device. The reader discards every buffer.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
xcrun clang -framework CoreAudio -framework CoreFoundation Tests/Reader.c -o "$tmp/offcomms-reader"
xcrun swiftc -warnings-as-errors -parse-as-library App/{Profiles,Discovery,Inputs}.swift Tests/CommandInput.swift -o "$tmp/check"
"$tmp/check" "$tmp/offcomms-reader"
