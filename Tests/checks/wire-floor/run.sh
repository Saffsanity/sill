#!/bin/bash
# What the first public build does with everything this build can say: floor.swift holds Sill 0.3.0's own readers, frozen
# (every Codable type its Sources/StreamProtocol had, read from the tag v0.3.0), and main.swift gives them each message
# 0.3.0 had as this build writes it with EVERY registered field set at once, and gives this build the messages of 0.3.0.
# The samples are made from the wire's registry (Tests/checks/wire-registry/check.py --samples), so a new field is in
# them from the day it has its line, with no case to write here.
#   Tests/checks/wire-floor/run.sh             make the samples, compile and run the check
#   Tests/checks/wire-floor/run.sh --mutants   one-line mutants of StreamProtocol; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../wire-registry/check.py" "$root" --samples > "$out/samples.json"
swiftc -O Sources/StreamProtocol/*.swift "$here/floor.swift" "$here/main.swift" -o "$out/check"
"$out/check" "$out/samples.json"
