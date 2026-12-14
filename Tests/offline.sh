#!/bin/bash
# No installation, physical input, microphone permission or call required.
set -euo pipefail
cd "$(dirname "$0")/.."
./Core/build.sh
./Tests/commands.sh
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
xcrun clang -std=c11 -O2 -fblocks -Werror -c Tests/DemandHAL.c -o "$tmp/demand.o"
xcrun swiftc -O -warnings-as-errors -parse-as-library -import-objc-header Tests/DemandHAL.h "$tmp/demand.o" Audio/{Gate,AudioBridge}.swift Tests/Demand.swift -o "$tmp/demand"
"$tmp/demand"
xcrun swiftc -O -warnings-as-errors -parse-as-library App/{Profiles,Discovery}.swift Tests/DiscoveryTests.swift -o "$tmp/discovery"
"$tmp/discovery"
rustc --edition=2021 --test Core/status.rs -o "$tmp/transport"
"$tmp/transport"
xcrun clang -std=c11 -O2 -Wall -Wextra -Werror -framework CoreAudio -framework CoreFoundation Tests/Driver.c -o "$tmp/driver-test"
xcrun clang -std=c11 -O2 -Wall -Wextra -Werror -bundle -framework CoreAudio -framework CoreFoundation Audio/Driver/OffCommsDriver.c -o "$tmp/driver"
"$tmp/driver-test" "$tmp/driver"
xcrun swiftc -whole-module-optimization -swift-version 5 -O -parse-as-library Audio/*.swift App/Profiles.swift App/Decision.swift Tests/Behavior.swift -o "$tmp/behavior"
"$tmp/behavior"
xcrun swiftc -whole-module-optimization -swift-version 5 -O -parse-as-library Audio/Gate.swift Tests/Budget.swift -o "$tmp/budget"
"$tmp/budget"
xcrun swiftc -whole-module-optimization -import-objc-header Core/Status.h build/libstatus.a -swift-version 5 -warnings-as-errors -O -parse-as-library App/{Placement,Profiles,Hex,Decision,Monitor,Discovery,Inputs}.swift Audio/Gate.swift Tests/Feedback.swift -o "$tmp/feedback"
"$tmp/feedback"
xcrun swiftc -whole-module-optimization -swift-version 5 -warnings-as-errors -O -parse-as-library App/{Profiles,Speakers,Playback,NativeMute,Discovery,Inputs}.swift Tests/Options.swift -o "$tmp/options"
"$tmp/options"
