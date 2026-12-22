#!/bin/bash
# What an app that uses Sill Camera gets, picture by picture (Sources/CameraFeed, docs/camera-plan.md §24): Sill's words and
# a device's recorded pictures through both ends' own code (CameraFit, CameraSamples, CameraWords, CameraFeedEngine) to a
# stand-in app, without CoreMediaIO. VideoToolbox's software decoder reads Scripts/camera/fixture-640x360.bin; no camera, no
# extension, no encoder.
# Compiled with the files in module.txt as one module (../module.py).
#   Tests/checks/camera-picture/run.sh             compile and run the check
#   Tests/checks/camera-picture/run.sh --mutants   one-line mutants of the files; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
