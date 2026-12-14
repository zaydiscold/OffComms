#!/bin/bash
# Read the running Hex status without starting or stopping a recording.
set -euo pipefail
cd "$(dirname "$0")/.."
./Core/build.sh
swiftc -O -whole-module-optimization -import-objc-header Core/Status.h build/libstatus.a -parse-as-library App/Hex.swift Tests/StatusCost.swift -o build/status-cost
build/status-cost
