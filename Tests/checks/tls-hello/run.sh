#!/bin/bash
# TLSHello and TLSGroupObserver (docs/post-quantum-plan.md, step 1): the TLS hellos' parser, pure, on
# hand-built and captured hellos; then the observer below TLS live on loopback, RemoteTLS on both
# ends through a relay that reads the same hellos.
#   Tests/checks/tls-hello/run.sh             compile and run both halves
#   Tests/checks/tls-hello/run.sh --mutants   one-line mutants of TLSHello.swift and TLSGroupObserver.swift
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
rm -f "$out/pure" "$out/live"
"$here/build.sh" pure "$root" "$out/pure"
"$here/build.sh" live "$root" "$out/live"
status=0
"$out/pure" "$here" || status=1
alone   # handshakes over loopback, timed
rm -rf "$out/data"; mkdir -p "$out/data"
"$out/live" "$out/data" || status=1
exit $status
