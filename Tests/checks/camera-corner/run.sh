#!/bin/bash
# CameraCorner (iOSClient/CameraCorner.swift; the iPhone Duo's cover, closed: a style around its camera), the Mac's
# battery on the wire (Sources/StreamProtocol/MacBattery.swift, WindowList.macBattery) and the host's battery watch
# (Sources/SillHost/MacBatteryWatch.swift): which styles are offered when, what shows and what a swipe steps to, when
# they move, where they are drawn from what iOS reports, their shapes clear of the lens, the battery's colours, and the
# wire's round trip. Compiled with the files in module.txt as one module.
#   Tests/checks/camera-corner/run.sh             compile and run the check
#   Tests/checks/camera-corner/run.sh --mutants   one-line mutants of the three files; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
