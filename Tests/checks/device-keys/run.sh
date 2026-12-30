#!/bin/bash
# A device's key never acts on Sill itself (Sources/SillHost/DeviceKeys.swift, Sources/SillMenuBar/DeviceKeyGuard.swift):
# key events made as InputInjector makes them, and as a person's keyboard does, put through this process's own event
# queue and Sill's real main menu, before and after the guard starts; what is held back while a menu of Sill's own is
# open; and that the injector, the app and the text focus use the rule. No window, nothing posted to the Mac.
#   Tests/checks/device-keys/run.sh             compile and run the check
#   Tests/checks/device-keys/run.sh --mutants   mutants of those files; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
rm -f "$out/check"
"$here/build.sh" "$root" "$out/check"
[ -x "$out/check" ] || { echo "$name: did not compile" >&2; exit 1; }
alone   # a run loop's turns, two seconds at most
"$out/check" "$root"
