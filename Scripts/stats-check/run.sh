#!/bin/bash
# Stats for Nerds' loopback gate (docs/stats-plan.md, gate.py): kind 58 only to a device that said it takes it and
# asked, a stop ends it, an older device and one that never said it get none. One synthetic SillHost on 127.0.0.1 alone
# (software encoder, no router, no screen), under a minute. Needs `swift build -c release` first. Heavy: inside the
# heavy lock.
#   Scripts/stats-check/run.sh
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../.." && pwd)"
python3 "$here/gate.py" "$root" "$root/.build/stats-check/$(date +%Y%m%d-%H%M%S)"
