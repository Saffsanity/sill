#!/bin/bash
# usage: build.sh WT OUT [FILE=OVERRIDE ...]
# Compiles the check with StreamProtocol's sources as one module, -package-name sill for the host files' `package`
# access: Sources/SillHost/GamepadHostPolicy.swift, PadReports.swift, PadIdentity.swift and PadWatch.swift, each with its `import StreamProtocol`
# stripped. FILE=OVERRIDE (a basename, then a path) compiles OVERRIDE in FILE's place (the mutants').
# CHECK_OPT=-Onone compiles in half the time (the mutants': the check itself is quick either way).
WT=$1; OUT=$2; shift 2; T=$(mktemp -d)
FILES=(Sources/SillHost/GamepadHostPolicy.swift Sources/SillHost/PadReports.swift Sources/SillHost/PadIdentity.swift
       Sources/SillHost/PadWatch.swift)
cp "$WT"/Sources/StreamProtocol/*.swift "$T"/
for rel in "${FILES[@]}"; do
    f="$(basename "$rel")"; src="$WT/$rel"
    for o in "$@"; do [ "${o%%=*}" = "$f" ] && src="${o#*=}"; done
    sed '/^import StreamProtocol$/d' "$src" > "$T/$f"
done
cp "$(dirname "$0")/main.swift" "$T/main.swift"
swiftc "${CHECK_OPT:--O}" -wmo -package-name sill "$T"/*.swift -o "$OUT" 2>&1 | grep -E "error" ; rm -rf "$T"
