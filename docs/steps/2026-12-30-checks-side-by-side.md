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
