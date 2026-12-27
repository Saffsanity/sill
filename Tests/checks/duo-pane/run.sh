#!/bin/bash
# DuoPane (iOSClient/DuoPane.swift), compiled with DuoPosture and PhonePortraitLayout, whose split, stand-in and tall
# pictures it goes with: the iPhone Duo open flat and upright, after Noah's Duo was left with a small trackpad, a pad that
# moved wrong and a Keyboard button on the picture (2026-12-22): the pane's shape against a Mac whose Virtual Desktop
# follows it through random sequences of Full Screen, bends and turns, the flat pad's stroke, and the keyboard's place
# while UIKit reports the laptop pose's page.
#   Tests/checks/duo-pane/run.sh             compile and run the check
#   Tests/checks/duo-pane/run.sh --mutants   one-line mutants of DuoPane.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
swiftc -O iOSClient/DuoPane.swift iOSClient/DuoPosture.swift iOSClient/PhonePortraitLayout.swift "$here/main.swift" -o "$out/check"
"$out/check"
