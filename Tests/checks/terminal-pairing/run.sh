#!/bin/bash
# TerminalPairing (Sources/SillMenuBar), the rules and words of pairing from the terminal (issue #180): which launch
# is the command, the messages over the socket, the wrong passwords' count and the door shut after three, the order
# of Sill's checks, how the code's end is read and when the terminal's leaving closes the window, every word the
# command prints and the log's lines (never a code), and the QR code as text. Compiled on its own with swiftc
# (Foundation only).
#   Tests/checks/terminal-pairing/run.sh             compile and run the check
#   Tests/checks/terminal-pairing/run.sh --mutants   one-line mutants of TerminalPairing.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
rm -f "$out/check"
"$here/build.sh" "$root" "$out/check"
[ -x "$out/check" ] || { echo "$name: did not compile" >&2; exit 1; }
"$out/check"
