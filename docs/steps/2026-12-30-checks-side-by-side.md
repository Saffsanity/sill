**The pure checks can run side by side: `run-all.sh --jobs N`, and each says how long it compiled (2026-12-30, branch `checks-side-by-side` from main at 68619031d).**
The 254 checks ran strictly one after another: 118 of a CI run's 153 Mac minutes, on machines with three cores, and over an hour on this Mac.

- **`--jobs N`** runs N checks at once, the longest first (`shard-seconds.tsv`). One is the default, so nothing changes for who does not ask. What a check says, the
  summary, its order and the exit status are those of a run one by one. CI's three Macs ask for 3 each. It goes with neither `--mutants` (time limits of their own) nor `-v`.
- **Those that judge real time run alone, at the end: 29 of them, not six.** 31 have a clock. Every check's sources were searched for sleeps, clocks, run loops and listeners, and each read.
  Such a check says `alone` once it has compiled: it compiles beside the others, gives up its place, and runs when nothing else compiles or runs. Why not the
  whole check at the end: their compile is most of their time. `virtual-display-api`, on the first list, has a clock of its own and waits on nothing: it runs beside others.
  `combination-keys` and `key-row-layout` only have a clock that stops a run that never ends, and say so. `check-shards` fails a new check that has a clock and says neither.
- **How long each compiled.** A `swiftc` with a clock stands first in PATH; each check's line says the compile's seconds and the rest's, `.build/checks/times.tsv` has all.
  `harness-lists` calls /usr/bin/swiftc by its path and `mic-plugin` clang: those count as "the rest".
- **While a device is connected to this Mac's Sill, `--jobs` goes down to one**, read from Sill's own log before each start (its last "N clients", if it was
  written to in the last two minutes): the compiles kept Noah's stream from its frames on 2026-12-25. Not on battery: the work is the same, over sooner.
- **CLAUDE.md said "~5 min"** for all of the checks. It says over an hour.
- **Left as they are:** `nightly.yml` and `release.yml` still run every check one after another. `--jobs 3` there is one word each, once CI has shown that it holds on GitHub's Mac.
- **Found by this Mac's run of the fault list, 2026-12-30 evening (66 of 68):** two of main's own faults were caught by nothing, on main as here. "A shard past
  the last": `shards.py 4/3` without its guard ends in a Python traceback, which `run-all.sh` refuses just like the usage line, so the case that asks through
  `run-all.sh` could not tell. The split is now also asked directly. "No checks is fine": two empty shards are still a problem without that rule, under the
  other rule's words. The case now reads the words. Both faults fail the check now.
- **One case of this branch failed about one run in three**, "and times.tsv has them all": a check that waits for its turn has its wait taken off its
  seconds in all, and the wait is counted in whole seconds (bash 3.2 has no finer clock), so the row could say 1.2 s compiling and 1.1 s in all. `run-all.sh`
  now never says less in all than compiling. Eight runs of the check in a row hold. No fault for it in the list: it would be caught only by chance.
- **`module.py` died clearing away a folder nobody may open (found 2026-12-31 by the whole fault list of `device-files`, which stopped at its 24th
  fault with `open() missing required argument 'flags'`).** A fault there leaves a folder with no permissions; Python's `rmtree` then hands the
  opening that failed to `remove_tree`'s helper, which called it again with one argument. Main has this too. The helper now mends the modes and takes
  the folder away itself, once for each path. A case in `check-shards` (a folder closed to everybody, a read-only one, and a link leading out alone in
  a read-only folder): it fails on the tool as it was, with that very error. Two faults for it. A third, the file's own retry taken out, is not in
  the list: the folder's retry comes next and clears it, so no check can tell.
