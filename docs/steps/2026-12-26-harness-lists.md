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

**Verified** (2026-12-26, #735): every mended harness really built, no stand-in: menu-check's reader, budget, mirror and
close, the encoder's hardware harness (its base 4fe37d4 and this tree), the restore probe's driver, the touch rig, the sound's
and pacing's; away-rate's rule answers 60, 120, 60 and 120, as its gate expects. One case each of
the two that run on loopback: `Scripts/audio/run.sh --cases retry` 0 gates failed, `Scripts/pacing/run.sh --cases home
--max-seconds 20` every gate passed. `harness-lists` 28 of 28 in 122 s, its mutants 14 of 14, `repo-rules` 13 of 13.

**Not run:** what the menus' harness, the restore probe, the touch rig and the encoder's hardware harness do once built (they
need Accessibility and a window, a simulator, or the hardware encoder), and the whole of the sound's, pacing's and away
rate's gates: that they build is what was mended.
