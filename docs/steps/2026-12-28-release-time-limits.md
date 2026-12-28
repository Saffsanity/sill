**A release and a nightly may take 330 minutes, not 180 (2026-12-28, branch `release-time-limits` from main at d46c44fd0).**
`release.yml` and `nightly.yml` run every pure check before they sign. Those took 85 minutes when the limits were set and 120 with 0.8's
fifth wave (run 52248841927), and the sixth adds more. What follows them, two builds and two answers from Apple, has no fixed time. At
the old limit GitHub could cancel 0.8.0's own release with nothing failed, as it did with the fifth wave's check at 150 (#797, which
raised `ci.yml`'s alone and names this as its follow-up).

- **Changed:** `release.yml`'s publish job and `nightly.yml`'s Mac job, 180 to 330; `release.yml`'s verify job, 150 to 240, as `ci.yml`'s.
  GitHub ends a job of its own machines at 360 whatever is asked.
- **What it costs:** nothing; the machines are free for a public repository. A job that hangs holds its Mac up to 150 minutes longer.
- **Not changed:** what the jobs do. Splitting the pure checks over jobs side by side is another draft's work (ci-shards).
- **Checked:** `repo-rules`; both files read as YAML. `release-ios`, which reads `nightly.yml`'s iPhone and iPad job, waits for a quiet Mac.
