**Harness photos: the app is always the commit's own (2026-12-26, branch `harness-photos-same-second` from main at 6f4f3c6).**
A fault of the tool, found as a test compared an app before and after a change and saw no difference: Xcode had built nothing for
the second app ("built in 6 s", no file compiled) and the first one's program was kept under the second commit's name.

- Why: `photos.py` lays each commit's files into one shared source folder. Every file got its commit's date (rsync's `-a`), and the
  two commits were made in the same second. A changed file then had the date it had before, and Xcode goes by dates.
- Now only a file whose bytes changed gets a new date, and that date is now (`lay`). The others keep theirs, so the next build
  compiles only what changed, as the old comment meant; with `-a` every file was dated anew at each commit.
- Of the last fifty builds in the cache, that one alone had compiled nothing. No other photo was of the wrong app.
- Check: `harness-photos`, three cases more (49) and three mutants more, all 21 caught.
- Not run: a build with it (a device was connected to this Mac).
