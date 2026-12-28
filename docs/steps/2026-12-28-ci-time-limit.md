**GitHub's check may take 240 minutes, not 150 (2026-12-28, branch `ci-time-limit` from main at d46c44f).**
`ci.yml`'s job "Build and check" was cancelled by its own time limit while everything in it passed. The limit alone changes.

- **What happened.** Run 52248841927 (0.8's fifth wave, 3672f8d0e) ended "cancelled" after 150 minutes. The Mac build took 8,
  the app bundle 15 and the pure checks 121, all passing; the iOS app's Debug build passed too. The limit fell two minutes
  into its Release build, and the CLI's step never ran.
- **Why 240.** The same job took 95, 98, 112 and 114 minutes for waves 1 to 4 (their pure checks 74, 76, 87 and 86). Wave 5
  needs about 155, so 240 leaves well over an hour for a slow machine and for the checks still to come.
- **What it costs.** Nothing: the runners are free for a public repository. A job that hangs holds its Mac up to 90 minutes longer.
- **Checked.** `repo-rules`, `release-parts` and `cli-arguments`, the checks that read `ci.yml`.
- **Follow-up, NOT done here: split the pure checks over two or three jobs side by side.** Each wave adds checks and makes
  the one job longer; a higher limit only makes room for that.
- **Follow-up, NOT done here: the other two workflows that run every pure check.** `release.yml`'s verify job still has 150
  minutes ("as ci.yml's build job") and `nightly.yml`'s and `release.yml`'s signing jobs 180, all set when the checks took 85.
