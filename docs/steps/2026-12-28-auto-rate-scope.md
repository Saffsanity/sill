**Automatic Frame Rate, scoped: what a slow connection does to each rate, and a plan (2026-12-28, branch `auto-rate-scope` from main at cde2541).** A plan and
its questions, docs/auto-frame-rate-plan.md; no feature code.

Noah, 2026-12-27: "Scope the auto frame rate after the two rate PRs land". They landed on 2026-12-28 (#635, #768).

- **Measured first**, with Scripts/pacing's harness on the server's own TestLink: 120, 80, 60, 40 and 30 fps on 50 to 1 Mbit/s, with loss, and with Wi-Fi's pauses. The table is in the plan.
  A rate that doesn't fit loses most of its pictures, not a few; the rate that fits is clean.
- **TestLink's default buffer (128 KB) at 40 ms carries 26 Mbit/s at most**, whatever `down` says: for a link faster than about 20, give it `buffer=1048576`. A first run at 50 Mbit/s was wrong for it.
- **This Mac's log** (December 25 to 28): 36 spells of withheld pictures, 35 of them 1 to 5 s and over by themselves. LinkJudge's 3 seconds of 5 would have stepped
  down 20 times, the plan's 6 of 8 once. The usual picture's age is the signal; the worst one's is Wi-Fi's rhythm.
- **LinkJudge's carried rate reads far too low while the Mac itself holds pictures back** (4 Mbit/s taken on a link of 20), so the plan steps one rate at a time and not to "what fits".
- **The Mac decides**, asked by one optional field in the viewport: it has what the rule reads, and the harness can prove it.

Verified: the runs, one of each. Not: anything on a device, a real network or the hardware encoder; the rule is a model in Python, not in the repository.
Untested for Noah: nothing to test; he answers the plan's four questions.
