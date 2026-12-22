#!/bin/bash
# Sill Camera's look at the program that asks to feed it (CameraFeedLook, docs/camera-plan.md §23), on programs of the
# check's own: a genuine app, a stranger's, and a stranger's with the genuine one put in its place after it started, in
# every way that gave the old check (the file at the program's path) the wrong answer; outside a sandbox and inside one
# with a camera extension's own process rules, with and without the read pass. Nothing of Sill's, no camera, no extension.
# Compiled with the files in module.txt as one module (../module.py).
#   Tests/checks/camera-look/run.sh             compile and run the check
#   Tests/checks/camera-look/run.sh --mutants   one-line mutants of CameraFeedLook.swift and CameraFeedPass.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
