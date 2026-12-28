**A check's mutants in one build (2026-12-28, branch `mutants-once` from main at d46c44f, PR #805).** Noah: "Work on all 7 of
these suggestions."; this is the one about fault tests. Nearly every draft of that night came back "mutants written, not
run": each mutant was a compile of its own. No app changes: only `Tests/checks/` and the docs.

What it does: `run_mutants` (common.sh) hands every check's `mutants.py` to `Tests/checks/mutants_once.py`. A `swiftc` of
its own first in the scripts' PATH notes what each mutant changes, without compiling; every one that lies in a function's
body, a property's first value or a parameter's default (`swift_bodies.py`) becomes `if __sillOn(7) { … } else { … }` in one
copy of the sources; that is compiled once; `mutants.py` then runs again and each such compile is a small script that starts
the one build with `SILL_CHECK_MUTANT=7`. The verdicts, words, counts and time limits stay the script's own, so no
mutants.py changed.

Decisions:
- The whole body is written twice, not the changed expression alone: the replaced text is seldom an expression by itself
  (`, same(given, pass) else`), and a body means the same inside an `if`. Never a `switch` statement: a `break` in the
  mutant would leave the switch and not its loop.
- A first value uses an `if` expression, whose branches Swift types one by one, so `3` never becomes `3.0` because its
  mutant is; a default uses `? :`, its type being written.
- The original comes from run.sh's own compile, and run.sh itself must pass in the one build with no mutant on, or every
  mutant goes the old way. A place must still be itself with the mutant in it (one that closes a brace is not).
- New: a mutant's process is stopped at 2 GB of memory (only time was limited before; 2026-12-26's runaway took 15 GB).

Measured (this Mac, under heavy.sh, other work beside it), `--compare`, every verdict the same both ways in all five:

| check | verdicts | one build | one by one |
| --- | --- | --- | --- |
| camera-wire (with StreamProtocol) | 45 | 122 s | 2,154 s |
| cli-arguments | 53 | 93 s | 441 s |
| quick-open | 134 | 26 s | 162 s |
| live-activities | 110 | 40 s | 122 s |
| away-wire | 9 | 14 s | 25 s |

Through the one build alone: key-strokes, 229 of 229 caught in 317 s; gamepad, 354 of 355 in 1,152 s (one of its mutants
takes 41 to 42 s by itself, so about four hours before). The one not caught, "a narrow line on one row", is not caught the
old way either: a gap in `gamepad`'s check that main has had, found because its whole list was run.

How many can share a build, over every check with mutants (`--plan`, nothing compiled): 13,568 of 14,138 compiles, 126 by
themselves (49 of them `compatibility`'s, a wire message's own fields), and the rest the same sources again or no change to
a compiled file.

`mutants_once.py --in WORKTREE NAME` does the same for a worktree whose branch has no such file yet.

Not verified: every check's mutants through the one build (hours; `run-all.sh --mutants` or CI's mutants run does it).
