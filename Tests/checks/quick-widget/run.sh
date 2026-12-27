#!/bin/bash
# Sill's widgets and its Control Center button (QuickWidget; iOSClient): which Mac, which apps, what is drawn and what each tap
# opens; and rules.py, what the extension's sources keep to.
#   Tests/checks/quick-widget/run.sh             compile and run the check
#   Tests/checks/quick-widget/run.sh --mutants   one-place mutants of the checked files; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
rm -f "$out/check"
swiftc -O iOSClient/QuickOpen.swift iOSClient/QuickOpenPolicy.swift iOSClient/MacIcon.swift iOSClient/QuickWidget.swift Sources/StreamProtocol/SharpIcons.swift "$here/main.swift" -o "$out/check"
"$out/check"
python3 "$here/rules.py"
