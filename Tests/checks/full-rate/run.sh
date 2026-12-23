#!/bin/bash
# Every animation and move of Sill's on the iPhone and iPad at the screen's full rate (Noah, 2026-12-23; docs/full-rate-plan.md):
# main.swift, when the screen is asked (FullRatePolicy, beside FramePace's own ask), the curves (FullRateAnimation) compared with
# SwiftUI's and drawn by it in a window that is never shown, the pace of the style round the camera (CameraCorner); rules.py, the
# app's text: no animation, layer, link or sheet in iOSClient/ that this does not reach.
#   Tests/checks/full-rate/run.sh             compile and run the check
#   Tests/checks/full-rate/run.sh --mutants   one-line mutants of the files it reads; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
python3 "$here/rules.py" "$root/iOSClient"
python3 "$here/../module.py" "$name" "$root" "$out/check"
"$out/check"
