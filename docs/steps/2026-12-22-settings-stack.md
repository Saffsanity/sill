**Settings no longer crashes on an iPhone Duo on iOS 27.3 (2026-12-22, branch `settings-stack` from main at 41c80315).**
The combined 0.7.1 test build crashed each time Settings opened on Noah's iPhone Duo on iOS 27.3 (2026-12-20): SIGSEGV
in the Swift runtime's type decoder, the main thread's 1 MB stack used up. The fix lived only in the test tree
(4038004f, 84bc6da3, first 7b084cea); this is it alone, on main, before the pull requests that add rows to Settings.

- The app's main thread has a 16 MB stack: the Sill target's `OTHER_LDFLAGS` `-Wl,-stack_size,0x1000000` in Debug and
  Release, `ENABLE_DEBUG_DYLIB = NO` in Debug so that the flag reaches the app's own binary (docs/BUILD-AND-RUN.md).
  This is what ended the crash on the Duo.
- `HostSettingsPanel.thisDevice` in six parts (the test tree has eight, with more rows). First tried alone there: the
  crash moved from `thisDevice.getter` to `filesRows.getter`. No row, word, order or default changed.
- Not brought: the rest of 84bc6da3 (the camera's rows, four checks' mutants for kinds main does not have).

Can main alone reach the crash? Not known; nobody has opened Settings of a main build on iOS 27.3 and written it down.
What the compiler says (SIL of HostSettingsPanel.swift, Xcode 27.1, Debug; the longest type each getter names):

| | `body` | nesting | `thisDevice` | `filesRows` |
|---|---|---|---|---|
| main (41c80315) | 89,885 characters | 71 | 8,416 | 2,464 |
| the build that crashed in `thisDevice` (4038004f^) | 106,646 | 72 | 11,217 | 2,706 |
| the build that crashed in `filesRows` (4038004f) | 107,062 | 73 | 11,134 | 2,706 |
| this branch | 90,197 | 72 | 8,359 | 2,464 |

Main is as deeply nested as the builds that crashed and 84% of their size, so it is close, and #540, #541 and #542 each
add rows. The parts do not make the whole type smaller, only each getter's own; the stack is the margin.
