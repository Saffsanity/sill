#!/bin/bash
# Sill's widgets and Control Center control (iOSClient/SillWidgets): the rule that turns a widget's choice into
# what the app opens (QuickOpenPolicy), the link (QuickOpen, ConnectionLink's `open`), the list of saved Macs the
# app shares with them (IDs and names only); then rules.py: the extension can read no Keychain item of the app's
# (its entitlements, the app's, its sources and the project's lists of them).
#   Tests/checks/quick-open/run.sh             compile and run the check, then rules.py
#   Tests/checks/quick-open/run.sh --mutants   one-line mutants of the checked files; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
rm -f "$out/check"
"$here/build.sh" "$root" "$out/check"
[ -x "$out/check" ] || { echo "$name: did not compile" >&2; exit 1; }
"$out/check"
python3 "$here/rules.py" "$root"
