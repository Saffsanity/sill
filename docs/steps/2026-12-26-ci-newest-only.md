# A push to main no longer cancels the check of the push before it (2026-12-26, branch `ci-newest-only`)

Asked for because GitHub's checks were 10 to 11 hours behind on 2026-12-26 (5 running, 28 waiting, about 2
hours each; the account runs five macOS jobs at a time), on the belief that every push starts a whole run
and the replaced ones go on.

- **What was there already.** Since 2026-09-25 `ci.yml` has a `concurrency` keyed by the pull request with
  `cancel-in-progress: true`: a newer push cancels the older commit's run, waiting or going. The runs of
  2026-12-26 show it work (sound-idle's run of 07:38 cancelled at 09:59, six seconds after the next push). So the 28
  waiting were not replaced commits: each was the newest of its own branch.
- **What was wrong.** The same lines cancelled runs of `main`: of the 21 that ended from 2026-12-23 on, 16
  had been cancelled by the next push to it, 5 finished.
- **Now.** A push to main has a group of its own (`github.run_id`), so nothing cancels it and nothing waits
  for it. Pull requests and runs by hand as before. The nightly, release and TestFlight workflows
  untouched: each had `cancel-in-progress: false`. `repo-rules` holds both.
- **What it costs.** Merges one after another each get their whole run: 12 pushes to main on 2026-12-25
  were cancelled, which is up to 12 more runs of about 1 h 50 on such a day. The other way: one group for main
  with `cancel-in-progress: false`, where the one going ends, the newest waits, and those between are dropped.
- **What makes a run long** (run 51933561973, 2026-12-26, 1 h 47): `swift build` 5.5 min, the app bundle 10,
  the pure checks 83.5, the iOS app twice 8. Of the checks' 83 minutes, about 70 of the 197 take 55 to 80 s
  each, nearly all of it `swiftc -O` compiling `Sources/StreamProtocol` (59 files) again for each one.
- **Checked here:** `repo-rules`, and that it fails on six breaks of what it guards (main in one group again,
  main cancelled mid-run, a pull request not cancelling, the nightly cancelling, the release's or
  TestFlight's lines gone); `actionlint`; the four files as YAML. **Not checked:** GitHub running it. That
  shows at two pushes to main within two hours: both runs must go to their end.
