#!/bin/bash
# build.sh pure|live ROOT OUT [FILE…]: compiles one half of the check to OUT, each half's file as its
# main.swift. A FILE named like a StreamProtocol source replaces it (the mutants).
#   pure: Sources/StreamProtocol/TLSHello.swift, KeyExchange.swift and ConnectionDetails.swift, util.swift, pure.swift (Foundation alone)
#   live: Sources/StreamProtocol/*.swift, util.swift, relay.swift, live.swift (Network, Security)
set -euo pipefail
half="$1"; root="$2"; out="$3"; shift 3
here="$(cd "$(dirname "$0")" && pwd)"
src="$(mktemp -d)"; trap 'rm -rf "$src"' EXIT
if [ "$half" = pure ]; then
    files=("$root/Sources/StreamProtocol/TLSHello.swift" "$root/Sources/StreamProtocol/KeyExchange.swift" "$root/Sources/StreamProtocol/ConnectionDetails.swift")
else
    files=("$root"/Sources/StreamProtocol/*.swift)
fi
for f in "$@"; do
    for i in "${!files[@]}"; do [ "$(basename "${files[$i]}")" = "$(basename "$f")" ] && files[$i]="$f"; done
done
cp "$here/$half.swift" "$src/main.swift"
extra=("$here/util.swift")
[ "$half" = live ] && extra+=("$here/relay.swift")
opt=-O; [ -n "${TLS_HELLO_ONONE:-}" ] && opt=-Onone
swiftc $opt "${files[@]}" "${extra[@]}" "$src/main.swift" -o "$out"
