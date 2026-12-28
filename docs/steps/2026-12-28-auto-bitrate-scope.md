**Automatic Bitrate, scoped: what fewer bits do on a slow connection, why the link's number goes missing, and a plan (2026-12-28, branch `auto-bitrate-scope` from main at cde2541).**
A plan and its questions, docs/auto-bitrate-plan.md; no feature code.

Noah, 2026-12-28: "What about Automatic Bitrate?", then "Scope it".

- **Measured first**, on Scripts/pacing's harness with counters and a trial rule in a scratch copy: the bits fitted to the link hold 55 to 60 pictures a second about 0.03 s old at home on 10 to 2 Mbit/s,
  where Balanced shows 5 to 11. 1 Mbit/s stays half a second behind. Half the rate alone helps at home on 10 only.
- **The link's number is missing, not low, while the Mac holds pictures back** (this corrects docs/auto-frame-rate-plan.md, whose "4 on a link of 20" is the bytes sent a second): after a drop at home nothing is sent until the next
  keyframe, asked for at most every 2 s, and LinkJudge counts whole seconds that end with bytes waiting. The bytes taken over the time something waited read 17.4, 9.1 and 4.7 for 20, 10 and 5.
- **That reading is fooled by bytes that wait on the way** (a relay: 13 to 145 for 5); what the device got in a late second read 5.0 there. The smaller of the two holds in both.
- **Apple's software encoder takes the average live** (status 0, the data follows from the next picture), overshoots up to three times on a large step up, and has no data rate limits at all (-12900). So #485's claim about the limits
  is the hardware's alone to answer: the check is written, not run (the plan has its command).
- **Encoding nothing for as long as what waits needs** empties the queue without a lost picture or a keyframe.
- **From #485** (lie5860): the live change of the encoder. Not its sensing, its start at 0.65 Mbit/s or its 135 ms.

Verified: the runs, one of each. Not: the hardware encoder, a device, a real network, both automatic rules together.
Untested for Noah: nothing to test; he answers the plan's four questions.
