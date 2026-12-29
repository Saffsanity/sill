#!/bin/bash
# finish.sh — the whole film, from the project's history to the finished files. One command:
#
#     Tools/HundredDays/finish.sh
#
# It reads every number again (facts.py), writes the music from them (score.js), draws and encodes the film in 4K, makes
# the small copy, the stills, the thumbnail, the captions and the description, and checks what it made. Days that
# have not happened yet are drawn dashed; from day 100 on (December 30, 2026) there are none left.
#
# Who supports Sill on Ko-fi and Buy Me a Coffee cannot be read from here. Their number, and the names of those who may be
# named, go into the sponsors file, which this command makes beside the film with the lines to fill in, and reads each time.
#
#     --supporters N                   how many supporters in all, instead of GitHub's count and the sponsors file's
#     --sponsors FILE                  the sponsors file   (sponsors-to-add.txt beside the film)
#     --stats windows|apps|keys|none   how the project's numbers are shown (windows)
#     --days glow|frame|light          how a day goes by in its window (glow)
#     --names on|off                   the contributors' handles and the sponsors' names on screen (on)
#     --credits merged|site            who is in the thanks: authors of merged pull requests, or everyone the site lists (merged)
#     --without a,b                    names to leave out, for anybody who asked
#     --ending blue|plain|both         the last seconds: blue, the year's windows and "More coming soon." (Sill-100-days-4K.mp4);
#                                      plain, "Much more to come in 2027." as in the fourth cut (Sill-100-days-plain-4K.mp4);
#                                      or both, which draws only the last pieces twice (both)
#     --hdr                            also the 4K film in HDR (Sill-100-days-HDR-4K.mp4): the same picture, with the days' windows as
#                                      bright as they were busy. The ordinary film is made as always; everything beside it comes from that
#     --hdr-rest N --hdr-peak N         how bright that one is, in nits: the busiest day on the finished wall, and the most any flash may
#                                      reach (643 and 1000). A trial: 1000 1600, or 1600 2000
#     --hdr-spread N                   share the light out between the days by the eye: 1 is an equal step for each doubling of a day's
#                                      commits, more keeps the middle darker, less lifts it (left alone, the days are as in --hdr)
#     --hdr-grade distinct             1000 2000 1 under one name: the busiest day flashes to 2,000 nits and stays at 1,000
#     --out DIR      where the finished files go   (~/Downloads/sill-handoff/video-100-days)
#     --work DIR     where the pieces are kept     (~/Downloads/sill-handoff/next/video-100-days-2/work)
#     --repo DIR     a clone of Saffsanity/sill    (~/Downloads/sill)
#     --as-of DATE   make it as on another day     (today, in New York)
#     --to-come      with --as-of a day ahead: a day that has not ended yet and has no commit so far counts as a usual day,
#                    so its window is lit, not dark; the totals and the stars stay today's
#     --draft        only the 1080p copy: quick, to look at
#     --review       only one 1080p film of each ending, in full quality, with its stills and every check of the picture; with
#                    --hdr it is the HDR one (Sill-100-days-HDR-1080p.mp4), and nothing ordinary is drawn. No kit
#     --offline      use the facts already read
#     --facts-only   read the facts, say what they would change in the film and whether every name still fits; make and change nothing
#     --with-gaps    go on although a number could not be read; the film then leaves it out
#     --fresh        start over, even if a run was stopped half way
#     --kit on|off   the publishing kit: the film, the thumbnails, titles, description, captions and what to do with them, in a
#                    folder kit/ beside the film (on; a draft has none)
#     --reel DIR     ReelRenderer, which makes the kit; built once with `swift build -c release`   (~/Downloads/wt-reelrenderer)
#
# Nothing is built and nothing is installed: macOS's own osascript, jsc, git and gh. The video encoder is Apple's software
# one, never the Mac's hardware encoder, which Sill streams with; it runs at low priority, a piece at a time, and waits
# while a device is connected to Sill. Stopped half way, the same command goes on from the last finished piece, with the
# numbers it had read (for twelve hours; --fresh reads them again). If a check of the finished picture finds something,
# everything is made all the same; it says so in its last line, and ends with 1.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
KIT=on REEL=$HOME/Downloads/wt-reelrenderer
HAND=$HOME/Downloads/sill-handoff
OUT=$HAND/video-100-days WORK=$HAND/next/video-100-days-2/work REPO=$HOME/Downloads/sill
STATS=windows DAYS=glow NAMES=on CREDITS=merged WITHOUT= SUPPORTERS= SPONSORS= ASOF= DRAFT= OFFLINE= FRESH= ENDING=both FACTSONLY= GAPS= HDR= REST=643 PEAK=1000 SPREAD= GRADED= REVIEW= TOCOME=
while [ $# -gt 0 ]; do
  case $1 in
    --kit) KIT=$2; shift ;; --reel) REEL=$2; shift ;;
    --stats) STATS=$2; shift ;; --days) DAYS=$2; shift ;; --names) NAMES=$2; shift ;; --credits) CREDITS=$2; shift ;; --without) WITHOUT=$2; shift ;; --ending) ENDING=$2; shift ;;
    --supporters) SUPPORTERS=$2; shift ;; --sponsors) SPONSORS=$2; shift ;;
    --out) OUT=$2; shift ;; --work) WORK=$2; shift ;; --repo) REPO=$2; shift ;; --as-of) ASOF=$2; shift ;;
    --draft) DRAFT=1 ;; --review) REVIEW=1 ;; --offline) OFFLINE=1 ;; --facts-only) FACTSONLY=1 ;; --with-gaps) GAPS=1 ;; --hdr) HDR=1 ;; --hdr-rest) REST=$2; shift ;; --hdr-peak) PEAK=$2; shift ;; --hdr-spread) SPREAD=$2; shift ;; --hdr-grade) GRADED=$2; shift ;; --fresh) FRESH=1 ;; --to-come) TOCOME=1 ;;
    -h|--help) awk 'NR>1&&!/^#/{exit} NR>1' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "finish.sh: unknown option $1 (--help)" >&2; exit 2 ;;
  esac; shift
done
case $STATS in windows|apps|keys|none) ;; *) echo "--stats is windows, apps, keys or none" >&2; exit 2 ;; esac
case $DAYS in glow|frame|light) ;; *) echo "--days is glow, frame or light" >&2; exit 2 ;; esac
case $ENDING in blue|plain) ENDINGS=$ENDING ;; both) ENDINGS="blue plain" ;; *) echo "--ending is blue, plain or both" >&2; exit 2 ;; esac
case $KIT in on|off) ;; *) echo "--kit is on or off" >&2; exit 2 ;; esac
[ -z "$DRAFT$FACTSONLY$REVIEW" ] || KIT=off
REEL=$REEL/.build/release/ReelRenderer
[ $KIT = off ] || [ -x "$REEL" ] || { echo "no ReelRenderer at $REEL: build it (swift build -c release), or --kit off" >&2; exit 2; }
case $SUPPORTERS in *[!0-9]*) echo "--supporters is a number" >&2; exit 2 ;; esac
JSC=/System/Library/Frameworks/JavaScriptCore.framework/Versions/Current/Helpers/jsc
NAME=Sill-100-days
mkdir -p "$OUT" "$WORK"
SPONSORS=${SPONSORS:-$OUT/sponsors-to-add.txt}
[ -e "$SPONSORS" ] || cat > "$SPONSORS" <<'FILE'
# The film's supporters: what cannot be read from here. Lines that begin with # are left alone.
#
# 1. How many people have supported Sill on Ko-fi and on Buy Me a Coffee, together? Put the number after the colon.
#    (GitHub's sponsors are counted by themselves, on the day the film is made.)
Ko-fi and Buy Me a Coffee:
#
# 2. The names to show with GitHub's sponsors, one on each line below: only people who are happy to be named, by handle,
#    as GitHub's are.
FILE
# This run draws from its own copy of the code, so editing it meanwhile cannot mix two versions in one film.
REPOSITORY=$(cd "$HERE/../.." && pwd); CODE=$(mktemp -d "$WORK/code.XXXXXX"); trap 'rm -rf "${CODE:?}"' EXIT
cp "$HERE"/*.{js,json,metal,py} "$REPOSITORY/site/app-store-badge.svg" "$CODE/"; HERE=$CODE
say() { echo "[$(date +%H:%M:%S)] $*"; }
FACTS=$WORK/facts.json
FILM=(--facts "$FACTS" --stats "$STATS" --days "$DAYS" --names "$NAMES" --credits "$CREDITS" --without="$WITHOUT")
host() { local command=$1; shift; osascript -l JavaScript "$HERE/host.js" "$command" "$@" "${FILM[@]}" 2> >(grep -v 'finishWriting should not be called' >&2); }
# Nothing is encoded while a device is connected to Sill (the repository's own check; it reads Sill's log).
# PATIENCE=600 in the environment gives up after ten minutes of that, for a run that holds something others wait for;
# the finished pieces are kept, and the same command goes on from them.
quiet() {
  local check=$REPOSITORY/Scripts/encoder-check/no-device.sh told= from=$SECONDS
  [ -x "$check" ] || return 0
  until "$check" >/dev/null 2>&1; do
    [ -n "$told" ] || say "a device is connected to Sill: waiting"; told=1; sleep 20
    [ -z "${PATIENCE:-}" ] || [ $((SECONDS - from)) -lt "$PATIENCE" ] || { say "still connected after $PATIENCE s: giving up for now"; return 1; }
  done
}
room() { # megabytes needed over the floor kept on this Mac
  local floor=10240 file=$HAND/tools/DISK-FLOOR.txt free; [ -r "$file" ] && floor=$(awk 'NR==1{print $1}' "$file")
  free=$(df -m / | awk 'NR==2{print $4}'); [ "$free" -ge $((floor + $1)) ] || { echo "only $free MB free; this needs $1 MB over the floor of $floor MB" >&2; exit 1; }
}

# 1. The facts, read now: GitHub and main as they are at this moment, so whoever has a merged change or a public sponsorship is in it.
# A run that was stopped goes on with its own.
whole() { # stops for a number that could not be read: it is never guessed, and it should not go missing unnoticed
  local gaps; gaps=$(/usr/bin/python3 -c 'import json, sys; print("; ".join("%s (%s)" % tuple(m) for m in json.load(open(sys.argv[1])).get("leftOut", [])))' "$1")
  [ -z "$gaps" ] || { echo "could not be read: $gaps" >&2; [ -n "$GAPS" ] || { echo "nothing is made without them: try again, or give --with-gaps to leave them out" >&2; return 1; }; }
}
if [ -n "$FACTSONLY" ]; then
  T=$CODE/facts; mkdir -p "$T"; FILM[1]=$T/facts.json
  /usr/bin/python3 "$HERE/facts.py" --repo "$REPO" --out "$T" --sponsors "$SPONSORS" --against "$FACTS" ${SUPPORTERS:+--supporters "$SUPPORTERS"} ${ASOF:+--as-of "$ASOF"} ${TOCOME:+--to-come}
  whole "$T/facts.json"; for e in $ENDINGS; do say "the $e ending:"; host words --ending "$e"; done
  say "nothing was made and nothing was changed"; exit 0
fi
CHOICES="$STATS $DAYS $NAMES $CREDITS $WITHOUT $SUPPORTERS $ASOF $(shasum < "$SPONSORS" | cut -c1-12)"
if [ -z "$FRESH$OFFLINE" ] && [ -f "$WORK/facts.json" ] && [ "$(find "$WORK/unfinished" -mmin -720 -exec cat {} \; 2>/dev/null)" = "$CHOICES" ]; then
  OFFLINE=1; say "going on with the run that was stopped (--fresh starts over)"
fi
if [ -n "$OFFLINE" ] && [ -f "$WORK/facts.json" ]; then say "facts: as read before"; else
  rm -f "$WORK/unfinished"; /usr/bin/python3 "$HERE/facts.py" --repo "$REPO" --out "$WORK" --sponsors "$SPONSORS" --against "$FACTS" ${SUPPORTERS:+--supporters "$SUPPORTERS"} ${ASOF:+--as-of "$ASOF"} ${TOCOME:+--to-come}
fi
whole "$FACTS"
echo "$CHOICES" > "$WORK/unfinished"
cp "$WORK/FACTS.md" "$OUT/FACTS.md"; cp "$WORK/facts.json" "$OUT/facts.json"
for e in $ENDINGS; do host words --ending "$e"; done    # before anything is drawn: can every line be read, and does nothing overlap?
# The publishing kit's words too: a title too long or a caption too brief is found now, not after the film is drawn.
[ $KIT = off ] || { host kit "$WORK/kit" --only words --ending "${ENDINGS%% *}"; "$REEL" kit --check "$WORK/kit/kit.json"; }

# 2. The sound.
for e in $ENDINGS; do (cd "$HERE" && "$JSC" score.js -- "$WORK/facts.json" words.json "$WORK/score-$e.wav" "$WORK/score-$e.txt" "$STATS" "$NAMES" "$WITHOUT" "$CREDITS" "$e"); done
cp "$WORK/score-${ENDINGS%% *}.txt" "$OUT/SOUND.txt"

# 3. The picture, in pieces of five seconds.
SHARED=$(host about | sed -E 's/.*"tease":([0-9.]+).*/\1/' | awk '{print int($1 * 60)}')    # up to this frame the endings are one film, and so are their pieces
KEY=$(cat "$HERE"/{film,devices,marks,party,host}.js "$HERE/wall.metal" "$HERE/words.json" "$WORK/facts.json" | cat - <(echo "$STATS $DAYS $NAMES $CREDITS $WITHOUT") | shasum | cut -c1-12)
piece() { # scale megabits first last file ending [more options for the frames]
  [ -s "$5" ] && return 0
  quiet || return 1; local t=$5.part.mp4; rm -f "$t"
  taskpolicy -c utility osascript -l JavaScript "$HERE/host.js" render "$t" --from "$3" --to "$4" --scale "$1" --rate "$2" "${FILM[@]}" --ending "$6" ${7:+$7} > "$5.log" 2>&1 \
    && mv "$t" "$5" || { echo "piece $3 to $4 failed:" >&2; tail -5 "$5.log" >&2; return 1; }
}
film() { # scale megabits file ending [options for HDR]
  local dir=$WORK/pieces/$KEY-x$1${5:+-hdr-$REST-$PEAK${SPREAD:+-$SPREAD}}${REVIEW:+-review} list=() i n=0 pids=() t0=$SECONDS FRAMES; mkdir -p "$dir"; FRAMES=$(host about --ending "$4" | sed -E 's/.*"frames":([0-9]+).*/\1/')
  name() { local last=$(($1 + 300)); [ $last -gt "$SHARED" ] && echo "$dir/$(printf %05d "$1")-$2.mp4" || echo "$dir/$(printf %05d "$1").mp4"; }
  for ((i = 0; i < FRAMES; i += 300)); do list+=("$(name "$i" "$4")"); done
  say "drawing $FRAMES frames at $((1080 * $1))p in ${#list[@]} pieces, the $4 ending${5:+, in HDR}"
  for ((i = 0; i < FRAMES; i += 300)); do
    local last=$((i + 300)); [ $last -gt "$FRAMES" ] && last=$FRAMES
    piece "$1" "$2" "$i" "$last" "$(name "$i" "$4")" "$4" "${5:-}" & pids+=($!); n=$((n + 1))
    if [ $((n % ${JOBS:-2})) = 0 ]; then for p in "${pids[@]}"; do wait "$p" || exit 1; done; pids=(); say "  $last of $FRAMES frames, $((SECONDS - t0)) s"; fi
  done
  for p in ${pids[@]+"${pids[@]}"}; do wait "$p" || exit 1; done
  host join "$3" "$WORK/score-$4.wav" "${list[@]}" --title "$(sed -n 's/.*"title-of-the-film": "\(.*\)",/\1/p' "$HERE/words.json")"
  host verify "$3" --ending "$4"
}
# The brightest whole frame goes into the file with the light no pixel passes: some screens decide by them how far to go.
light() { GRADE="--hdr-rest $REST --hdr-peak $PEAK${SPREAD:+ --hdr-spread $SPREAD}"; [ -n "${FRAME:-}" ] || FRAME=$(host light --every 4 $GRADE | tail -1 | cut -d, -f2); say "HDR: the brightest whole frame is $FRAME nits"; }
FOUND=
[ -z "$GRADED" ] || read -r REST PEAK SPREAD <<< "$(host grade --hdr-grade "$GRADED")"; [ -n "$PEAK" ] || { echo "--hdr-grade is distinct" >&2; exit 2; }
for e in $ENDINGS; do
  # The first ending asked for has the plain names; the other one says which it is.
  SELF=$NAME; [ "$e" = "${ENDINGS%% *}" ] && [ "$ENDING" != plain ] || SELF=$NAME-$e
  if [ -n "$REVIEW" ]; then
    [ "$e" = "${ENDINGS%% *}" ] && room 400 || room 200       # about 120 MB of pieces and a film as large; the other ending draws its last pieces only
    if [ -n "$HDR" ]; then light; FROM=$OUT/$SELF-HDR-1080p.mp4; film 1 20 "$FROM" "$e" "--hdr --light $PEAK,$FRAME $GRADE"
    else GRADE=; FROM=$OUT/$SELF-1080p.mp4; film 1 24 "$FROM" "$e"; fi
    host compare "$FROM" 12.5 31 48.5 64 72 85 $(host beats --ending "$e" | awk '{print $NF}') --ending "$e" $GRADE
    host motion "$FROM" --ending "$e" || FOUND="$FOUND motion-$e"
    host pops "$FROM" --ending "$e" || FOUND="$FOUND pops-$e"
    STILLS=$OUT/stills${SELF#"$NAME"}; rm -rf "${STILLS:?}"; host grab "$FROM" "$STILLS" $(host beats --ending "$e") --type jpg --prefix still
    host sheet "$OUT/contact-sheet${SELF#"$NAME"}.jpg" 5 480 "$STILLS"/*.jpg
    continue
  fi
  if [ -z "$DRAFT" ]; then
    room 3400
    film 2 68 "$OUT/$SELF-4K.mp4" "$e"
    host compare "$OUT/$SELF-4K.mp4" 2 12.5 31 48.5 64 72 85 91 $(host beats --ending "$e" | awk '{print $NF}') --scale 2 --ending "$e"
    FROM=$OUT/$SELF-4K.mp4
  fi
  room 500
  film 1 4 "$OUT/$SELF-1080p-phone.mp4" "$e"
  [ -n "$DRAFT" ] && FROM=$OUT/$SELF-1080p-phone.mp4
  host motion "$FROM" --ending "$e" || FOUND="$FOUND motion-$e"
  host pops "$FROM" --ending "$e" || FOUND="$FOUND pops-$e"
  [ -n "$DRAFT" ] || host pops "$OUT/$SELF-1080p-phone.mp4" --ending "$e" || FOUND="$FOUND small-copy"       # compressed harder: what fades may step there first

  if [ -n "$HDR" ] && [ -z "$DRAFT" ]; then
    room 1800
    light
    film 2 66 "$OUT/$SELF-HDR-4K.mp4" "$e" "--hdr --light $PEAK,$FRAME $GRADE"
    host compare "$OUT/$SELF-HDR-4K.mp4" 12.5 31 48.5 64 72 85 $(host beats --ending "$e" | awk '{print $NF}') --scale 2 --ending "$e" $GRADE
    host motion "$OUT/$SELF-HDR-4K.mp4" --ending "$e" || FOUND="$FOUND HDR-motion-$e"
    host pops "$OUT/$SELF-HDR-4K.mp4" --ending "$e" || FOUND="$FOUND HDR-pops-$e"
  fi

  # 4. Beside the film: the storyboard's moments out of the finished file, the thumbnail, the captions, the description, a contact sheet.
  STILLS=$OUT/stills${SELF#"$NAME"}
  rm -rf "${STILLS:?}"; host grab "$FROM" "$STILLS" $(host beats --ending "$e") --type jpg --prefix still
  host beside "$OUT" "$SELF" --ending "$e" $([ "$e" = "${ENDINGS%% *}" ] || echo "--only captions")       # all but the captions are the same
  host sheet "$OUT/contact-sheet${SELF#"$NAME"}.jpg" 5 480 "$STILLS"/*.jpg
done
# 5. The publishing kit, by ReelRenderer: everything in it from the facts this film was drawn with. The first ending is the one to publish.
if [ $KIT = on ]; then
  SELF=$NAME; [ "$ENDING" != plain ] || SELF=$NAME-plain
  host kit "$WORK/kit" --ending "${ENDINGS%% *}"
  "$REEL" kit "$WORK/kit/kit.json" "$OUT/kit" --film "$OUT/$SELF-4K.mp4" --small "$OUT/$SELF-1080p-phone.mp4" || FOUND="$FOUND publishing-kit"
fi
find "${WORK:?}/pieces" -mindepth 1 -maxdepth 1 -type d ! -name "$KEY-*" -exec rm -rf {} + 2>/dev/null || true
rm -f "$WORK/unfinished"; say "done: $OUT"; ls -la "$OUT" | awk 'NR>1{print $5, $9}' | grep -v ' \.*$'
[ -z "$FOUND" ] || { say "BUT LOOK AT THIS FIRST: a check found something, see above:$FOUND"; exit 1; }
