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
