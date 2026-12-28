**A nightly speed record on the software encoder (2026-12-28, branch `speed-record` from main at d46c44f).** Asked for by Noah
on 2026-12-28 as one of seven tools: a merge that makes the stream slower was only found when somebody felt it.

- **What it does.** `Scripts/speed-record/run.py FOLDER` runs a synthetic test host for each of the seven qualities on loopback,
  measures the first picture, a frame's age, the encode time, the bytes of a frame and the frames a second with
  `sillclient.py`, adds a line for each to `FOLDER/speed.tsv` and makes `FOLDER/speed.html` again. `--noise` does it five times
  on one build; later numbers are flagged only past that. A flag is a last line that says CHANGED or CREPT, never a failure.
- **The picture is the test pattern with noise** (`SILL_TEST_PATTERN=noise`): the plain pattern weighs the same at every quality.
- **A frame's age is two numbers added.** The stamp a frame carries is set as it leaves the encoder, so `sillclient.py`'s
  "frame age" is only the way across; the host's `enc.age` is the rest.
- **The rule.** The plain spread of five passes raised a false flag on 9 nights of 10 with 35 numbers (drawn at random); 1.25
  times it, or the qualities' middle spread where that is more, on 1 night of 13. The usual is the middle of the last five
  nights, so a lasting change goes on being told, as crept, until a new `--noise` accepts it.
- **A busy Mac is not judged.** What other programs used of the processors is measured beside each pass (iostat, less the host,
  the test device and macOS's encoder service); more than a sixth of them, the battery, or a pass held up, and it counts for nothing.
- **Checks.** `Tests/checks/speed-record`: the rules, then `run.py` whole against a stand-in host that encodes nothing.
- **Not shown by it:** the Mac's own video encoder, capture, Wi-Fi, or what a person sees.
