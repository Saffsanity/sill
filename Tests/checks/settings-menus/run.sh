#!/bin/bash
# SettingsMenus (iOSClient/SettingsMenus.swift): Settings' first screen and its eleven menus (Noah, 2026-12-21;
# docs/settings-pane-plan.md, "Menus"): every group of rows on exactly one page, none on the first screen but Quality,
# Resolution, Frame Rate and Full Screen, the pages' order and each page's order rules, which menus show on which
# device and Mac, the summaries' words, where each harness argument lands; and HostSettingsPanel drawing what it says
# (every row behind its own AnyView, the old one-builder parts gone, Disconnect on the first screen alone), Recording's
# footnote naming Send Audio's menu as it is called, Mirror Camera under Camera: Front | Back, and the app's 16 MB main-thread stack (the iOS 27.3 crash) in both
# builds; and the swipe back from a page (SettingsBackDrag, on full screen's rules): which strokes are one and when one goes back.
#   Tests/checks/settings-menus/run.sh             compile and run the check
#   Tests/checks/settings-menus/run.sh --mutants   one-line mutants of SettingsMenus.swift, SettingsBackDrag.swift and the panel; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
swiftc -O iOSClient/SettingsMenus.swift iOSClient/SettingsBackDrag.swift iOSClient/FullScreenPolicy.swift iOSClient/DuoPosture.swift \
  iOSClient/PhonePortraitLayout.swift iOSClient/SettingsPane.swift "$here/main.swift" -o "$out/check"
"$out/check" iOSClient/HostSettingsPanel.swift iOSClient/Sill.xcodeproj/project.pbxproj iOSClient/SettingsPager.swift \
  iOSClient/RecordingPolicy.swift iOSClient/SettingsBackSwipe.swift iOSClient/StreamScreen.swift
