#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
./Core/build.sh
mkdir -p build
swiftc -import-objc-header Core/Status.h build/libstatus.a -swift-version 5 -O -parse-as-library App/{Monitor,Discovery,Inputs,Hex,Decision,Profiles}.swift Tests/MonitorCLI.swift -o build/monitor-test
build/monitor-test
