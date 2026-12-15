#!/bin/bash
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
swiftc -O Sources/SillHost/StagePlacementWait.swift "$here/main.swift" -o "$out/check"
"$out/check"
