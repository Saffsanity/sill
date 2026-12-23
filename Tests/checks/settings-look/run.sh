#!/bin/bash
# How Settings' menus move and look (Noah, 2026-12-22; docs/settings-pane-plan.md, "Menus"): SettingsMotion and SettingsPlace
# (iOSClient/SettingsPlace.swift), a page over the first screen and the place going back finds, played on a model of the
# rows through turns, folds and closings; SettingsLook (iOSClient/SettingsLook.swift), what each look shows; and
# SettingsPager.swift and HostSettingsPanel.swift as text: the first screen kept, nothing inside a moving page animated or
# measured by where the page is; SettingsPace.swift, StreamScreen.swift and StreamClient.swift: the screen at its full rate
# while Settings moves or is used (SettingsRate, SettingsPlace.swift), and nothing drawn anew under it.
#   Tests/checks/settings-look/run.sh             compile and run the check
#   Tests/checks/settings-look/run.sh --mutants   one-line mutants of the files it reads; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
swiftc -O iOSClient/SettingsMenus.swift iOSClient/SettingsPlace.swift iOSClient/SettingsLook.swift "$here/main.swift" -o "$out/check"
"$out/check" iOSClient/SettingsPager.swift iOSClient/HostSettingsPanel.swift iOSClient/StreamScreen.swift \
  iOSClient/SettingsPace.swift iOSClient/StreamClient.swift
