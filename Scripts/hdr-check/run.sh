#!/bin/bash
# HDR's picture from end to end without a display, a capture or the hardware encoder: Sill's own encoder
# (HEVCEncoder, its SOFTWARE session) on the 10-bit test pattern in 8 bits, PQ (what HDR streams in) and HLG (which Sill can still read), and Sill's own device code on what
# comes out (HDRPicture, KeyframePicture): the profile and the colours in the parameter sets, no data for each frame in HLG,
# an ordinary picture's white and grey back where they were, and 4 times white
# still 4 times white after the encoder and the decoder. Local only, not in run-all: CI's Macs may have no 10-bit
# software encoder. usage: Scripts/hdr-check/run.sh [--write]   (--write: iOSClient/HDRTestFrames.swift, the pictures of the HDR test and of -SillHDRCompare, made anew)
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
out="$root/.build/hdr-check"
rm -rf "$out/src"; mkdir -p "$out/src"
cd "$root"
# One module of both: the host's own StreamRate goes over StreamProtocol's of the same name, as it does in the host.
for f in Sources/StreamProtocol/*.swift \
    Sources/SillHost/{HEVCEncoder,HEVCLevel,CappedFrames,EvenCap,StreamRate,EncoderMailbox,EncoderSlowState,EncoderSecondPlace,Stats,SyntheticCapture,HDRPolicy,KeyframeRhythm}.swift \
    iOSClient/{HDRPicture,HDRTestPlan,KeyframePicture,KeyframeRecovery,ConnectionList}.swift; do
    sed -e '/^import StreamProtocol$/d' "$f" > "$out/src/$(basename "$f")"
done
cp Scripts/hdr-check/{main,ComparePicture}.swift "$out/src/"
swiftc -O -package-name sill "$out"/src/*.swift -o "$out/hdr-check"
if [ "${1:-}" = "--write" ]; then "$out/hdr-check" --write iOSClient/HDRTestFrames.swift; else "$out/hdr-check"; fi
