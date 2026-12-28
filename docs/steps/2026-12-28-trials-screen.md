**Trials: a test build lists what to try by hand, and the answers come back as a file (2026-12-28, branch `trials-screen` from main at d46c44f).**
Noah's results on a build came back between chat messages and got lost. He was offered seven tools and said: "Work on all 7 of
these suggestions." This is one of them. The mockup and this draft were made together, so that a yes costs nothing more.

- **On the device.** At the foot of Settings' first screen, over the version: Trials, with how many are done. Its page has the
  tree it was built from on top, then each draft's trials under what the draft does, one open at a time: what to do, what
  failure looks like, a note, and Pass, Fail and Skip. It opens at the first one still to do. Pass and Skip go on to the next,
  Fail stays with the note ready. The same button again takes an answer back.
- **Test builds alone.** Both files are inside `#if DEBUG`, the Release configuration leaves them and the list out
  (`EXCLUDED_SOURCE_FILE_NAMES`), `release-ios.sh` refuses an app that has either, and `Tests/checks/trials` holds all of it.
  The list in the repository is empty, and an empty list shows no row: a Debug build from Xcode is as it was.
- **Nothing new on the wire.** Each answer is kept on the device at once (Application Support/Trials, a file for each tree).
  Closing the page sends what the Mac has not kept, with Send Files' own way, as "Sill Trials ‹commit› ‹device› ‹time›.json".
  It counts as sent when the Mac says it kept it, so a stop on the way sends it again the next time. Without a Mac that takes
  files the answers stay, and the page says so; Copy Answers puts them on the clipboard as text.
- **Where they land.** Sill's folder for files on the Mac: the one chosen in its Settings, else Downloads/Sill. On Noah's Mac
  that is also the folder of the repository's clone, Downloads/sill: the disk takes both names for one. That clone ignores
  "Sill Trials *.json" for itself alone (its .git/info/exclude, 2026-12-28), so no answer shows as untracked there or gets into
  a commit. `git clean -x` would still delete them. `Scripts/trials.py read` prints them.
- **Where the list comes from.** `Scripts/trials.py make --tree DIR`, after the tree is assembled and before the app is built:
  the steps for Noah in the description of every open pull request whose head is in the tree. Or a hand-back's `noahSteps`,
  a TRIAL.md, VERIFY.md. What failure looks like is taken from the step's own words and never made up: a step without it is
  named, and the page says so. A trial that passed on the same head with the same words is left out the next time.
- **English alone.** Not in what people get, so not in the nine languages and not in the tables: right for a build's own page,
  as Debug Mode's line is.
- **Meets.** The sheet and the row are two short blocks in HostSettingsPanel.swift. The languages' tree: `localization` may
  want the page's words named among those that stay English.
