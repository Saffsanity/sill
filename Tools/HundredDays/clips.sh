#!/bin/bash
# clips.sh <out folder> <work folder> — the beat with the project's numbers, each way it can be shown, as short 1080p clips
# with their sound and a still each (after finish.sh, whose facts it uses). Software encoder, low priority, as finish.sh.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd); OUT=$1 WORK=$2; mkdir -p "$OUT"
JSC=/System/Library/Frameworks/JavaScriptCore.framework/Versions/Current/Helpers/jsc
n=0
for way in windows apps keys; do
  n=$((n + 1)); host() { osascript -l JavaScript "$HERE/host.js" "$@" --facts "$WORK/facts.json" --stats $way 2> >(grep -v 'finishWriting should not be called' >&2); }
  read -r from to still <<< "$(host about | /usr/bin/python3 -c 'import json,sys; s=json.load(sys.stdin)["sections"]; print(round((s["free"]+1.2)*60), round((s["statsEnd"]+1.6)*60), s["stats"]+1.5)')"
  (cd "$HERE" && "$JSC" score.js -- "$WORK/facts.json" words.json "$WORK/$way.wav" "$WORK/$way.txt" $way on)
  taskpolicy -c utility osascript -l JavaScript "$HERE/host.js" render "$WORK/$way.mp4" --from "$from" --to "$to" --rate 5 --facts "$WORK/facts.json" --stats $way > "$WORK/$way.log" 2>&1
  host join "$OUT/$n-$way.mp4" "$WORK/$way.wav" "$WORK/$way.mp4" --sound-from "$(/usr/bin/python3 -c "print($from/60)")"
  host stills "$WORK/clip" "$still" --prefix $way; mv "$WORK/clip/$way"-*.png "$OUT/$n-$way.png"; rm -f "${WORK:?}/$way".{wav,txt,mp4,log}
done
rm -rf "${WORK:?}/clip"
