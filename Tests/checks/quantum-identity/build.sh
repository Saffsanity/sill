#!/bin/bash
# build.sh ROOT OUT [FILE…]: compiles the check with StreamProtocol's sources as one module. A FILE named like one of them
# replaces it (the mutants).
set -euo pipefail
root="$1"; out="$2"; shift 2
here="$(cd "$(dirname "$0")" && pwd)"
files=("$root"/Sources/StreamProtocol/*.swift)
for f in "$@"; do
    for i in "${!files[@]}"; do [ "$(basename "${files[$i]}")" = "$(basename "$f")" ] && files[$i]="$f"; done
done
swiftc -Onone "${files[@]}" "$here/main.swift" -o "$out"
