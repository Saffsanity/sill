#!/bin/bash
# What a chip, a light or the window strip alone shows draws only that, never the stream screen (ScreenNews, Follows): main.swift
# draws a screen and its chips with SwiftUI in a window that is never shown and counts what is made again; rules.py, the app's
# text: who holds such news, and that nothing on the stream screen reads it but inside a Follows.
#   Tests/checks/screen-news/run.sh             compile and run the check
#   Tests/checks/screen-news/run.sh --mutants   one-line mutants of the files it reads; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/rules.py" "$root/iOSClient"
python3 "$here/../module.py" "$name" "$root" "$out/check"
