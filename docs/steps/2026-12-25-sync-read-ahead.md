**Reading a large Sill Folder no longer holds up every other file transfer (2026-12-25, branch `sync-read-ahead` from main at 91f081a).**

Found by the review of the Mac app of 2026-12-21 (host finding 11), still in main. The Mac reads the Sill Folder on the
queue that carries every file transfer. With tens of gigabytes put into it at once, a device's listing had all of it read
in one go; a person's transfer meanwhile stood still, and one without progress for 30 s ends. The stop that a lock asks
for waited too.

Now what is not read yet is read a second at a time with the queue's other work between (docs/files-sync-plan.md §4).
Nothing new on the wire: `busy` and `syncAsk` are what a device already takes. The longest anything waits is one file
(2 GB at most) and a second. On the device nothing changes: it keeps no hashes, and reads its folder at each listing.

Verified: `file-hub` (the new part, with slices of one file), `device-files` and `folder-sync` as they were. Not verified:
the eight new mutants (listed, patterns found once each; heavy work waited for Noah's test), and a folder of tens of gigabytes.

**Run afterwards (2026-12-25, with main at ca88bff merged).** The release build; the loopback gates `sync` (24 of 24) and
`syncdeep` (25 of 25); the eight new mutants of `file-hub`, all caught.

**Review, 2026-12-25 evening (two faults of the reading ahead itself, mended here).**
- A listing that had waited for the reading and was then refused without a plan (the folder not readable at that moment, or
  more items than a listing holds) left its device marked as having waited: every later listing of that device passed the
  reading ahead over, and the first one after the folder was in order again read everything new in one go, the fault this
  branch cures. The mark is now cleared as the listing takes it (`FolderSync.listed`). `file-hub`: the folder made unreadable
  for the listing after the wait, then four new files: the next listing is `busy` again, not a plan.
- In a folder with more items than a listing holds (1,000, or 250 folders: its devices are told so, and ask again every 30 s),
  the reading ahead read up to 1,000 files past that limit, the listing, which stops at the limit, forgot them as gone
  (`SyncDisk.list` kept only what it had listed), and the next listing's reading ahead read them again: every 30 s for as long
  as a device was connected, where main read nothing past the limit. A listing that stopped at its limit now forgets nothing.
  `file-hub`: 1,003 files read ahead, listed, and nothing left to read for the next listing.
Both type-checked as the check's module, neither run on this Mac (Noah was streaming from it): CI runs `file-hub`; its two new
mutants are listed and their patterns found once each.
