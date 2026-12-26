**The test harnesses build again, and a check says so when one stops (2026-12-26, branch `harness-lists` from main at 8ac07f8).**
Draft #731's agent found that the sound's and pacing's harnesses no longer built on main. Every script outside
`Tests/checks` that compiles the apps' own files from a list kept by hand was then tried on main: seven of 24 did not
build. None of it is in either app; nothing people run changes.

| harness | what it lacked | since (first merge into main) |
| --- | --- | --- |
| `Scripts/audio`, `Scripts/pacing` | NativeTouchPolicy, TouchscreenReports, CaptureScale (StreamServer) | #682, 8ac07f8d3, 2026-12-26 |
| `Tests/touchrig` | NativeTouchStroke (InputOverlay) | #682, 8ac07f8d3, 2026-12-26 |
| `Scripts/menu-check` reader, budget, mirror | AccessibilityPlace (MenuPolicy) | #662, 91220beae, 2026-12-26 |
| `Scripts/menu-check` mirror | LockPolicy too (MenuMirror) | #274, a39084f48, 2026-11-02 |
| `Scripts/menu-check` close, `Scripts/restore-probe` | StageRelease, DesktopWindowLedger, and two calls into the list of windows and one into AppWindows (WindowSizer) | #642, c325b0cff, 2026-12-24 at the latest |
| `Scripts/encoder-check/harness` | HEVCLevel, EncoderSecondPlace (HEVCEncoder); HDRPolicy | #642, c325b0cff, 2026-12-24; #652, 91f081a23, 2026-12-25 |
| `Scripts/away-rate-check` | nothing: its own `main.swift` had `.some(nil)` where the compiler wants `nil` | #642, c325b0cff, 2026-12-24, its first merge |

**Why it went unseen.** CI builds the package, the app bundle, the iOS app and the pure checks, and none of these harnesses:
they take minutes, a screen, Accessibility or a simulator. Each is built only when somebody runs it.

**The mend.** The missing files, in each list. WindowSizer's neighbours pull in thirty files and the stage, so
`Scripts/restore-probe/Neighbours.swift` answers its three calls instead, for restore-probe and menu-check's `close`.

**The check** (`Tests/checks/harness-lists`, in run-all and so in CI): each harness's own script, run in a scratch copy with
stand-ins for the compiler that type-check and build nothing. The lists are read by the scripts themselves, so there is no
second copy of them to go stale; and a rule fails when a new script compiles the apps' files and is not in it. 28 results,
14 mutants. It costs CI two minutes on an M-series Mac's clock, more on a runner, beside checks that take over an hour. A
source rule in `repo-rules` would be quicker but can only say that a named file is there: every broken list named files that
were there, and lacked one.

**Verified:** see the draft (the real builds are queued).
