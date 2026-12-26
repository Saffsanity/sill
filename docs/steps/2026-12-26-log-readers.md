**Two readers of macOS's own log: what the capture service did with each start and stop, and what the Mac's text focus and keyboard did (2026-12-26, branch `log-readers` from main at 8ac07f8d3).**

Why: a reader of the window server's own lines settled in minutes what three guesses had not (Native Touch going dead, draft #721).
Two faults are open without such a reader: a picture start that macOS does not answer (issue #706; this Mac on 2026-12-25 02:46),
and the device's keyboard that flashes (the trap on the device is draft #718; this is the Mac's side). They read afterwards, need no
build of Sill and change nothing in it: no app and no host differs by this branch.

- `Scripts/maclog.py`: what both share: the time asked for, `log show`, Sill.log beside it, `--save` and `--from`, `--command`.
- `Scripts/capture-check/macos.py` and `Scripts/keyboard-check/macos.py`; what each lists, what each line comes from, how long macOS
  keeps it and what is in no log: the README.md beside each.
- `Tests/checks/mac-log`: the pure check, 46 mutants.

**What was learned of the log itself** (macOS 27.3.1; read off, Apple documents none of it):
- ScreenCaptureKit's and replayd's lines carry no subsystem: a predicate by subsystem finds none of them. They and the lines of
  text focus last about eight hours here; the window server's lines inside replayd, display changes and powerd's last for days.
  So a reader has to be run, or its lines kept, on the day.
- A start runs through replayd on one thread, then after the privacy check on another to its end. Its id is private; the thread and
  the window server's stream are what tie the lines together.
- "Made" and "started" are two lines of the window server's inside replayd, 19 ms apart as a rule in Sill's starts.
  In 4,124 streams made in three and a half days, two stood there for longer than 0.21 s: both on 2026-12-25 at 02:46 and 02:47, both let go
  within 1.2 ms of each other at 02:47:43.11. One of the two was not Sill's, by its log and its code
  (each of its own starts is on the other thread, and it takes no picture of a whole display that its log does not name). Four starts went through meanwhile.
- The step at which that start stood comes before the sound device is asked to start, in all 20 starts with sound kept whole.
- The window server made no stream of 13 starts, and Sill's log has a line for each: seven pictures ("The stream is nil"), one sound
  start that failed, and five of the starts that failed late as the hang of 02:47 ended.
- Sill's own keys show in the window server's lines like any other (34 of 34 seconds in which Sill typed): the log tells where they
  went, not which they were.

Decisions: a reader each beside the gate of the same matter, not one tool; the readers say what stood and between which steps, and no
cause; a key is counted, never named; the kept files stay on the Mac (they name apps and windows); for a Mac with the fault the capture
reader's `--command` keeps macOS's lines alone, which name neither.

Verified: `mac-log` (64 cases, 46 of 46 mutants), `repo-rules`; both readers on this Mac's log of 2026-12-22 22:00 to 2026-12-26
07:00: 162 of 162 starts kept whole followed to their answer; the keyboard's with a record pulled off the Duo on 2026-12-25 (the two
clocks bounded to 70 ms by 8 pairs).
Not verified: another macOS than 27.3.1; a sound start that hangs (none did here in that time: the reader's lines for one are proved on
a made log alone); a record with a MARK in it (none exists yet).

**The lines Sill writes itself since `log-lines` (2026-12-26).** Sill now writes each start and stop it asks for (`Capture ask 12: …`)
and why it tells a device "none", "editable" or a tap (that branch's docs/BUILD-AND-RUN.md, "Sill.log on a capture and on text focus").
The capture reader lists an ask that stood, failed or was never answered, gives a start in the service the number of Sill's ask right
before it, and counts them; it works an ask out from its late answer only where Sill has no line of it. The keyboard reader writes
the reason beside each word and beside each "none" that went against macOS's cursor, and counts the reasons. A log of an older Sill
reads as before (the kept lines of 2026-12-25 22:29 on: the same 23 "none", 7 of them taken back). `mac-log`: 74 cases, 56 of 56 mutants.
Not read yet: a real log with these lines, which needs a Sill of that branch.
