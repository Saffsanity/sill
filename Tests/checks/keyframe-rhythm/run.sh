#!/bin/bash
# KeyframeRhythm (Sources/SillHost/KeyframeRhythm.swift) on its own: when the encoder makes a keyframe nobody asked for, and that no device
# is left without a picture by it. Then that the encoder and the server go by it (the lines that hand it over).
#   Tests/checks/keyframe-rhythm/run.sh             compile and run the check
#   Tests/checks/keyframe-rhythm/run.sh --mutants   one-line mutants of KeyframeRhythm.swift; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py"; exit; fi
handed() {   # FILE TEXT: the line that hands the rule over is there, once
    if [ "$(grep -cF "$2" "$1")" = 1 ]; then echo "ok   $1: $2"; else echo "FAIL: $1 has not, once: $2"; exit 1; fi
}
handed Sources/SillHost/HEVCEncoder.swift 'set(kVTCompressionPropertyKey_MaxKeyFrameInterval, KeyframeRhythm.interval(fps: fps) as CFNumber)'
handed Sources/SillHost/HEVCEncoder.swift 'rhythm.handed(asked: $0.keyframe || retired != nil, leaned: leaned, fps: fps)'
handed Sources/SillHost/HEVCEncoder.swift 'rhythm.came()'
handed Sources/SillHost/StreamCoordinator.swift 'enc.leanedOn = { server.keyframesLeanedOn }'
handed Sources/SillHost/StreamServer.swift 'client.asksForKeyframes = DeviceGate.asksForKeyframes(hello)'
handed Sources/SillHost/StreamServer.swift 'client.waitsSince = client.needsKeyframe ? client.waitsSince ?? uptime : nil'
rm -f "$out/check"
swiftc -O -package-name sill Sources/SillHost/KeyframeRhythm.swift "$here/main.swift" -o "$out/check"
"$out/check"
