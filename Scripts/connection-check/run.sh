#!/bin/bash
# Connection Test's loopback gate (docs/connection-test-plan.md, gate.py): kind 62 between a device and the Mac. Synthetic
# SillHosts on 127.0.0.1 alone (software encoder, no router, no screen), each under a minute. Needs `swift build -c release`
# first. Heavy: inside the heavy lock.
#   Scripts/connection-check/run.sh
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../.." && pwd)"
python3 "$here/gate.py" "$root" "$root/.build/connection-check/$(date +%Y%m%d-%H%M%S)"
