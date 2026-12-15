#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
./Tools/package.sh --local
open "build/Install TurnOff.app"
