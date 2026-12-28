#!/bin/bash
# The Language row (Sources/StreamProtocol/AppLanguage.swift; Noah, 2026-12-25) in both apps' Settings: when it shows, the
# language it says, and, read as text, both rows: iOS's page for Sill and macOS's Language & Region opened, no list of
# Sill's own, none on a Mac running the iPad app, the two Info.plist files asking Settings for the choice.
#   Tests/checks/app-language/run.sh             compile and run the check
#   Tests/checks/app-language/run.sh --mutants   one-line mutants of the rule, the two rows and the plists; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
rm -f "$out/check"
swiftc -O Sources/StreamProtocol/AppLanguage.swift "$here/main.swift" -o "$out/check"
"$out/check" iOSClient/HostSettingsPanel.swift Sources/SillMenuBar/SettingsPanes.swift iOSClient/Info.plist iOSClient/Info-Debug.plist
