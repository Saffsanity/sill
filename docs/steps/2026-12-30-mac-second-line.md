**The Mac's log says each second what Sill costs and carries, and what the device said of its own screen (2026-12-30, branch `mac-second-line` from main at 68619031d).**
55,209 of Noah's one-second lines were read in the night of 2026-12-30 and four questions could not be answered from them: what Sill
costs in processor time, how many bytes a stream takes, how long a frame waits in the Mac before the network has it, and whether a
slow second was Sill's or a busy Mac's. The device had sent its own figures (frames shown, repeated, held) every second since
2026-12-22, and the host threw them away: the words for them (`ClientStats.paceWords`) were used by a check alone.

The one-second line has five words more:
- `cpu 4.1%`: this process's own user and system time over the second (getrusage), 100 for one core. macOS's capture service and video
  encoder are other processes and not in it. The idle line every 30 s has it too.
- `load 9.1`: the Mac's load average over the last minute.
- `net.kB 3412`: what the devices' connections took, everything counted (`StreamServer.Client.taken`), in thousands of bytes.
- `net.key 1`: keyframes sent. `net.sent` counts them too.
- `net.wait 0.8/4.2`: a frame's time from being handed to its connection until `.contentProcessed`, average and longest, in ms. It is
  TLS, the Mac's send buffer and what waited before the frame; not the way over the network, which starts after.

The device's line ends with `paceWords` and, from a device of this version, `, cpu 12%`: `ClientStats.cpu` (kind 12), optional, skipped by
an older Mac (docs/COMPATIBILITY.md).

What it costs, timed on the M2 Pro: a counter 99 ns, a time 111 ns, a reading of the clock 31 ns; at 120 frames and 100 sound packets a
second about 40 microseconds a second, 0.004 % of a core. The processor's reading and the load are 0.6 microseconds, once a line.
On the device one reading a second, in a report that is sent anyway, and about 11 bytes more in it.

Decisions:
- The bytes are counted as the connection takes them, not from the sweep's own second (`takenThisSecond`), though that needs no call a
  message: the sweep and this line are two timers a little apart, so a line would now and then have had none and the next one double.
- "nothing captured" stays for a second in which a connection only took a pong or a tick.
- The line's end ("· 1 client") and the form of a counter ("name 12") and a time ("name 8.3/11.0") are what the scripts read, and stay.
- `Stats.line` is pure now, and `Tests/checks/stats-line` holds it with the patterns the scripts read it by.

Not done here: with iOS's own video layer (the default) the device does not know when a frame came on the screen, so `on screen in` is
still missing from its line there; it needs the time Even Motion set for the frame, less its arrival (perf-numbers-2 of that night).

## The localization check (2026-12-30, afternoon)

A sweep of every cross-cutting check over this branch found one red: `localization` took `", cpu "` (Viewport.swift, the client
line's new piece) for words a person reads. It is a piece of the Mac's one-second line in the log, English like its eight
neighbours, and now stands with them in `Tests/checks/localization/english.txt`. After: 23 of 23 rules hold.

## A fault of test-link that could no longer be applied (2026-12-30, afternoon)

This branch gives the completion of a file part's send its error (`_ in` became `error in`), and test-link's mutant "W1 a part of
a file passes it by" is found by that line, so it applied nowhere. The check itself held. The mutant reads the line as it is now;
test-link: all passed, 33 of 33 mutants caught. Found by a scan of every draft's mutants for text that is gone from its branch.
