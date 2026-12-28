#!/bin/bash
# RemovableVolumesPermission (Sources/SillMenuBar): what Settings › Permissions says of Removable
# Volumes in each of macOS's answers, and the files section's warning while it is refused (AGENT-RULES
# rule 16). Compiled on its own with swiftc (the standard library only).
#   Tests/checks/permission-rows/run.sh             compile and run the check
#   Tests/checks/permission-rows/run.sh --mutants   one-line mutants of RemovableVolumesPermission.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
rm -f "$out/check"
"$here/build.sh" "$root" "$out/check"
[ -x "$out/check" ] || { echo "$name: did not compile" >&2; exit 1; }
"$out/check" Sources/SillMenuBar/SettingsPanes.swift
