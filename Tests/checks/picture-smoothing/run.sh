#!/bin/bash
# PictureSmoothing (iOSClient), the This-device setting for how the picture is scaled: the five levels,
# which layer is fed the frames (Picture in Picture included), where the renderer draws (pinch zoom
# included), the shader's filters and their weights; then the shader on this Mac's GPU.
#   Tests/checks/picture-smoothing/run.sh             compile and run the check
#   Tests/checks/picture-smoothing/run.sh --mutants   one-line mutants of PictureSmoothing.swift and StreamShader.swift; each must fail a check
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
rm -f "$out/check" "$out/gpu"
swiftc -O iOSClient/PictureSmoothing.swift "$here/main.swift" -o "$out/check"
"$out/check"
# The shader on this Mac's GPU against the reference (it passes, saying so, without a Metal device).
mkdir -p "$out/gpu-src" && cp "$here/gpu.swift" "$out/gpu-src/main.swift"     # top-level code lives in main.swift
swiftc -O iOSClient/PictureSmoothing.swift iOSClient/StreamShader.swift "$out/gpu-src/main.swift" -o "$out/gpu" -framework Metal
"$out/gpu"
