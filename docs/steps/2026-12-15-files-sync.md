**The Sill Folder: one folder kept in sync between the Mac and a paired device (first try, files-sync)**

Branch `files-sync`, cut from #417's head (05646a3d, `files-to-device`), a draft pull request against main that builds
on #417. Noah, 2026-12-15, on "bi-directional files sync": "Both options are good! I mean sending both ways but let's
try both." #417 is sending both ways; this is the synced folder. The plan, with what the platforms allow and every
decision with its default: docs/files-sync-plan.md.

What it is: Sync the Sill Folder with Devices on the Mac (Settings › General, off) and Sync the Sill Folder on the
device (its Files rows, off). With both on, `~/Sill Folder` on the Mac and Files › Sill › Sill Folder on the device hold
the same files while a session runs: new files, edits, renames and deletions go across; both changed keeps both (the
device's copy renamed "‹name› (‹device›)"); a deletion goes to the Mac's Trash or the device's Removed from Sill Folder,
and only when the other copy is unchanged since they last agreed. No clock decides: the Mac keeps, per device, an index
of each file's SHA-256 as both last agreed, and plans each round from it and both listings (SyncPlanner, pure).

Wire: no new kind. Kind 49 gains `syncList`, `syncPlan`, `syncAsk` and optional fields; the hello's and the window
list's `sync` (docs/COMPATIBILITY.md). The bytes go by #417's transfer (window, acks, hashes, staging), an offer with
`sync` whose files carry the SHA-256 the plan named and the `base` they may replace.

Rules found:
- `FolderSync.swift` in both StreamProtocol and SillHost broke every check that compiles them together (module.py
  copies by base name): the pure file is `SyncPlanner.swift`.
- A module-level `open` in a check's module (LockPolicy's) shadows Darwin's: SyncDisk says `Darwin.open`, `.read`,
  `.write`, `.close`.
- The device may not use the stat family or file dates (the privacy manifest, ITMS-91053): SyncDisk looks with
  FileManager's attributes there and keeps no hash cache.
- A listing missing a file reads as that file deleted: a listing with a file that cannot be read now, or with more
  than 1,000 files, is never sent or planned from.

Verified, and what is left: see the pull request's description and next/files-sync/PROGRESS.md in the handoff folder.

**polish-071 (2026-12-16), the combined 0.7.1 tree's known defects.** A file that grows past 2 GB, or that cannot be
read now, no longer reads as deleted (the other side's older copy went to the Trash) nor stops every round: the
listing names it in `held` (SyncDisk.Listing; the device's `syncList` carries it), the planner leaves it and the other
side's copy of its name as they are, keeps what was agreed on it and gives no conflict's copy its name
(SyncPlanner.plan's `macHeld`/`deviceHeld`), and the rest syncs. The device's line says so: "1 file can't be read now
and syncs once it can.", the Mac's unreadable files counted too (`syncPlan`'s `unreadable`); a file over 2 GB is one
of the items left out. Only more than 1,000 files still stops a round, said now as that ("…holds more than 1,000
files, so nothing syncs.", the Mac's refusal `tooMany`, no longer `cantRead`). folder-sync: the held cases and the
model with held files (20,000 states), a sparse 2 GB file and an unreadable one on disk; 77 mutants.

**polish-071: a person's files go first.** A Send Files from the device while the Sill Folder's transfer ran was
dropped (one transfer each way at a time, and the folder's never shows on the chip). Now the person's send, and
their Get Files, stop the folder's transfer that way (the other side told `busy`; its round ends), and the folder
lists again once the person's transfer is over (the device lists nothing while its own send runs or its Get Files
waits). On the Mac the same: Send Files to ‹device› and a device's Get Files stop the folder's transfer to it, and a
round whose files waited for a person's transfer is asked for when that ends (FolderSync.personDone).
device-files and file-hub: each way end to end, with their mutants.

