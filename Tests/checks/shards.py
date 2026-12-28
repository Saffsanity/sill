#!/usr/bin/env python3
"""The pure checks split over machines that run side by side: CI's jobs "Pure checks (1 of 3)" and so on
(.github/workflows/ci.yml), each `Tests/checks/run-all.sh --shard I/N`.

    python3 Tests/checks/shards.py I/N                 the checks of shard I of N, one a line
    python3 Tests/checks/shards.py --plan N            every shard, how long it should take, its checks
    python3 Tests/checks/shards.py --from-log LOG...   measure again: writes shard-seconds.tsv from logs of
                                                       run-all.sh (its own, or a CI job's:
                                                       `gh run view --job ID --log`), the longest of each

Every folder with a run.sh is a check, as in run-all.sh; nothing lists them by hand. shard-seconds.tsv holds
only how long each took, so that the shards end together: the longest check goes first, each to the shard with
the least so far. A check that is not in it yet (a new one) comes after those, in the order of the names, to
the shard with the least, and counts as the average one: adding a check edits nothing here and moves no other.
A name in the file that is no check any more is passed over. The same folders and the same file always give the
same split.

Before it prints a shard it looks at the whole split, against git's own list of the run.sh files: a check in
no shard, or in two, is an error, so none can sit out CI unseen. Tests/checks/check-shards tries all of it.
"""
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
SECONDS = "shard-seconds.tsv"
HEADER = ("# How long each pure check took on GitHub's Mac, in seconds: written by shards.py --from-log, never by hand.\n"
          "# It only balances the shards. A check that is not here runs all the same (shards.py says how).\n")


def checks(here):
    """Every check: a walk of the folder, as run-all.sh's own."""
    return sorted(d for d in os.listdir(here) if os.path.isfile(os.path.join(here, d, "run.sh")))


def expected(here):
    """The checks found another way: git's index (the walk if git can't answer)."""
    r = subprocess.run(["git", "-C", here, "ls-files", "-z", "--", "*/run.sh"], capture_output=True)
    paths = [p for p in r.stdout.decode().split("\0") if p.count("/") == 1] if r.returncode == 0 else []
    return sorted(p.split("/")[0] for p in paths) or checks(here)


def measured(here):
    path = os.path.join(here, SECONDS)
    if not os.path.isfile(path):
        return {}
    with open(path, encoding="utf-8") as f:
        rows = [l.rstrip("\n").split("\t") for l in f if l.strip() and not l.startswith("#")]
    return {name: int(seconds) for name, seconds in rows}


def split(names, seconds, count):
    """`count` lists of names, and how long each should take."""
    known = sorted((n for n in names if n in seconds), key=lambda n: (-seconds[n], n))
    average = max(1, round(sum(seconds[n] for n in known) / len(known))) if known else 1
    shards, sums = [[] for _ in range(count)], [0] * count
    for name in known + sorted(n for n in names if n not in seconds):
        i = sums.index(min(sums))
        shards[i].append(name)
        sums[i] += seconds.get(name, average)
    return [sorted(s) for s in shards], sums


def problems(shards, want):
    """What is wrong with a split; empty when each check is in exactly one shard."""
    got = [n for s in shards for n in s]
    found = []
    left = [n for n in want if n not in got]
    if left:
        found.append("in no shard: " + ", ".join(left))
    twice = sorted({n for n in got if got.count(n) > 1})
    if twice:
        found.append("in two shards: " + ", ".join(twice))
    if not got:
        found.append("there are no checks")
    elif not all(shards):
        found.append(f"{len(shards)} shards for {len(got)} checks: one has nothing to do")
    return found


def from_logs(here, logs):
    seconds = {}
    for log in logs:
        with open(log, encoding="utf-8", errors="replace") as f:
            for line in f:
                m = re.search(r"(?:^|\s)passed +(\d+)s +([a-z0-9][a-z0-9-]*) (?!--mutants)", line)
                if m:
                    seconds[m.group(2)] = max(int(m.group(1)), seconds.get(m.group(2), 0))
    if not seconds:
        print("shards: no \"passed  12s  name\" line of run-all.sh in " + ", ".join(logs), file=sys.stderr)
        return 1
    with open(os.path.join(here, SECONDS), "w", encoding="utf-8") as f:
        f.write(HEADER + "".join(f"{n}\t{s}\n" for n, s in sorted(seconds.items())))
    print(f"shards: {len(seconds)} checks, {sum(seconds.values())} s in all, written to {SECONDS}")
    return 0


def main(argv, here=HERE):
    args = argv[1:]
    if len(args) > 1 and args[0] == "--from-log":
        return from_logs(here, args[1:])
    plan = re.fullmatch(r"[1-9]\d?", args[1]) if len(args) == 2 and args[0] == "--plan" else None
    one = re.fullmatch(r"([1-9]\d?)/([1-9]\d?)", args[0]) if len(args) == 1 else None
    if not plan and not (one and int(one.group(1)) <= int(one.group(2))):
        print("usage: Tests/checks/shards.py I/N (1/3, 2/3 or 3/3 of three) | --plan N | --from-log LOG...", file=sys.stderr)
        return 2
    names, seconds = checks(here), measured(here)
    shards, sums = split(names, seconds, int(plan.group() if plan else one.group(2)))
    wrong = problems(shards, expected(here))
    for p in wrong:
        print(f"shards: {p}", file=sys.stderr)
    if wrong:
        return 1
    if plan:
        for i, (shard, total) in enumerate(zip(shards, sums), 1):
            new = [n for n in shard if n not in seconds]
            print(f"{i} of {len(shards)}: {len(shard)} checks, about {total} s"
                  + (f", {len(new)} not measured yet ({', '.join(new)})" if new else ""))
            print("  " + " ".join(f"{n}={seconds.get(n, '?')}" for n in shard))
    else:
        print("\n".join(shards[int(one.group(1)) - 1]))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
