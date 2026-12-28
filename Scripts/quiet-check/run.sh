#!/bin/bash
# What the Mac no longer sends (docs/audio-plan.md, "Silence is not sent"; kind 65, DeviceTakes), and when it no longer captures
# the sound (AudioIdle), on loopback: gate.py. Four synthetic SillHosts one after the other, on 127.0.0.1 alone (software
# encoder, no router, no screen), under a minute each. Needs `swift build -c release` first. Heavy: inside the heavy lock.
#   Scripts/quiet-check/run.sh
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../.." && pwd)"
python3 "$here/gate.py" "$root" "$root/.build/quiet-check/$(date +%Y%m%d-%H%M%S)"
