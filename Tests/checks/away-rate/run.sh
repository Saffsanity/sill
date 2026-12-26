#!/bin/bash
# Who asks for which frame rate, and what a Mac makes of it: StreamFrameRate (iOSClient: a device's request at home, by
# address, through a VPN and over the internet, High Frame Rate Away and Low Power Mode, and the switch's words) and
# StreamRate (Sources/StreamProtocol: the Mac's Frame Rate over every device's request, and the bits a rate costs).
# Compiled with the files in module.txt as one module (../module.py drops their `import StreamProtocol`).
#   Tests/checks/away-rate/run.sh             compile and run the check
#   Tests/checks/away-rate/run.sh --mutants   one-line mutants of both; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
