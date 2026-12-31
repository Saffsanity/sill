**A busy app on the Mac no longer holds up every device for a second or more (2026-12-30, branch `busy-app-input` from main at 6861903).**
Found by reading. A click, a key or a pick for a window that is not in front brings it forward by asking its app through
Accessibility, and Close, Minimize, Full Screen and a device's menus ask it too. Each question waits for that app's main thread, up to
1 s for the app and 0.5 s a window, and all of them were asked on Sill's own main thread, where every device's taps, picks, window
list and Sill's own menu wait behind them. An app that hangs cost 1 s and the rest was skipped; one that answers just inside each limit
4 s with one window (the active app 1.0, its windows 1.0, the title 0.5, the key window 2 x 0.5, the raise 0.5), and again at a click
2 s on. Switch App and Bring Windows to the Desktop ask away from the main thread since December (`MacKeyAway`, `AppReach`).

Now (`AppForward`) these do too, on `AppReach.waited`:
- `raiseIfInteracting`: what the devices send to the window is held from the first event until the app has answered and is in front, as
  it was, for 5 s at most (`longest`), so nothing typed lands in the app that was in front. The held queue was there already; only its
  end moved. While the app has not answered it is not asked again. Another window picked meanwhile ends the hold at once
  (`select`, as before), and what is left of the ask is not done (`Wanted`): a late answer raises no old window over the new one.
- a pick (`activateAndRaise`), a menu (`focusForMenus`) and a window's buttons (`press`). A pick waits for the answer before its
  capture starts, as it did; the lock is read once more after it. A picked app that did not answer is not asked for its size either:
  that was a second more, and came to nothing.

The usual case, an app that answers in milliseconds, does the same calls in the same order.

Still asked on the main thread, not changed here: a window fitted to the device's shape (`fitToViewport`: WindowRestore's reads and
writes, which use the Mac's screens), the way back from a Space no screen shows (`bringSpaceForward`), an app opened onto the Virtual
Desktop (`forward`), and Sill's own display's staging. A click still waits for a hung app itself, and moves and clicks from a second
device on that same window wait with it: they are for that window.

What it costs: nothing at rest. A thread of the system's pool for the length of each ask, one at most every 2 s.

Verified: `app-forward` (34 rules; a stand-in app that answers only once the main thread has had 50 turns, which on the main thread is
never; 23 mutants), `full-screen-windows`, `lost-input` (its scan reads the new function too), `own-app`, `mac-keys`, `lock-policy`,
`full-screen-exit`, `log-lines`, `stage-release`, `main-watch`, `desktop-return`, `capture-restart`, `unlock-policy`, `key-strokes`,
`full-screen-where`, `screenless-lock`, `repo-rules`; the changed files type-check in the whole module. Not verified: on a Mac with an
app that hangs. A synthetic host brings no app forward.

For Noah: 1. Two minutes, the usual case: Virtual Display off, stream a window, click another app on the Mac, then tap and type on the
device; close, minimize and pick windows from it. All as before. 2. An app with a beach ball: tap its window on the device, then tap
another window's thumbnail at once. The other window opens without the second's wait.

When this meets #867 (a window manager's tug): one line conflicts, the raise in `select`'s regular path. It becomes
`if comeForward || letGo, !shuttingDown, acts {` with this branch's body.

## Its first whole run (2026-12-30, evening)

app-forward 23 of 23 and full-screen-windows 142 of 142 mutants caught, the Mac builds. Three things beside:

- lost-input, "the app that came too late, not counted", was caught by nothing. This branch counts `forwardLate` at a second
  place (the app that let the question run out its time), and the scan asked only that each case be said somewhere, so taking
  the older place away left it said. The scan now knows the cases said at several places and asks for each (`PLACES`); a mutant
  for the new place too. Both caught.
- lost-input, "the touchscreen not ready, silent": main's own hole, mended in #895. Until that is in main, lost-input's mutants
  end here with 18 of 19 of the compiled ones.
- stage-release's mutants did not build: main's list, the two lines #853 mends. The same two here, letter for letter (#869
  carries them too). 73 of 73.
