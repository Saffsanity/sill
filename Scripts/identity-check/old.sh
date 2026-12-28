#!/bin/bash
# TEST ONLY (docs/post-quantum-plan.md, step 3): builds device.swift as a device of one version of Sill: that commit's own
# Sources/StreamProtocol under it. For matrix.py.
#   Scripts/identity-check/old.sh COMMIT OUT        (OUT: the program; COMMIT "." is this tree as it stands)
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../.." && pwd)"
t="$(mktemp -d)"
trap 'rm -rf "$t"' EXIT
if [ "$1" = . ]; then mkdir -p "$t/Sources"; cp -R "$root/Sources/StreamProtocol" "$t/Sources/"
else git -C "$root" archive "$1" Sources/StreamProtocol | tar -x -C "$t"; fi
cp "$here/device.swift" "$t/main.swift"
flags=(); [ -e "$t/Sources/StreamProtocol/QuantumIdentity.swift" ] && flags=(-D PQ_IDENTITY)
mkdir -p "$(dirname "$2")"
swiftc -Onone ${flags[@]+"${flags[@]}"} "${@:3}" "$t"/Sources/StreamProtocol/*.swift "$t/main.swift" -o "$2"
