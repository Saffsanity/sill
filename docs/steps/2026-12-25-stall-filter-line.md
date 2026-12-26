**Sill.log says whether macOS's network filter failed inside Sill when devices' connections stall (2026-12-25, branch `stall-filter-line` from main at 6f4f3c6).**

Issue #314: with the macOS firewall on, four people's devices cannot finish connecting. macOS holds the connections inside Sill
before Sill sees a byte. Two reporters found the cause's trace with `log show` in Terminal: the client of macOS's network filter,
which macOS runs inside every app that listens with Network.framework, failed there, so the firewall was never asked.

- When a run of stalled connections is said (`StallRun`, the third in a row), Sill reads its own process's entries of the
  subsystem com.apple.networkextension for the run's ten minutes (`FilterLog`, OSLogStore's `currentProcessIdentifier` scope: no
  permission, no other process) and prints one line: the filter failed, how often and how; or it did not, so something else holds
  the connections; or the log could not be read.
- Only counts leave the reader, never a line of macOS's log, which may name an address. At most 5,000 lines, on a queue of its own.
- **It mends nothing.** It tells the reporters' case from another one without Terminal.
- What might cure it, not started: the reporters' plain Python listener was let through where Network.framework's was held. Whether
  a plain socket inside Sill's own process is, nobody has tried; a door built on one would lose the path and the interface Sill
  reads from each connection today.
