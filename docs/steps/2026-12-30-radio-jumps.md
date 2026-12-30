**The log says when a device's round trips begin to jump, as beside a radio that leaves its channel, and when they stop (2026-12-30, branch `radio-jumps` from main at 68619031d).**
Noah's log of 2026-12-25 to 12-30 (read that night): with the Mac on Wi-Fi the worst round trip of two seconds was 60 ms and more in
40 % of the device's reports, with the Mac on Ethernet and the same iPhone in 1 %, and the picture hitched by about 90 ms each time. It
was all of a session or none of it: from 12-25 16:27 to 12-26 02:47, then gone on the same Mac and Wi-Fi, and back on 12-30 from 05:23.
Size and rhythm are those of peer-to-peer Wi-Fi (docs/steps/2026-09-22-trackpad-stutter.md), but Sill's own Direct Wireless was off, and
**what held the radio is not known**. Two leads, neither proved: a Sill in another account of the Mac, which has a Direct Wireless setting of
its own (one was open on those days); and AirDrop, Sidecar or Universal Control.

So this mends nothing. It is the instrument: `RoundTripJumps` looks at what each device at home reports anyway, two seconds at a time,
and the Mac writes a line as it begins (12 of the last 30 stretches with a round trip of 60 ms or more, the usual one 20 ms or less) and one as it
ends (3 of 30 left) or the device leaves. The line says this Mac's end of the link, whether awdl0 is up, Sill's own Direct Wireless, and
whether a Sill runs in another account; the second line how many packets went through awdl0 meanwhile. On this Mac, at rest, awdl0 is always "up"
and carries none in 20 s, so the packets are what tells.

**The rule was fitted to that log, not guessed.** The first numbers (9 of 15 begin it) came from "in most two-second windows". In the log it is
about half of them, 47 % at rest and 51 % in motion, for a ping goes only four times a second and misses the other gaps: with that rule a session
that jumped throughout was noticed for its first quarter of an hour. Other links have 2 to 3 %. The real rule, run over all of the log's device
lines: 31 times with the Mac on Wi-Fi, 315 of 388 minutes, and none in 526 minutes on two wired links. Four times on others: three on
12-29 around 01:40, with round trips up to 8.9 s, which did jump, and once over an IPv4 address, whose link the log does not name.

Decisions:
- Said for every link at home, with the link's name, not for Wi-Fi alone: a device's own radio can do it with the Mac on Ethernet.
- Not away from home: the way there has reasons of its own.
- Nobody's name for the other account, only whether one runs.
- No sentence in the Connection Test: that one says "Poor" already, and more could not be true without the cause.
- Read as the jumps begin and end alone: one look at the interfaces and one at the list of processes, 1 ms together. In between, two whole
  numbers kept every two seconds for each device.

To find the cause: macOS's own log of that hour ("abling AWDL", docs/steps/2026-09-24-direct-wireless.md has the words), before macOS throws it
away, beside the times of these two lines.

Mended 2026-12-30 after the whole mutant run (22 of 25): three of the check's own mutants were caught by nothing.
Three cases, each written from the rule, and all 25 are caught:
- a jump in a window's second second counts (every case had it in the first);
- a second with a worst round trip and no usual one is no sample (the case there had neither);
- it went on, the device paused over ten seconds, then quiet: not said to be over before a full minute has said so,
  and then once, with the right count (160 s, 39 of 69).
