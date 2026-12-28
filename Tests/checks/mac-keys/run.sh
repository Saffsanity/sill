#!/bin/bash
# The keys of a device's key row that the Mac does itself (kind 67): the wire (Sources/StreamProtocol/MacKeys.swift), the Mac's
# rules and its hub (Sources/SillHost/MacKeyPolicy.swift, MacKeyHub.swift) with a stand-in that only records what it was asked, the
# runner of Apple's `shortcuts` command (CommandRun.swift) with /bin/echo and /bin/sleep in its place, and the device's side
# (iOSClient/MacKeyLink.swift), with calls that never come back in macOS's place. Then calls.py reads MacKeyDoer.swift and the
# coordinator as text: every call that can wait is made off the main thread. Nothing of this Mac is read or changed.
#   Tests/checks/mac-keys/run.sh             compile and run the check
#   Tests/checks/mac-keys/run.sh --mutants   one-line mutants of those files; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
python3 "$here/calls.py" "$root"
