#!/bin/bash
# The post-quantum identity beside P-256 (docs/post-quantum-plan.md, step 3): QuantumIdentity's rules, QuantumKeys and the TLS
# exporter, pure and on loopback.
#   Tests/checks/quantum-identity/run.sh             compile and run
#   Tests/checks/quantum-identity/run.sh --mutants   one-line mutants of QuantumIdentity.swift, QuantumKeys.swift and RemoteTLS.swift
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
rm -f "$out/check"
"$here/build.sh" "$root" "$out/check"
alone   # sessions over loopback
"$out/check"
