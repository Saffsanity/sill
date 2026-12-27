#!/bin/bash
# TEST ONLY (docs/post-quantum-plan.md, step 3): builds Scripts/identity-check/gate.swift with Sources/StreamProtocol into
# .build/identity-check/gate.
#   Scripts/identity-check/build.sh
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../.." && pwd)"
out="$root/.build/identity-check"
mkdir -p "$out"
t="$(mktemp -d)"
trap 'rm -rf "$t"' EXIT
cp "$here/gate.swift" "$t/main.swift"
swiftc -O "$root"/Sources/StreamProtocol/*.swift "$t/main.swift" -o "$out/gate"
