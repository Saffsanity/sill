#!/bin/bash
# TEST ONLY (docs/post-quantum-plan.md, step 1(a)): builds Scripts/tls-check/gate.swift with
# Sources/StreamProtocol and Tests/checks/tls-hello's util.swift and relay.swift into
# .build/tls-check/gate.
#   Scripts/tls-check/build.sh
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../.." && pwd)"
out="$root/.build/tls-check"
mkdir -p "$out"
t="$(mktemp -d)"
trap 'rm -rf "$t"' EXIT
cp "$here/gate.swift" "$t/main.swift"
swiftc -O "$root"/Sources/StreamProtocol/*.swift "$root/Tests/checks/tls-hello/util.swift" "$root/Tests/checks/tls-hello/relay.swift" \
    "$t/main.swift" -o "$out/gate"
