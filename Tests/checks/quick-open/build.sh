#!/bin/bash
# Compiles the quick-open check: QuickOpen.swift, QuickOpenPolicy.swift and ConnectionLink.swift (with the saved
# Macs' files they read) and StreamProtocol's sources as one module (`import StreamProtocol` stripped).
#   build.sh <repository root> <output binary>
SELF="$(cd "$(dirname "$0")" && pwd)"
WT="$1"; OUT="$2"; T=$(mktemp -d)
cp "$WT/Sources/StreamProtocol/"*.swift "$T/"
for f in QuickOpen.swift QuickOpenPolicy.swift ConnectionLink.swift SavedMacs.swift DiscoveryPolicy.swift RemoteDialPolicy.swift; do
  sed '/^import StreamProtocol$/d' "$WT/iOSClient/$f" > "$T/$f"
done
cp "$SELF/main.swift" "$T/main.swift"
swiftc -O "$T/"*.swift -o "$OUT" 2>&1 | grep -E "error" ; rm -rf "$T"
