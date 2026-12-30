# Sourced by every Tests/checks/<name>/run.sh once it has set `here` (its own folder).
#
# Sets `root` (the repository: every path in a check's compile line starts there), `name` (the
# check's folder name) and `out` (.build/checks/<name>: its binary, data and logs; .build is
# git-ignored), makes `out`, and changes to `root`. Gives `run_mutants` and `alone`.
set -euo pipefail
root="$(cd "$here/../../.." && pwd)"
name="$(basename "$here")"
out="$root/.build/checks/$name"
mkdir -p "$out"
cd "$root"

# alone: a check that waits on real time or answers on loopback calls it once it has compiled, just before what must not run
# beside anything else. Under run-all.sh --jobs it waits there for its turn, when nothing else compiles or runs, and gives up
# its place meanwhile; anywhere else it does nothing. A check through module.py says it with a line `alone: WHY` in its
# module.txt instead. Tests/checks/check-shards fails a check that sleeps, reads a clock or listens and says neither.
alone() {
    local turn="${SILL_CHECK_TURN:-}" word
    unset SILL_CHECK_TURN
    if [ -z "$turn" ]; then return 0; fi
    exec 7<> "$turn"                    # held open from before the question, so the answer is never lost
    echo "waits $(basename "$turn")" >> "$(dirname "$turn")/events"
    read -r word <&7
    exec 7>&-
}

# run_mutants COMMAND [ARG...]: runs a check's mutants script. Each mutant changes the checked source
# in one place, is compiled with the check (most of them in one build) and must make the check fail. The script's last word is
# a count, "12 of 12 mutants caught" or "mutants caught: 12 of 12", and some scripts exit 0 whatever
# it says, so the count decides: every mutant caught and a zero exit, or this returns 1.
run_mutants() {
    local log="$out/mutants.log" status summary=""
    set +e
    # Through mutants_once.py: every mutant that can be a switch in one build, the others a compile each, the same
    # verdicts from the check's own script. SILL_MUTANTS_OLD=1: the script alone, a compile a mutant.
    local once=(python3 "$here/../mutants_once.py" "$name" --)
    if [ -n "${SILL_MUTANTS_OLD:-}" ]; then once=(env); fi
    PYTHONUNBUFFERED=1 "${once[@]}" "$@" 2>&1 | tee "$log"   # unbuffered: each mutant's line as it is judged
    status=${PIPESTATUS[0]}
    set -e
    summary="$(grep -E '[0-9]+ of [0-9]+ mutants caught|mutants caught: [0-9]+ of [0-9]+' "$log" | tail -n 1 || true)"
    if [[ "$summary" =~ ([0-9]+)\ of\ ([0-9]+) ]] && [ "${BASH_REMATCH[1]}" = "${BASH_REMATCH[2]}" ] && [ "$status" -eq 0 ]; then
        echo "$name: every mutant caught (${BASH_REMATCH[1]} of ${BASH_REMATCH[2]})"
        return 0
    fi
    echo "$name: mutants FAILED (exit status $status; ${summary:-no count printed}); the log is $log" >&2
    return 1
}
