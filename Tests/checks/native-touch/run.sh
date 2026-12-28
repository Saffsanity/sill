#!/bin/bash
# Native touch (kind 57; docs/steps/2026-12-25-native-touch.md): the message, the Mac's rules (NativeTouchPolicy.swift), the
# touchscreen's descriptor and reports (TouchscreenReports.swift), the device's fingers (NativeTouchStroke.swift) and Touch
# Mode's third choice. Compiled with StreamProtocol's sources as one module (build.sh). No device is made.
#   Tests/checks/native-touch/run.sh             compile and run the check
#   Tests/checks/native-touch/run.sh --mutants   one-line mutants; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
rm -f "$out/check"
"$here/build.sh" "$root" "$out/check"
[ -x "$out/check" ] || { echo "$name: did not compile" >&2; exit 1; }
python3 -I "$root/Scripts/touch-check/macos.py" --selftest || exit 1      # the reader of macOS's own log, on a log it makes
python3 -I "$root/Scripts/touch-check/why.py" --selftest || exit 1        # and the one that lays Sill's log beside it
"$out/check"
