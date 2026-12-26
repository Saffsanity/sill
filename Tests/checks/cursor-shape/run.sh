#!/bin/bash
# CursorShapeWatcher (Sources/SillHost) with a scripted reader in place of macOS's cursor: a read that
# takes long never holds the main queue, where every device's input is handled (#561), one read is out
# at a time, and what a stopped or restarted stream's read brings is thrown away. Reads no cursor. scan.py reads in the
# source that nothing of Sill for Mac's asks for the pointer on the main queue.
# Compiled with the files in module.txt as one module (../module.py drops their `import StreamProtocol`).
#   Tests/checks/cursor-shape/run.sh             compile and run the check (about two seconds)
#   Tests/checks/cursor-shape/run.sh --mutants   one-line mutants of CursorShapeWatcher.swift and of who asks it; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 -I "$here/scan.py" "$root"
python3 "$here/../module.py" "$name" "$root" "$out/check"
