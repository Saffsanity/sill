**The file transfer check no longer fails or crashes on a slow machine (2026-12-27, branch `device-files-steady` from main at 6c51dac).**
`device-files` failed twice on GitHub in pull requests that touch no file of it. Both faults were the check's own; the apps' code is unchanged.

- **"At most 131072 bytes in 10 samples"** (#729's run). The window was looked at by a thread every millisecond, and more than 10 looks
  were wanted; the slow runner gave it 10. Now it is looked at as the stand-in Mac reads each part, so as often as there are parts:
  356 looks in the first transfer and 77 in the second, on any machine.
- **A crash, "Attempted to read an unowned reference"** (#713's run). The stand-in Mac's listener held it `unowned`. On a slow runner its
  queue heard of the "lost" scene's second connection only after the scene, when the stand-in was gone. Now it holds it weakly, and that scene
  makes its queue late in every run, which crashes the old line each time.
- **Not Sill's `FileHub`**, which holds itself `unowned` in two closures (`folderSync.push`, `personSending`). Only `FolderSync.listed` calls
  them, only the hub calls that, and it holds itself while it does. In the app the hub lives as long as Sill, and that scene has no
  Sill Folder at all.

**Proven.** With main's check and the stand-in's queue 1.5 s late, the same crash; its report names the queue `mac` and
the closure in `Mac.init`, called by Network's listener.

**Verified:** `device-files` 180 of 180. With only the old listener's line put back, it crashes 3 times of 3. The six mutants this bears on are
caught; with the window ignored the check now sees 4.9 MB unacknowledged where 128 KB are allowed.
