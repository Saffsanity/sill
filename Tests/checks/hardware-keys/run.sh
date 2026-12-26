#!/bin/bash
# HardwareKeyMap (iOSClient/HardwareKeyMap.swift), issues #549 and #482: what this device's hardware keyboard means to the
# Mac where iPadOS keeps a key for itself: ⌥ as ⌘, Caps Lock as the Mac's input source switch or the Hyper key. A keyboard
# goes through the overlay's own path (HardwareKeyMap, then ForwardedKeys) into the Mac's KeyStrokes; then when the Mac
# follows the iPad's keyboard (InputSourceFollow), the words, and 4,000 random sessions.
#   Tests/checks/hardware-keys/run.sh             compile and run the check
#   Tests/checks/hardware-keys/run.sh --mutants   one-line mutants of HardwareKeyMap.swift and ForwardedKeys.hyper; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
