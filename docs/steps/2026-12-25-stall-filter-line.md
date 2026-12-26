**Sill.log says whether macOS's network filter failed inside Sill when devices' connections stall (2026-12-25, branch `stall-filter-line` from main at 6f4f3c6).**

Issue #314: with the macOS firewall on, four people's devices cannot finish connecting. macOS holds the connections inside Sill
before Sill sees a byte. Two reporters found the cause's trace with `log show` in Terminal: the client of macOS's network filter,
which macOS runs inside every app that listens with Network.framework, failed there, so the firewall was never asked.

- When a run of stalled connections is said (`StallRun`, the third in a row), Sill reads its own process's entries of the
  subsystem com.apple.networkextension for the run's ten minutes (`FilterLog`, OSLogStore's `currentProcessIdentifier` scope: no
  permission, no other process) and prints one line: the filter failed, how often and how; or none of the
  three known failures is there; or the log could not be read.
- Only counts leave the reader, never a line of macOS's log, which may name an address. At most 5,000 lines, on a queue of its own; macOS is asked for
  the three failures' lines alone.
- **It mends nothing.** It tells the reporters' case from another one without Terminal.
- What might cure it, not started: the reporters' plain Python listener was let through where Network.framework's was held. Whether
  a plain socket inside Sill's own process is, nobody has tried; a door built on one would lose the path and the interface Sill
  reads from each connection today.

**An independent review (2026-12-26)** ran the reader for the first time, in a small program of its own that writes such lines itself
(macOS 27.3): it reads its own process's lines without asking for anything, in 2 to 8 s. Two faults, both mended:
- It took 5,000 lines of the subsystem oldest first, so after 6,000 others the failures were never reached, and the line said that the
  filter had none. Now macOS is asked for the failures alone; the same program finds them after 6,000 others.
- The line said that the connections stop at the filter wherever a failure was found. One reporter of #314 had the same failure 2 ms
  after a connection that worked. The line now says that such a failure can hold a connection; and with none found it no longer says that
  something else holds them, as only three kinds of failure are known.
