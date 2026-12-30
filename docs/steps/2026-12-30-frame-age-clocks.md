**A frame's age is no longer how far the two clocks are apart (2026-12-30, branch `frame-age-clocks` from main at 68619031d).**
The age of a frame (Stats for Nerds, the Mac's client line, the Mac's own list of devices) was the device's wall clock less the Mac's stamp, a
negative one told as 0. Two clocks set from the internet are a few milliseconds apart, which at home is as much as the way over the network: in
2,886 of 10,686 of Noah's reports in motion (27 %) the typical age was less than half the round trip less 1 ms, which cannot be, and for long
stretches it read "0/0 ms" at a round trip of 8.

`LatencyMath` had the rule for the latency test and the Connection Test: the quickest small message less half the quickest ping is the clocks'
distance, right to that half. `LatencyMath.FrameAges` runs it in every session, once a second, and takes the distance out of the second's ages
as the second closes. Nothing on the wire changed: the ticks, the pointer's messages, the frames and the pings were there.

What a whole session needs that a test of a few seconds does not:
- **A full link.** While messages wait in a queue, pings wait in it too, and a comparison made then takes half of the wait for the clocks': an age
  of 300 ms would read 150. So the best comparison is kept (the one with the quickest ping), not the newest, and it counts for less by 0.1 ms a
  second, since clocks drift.
- **A clock set, or a device that slept.** Then the kept one is wrong for good. A new one that differs by more than both can be off, two seconds in a
  row, takes its place.
- **One second is not enough.** A ping that comes back just before the link fills, with the second's only small message just after, looks exactly like
  a clock that was set. The first version used `Clock` as it is, which looks for the quickest message and the quickest ping in five
  seconds each for itself, and told 3 ms for 303 on a full link; the check found it. Both are now of one second.
- **No ping yet** (the first quarter of a second): as before, the clocks taken as set alike.

Compared by the device's media clock, not its wall clock: setting the device's time changes nothing.

Cost on the device: a subtraction and two comparisons a frame or tick, and a dozen sums a second. Nothing is kept but one comparison.

Left: Stats for Nerds does not say how far off the age can be (half the round trip in the row beside it); it would be a new word on a screen.

Mended 2026-12-30 after the whole mutant run: "A10 a large frame taken for a quick one" was caught by nothing (72 of
73). The case with a large frame alone had no ping, so no clocks were compared in it either way; and one second that
contradicts is not believed, so one such second would not have shown it. A case with two seconds running, a ping each
and only a large frame 50 ms in the sending: the age stays 52 ms both times (with the fault the second says 2 ms).
