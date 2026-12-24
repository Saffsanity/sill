**Connection Test in Settings: each machine's link, the way between them, the picture (2026-12-23, branch `connection-test` from
`test-build-071-fixes-2` at 85acd38, pull request #624 into `test-build-071`).** Noah, 2026-12-23: "a detailed connection test right
into settings, test each machines individual internet/wifi connection and connection to each other and anything else relevant …
Basically stats for nerds in a benchmark form." What it does, its limits and its wire: docs/connection-test-plan.md. Built from the
first run's own suggestions while Noah slept; the internet part is what iOS and macOS say alone.

Found and decided:
- The two pings to the router are the point: the round trip between the two says something is slow, the two legs say whose side.
  Judged by the ninth of ten as well as the middle one: with Direct Wireless on, most of the Mac's pings are quick
  (2026-09-22-trackpad-stutter.md).
- No second encoder: the running one is fed `ConnectionTestPicture`'s page in the capture's place, and given the newest captured
  frame back at the end, so a still window's picture returns.
- The time to the screen is read from the code in that page's corner (#614's LatencyCode, which moved to StreamProtocol), with iOS's
  own layer alone. With a Picture Smoothing level chosen Sill's renderer draws, and the figure is left out.
- A page over a menu's page needs a pager in a pager. The outer one stills everything in it (`still`), which would stop the inner
  one's slide, so it stills nothing where it `nests`; a swipe back belongs to the page on top (`covered`).
- What the other machine says is cleaned as it is read: a number like 1e300 would have trapped in `Int()` on either side, and a word
  shown as it came could have put a name into the copied text.
- `NWPath.gateways` gives the router's address on both systems, so neither needs a private call.

Not known until a real device runs it: whether iOS answers pings to the router under the Local Network permission, what the
generation reads on Wi-Fi 7 (Apple's list ends at 6), whether 2 s is long enough for a steady speed on slow links, and every
threshold.

**The first run's results (2026-12-23, evening).** The loopback gate failed one line of 33: the speed up came without a figure. The
burst's 100 MB were through in 47 ms, and `Burst` said nothing under 50. It now speaks from 10 ms on. GitHub's run failed three
checks: `display-wake` wants each new kind decided (62 is no person at the picture: tapped in Settings, and the Mac's screen shows
none of it), and `lid-lock` and `windows-by-id` needed the third test tree's correction, picked from there. Mutants: three of this
check's got through (two wanted a case; the third, a step twice, was a guard the order already is, now gone), two of `compatibility`
were a stale pair a merge had left beside its successor, and nine of `latency` were #614's own, uncaught or not compiling since it
was written: each now has its case.

`protocol`'s mutant of kind 62 made it 63, which the Apps list's dates took (#627), so in the third fixes test tree it did not
compile. It is 254 now, one of the numbers kept for the checks' mutants.
