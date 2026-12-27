#!/bin/bash
# Favorites on Settings' first screen (Noah, 2026-12-25; docs/settings-pane-plan.md, "Favorites"): SettingsFavorites
# (iOSClient/SettingsFavorites.swift), every single setting by a name that never changes, the list kept on this device, the drag's
# sums; SettingsSearch (iOSClient/SettingsSearch.swift), finding a setting by typing, there and in the search over the list of menus; and
# HostSettingsPanel.swift, SettingsFavoritesView.swift and SettingsSearchView.swift as text: one row a setting wherever it is drawn,
# nothing of it sent to a Mac.
#   Tests/checks/settings-favorites/run.sh             compile and run the check
#   Tests/checks/settings-favorites/run.sh --mutants   one-line mutants of the five files; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
# The panel's text first, nothing compiled: every switch Settings draws is a setting the search and Favorites know.
python3 "$here/rules.py" iOSClient/HostSettingsPanel.swift
swiftc -O iOSClient/SettingsMenus.swift iOSClient/SettingsFavorites.swift iOSClient/SettingsSearch.swift "$here/main.swift" -o "$out/check"
"$out/check" iOSClient/HostSettingsPanel.swift iOSClient/SettingsFavoritesView.swift iOSClient/SettingsSearchView.swift
