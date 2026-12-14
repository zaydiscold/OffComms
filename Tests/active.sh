#!/bin/bash
# Opt-in test of a second real Core Audio client, limited to the virtual input.
set -euo pipefail
exec "$(dirname "$0")/live.sh" active
