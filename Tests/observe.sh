#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
./Core/build.sh
mkdir -p build
swiftc -import-objc-header Core/Status.h build/libstatus.a -swift-version 5 -parse-as-library -O App/{Profiles,Discovery,Inputs,Hex}.swift Tests/{Probe,Observe}.swift -o build/observe
exec build/observe "${1:-20}"
