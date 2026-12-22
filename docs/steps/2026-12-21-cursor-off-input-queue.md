**A slow question about the Mac's pointer no longer holds up a device's taps and keys (2026-12-21, branch `cursor-off-input-queue` from main at 43765e5, on mrkinglollipop's commit from #561, draft #585).**

Sill for Mac asks macOS twenty times a second which picture the pointer has, so a device's pointer turns into an I-beam
over text. It asked on the main queue, where every device's taps, keys and scrolls are handled too, and waited there for
the window server's answer. On mrkinglollipop's Macs without a screen an answer took hundreds of milliseconds, so input
came in bursts while the device's own round trip stayed in single digits (the pings are answered on the network queue).
His commit (00a8c071, here as he made it) asks on a queue of its own, one question at a time, as PointerWatch has always
asked where a window is, and only hands the answer to the main queue; his notes are in `2026-12-17-studio-streaming.md`.

What this branch adds on top:

- `Tests/checks/cursor-shape` holds more of it, with 13 mutants: his scenario (a restart while a read is out), and a read
  of several polls with no other waiting behind it, a lock while a read is out, the same shape again after a restart, no
  cursor at all, each shape with its own kind. Of twelve of those mutants his check alone let three through: reads waiting
  behind a slow one, a stop that keeps the last shape's number, and no read after one that found nothing new.
- A comment on why the list of standard cursors is made at the first shape, on the reader's queue. A first review asked
  for it on the main queue as the stream starts; that would put the hold back: AppKit fetches each of the 46 pictures
  over the window server connection the first time it is asked for (4 ms for all of them on this Mac, 0.1 ms after that).

**Verified** (2026-12-21, M2 Pro, macOS 27.3; the probes and the instrumented copies of the host stayed out of the
repository). A test host on loopback (`--synthetic`, the software encoder) was sent 960 pointer moves, 120 a second, while
each cursor read was made to take longer by a sleep in a scratch copy of main and of #561. From a move's sending to its
landing (median / worst, ms):

| Each read takes | main | with the change |
|---|---|---|
| nothing added | 0.2 / 16 | 0.4 / 24 |
| +50 ms | 28 / 61 | 0.2 / 1.2 |
| +150 ms | 79 / 161 | 0.2 / 3.2 |
| +300 ms | 155 / 310 | 0.2 / 0.8 |
| +100 to 500 ms | 180 / 485 | 0.2 / 1.8 |

- Other builds ran on this Mac throughout, and slowed the first row's two runs most (their frames came at 50 and 32 a
  second, the others' at 51 to 57).
- Every move landed, in the order sent, in all ten runs. The round trip a device measures read 0.2 to 0.4 ms at the median
  in every one, so a device cannot see the fault in its own numbers. The frames were the same either way: 60.0 a second
  asked for 60, and 118 to 119 asked for 120 (a small test picture, the software encoder's 60 lifted in the scratch copy).
- The pointer's pictures, one new one at each read, to two devices with the stream stopped and started and the Mac locked
  and unlocked under them: each came right after its own kind, in order, none while locked, none read before an unlock
  sent after it.
- The real read on this Mac, with a screen: 0.3 ms, 1.2 ms at worst once warm. Sill's own log has the main queue late by
  more than 100 ms at 0.3% of 57,288 streamed seconds since 2026-11-14, so nothing is won here: the fault is a Mac's whose
  window server answers slowly.
- The standard cursors read on the queue while the main thread reads and draws the same shared ones: three runs of 4 s,
  110,000 lists all the same, no crash.

**Not verified:** a real Mac without a screen (the author's 12 to 26 turns a second before and 117 to 120 after are his);
a window streamed in place on such a Mac, where Sill still asks the window server for the window's place on the main
queue, at most ten times a second and only while input comes (`liveBounds`).

Left out of #561, each for a change of its own: the headless display's 120 Hz, High Frame Rate Away, the Ethernet-only
setting and the decoder's recovery.
