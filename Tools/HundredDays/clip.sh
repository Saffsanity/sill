#!/bin/bash
# clip.sh <work folder> <out.mp4> <from> <to> [film options…] — a few seconds of the film with their sound, 1080p, to look at
# one moment or one other way of showing it (after finish.sh, whose facts it uses). <from> and <to> are seconds, or names of
# the film's sections (host.js about prints them): stats, statsEnd, thanks, pop, tease, end …, with an offset if wanted: pop-1.5
#
#     Tools/HundredDays/clip.sh ~/Downloads/sill-handoff/next/video-100-days-2/work ~/Desktop/keys.mp4 stats-1.5 statsEnd+1.6 --stats keys
#     Tools/HundredDays/clip.sh <work folder> <out.mp4> hundred-7.7 hundred+2.3 --hdr --light 1000,24 --scale 2 --rate 66      # in HDR, 4K
#
# The software encoder at low priority, and only while no device is connected to Sill, as finish.sh.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd); WORK=$1 OUT=$2 FROM=$3 TO=$4; shift 4
JSC=/System/Library/Frameworks/JavaScriptCore.framework/Versions/Current/Helpers/jsc
host() { osascript -l JavaScript "$HERE/host.js" "$@" --facts "$WORK/facts.json" 2> >(grep -v 'finishWriting should not be called' >&2); }
opt() { local want=$1 or=$2; shift 2; while [ $# -gt 0 ]; do case $1 in "--$want") echo "$2"; return ;; "--$want="*) echo "${1#*=}"; return ;; esac; shift; done; echo "$or"; }
read -r from to <<< "$(host about ${@+"$@"} | /usr/bin/python3 -c '
import json, re, sys
film = json.load(sys.stdin)
def at(s):
    m = re.match(r"([A-Za-z]*)([-+]?[0-9.]*)$", s)
    return (film["sections"][m.group(1)] if m.group(1) else 0) + float(m.group(2) or 0)
print(round(at(sys.argv[1]) * 60), min(film["frames"], round(at(sys.argv[2]) * 60)))' "$FROM" "$TO")"
CHECK=$HERE/../../Scripts/encoder-check/no-device.sh
[ ! -x "$CHECK" ] || until "$CHECK" > /dev/null 2>&1; do echo "a device is connected to Sill: waiting"; sleep 20; done
T=$(mktemp -d "$WORK/clip.XXXXXX"); trap 'rm -rf "${T:?}"' EXIT; mkdir -p "$(dirname "$OUT")"
(cd "$HERE" && "$JSC" score.js -- "$WORK/facts.json" words.json "$T/sound.wav" "$T/sound.txt" "$(opt stats windows ${@+"$@"})" "$(opt names on ${@+"$@"})" "$(opt without '' ${@+"$@"})" "$(opt credits merged ${@+"$@"})" "$(opt ending blue ${@+"$@"})" > /dev/null)
taskpolicy -c utility osascript -l JavaScript "$HERE/host.js" render "$T/picture.mp4" --from "$from" --to "$to" --rate 8 --facts "$WORK/facts.json" ${@+"$@"} > "$T/log" 2>&1 || { tail -5 "$T/log" >&2; exit 1; }
host join "$OUT" "$T/sound.wav" "$T/picture.mp4" --sound-from "$(/usr/bin/python3 -c "print($from/60)")"
