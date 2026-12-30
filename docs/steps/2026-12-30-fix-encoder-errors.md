**An encoder that answers with errors alone is replaced (2026-12-30, branch `fix-encoder-errors` from main at 6861903).**
VideoToolbox can refuse a frame, or give it back with an error (a session gone invalid). Each such frame is back at
once, so the watchdog, which looks for a frame that never comes back, saw nothing; the error was counted
(`enc.refused`, `enc.error`) and that was all. A session that went on that way kept the last picture on every device
for good, while the Mac said it was streaming. Found by reading, in the bug hunt of 2026-12-30: the path is certain,
how often macOS does this is not known. Host only.
- `EncoderMailbox` counts errors in a row. Three or more, and nothing but errors for 1.5 s (`HEVCEncoder.hangAfter`),
  give the session up the way a hang does (`onHung`): the software encoder takes over, and the re-check brings the
  hardware back. A frame encoded ends the run, and so does one dropped for the rate cap (no error and no picture),
  which is a session at work.
- After an error with nothing more coming (a window that went still), the watchdog's look, twice a second, asks for the last
  picture again. So one stray error no longer leaves the last change missing, and a broken session is found on a still window too.
- Sill.log says it with VideoToolbox's number: "answered the last 90 frames with an error (-12903): giving up on this
  session". `enc.hung` counts both.
- Not touched: a frame dropped for the rate cap as the last one of a burst (the hunt's finding 3), of which no case is on
  record.
- TEST ONLY: `SILL_TEST_ENCODER_REFUSE=N` (docs/BUILD-AND-RUN.md).
