#!/bin/bash
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
swiftc Sources/SillHost/SkydiveVoice.swift "$here/main.swift" -o "$out/check"
"$out/check"
