#!/bin/bash
# Harness photos of a commit (and a baseline, compared pixel by pixel) on one of the agents' own simulators,
# one build per commit, inside the heavy lock: Scripts/harness-photos/photos.py says it all.
#   Scripts/harness-photos.sh CASES [--commit REV] [--baseline REV] [--repo DIR] [--sheet]
#                                  [--device duo|ipad-mini|ipad-pro|iphone]
#   Scripts/harness-photos.sh --sweep [quick|full|languages] [--accept]   every device and pose: what changed, what looks wrong
#   Scripts/harness-photos.sh --help
exec python3 "$(cd "$(dirname "$0")" && pwd)/harness-photos/photos.py" "$@"
