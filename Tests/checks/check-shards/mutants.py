"""Mutants of the shards: each changes shards.py, run-all.sh or ci.yml in one place, in a copy, and check.py runs against the
copy, which must fail (or not end within its limit). usage: mutants.py ROOT"""
import os, subprocess, sys, tempfile
HERE, ROOT = os.path.dirname(os.path.abspath(__file__)), sys.argv[1]
S, R, C = "Tests/checks/shards.py", "Tests/checks/run-all.sh", ".github/workflows/ci.yml"
OPTION = {S: "--shards", R: "--run-all", C: "--ci"}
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
    # ci.yml.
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
caught = 0
for name, path, old, new in MUTANTS:
    text = open(os.path.join(ROOT, path), encoding="utf-8").read()
    if text.count(old) != 1:
        print("STALE (pattern found %d times): %s" % (text.count(old), name)); continue
    with tempfile.TemporaryDirectory() as t:
        copy = os.path.join(t, os.path.basename(path)); open(copy, "w", encoding="utf-8").write(text.replace(old, new))
        try:
            r = subprocess.run([sys.executable, os.path.join(HERE, "check.py"), ROOT, OPTION[path], copy], capture_output=True, text=True, timeout=120)
            fails, said = [l for l in r.stdout.splitlines() if l.startswith("FAIL")], r.stderr[-200:]
            if r.returncode != 0 and not fails: fails = ["the check stopped: " + said.strip().split("\n")[-1]]
            if r.returncode == 0: fails = []
        except subprocess.TimeoutExpired:
            fails, said = ["no end within 120 s"], ""
    if fails: caught += 1; print("caught: %s (%s)" % (name, fails[0][:150]))
    else: print("MISSED: %s %s" % (name, said))
print("%d of %d mutants caught" % (caught, len(MUTANTS)))
sys.exit(0 if caught == len(MUTANTS) else 1)
