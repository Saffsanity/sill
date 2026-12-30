**Sill for Mac wakes its main thread 18 times a second less while nobody touches anything (2026-12-30, branch `cursor-timer-rests` from main at 6861903).**
Found by reading. While something streams, a timer looks at the Mac's cursor 20 times a second (`CursorShapeWatcher`). Since
2026-12-23 the look reads it only twice a second once nobody has touched anything for a second (`CursorPace`), but the timer went on
waking the main thread for the other 18, to find that there was nothing to do.

Now the timer rests with it: every 0.55 s, each look a read. A device's input wakes it at once (`used`), and so does the Mac's own
mouse as it sets off (`PointerWatch.onSetsOff`, from the sample the link's tick takes 33 times a second anyway), so a shape shows as
soon as before. Only a cursor that a key at the Mac itself changes, after a second in which nobody touched anything, may show up to
half a second later than before: that look was due within 50 ms, and is at the next resting one now.

What it saves, measured in a scratch program with the same timer and the same question on this Mac: 12.8 to 14.9 ms of CPU in 10 s at
20 a second, 1.4 at 2 a second. So about 0.12 % of one core, over every still picture. The link's tick still wakes Sill 33 times a
second, on another thread.

Verified: `pen` (ten minutes untouched: 1,110 wakes where there were 12,000; a use after a rest read at once; 2 new mutants),
`cursor-shape` (3 new mutants), `pointer-watch` (3 new mutants), `repo-rules`; the changed files type-check in the whole module. Not
verified: on a Mac with a device, nor the energy itself (the battery audit's five still minutes, before and after, would say).

For Noah: stream a window, leave everything alone for five seconds, then move the Mac's mouse over text. The pointer on the device turns
into the text cursor as quickly as ever.
