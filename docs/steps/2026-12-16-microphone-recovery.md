**Recover a microphone stream after a stall or a connection change (2026-12-16, local follow-up to #415).**

Seven quick starts triggered a one-minute refusal. After the minute elapsed,
a plain offer still counted the seven old starts and renewed the refusal.
Expire those timestamps on every offer. The start and sound limits stay in place.

The microphone's pending sends now belong to the connection that sent them.
A late completion from a previous connection cannot block or release the
new one's budget. Local send completion still says nothing about delivery.
The host validates capture times first. After a stall it skips stale sound
only when buffers arrive faster than they were captured. The time spent
waiting on the Mac bounds those skips. A single bad second cannot raise
the jitter buffer above its starting value. Playout gives back small
reductions in target delay one frame at a time while speech is continuous.
Larger corrections still favor low latency. The host uses the device's round trip, counts timing corrections
and joins, and rearms the same timer for the end of a packet.

The Mac observes engine changes before startup, refreshes output latency
when a running engine changes or resumes, backs off after failure and
leaves no active source on a failed start.
A different output still stops the feed. No change to the driver or wire.

On macOS 27.3 with Xcode 27.3, the release host and unsigned iOS simulator and
device builds passed. The new regression cases failed before and passed after.
All 104 check groups and all 36 synthetic microphone checks passed. In five
loopback trials a 1.5-second pause stopped triggering refusals (five before,
none after). The generated click at a half-second stall was still lost, but
the later gap disappeared in all five longer trials. The median CPU cost on
the dry host was 0.72 percentage points of one core across five paired runs on separate synthetic hosts.

Still to check on hardware after installation: a real handover, engine
restarts, failed starts, phone energy, speech intelligibility and recovery
on a poor remote network. The earlier hardware results describe the build
before these changes.

The public input is the same for any Mac app that accepts a virtual microphone.
The plug-in check now has two simulated clients read the same frames. Ending one
input keeps the other running. Only Sill may write the hidden output. All 132
plug-in checks passed and all 43 mutants were caught. A real meeting with echo
cancellation and short dictations from a cold start still need hardware trials.

A second pass covered the review's path changes and restart cases. A 250 ms
increase in delay after pauses of zero, three or ten seconds used to lose 3,
33 or 100 fresh messages. The revised checks lost none. A gradual queue buildup
and a 13.5-second backlog recovered without a refusal in the policy check.
A narrower check caught a remaining problem with 101 to 124 ms between
100 ms buffers. A full queue can also hold its depth for several seconds
before draining. Track that depth separately from the recent excess rate.
All eight pacing cases passed, as did the six plateaus, paired deliveries
and 80 seeded jitter tests after a change of path.
In a 270-second remote simulation with one 500 ms stall at second four,
excess delay at second 60 fell from 404 ms on the first attempt to under
1 ms. This trades late packets during the interruption for a quicker return
to conversational delay. The test does not measure loss on a physical link.
