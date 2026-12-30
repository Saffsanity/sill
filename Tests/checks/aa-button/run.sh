#!/bin/bash
# AaButton (iOSClient/AaButton.swift), with the wire's StreamSource and TextScale: Hide Aa When It Can’t Be Used (Settings,
# Look; Noah, 2026-12-23): when the bar has the Aa button, how long it stays while nothing streams, the switch's key, its
# default (on), what a device has stored and its words; and the text size Aa was set to, kept from one connection to the next
# (KeptTextSize, issue #788), with the stream screen's lines that use it, read as text. Where the other buttons go without it: Tests/checks/duo and Tests/checks/phone-portrait.
#   Tests/checks/aa-button/run.sh             compile and run the check
#   Tests/checks/aa-button/run.sh --mutants   one-line mutants of AaButton.swift and of those lines; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
