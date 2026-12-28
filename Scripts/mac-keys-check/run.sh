#!/bin/bash
# The loopback gate of the keys the Mac does itself (kind 67, live.py): synthetic SillHosts on 127.0.0.1 alone, one after the other,
# whose keys only say what they were asked (RecordedMacKeys); about 40 s. Needs `swift build -c release` first and a python3 with
# TLS 1.3. Heavy: inside the heavy lock.
#   Scripts/mac-keys-check/run.sh [case …]
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../.." && pwd)"
python=/usr/local/bin/python3; [ -x "$python" ] || python=python3
"$python" "$here/live.py" "$root/.build/mac-keys-check/$(date +%Y%m%d-%H%M%S)" "$@"
