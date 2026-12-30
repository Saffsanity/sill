#!/bin/bash
# Runs the pure checks. Each folder's run.sh compiles the app's own source files it names together
# with its main.swift (swiftc; no Xcode project, no package build) and runs the result. Nothing here
# needs a device, Screen Recording, Accessibility, the video encoder or any network but loopback.
#
#   Tests/checks/run-all.sh                   every check (over an hour since late 2026)
#   Tests/checks/run-all.sh policy fence      only these
#   Tests/checks/run-all.sh --mutants [...]   also each check's mutants (slow: the lot takes well over an hour)
#   Tests/checks/run-all.sh -v [...]          show every check's whole output as it runs
#   Tests/checks/run-all.sh --shard 1/3       the first of three parts that take about as long (shards.py), as CI runs them
#   Tests/checks/run-all.sh --jobs 4 [...]    four at a time instead of one (a Mac with a device connected to Sill: one)
#   Tests/checks/run-all.sh --optimized [...] every check compiled with the optimiser on, as the nightly runs them
#   Tests/checks/run-all.sh --list [...]      only print the names of the checks it would run
#
# With --jobs, what a check says and what is printed at the end are the same, in the same order. A check that waits on real
# time or answers on loopback compiles beside the others and then waits for its turn (common.sh, `alone`): those run by
# themselves, one after another, once nothing else compiles or runs. The longest checks start first.
#
# After each check stands how long it compiled (every `swiftc` it called) and how long all the rest took, its own run above
# all; .build/checks/times.tsv has them all, with the processor's seconds.
#
# A check compiles whichever way it is quicker in all, with the optimiser (-O) or without (-Onone): most take their time
# compiling. --optimized turns it on for every one, so what only the optimiser breaks is seen once a night.
#
# Each check's output goes to .build/checks/<name>/run.log (and mutants-run.log). A failing check's FAIL
# lines and last lines are printed here. The exit status is the number of checks that failed. Every
# folder with a run.sh is a check: one whose run.sh is not executable fails rather than being
# skipped, so a new check can't sit out CI unnoticed.
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../.." && pwd)"
mutants=0 verbose=0 list=0 shard="" jobs=1 optimized=0
names=()
while [ $# -gt 0 ]; do
    arg="$1"; shift
    case "$arg" in
        --mutants) mutants=1 ;;
        -v|--verbose) verbose=1 ;;
        --list) list=1 ;;
        --optimized) optimized=1 ;;
        --shard) shard="${1:-none}"; if [ $# -gt 0 ]; then shift; fi ;;
        --jobs) jobs="${1:-none}"; if [ $# -gt 0 ]; then shift; fi ;;
        -h|--help) awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "$0"; exit 0 ;;
        -*) echo "usage: Tests/checks/run-all.sh [--mutants] [-v] [--list] [--optimized] [--jobs N] [--shard I/N | check ...]" >&2; exit 2 ;;
        *) names+=("$arg") ;;
    esac
done
case "$jobs" in
    [1-9]|[1-9][0-9]) ;;
    *) echo "error: --jobs takes how many checks may go at once, 1 to 99" >&2; exit 2 ;;
esac
if [ "$jobs" != 1 ] && [ "$mutants$verbose" != 00 ]; then
    # Mutants have time limits of their own, and whole outputs would mix.
    echo "error: --jobs goes with neither --mutants nor -v" >&2
    exit 2
fi
if [ -n "$shard" ]; then
    if [ ${#names[@]} -gt 0 ]; then echo "error: --shard takes no names: it is a part of every check" >&2; exit 2; fi
    # shards.py refuses a split that leaves a check out or has one twice: then nothing runs and this fails.
    part="$(python3 "$here/shards.py" "$shard")" || { echo "error: no shard $shard: nothing was checked" >&2; exit 2; }
    while IFS= read -r name; do if [ -n "$name" ]; then names+=("$name"); fi; done <<< "$part"
elif [ ${#names[@]} -eq 0 ]; then
    for dir in "$here"/*/; do
        if [ -f "$dir/run.sh" ]; then names+=("$(basename "$dir")"); fi
    done
fi
if [ ${#names[@]} -eq 0 ]; then
    echo "error: no checks: no Tests/checks/<name>/run.sh" >&2
    exit 1
fi
if [ "$list" = 1 ]; then printf '%s\n' "${names[@]}"; exit 0; fi

work="$(mktemp -d "${TMPDIR:-/tmp}/run-all.XXXXXX")"
# Stopped (Ctrl-C, a heavy job ended): what runs beside this script goes too, with everything it started.
stop_all() { local child; for child in $(pgrep -P "$1"); do stop_all "$child"; kill "$child" 2>/dev/null; done; }
trap 'if [ "$jobs" != 1 ]; then stop_all $$; fi; rm -rf "$work"' EXIT

# A `swiftc` first in PATH that is the real one with a clock: each compile's seconds go to $SILL_COMPILE_TIMES.
if swiftc="$(command -v swiftc)"; then
    mkdir "$work/bin"
    cat > "$work/bin/swiftc" <<EOF
#!/bin/bash
if [ $optimized = 1 ]; then
    given=("\$@"); set --
    for word in \${given[@]+"\${given[@]}"}; do if [ "\$word" = -Onone ]; then word=-O; fi; set -- "\$@" "\$word"; done
fi
TIMEFORMAT=%R
exec 8>> "\${SILL_COMPILE_TIMES:-/dev/null}"
{ time "$swiftc" "\$@" 2>&7 7>&- 8>&-; } 7>&2 2>&8
EOF
    chmod +x "$work/bin/swiftc"
    PATH="$work/bin:$PATH"
fi

# What is to run: each check, and its mutants after it.
folders=() labels=()
for name in "${names[@]}"; do
    folders+=("$name"); labels+=("$name")
    if [ "$mutants" = 1 ] && [ -f "$here/$name/mutants.py" ]; then folders+=("$name"); labels+=("$name --mutants"); fi
done

# The log of number I.
log_of() { case "${labels[$1]}" in *" --mutants") echo "$root/.build/checks/${folders[$1]}/mutants-run.log" ;; *) echo "$root/.build/checks/${folders[$1]}/run.log" ;; esac; }

# Runs number I; its exit status, whole seconds, seconds compiling, seconds in all and the processor's go to $work/I.result.
run_one() {
    local i="$1" name="${folders[$1]}" log args=() status start
    if [ ! -f "$here/$name/run.sh" ] || [ ! -x "$here/$name/run.sh" ]; then echo "none 0 0 0 0" > "$work/$i.result"; return; fi
    case "${labels[$i]}" in *" --mutants") args=(--mutants) ;; esac
    mkdir -p "$root/.build/checks/$name"
    log="$(log_of "$i")"
    export SILL_COMPILE_TIMES="$work/$i.compiles"
    : > "$SILL_COMPILE_TIMES"
    local TIMEFORMAT='%R %U %S'
    start=$SECONDS
    if [ "$verbose" = 1 ]; then
        { time "$here/$name/run.sh" ${args[@]+"${args[@]}"} 2>&1 | tee "$log"; status=${PIPESTATUS[0]}; } 2> "$work/$i.time"
    else
        { time "$here/$name/run.sh" ${args[@]+"${args[@]}"} > "$log" 2>&1; status=$?; } 2> "$work/$i.time"
    fi
    echo "$status $((SECONDS - start)) $(awk '{ s += $1 } END { printf "%.1f", s }' "$SILL_COMPILE_TIMES") $(tail -n 1 "$work/$i.time" | awk '{ printf "%.1f %.1f", $1, $2 + $3 }')" > "$work/$i.result"
}

# Says how number I ended, and keeps its line for the summary.
lines=() bad=() waited=()
say() {
    local i="$1" name="${folders[$1]}" label="${labels[$1]}" log status seconds compiling all cpu last
    read -r status seconds compiling all cpu < "$work/$i.result"
    if [ "$status" = none ]; then
        if [ ! -f "$here/$name/run.sh" ]; then
            echo "error: no check named '$name' (no Tests/checks/$name/run.sh)" >&2
        else
            echo "error: Tests/checks/$name/run.sh is not executable: chmod +x it (git keeps the bit)" >&2
            lines[$i]="$(printf '  FAILED  %4ss  %-26s run.sh is not executable' 0 "$name")"
        fi
        bad[$i]=1
        return
    fi
    # What it stood waiting for its turn is no time of its own.
    seconds=$((seconds > ${waited[$i]:-0} ? seconds - ${waited[$i]:-0} : 0))
    all="$(awk -v a="$all" -v w="${waited[$i]:-0}" 'BEGIN { printf "%.1f", (a > w ? a - w : 0) }')"
    log="$(log_of "$i")"
    awk -v c="$compiling" -v a="$all" 'BEGIN { r = a - c; printf "    %.0f s compiling, %.0f s the rest\n", c, (r > 0 ? r : 0) }'
    printf '%s\t%s\t%s\t%s\n' "$label" "$compiling" "$all" "$cpu" >> "$times"
    last="$(grep -v '^[[:space:]]*$' "$log" | tail -n 1 | cut -c1-110)"
    if [ "$status" -eq 0 ]; then
        lines[$i]="$(printf '  passed  %4ss  %-26s %s' "$seconds" "$label" "$last")"
    else
        lines[$i]="$(printf '  FAILED  %4ss  %-26s exit status %s' "$seconds" "$label" "$status")"
        bad[$i]=1
        if [ "$verbose" = 0 ]; then
            echo "---- $label failed (exit status $status); its FAIL lines:"
            grep -E '^(FAIL|MISSED)|NOT CAUGHT|NOT APPLIED|did not compile|DOES NOT COMPILE|error:' "$log" | head -n 40 || true
            echo "---- its last 25 lines ($log):"
            tail -n 25 "$log"
            echo "----"
        fi
    fi
}

# How many may go at once now: --jobs, but one while a device is connected to this Mac's Sill (its log says how many every
# half minute at least; one that has said nothing for two minutes is a Sill that is not running).
places() {
    local sill="${SILL_CHECKS_LOG:-$HOME/Library/Logs/Sill/Sill.log}" clients=""
    if [ -f "$sill" ] && [ $(($(date +%s) - $(stat -f %m "$sill"))) -lt 120 ]; then
        clients="$(tail -c 6000 "$sill" | LC_ALL=C grep -aoE '[0-9]+ clients?' | tail -n 1 | tr -dc 0-9)"
    fi
    if [ "${clients:-0}" -gt 0 ]; then echo 1; else echo "$jobs"; fi
}

unset SILL_CHECK_TURN                 # a run-all.sh that a check runs gives its own turns
started=$SECONDS
mkdir -p "$root/.build/checks"
times="$root/.build/checks/times.tsv"
printf '# check\tseconds compiling\tseconds in all\tseconds of processor (run-all.sh --jobs %s)\n' "$jobs" > "$times"
if [ "$jobs" = 1 ]; then
    for ((i = 0; i < ${#folders[@]}; i++)); do
        if [ -x "$here/${folders[$i]}/run.sh" ]; then echo "==> ${labels[$i]}"; fi
        run_one "$i"
        say "$i"
    done
else
    # The longest first, by the times shards.py keeps; one that was never measured before those.
    order=($(printf '%s\n' "${folders[@]}" | awk -v file="$here/shard-seconds.tsv" '
        BEGIN { while ((getline line < file) > 0) { split(line, part, "\t"); seconds[part[1]] = part[2] } }
        { print ($1 in seconds ? seconds[$1] : 9999), NR - 1 }' | sort -k1,1nr -k2,2n | cut -d' ' -f2))
    mkfifo "$work/events"
    exec 9<> "$work/events"
    pids=() going=" " waiting=() next=0
    while :; do
        while [ "$next" -lt ${#order[@]} ] && [ "$(set -- $going; echo $#)" -lt "$(places)" ]; do
            i="${order[$next]}"; next=$((next + 1))
            mkfifo "$work/$i"
            ( trap - EXIT; exec 9>&-; export SILL_CHECK_TURN="$work/$i"; run_one "$i"; echo "ended $i" >> "$work/events" ) < /dev/null &
            pids[$i]=$!; going="$going$i "
        done
        if [ "$going" = " " ]; then
            if [ ${#waiting[@]} -eq 0 ]; then break; fi
            i="${waiting[0]}"; waiting=(${waiting[@]+"${waiting[@]:1}"})      # nothing else goes: the next one alone
            going=" $i "; waited[$i]=$((SECONDS - waited[$i]))
            echo go 1<> "$work/$i"
        fi
        what="" i=""
        if ! read -r -t 5 what i <&9; then
            # One whose process is gone without a word (killed) has failed; nothing waits for it for ever.
            for i in $going; do
                if ! kill -0 "${pids[$i]}" 2>/dev/null; then what=ended; break; fi
            done
            if [ "$what" != ended ]; then continue; fi
            if [ ! -s "$work/$i.result" ]; then echo "137 0 0 0 0" > "$work/$i.result"; fi
        fi
        case "$going" in *" $i "*) ;; *) continue ;; esac
        going="${going/ $i / }"
        if [ "$what" = waits ]; then waiting+=("$i"); waited[$i]=$SECONDS; continue; fi
        if [ -x "$here/${folders[$i]}/run.sh" ]; then echo "==> ${labels[$i]}"; fi
        say "$i"
    done
fi

failed=()
for i in ${bad[@]+"${!bad[@]}"}; do failed+=("${labels[$i]}"); done
echo
echo "Pure checks${shard:+, shard $shard}, $((SECONDS - started)) s in all:"
if [ ${#lines[@]} -gt 0 ]; then printf '%s\n' "${lines[@]}"; fi
if [ ${#failed[@]} -gt 0 ]; then
    echo "FAILED: ${failed[*]}"
    exit "${#failed[@]}"
fi
echo "All passed."
