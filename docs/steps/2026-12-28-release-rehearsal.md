**A release rehearsed before the day: what would stop it, blockers first (2026-12-28, branch `release-rehearsal` from main at d46c44f).**
Noah, 2026-12-28: "Work on all 7 of these suggestions." (tools; this is the release rehearsal). `Scripts/release-rehearsal.sh`
does everything a release does but what leaves this Mac, and gives one report. How to run it: docs/release-checklist.md, part 2's
first item, and the script's header.

- **Extends what exists.** The builds are `release-ios.sh --unsigned` (or its export) and `release.sh --dry-run`; what the Mac's
  profile must grant is asked of `release.sh`'s own `parts_preflight_problems`; the checks are run by name. New are the rules that
  needed no build and had no place: `Scripts/release-rehearsal/rehearse.py`.
- **A blocker** is what Apple or our own release workflow refuses, what ends the app, or words of the version that would be untrue.
  A sentence in English alone is a warning: nothing refuses it.
- **Source, not a binary.** The required-reason APIs are looked for in the Swift a Release build compiles; `release-ios.sh` looks in
  the archive itself, which has the last word (`--heavy`).
- **The limits and sizes** are Apple's pages of 2026-12-28 ("Platform version information", "Screenshot specifications"). New there:
  iPhone Duo's screenshots can be uploaded now, and are asked of apps built with the iOS 27.1 SDK from April 2027.
- **Never in it:** an upload, a notarization, a tag, a GitHub release, the update signer, a key. The script unsets what those need, and
  its check holds the list of words it may not contain. Sourcing `release.sh` from `bash -c` needs a `$0` that is not the script's
  own path: with it, `release.sh` runs as if started. In the first draft that happened twice; it stopped at its own first refusal
  (no signing identity set), and built nothing.
- **Untested:** `--heavy` and the mutants have not run (a device was connected, then the Mac was kept quiet).
