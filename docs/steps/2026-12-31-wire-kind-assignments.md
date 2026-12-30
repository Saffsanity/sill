**Keep the missing-kind test working as the registry grows (2026-12-31, branch `test/wire-kind-assignments` from main at 68619031).**

The registry already claims kind 67 for `macKey`. Adding a case named `extra` with that number
exercises an existing claim, so the check no longer says that a line is missing. The same
literal also appears in the renumbering test. Pick a free byte for those two edits from the
clean registry, skipping all kind and held rows and the range 250–255. Stop if none remains.
Keep the specific diagnostic for each edit. The registry and production code stay unchanged.

Ran `bash Tests/checks/wire-registry/run.sh` and the same command with `--mutants`.
The latter caught 24 of 25 before the fix and 25 of 25 after. In memory, holding 68 and
then claiming 69 moved the candidate to 69 and 70 respectively. Filling the range failed
with an explicit diagnostic.
