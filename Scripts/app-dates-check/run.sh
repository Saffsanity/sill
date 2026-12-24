#!/bin/bash
# The loopback gate of the Apps list's sorts by date (kind 63, gate.py): one synthetic SillHost on 127.0.0.1 alone (software
# encoder, no router, no screen), under 20 s. Needs `swift build -c release` first. Heavy: inside the heavy lock.
#   Scripts/app-dates-check/run.sh
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../.." && pwd)"
python3 "$here/gate.py" "$root" "$root/.build/app-dates-check/$(date +%Y%m%d-%H%M%S)"
