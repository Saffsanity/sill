#!/bin/bash
# Windows in the Mac's own full screen and in Spaces no screen shows (issues #456, #457, #422, #346): MacSpaces (the window
# server's answer read, which desktop an app in full screen covers), CatalogWindows' `isStrip`, `filling`, `covering`,
# `look` and `asksForAll` (its toolbar's window left out, by Sill's own log of the white thumbnail; what is in full screen;
# what is listed though no screen shows it), and FullScreenPick (Noah's option A of 2026-12-21: the way, the picture, when
# it is made again, how a window's Space comes back); 3,000 random sessions on a stand-in Mac; and, read from the
# repository, that the host goes by them in one place.
# Compiled with the files in module.txt as one module.
#   Tests/checks/full-screen-windows/run.sh             compile and run the check
#   Tests/checks/full-screen-windows/run.sh --mutants   one-line mutants of the three files; each must fail it
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/../common.sh"
if [ "${1:-}" = "--mutants" ]; then run_mutants python3 "$here/mutants.py" "$root"; exit; fi
python3 "$here/../module.py" "$name" "$root" "$out/check"
