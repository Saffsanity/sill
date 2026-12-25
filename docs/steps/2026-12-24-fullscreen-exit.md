**A window that leaves the Mac's full screen goes on streaming, instead of the device falling to the Desktop (2026-12-24, branch `fullscreen-exit` from main at c325b0c; PR #649).**

Found by the main session in Noah's own Sill.log: five falls since midnight, each with "Could not start streaming
‹app› — : … The stream is nil."

- **The cause is not the window that was watched.** In all five the line before the failure is "Tab switched in ‹app›: window A → B
  ()." While macOS slides a window out of full screen, one look has the window on no list and a new, untitled window of the same
  app at the same frame. `CatalogWindows.tabSwaps` (#366) reads that as macOS's own window tabs do it, so Sill let go of A and
  picked B, which macOS throws away (gone within 2.4 s in Claude's three): no capture starts on it. A was there all along (Claude's window 93 was
  picked again after each of its three).

  | When | What | Before it | What Sill tried on B | Desktop again |
  | --- | --- | --- | --- | --- |
  | 00:39:33.659 | Safari 6460 → 6905 | keys from the device | stage: axWindowNotFound; in place: refused at .827 | 1.3 s |
  | 01:35:35.431 | Claude 93 → 7599 | Exit Full Screen, 145 ms before | a display made; windowMissing at 37.725; refused at 38.008 | 3.3 s |
  | 01:54:52.034 | Claude 93 → 8033 | Exit Full Screen, 131 ms before | the same; 54.487; refused at 54.771 | 1.4 s |
  | 01:58:55.056 | Claude 93 → 8264 | Exit Full Screen, 76 ms before | the same; 57.322; refused at 57.624 | 9.7 s |
  | 02:09:17.704 | Google Chrome 7067 → 8418 | a click in its picture, 1.1 s before | stage: axWindowNotFound; in place: refused at .908 | 0.8 s |

  (The last column from the refusal to the Desktop's capture.) The log does not say what B is, the app's toolbar window or macOS's
  picture for the slide, nor, for Safari and Chrome, that the window left full screen; both fit.
- **Sound at 02:18:03 is another cause with the same words.** Claude's window streamed from Sill's own display 124; a restart
  removed that display 40 ms after the sound's capture was asked for on it, so what it was to record from was gone. No tab, no
  full screen. It started again by itself at 04.159 on the next display. Not changed.
- **The mend** (`FullScreenExit`, pure). What takes the place of a window in full screen is its next tab only if it stays: a second
  with a title, three without. The window itself stays listed, as one no screen shows, while the window server has it, at most 4 s;
  the catalog looks every 0.25 s meanwhile, not every 2. Back on a screen, `FullScreenPick.Follow` has its picture made again as any
  window's, on Sill's display or in place, once it rests (Accessibility says it left full screen, the same frame twice 0.1 s
  apart, 1.5 s at most). Closed, it goes at once, as before.
- **The device meanwhile** has the running capture: that part of the Mac's screen with the app's windows on it, so the slide, or
  the last picture where nothing is drawn; then the last picture while the capture restarts.
- **A start macOS refuses with 1003** is tried again after 0.3, 0.6 and 1 s on the window as it then is, then given up as before. A
  pick meanwhile ends it and is served.
- **The check found one hole while it was written:** at the second look macOS's window counts as new again and the watched one is
  in no full screen any more, so the first version followed it 0.25 s later.
- **A native tab switched in full screen** is followed about a second later than before. The picture shows it at once all the same
  (the whole app is captured there).
- **#639** (`fullscreen-shown`) touches the same area and not the same lines: `git merge-tree` of the two is clean.
- **The first hold** (at 7ab7b066a): the release build; `stall-check` 45 of 45, `desktop-check` 116 of 116, `capture-check` 32 of
  34; 51 of the check's 52 compiled mutants.
  - `capture-check`'s two failures ("locked: the try at its time not made", "no fourth try") are the gate's, not this change's. Since
    #533 (2026-12-15, `CaptureRestart.lockStops`) a Desktop whose capture stopped is tried again while this Mac's own lock
    screen may stream; the gate, last changed on 2026-11-29, still wants the lock to end those tries. It streams the
    Desktop, and nothing here touches a Desktop's start or `CaptureRestart`. By reading; the run on main is queued.
  - The mutant missed (W6): a window picked after one that was given up, off every list at the catalog's first look at it, would not have been
    waited for. The code was right; the check has the case now, and W5, W6, W7 and W18, which touch it, are caught.
- **Not proved:** no window was put in full screen and nothing was captured. What the device shows during the slide, and that the
  window rests as judged, is Noah's try (the pull request's steps).
