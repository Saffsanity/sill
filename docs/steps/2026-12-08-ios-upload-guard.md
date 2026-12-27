**A time limit on the iOS export and upload, and one safe retry of each (2026-12-08, branch `ios-upload-guard` from main at 1d4cbe3).**
Nightly #50 (run 48206062559, 2026-12-09 UTC, main 1d4cbe30): the first attempt's export printed "Created
bundle at path … .xcdistributionlogs" and then nothing for 76 minutes until cancelled by hand; the job's re-run
exported in minutes, then the upload got "Account credentials have expired" 60 s after "Requesting upload
instructions", from a key that had just listed TestFlight's groups and signed the export, while the same build
uploaded from Noah's Mac two minutes later: Apple's service, not the key. Noah, 2026-12-08, to "the export step
has no time limit … and the upload doesn't retry. A limit and one retry would have turned tonight into a
five-minute delay": "Make the change".
- What: `Scripts/release-ios.sh` runs the export and the upload under `run_limited` (macOS has no `timeout`:
  the call in the background, a look each second, past the limit every process under it stopped, then SIGTERM,
  then SIGKILL after 10 s; none left), and tries each once more (`export_ipa`, `upload_archive`) when it hung
  or its log shows Apple's service failing (`service_words`: credentials have expired, a lost or refused
  connection, a timed-out request, a 5xx), never when the log has a signing, role, record, build-number or
  validation error (`refusal_words`, which win over the others). 30 s between tries; the first try's log kept
  as `.build/ios/<call>-first-try.log`.
- The limits, from the logs of the nightlies of 2026-11-25, 2026-12-08 and 2026-12-09: the export 65 to 80 s,
  the upload 1:51 to 3:50 (the failed one). Export 10 minutes, upload 15: several times the longest, and a
  hang costs at most that plus the second try. Worst case past the archive about 55 minutes (2 × 10 + 2 × 15,
  the pauses, the grace and the question below).
- The upload's second try is safe: before it, App Store Connect is asked through the key whether it lists the
  build (`asc build-state`; `--asc PATH` gives a compiled `Scripts/asc.swift`, the nightly passes the one it
  built, else the script compiles its own); listed (any state) counts as uploaded, with a line that says so, and
  nothing is sent again. Missing, or no answer, or no key: sent again, and a second try refused as a build App
  Store Connect has counts as the first one's arrival, since the first try was not refused so (that refusal is
  never retried). The nightly's `uploaded=true` stays right: the first try did upload it.
- GitHub Actions: the retry is a `::warning::`, a final failure an `::error::` (the first error line, or the
  two hangs), a first try found arrived a `::notice::`, so the script's words head the run's summary instead of
  "Process completed with exit code 1" alone. The step limits: nightly's export step 40 and upload step 75
  minutes, its iOS job 150 → 200 (75 + distribute's 110 + the rest); testflight.yml's export step 40, upload
  step 75, job 40 → 90.
- Check: `Tests/checks/release-ios` (new): the script sourced against a stand-in xcodebuild and asc on PATH,
  with 2 s limits; mutants of the script and the two workflows.
- Verified: the check and its mutants and repo-rules on this Mac (numbers in the pull request). NOT verified:
  any real call to Apple (no export or upload was made, by rule): that a real hung xcodebuild ends cleanly
  under SIGTERM, and Apple's real words for other service failures, are what the next nightlies show.
