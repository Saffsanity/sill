#!/bin/bash
# The menu bar icon that matches the app icon picked on an iPhone or iPad (issue #495): MenuBarIcon and DeviceIcons
# (Sources/SillMenuBar/MenuBarIcon.swift: which drawing shows, what each paired device said, Settings' words), the names on
# the wire (AppIconName, Sources/StreamProtocol/Compatibility.swift), what one connection says of it (DeviceIconWatch,
# Sources/SillHost), and the drawings themselves (StatusGlyph), each icon in each state drawn at 1x and 2x and judged by
# its pixels; the list held to the device's own (AppIconChoice, iOSClient).
# Compiled with the files in module.txt as one module.
#   Tests/checks/menu-bar-icon/run.sh             compile and run the check
#   Tests/checks/menu-bar-icon/run.sh --mutants   one-line mutants of the checked files; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
