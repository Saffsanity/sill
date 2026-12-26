**The command-line host refuses an argument it doesn't know (2026-12-26, branch `cli-unknown-flag` from main at 8ac07f8).**

Why: that morning an agent ran `SillHost --help` to read its options. The program ignored what it didn't know and started a
real host: for 17 minutes it advertised itself on the network, had asked the hardware encoder for one frame, and read the
Mac's windows and installed apps. No device connected.

What it does now:
- `SillHost` reads its arguments before anything else (main.swift's second statement). One it doesn't know, a value where none
  belongs, a missing value or one it doesn't take: one line on stderr that names the argument, exit status 2. `--help` or `-h`
  beside anything prints the list on stdout, exit status 0.
- One table, `HostArgument` (Sources/SillHostCLI/HostArguments.swift), holds every argument, its values and its line in
  `--help`; the parsing (`CommandLineArguments.swift`), main.swift and docs/BUILD-AND-RUN.md's list all come from it.
  main.swift reads `CommandLine` once, so an argument outside the table cannot be read; `Tests/checks/cli-arguments` fails when
  one is, when one in the table is unused, and when the page's list differs.
- Every run whose arguments are right prints what it did, byte for byte. A right argument without the `--synthetic` it needs
  (`--lock-wait=5`) is still ignored with its old line.
- The order: `--help`; the first argument that cannot be; `--internet` without `--remote` (its old line and status, which CI
  reads; on stderr now); then the words.

What changed for a run that used to start (each was ignored, some with a line):
- a wrong value of `--lock-after-session`, `--lock-wait`, `--darken…` or `--virtual-desktop-wait`; `--hdr` or `--name` with no value;
- a second word (`SillHost Google Chrome` streamed the first window that matched "Google"): it says to use quotes;
- an argument with one dash, which was read as a window's name. `-NSDocumentRevisionsDebugMode YES`, which Xcode adds to a
  program it runs, is dropped (not tried from Xcode here).
The refusals of `--virtual-desktop=`, `--hdr=` and `--remote=` went from stdout to stderr, and name the argument first.

Sill.app's own program had the same fault: `Sill --help` started a second Sill. An unknown argument with two dashes now ends it
the same way (`AppArgument`). Safe for macOS: Finder, `open`, the login item, an update (`AppUpdater.launchNewCopy`) and
Sill's own reopening (`DarkenPolicy.reopenCommand`) pass nothing; the running Sill.app's arguments were none; and what macOS,
Xcode or a test may add has one dash (`-AppleLanguages`, `-requirePairing NO`), which is left alone with the word after it.
`--pair-code --help` keeps its own help.

The gates: every argument the scripts pass was read out of them and is in the check; none is refused but `--lock-wait=7` in
Scripts/privacy-check/live.py (`choicedefault`), which was there to be ignored, and Scripts/desktop-check/live.py's size over
the ceiling, which read the refusal from stdout. Both now expect the refusal. The branch `vd-stays` adds an argument by
reading `CommandLine` itself: after a merge the check fails until it is a case of `HostArgument`.
