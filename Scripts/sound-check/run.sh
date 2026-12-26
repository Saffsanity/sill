#!/bin/bash
# A sound start that macOS never answers must not cost the picture (issue #706), on loopback: gate.py.
# Four synthetic SillHosts one after the other, on 127.0.0.1 alone (software encoder, no router, no screen; the test tone,
# never the Mac's sound), under half a minute each. Needs `swift build -c release` first. Heavy: inside the heavy lock.
#   Scripts/sound-check/run.sh
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../.." && pwd)"
python3 "$here/gate.py" "$root" "$root/.build/sound-check/$(date +%Y%m%d-%H%M%S)"
