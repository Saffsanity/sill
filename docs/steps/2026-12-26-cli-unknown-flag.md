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
- an argument that starts with one long dash (`—help`, what Notes, Mail and Messages make of two), which was read as a window's name
  and started a host: found by an independent review the same day, refused by both programs since;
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
the ceiling, which read the refusal from stdout. Both now expect the refusal.

What the drafts beside it need (each tried as a merge on 2026-12-26; the check fails until it is done):
- `vd-stays` (#638): two conflicts, main.swift and docs/BUILD-AND-RUN.md. In main.swift take this branch's reading and #638's comments;
  `--virtual-desktop-only-while-shown` becomes a case of `HostArgument` (`virtualDesktopOnlyWhileShown`, no value, help "with
  --virtual-desktop: it goes once no device shows it, though its device stays connected"), read as
  `let virtualDesktopOnlyWhileShown = arguments.has(.virtualDesktopOnlyWhileShown)`; `virtualDesktopWait`'s help and words say "once its
  devices are gone". In the page take #638's lines with "is refused before anything starts", and paste the new `--help-text`.
- `mcp-server` (#698): merges without a conflict, and `Sill --mcp` is then refused. `--mcp` becomes a case of `AppArgument` that ends by
  itself; AgentHost.swift's line that takes `CommandLine.arguments` goes into the check's `own`; the page gets the new list.
- `fps-90` (#635): nothing; it adds no argument, and 90 was a rate `--virtual-desktop` already took.

Verified (2026-12-26): `cli-arguments` 343 cases, 50 of 50 mutants (353 and 53 since the review); run-all, all 197 checks. Built, always with `--synthetic`
and the five test variables: nine wrong command lines end in 5 to 6 ms (210 ms the first) with one line on stderr and nothing
on stdout, `--help` and `-h` print the list; ten right ones, 26 of the 28 arguments a host starts with, print the same lines
as main's build at 8ac07f8 (numbers, codes and links masked). Gates: `privacy-check choicedefault` 3 of 3, `door-check idle` 3 of 3.
Not run: `--virtual-display` and `--direct-wireless` (the screen, the Wi-Fi), any argument without `--synthetic` (a real host),
the whole of `desktop-check`, `SillHost` from Xcode, and Sill.app opened by Finder, at login or by an update.
