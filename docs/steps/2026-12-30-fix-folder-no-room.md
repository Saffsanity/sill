**A Sill Folder file that doesn't fit on the device no longer stops the others, nor is sent on and on (2026-12-30, branch `fix-folder-no-room` from main at 68619031d).**
Found by reading (the hunt of 2026-12-30), not reported.

- **What happened.** A 1 GB file in the Sill Folder, an iPhone with 500 MB free: the phone filled up, stopped, emptied, and got the file again about ten
  seconds later, for as long as it was connected. And no file after it in the alphabet ever arrived.
- **Why.** A round's files are one transfer, in the order of their names, which ends at the first that fails. The Mac's guard against a repeated plan only
  held back its own ask; the device lists by itself 10 s after each transfer, and the Mac sent the same files in the same order.
- **The mend, on the Mac alone** (so it helps 0.8.0 on the App Store too): `SyncUnfit`, for each connection. The device's next listing says which file
  failed: the first that is not there with the plan's old content still in its place. After "no room", no file at least as large goes for 10
  minutes, then an hour; after "couldn't save", not that content for 10 minutes; the others go at once. A file that changes while it is read (a download
  into the folder) ended transfers in the same way: it now goes after the others.
- A new connection tries at once, so freeing room and opening Sill again is enough.
- Nothing is removed, renamed or replaced by it: it only leaves files out of a round, or puts them last.

**Known:** the device's line says "1 item is left out: links, aliases, packages, hidden files, files over 2 GB …", which does not name want of room; the notice
as it happens does ("There isn't enough room on this iPhone to sync …"). Its own words need a new device build.
**Not mended:** the other way, one file too large for the Mac's own disk refuses the device's whole offer before any byte, so the device's
other files wait too.
