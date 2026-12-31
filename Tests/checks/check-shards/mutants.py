"""Mutants of the shards and of the runner: each changes shards.py, run-all.sh, ci.yml, common.sh or module.py in one place, in a copy, and check.py runs against the
copy, which must fail (or not end within its limit). usage: mutants.py ROOT"""
import concurrent.futures, os, subprocess, sys, tempfile
HERE, ROOT = os.path.dirname(os.path.abspath(__file__)), sys.argv[1]
S, R, C, O, M = "Tests/checks/shards.py", "Tests/checks/run-all.sh", ".github/workflows/ci.yml", "Tests/checks/common.sh", "Tests/checks/module.py"
OPTION = {S: "--shards", R: "--run-all", C: "--ci", O: "--common", M: "--module"}
MUTANTS = [
    # The split.
    ("a new check in no shard", S, "known + sorted(n for n in names if n not in seconds)", "known"),
    ("a new check in every shard", S, "    return [sorted(s) for s in shards], sums", "    return [sorted(set(s) | {n for n in names if n not in seconds}) for s in shards], sums"),
    ("a new check first", S, "known + sorted(n for n in names if n not in seconds)", "sorted(n for n in names if n not in seconds) + known"),
    ("a new check weighs nothing", S, "seconds.get(name, average)", "seconds.get(name, 0)"),
    ("always the first shard", S, "i = sums.index(min(sums))", "i = 0"),
    ("the heaviest shard", S, "i = sums.index(min(sums))", "i = sums.index(max(sums))"),
    ("by name, not by time", S, "key=lambda n: (-seconds[n], n)", "key=lambda n: n"),
    ("the shortest first", S, "key=lambda n: (-seconds[n], n)", "key=lambda n: (seconds[n], n)"),
    ("equal times in the folder's order", S, "key=lambda n: (-seconds[n], n)", "key=lambda n: -seconds[n]"),
    ("the next shard's checks", S, "shards[int(one.group(1)) - 1]", "shards[int(one.group(1)) % len(shards)][1:]"),
    ("a check left out not seen", S, "    if left:\n", "    if False:\n"),
    ("a check in two not seen", S, "    if twice:\n", "    if False:\n"),
    ("no checks is fine", S, "    if not got:\n", "    if False:\n"),
    ("an empty shard is fine", S, "    elif not all(shards):", "    elif False:"),
    ("the folder's word for git's", S, 'return sorted(p.split("/")[0] for p in paths) or checks(here)', "return checks(here)"),
    ("a split that is not whole goes on", S, "    if wrong:\n        return 1\n", ""),
    ("a shard past the last", S, " and int(one.group(1)) <= int(one.group(2))", ""),
    # Measuring.
    ("the mutants' time as the check's", S, " (?!--mutants)", ""),
    ("a failure's time", S, r"passed +(\d+)s", r"(?:passed|FAILED) +(\d+)s"),
    ("the last time, not the longest", S, "max(int(m.group(1)), seconds.get(m.group(2), 0))", "int(m.group(1))"),
    ("a log with no times empties the file", S, "    if not seconds:\n", "    if False:\n"),
    # run-all.sh.
    ("--shard not heeded", R, '--shard) shard="${1:-none}"', '--shard) : "${1:-none}"'),
    ("a refused shard runs every check", R, '|| { echo "error: no shard $shard: nothing was checked" >&2; exit 2; }', '|| part="$(ls "$here")"'),
    ("a refused shard passes", R, 'nothing was checked" >&2; exit 2; }', 'nothing was checked" >&2; exit 0; }'),
    ("names beside a shard", R, "    if [ ${#names[@]} -gt 0 ]; then echo", "    if false; then echo"),
    ("a shard's first check dropped", R, 'done <<< "$part"', 'done <<< "${part#*$\'\\n\'}"'),
    ("a failing check passes", R, '    exit "${#failed[@]}"', "    exit 0"),
    # Side by side.
    ("two at once unless asked", R, 'shard="" jobs=1', 'shard="" jobs=2'),
    ("--jobs not heeded", R, '--jobs) jobs="${1:-none}"', '--jobs) : "${1:-none}"'),
    ("one more than asked", R, '-lt "$(places)"', '-le "$(places)"'),
    ("mutants beside others", R, '[ "$mutants$verbose" != 00 ]', '[ "$verbose" != 0 ]'),
    ("whole outputs mixed", R, '[ "$mutants$verbose" != 00 ]', '[ "$mutants" != 0 ]'),
    ("no check at once is fine", R, "[1-9]|[1-9][0-9]) ;;", "[0-9]|[1-9][0-9]) ;;"),
    ("a connected device not seen", R, 'if [ "${clients:-0}" -gt 0 ]', "if false"),
    ("a device long gone still counts", R, "-lt 120 ]", "-lt 12000 ]"),
    ("the log's first word, not its last", R, "'[0-9]+ clients?' | tail -n 1", "'[0-9]+ clients?' | head -n 1"),
    ("the lone ones while others go", R, '        if [ "$going" = " " ]; then\n            if [ ${#waiting', '        if [ ${#waiting[@]} -gt 0 ] || [ "$going" = " " ]; then\n            if [ ${#waiting'),
    ("the lone ones never let go", R, "            echo go 1<>", "            : 1<>"),
    ("the lone ones forgotten", R, 'then waiting+=("$i"); ', "then "),
    ("no turn given to a check", R, 'export SILL_CHECK_TURN="$work/$i"; ', ""),
    ("the summary in the order they ended", R, 'lines[$i]="$(printf \'  passed', 'lines[${#lines[@]}]="$(printf \'  passed'),
    ("a check that ended badly passes", R, 'echo "$status $((SECONDS', 'echo "0 $((SECONDS'),
    ("a killed check waited for", R, '; then what=ended; break; fi', "; then break; fi"),
    ("a killed check passes", R, 'echo "137 0 0 0 0"', 'echo "0 0 0 0 0"'),
    ("a compile not timed", R, '{ time "$swiftc"', '{ "$swiftc"'),
    ("the compiler's words lost", R, '"\\$@" 2>&7', '"\\$@" 2>/dev/null'),
    ("times not kept", R, '"$cpu" >> "$times"', '"$cpu" > /dev/null'),
    ("a script's turn not waited for", O, '    if [ -z "$turn" ]; then return 0; fi\n', "    return 0\n"),
    ("module.py's turn not waited for", M, "    alone(check)\n", ""),
    ("a folder nobody may open left behind", M, "                shutil.rmtree(p, onerror=retry)\n", "                os.rmdir(p)\n"),
    # Not here: "a read-only folder's file left behind" (the file's own retry taken out). Its folder's retry comes next and clears it, so no check can tell.
    ("a link followed out", M, "            if not os.path.islink(p) and os.path.isdir(p):", "            if os.path.isdir(p):"),
    ("module.txt's word not read", M, 'l.startswith("alone:") for l', 'l.startswith("lone:") for l'),
    # ci.yml.
    ("one at a time on GitHub", C, "run-all.sh --jobs 3 --shard \"$SHARD\"", "run-all.sh --shard \"$SHARD\""),
    ("a shard left out", C, "shard: [1, 2, 3]", "shard: [1, 3]"),
    ("a shard twice", C, "shard: [1, 2, 3]", "shard: [1, 2, 2]"),
    ("one more than there are", C, "/${{ strategy.job-total }}\n", "/4\n"),
    ("every shard the first", C, "SHARD: ${{ matrix.shard }}/", "SHARD: 1/"),
    ("the first failure stops the others", C, "      fail-fast: false\n      matrix:\n        shard:", "      fail-fast: true\n      matrix:\n        shard:"),
    ("the checks not waited for", C, "needs: [mac, checks, ios]", "needs: [mac, ios]"),
    ("the iOS app not waited for", C, "needs: [mac, checks, ios]", "needs: [mac, checks]"),
    ("skipped when a part fails", C, "    if: always() && (github.event_name", "    if: (github.event_name"),
    ("one success is enough", C, '[ "$MAC $CHECKS $IOS" != "success success success" ]', '[ "$MAC" != success ] && [ "$CHECKS" != success ] && [ "$IOS" != success ]'),
    ("only a failure is red", C, '[ "$MAC $CHECKS $IOS" != "success success success" ]', '[[ "$MAC $CHECKS $IOS" == *failure* ]]'),
    ("the checks' result not asked", C, "CHECKS: ${{ needs.checks.result }}", "CHECKS: success"),
    ("said, not red", C, "$CHECKS, Sill for iPhone and iPad $IOS\"\n            exit 1\n", "$CHECKS, Sill for iPhone and iPad $IOS\"\n"),
    ("the shards on a draft", C, "strategy.job-total }})\n    if: github.event_name != 'pull_request' || !github.event.pull_request.draft\n", "strategy.job-total }})\n"),
    ("a shard may fail unseen", C, "    timeout-minutes: 90\n", "    timeout-minutes: 90\n    continue-on-error: true\n"),
    ("stopped said as FAILED", C, "failure,*failure*) state", "failure,*) state"),
    ("a failure said as stopped", C, "failure,*failure*) state", "failure,*nothing*) state"),
    ("a job nobody waits for", C, "  # All of it passed, or this is red", "  more:\n    name: One more\n    runs-on: xcode-27\n\n  # All of it passed, or this is red"),
]


def judged(mutant):
    """(caught, its line)."""
    name, path, old, new = mutant
    text = open(os.path.join(ROOT, path), encoding="utf-8").read()
    if text.count(old) != 1: return False, "STALE (pattern found %d times): %s" % (text.count(old), name)
    with tempfile.TemporaryDirectory() as t:
        copy = os.path.join(t, os.path.basename(path)); open(copy, "w", encoding="utf-8").write(text.replace(old, new))
        try:
            r = subprocess.run([sys.executable, os.path.join(HERE, "check.py"), ROOT, OPTION[path], copy], capture_output=True, text=True, timeout=300)
            fails, said = [l for l in r.stdout.splitlines() if l.startswith("FAIL")], r.stderr[-200:]
            if r.returncode != 0 and not fails: fails = ["the check stopped: " + said.strip().split("\n")[-1]]
            if r.returncode == 0: fails = []
        except subprocess.TimeoutExpired:
            fails, said = ["no end within 300 s"], ""
    return bool(fails), "caught: %s (%s)" % (name, fails[0][:150]) if fails else "MISSED: %s %s" % (name, said)


# Four at a time: the check mostly waits for its stand-ins.
caught = 0
with concurrent.futures.ThreadPoolExecutor(4) as pool:
    for good, line in pool.map(judged, MUTANTS):
        caught += good; print(line, flush=True)
print("%d of %d mutants caught" % (caught, len(MUTANTS)))
sys.exit(0 if caught == len(MUTANTS) else 1)
