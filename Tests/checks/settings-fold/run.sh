#!/bin/bash
# SettingsFold (iOSClient/SettingsFold.swift): where Settings' list comes to rest with the half-open iPhone Duo's fold across it,
# between two rows (Noah, 2026-12-28); and SettingsFoldRest.swift, HostSettingsPanel.swift, ConnectionTestPage.swift and
# AppIconPicker.swift as text: asked as a finger lifts, only with a fold across the one list, and every kind of row saying where it is.
#   Tests/checks/settings-fold/run.sh             compile and run the check
#   Tests/checks/settings-fold/run.sh --mutants   one-line mutants of those files; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
swiftc -O iOSClient/SettingsFold.swift "$here/main.swift" -o "$out/check"
"$out/check" iOSClient/SettingsFoldRest.swift iOSClient/HostSettingsPanel.swift iOSClient/ConnectionTestPage.swift iOSClient/AppIconPicker.swift
