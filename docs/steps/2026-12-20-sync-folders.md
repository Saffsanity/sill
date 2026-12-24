**Folders inside the Sill Folder sync too (2026-12-20, branch `sync-folders` from `files-sync` at 727b91d4, a draft on top of #550).**

Noah, 2026-12-20: "Work on these: Folders inside the Sill Folder." Until this, only the top level of the Sill Folder
synced (#550, `files-sync`). The design, the limits with their reasons, what is left out and why, the compatibility
rule and the threat list with a check case for each: docs/files-sync-plan.md §11.

What it does: folders inside the Sill Folder sync like its files, 8 deep: made (empty ones too), renamed and moved as
one rename, deleted whole to the Trash on the Mac or Removed from Sill Folder on the device. Paths in the listing, the
steps and the sync offers; generation 2 of the `sync` values (hello and window list), so a device or a Mac of #550's
first try keeps syncing the top level and is never sent a path.

Notes as the work went:
- 2026-12-20: SyncPaths, the planner over trees (folders as items with a mark in the index, folder renames by a whole
  match of what they hold, folder removals whole only as agreed and checked by a digest, prune for a folder a rename
  emptied, makes parents first, the device's steps cut to one message), SyncDisk over trees (every step through real
  folders: `openat` with `O_NOFOLLOW`; aliases by their bytes; packages by name; 250 folders at most), the Mac's round
  depth, the device's listing depth, the test client's deep device and `--sync-flat`, SILL_TEST_SYNC_FLAT, the gate
  `live.py OUT syncdeep`.
- Fixed on the way (it was #550's too): the device's steps could exceed one kind 49 message (512 KiB) with long names
  and many conflicts, and the Mac sent nothing; now what does not fit waits for the next round.
- Found by the random trees and fixed: a folder moved into a new place while an empty folder was deleted could match
  the empty one to a folder inside the new place first; new folders are now matched outer first (a check case).
  Unicode-form twin folders on a disk that keeps both: the planner's folders are matched by bytes.

Verified (2026-12-20): `swift build -c release`; the iOS app for the simulator, Debug and Release; CI green at f9228a40
(build, run-all, the iOS build). `folder-sync` about 387,000 checks, 20,000 random trees among them; its mutants 164 of
164 (162 in one run with three workers in 2,425 s, the two answered after it again). `file-hub` 115/115,
`device-files` 140/140. Gates on loopback test hosts: `live.py OUT sync` 24/24 (a client before folders),
`live.py OUT syncdeep` 25/25.

Not verified: the device half on a real device (the Files app, the device's own file system and case rules), the Mac's
real Trash for a folder (a test host uses its own folder), a Finder alias made by Finder itself, Sill for Mac's
footnote previewed. Noah's steps are in the pull request (#570).

Known: a folder renamed only in case does not follow (as files since #550: the index keeps keys, not names).

