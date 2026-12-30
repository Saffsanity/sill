**"Captured to encoded" is counted from when macOS hands a picture over, so it is never shorter than the encoder's own time (2026-12-30, branch `captured-to-encoded` from main at 68619031d).**
Stats for Nerds shows two times of the Mac's: a frame's in the encoder, and "Captured to encoded", which is meant to hold the first and
the wait before it. In Noah's log, in 9,946 of 10,681 seconds of full motion (93 %), the second was the shorter one, and in 677 it was
exactly 0. The cause is in the code: the encoder counted it from the capture's stamp on the picture, and that stamp is the refresh of the
Mac's screen the picture is for (WindowCapture's own comment), which is later than the moment macOS hands the picture over, by about 4 ms.
`max(0, …)` hid the rest. docs/steps/2026-12-22-perf-120.md read the figure as true.

Now `CappedFrames` stamps each picture as macOS hands it over, and `EncodeTimes` splits its time on the Mac into parts that add up:
- `enc.wait`: from the handing over until its own turn in the encoder begins. New: nothing said how long a frame waits for the encoder. A
  frame held for its slot of a slower stream has that in it.
- `enc.ms`: its turn in the encoder, as before.
- Captured to encoded (kind 58's `ageMs`, `ageMaxMs`): the two together.
- `enc.age` in the log: from the refresh until it was back, as before, but below 0 now when the frame left before its refresh. This is the
  Mac's part of the delay against the Mac's own screen.
- `cap.late` in the log: how long after the refresh the capture handed a picture over, average and latest; below 0 when before it. So
  cap.late + enc.wait + enc.ms = enc.age for the frames that reached the encoder.

Decisions:
- The row keeps its words and its figure changes, rather than the row being renamed "After the Mac's refresh" for the old figure. The words
  were right and the figure wrong; a device of an older version shows the right figure too, since only the Mac changes; and there is
  nothing to translate (Stats for Nerds' figures are English in every language, docs/localization-glossary.md).
- The figure goes up, by about 4 ms at 120. The delay does not: it was always there.
- `cap.late` and not a lead: the worst of a second is then the latest hand-over, which is the one to look for.
- The latency test's line (a Debug build's) said the Mac's own figure was "of" the part from the refresh. It is not in that part, so its
  words say what it is.

Cost: two more times added up a frame, about 0.2 microseconds, 0.003 % of a core at 120.
The scripts that read the line take a time below 0 now (`rates.py`, `record.py`), and `rates.py` prints the wait. The speed record's
`age_ms` is as it was: a test host stamps its picture as it hands it over.
