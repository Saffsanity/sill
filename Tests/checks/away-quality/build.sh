#!/bin/bash
# usage: build.sh ROOT OUT [SOURCE=OVERRIDE ...]
# Compiles HostConfig.swift, DeviceSettings.swift, AwayPolicy.swift, OriginPolicy.swift and VirtualDesktopSize.swift (Sources/SillHost;
# the Virtual Desktop's choices, which HostConfig.validated takes)
# with StreamProtocol's HostSettings.swift, HDR.swift and TrackpadOnly.swift (the shortcuts' names) as one module, `import StreamProtocol` stripped, and
# -package-name sill for their `package` access. An OVERRIDE replaces one file by its name (a mutant).
ROOT=$1; OUT=$2; shift 2
T=$(mktemp -d)
cp "$ROOT/Sources/StreamProtocol/HostSettings.swift" "$ROOT/Sources/StreamProtocol/HDR.swift" "$ROOT/Sources/StreamProtocol/TrackpadOnly.swift" "$T/"
for f in HostConfig DeviceSettings AwayPolicy OriginPolicy VirtualDesktopSize; do
    sed '/^import StreamProtocol$/d' "$ROOT/Sources/SillHost/$f.swift" > "$T/$f.swift"
done
for o in "$@"; do
    name="${o%%=*}"; src="${o#*=}"
    sed '/^import StreamProtocol$/d' "$src" > "$T/$name"
done
cp "$(dirname "$0")/main.swift" "$T/main.swift"
swiftc -O -package-name sill "$T"/*.swift -o "$OUT" 2>&1 | grep -E "error" ; rm -rf "$T"
