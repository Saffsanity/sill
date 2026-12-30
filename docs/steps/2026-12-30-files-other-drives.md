**Files from devices can be saved on a Mac OS Extended disk, and an exFAT or FAT one is not taken as the folder (2026-12-30, branch `files-other-drives` from main at 68619031d).**
Found by reading (the hunt of 2026-12-30), then measured on disk images; not reported.

- **What happened.** With Settings › General › Files › Other Folder… on an external disk that is not APFS, every file from a device was refused: "There isn't enough room on ‹Mac›
  for these files.", however much was free.
- **Why.** Sill asks macOS for the room there is for something a person asked for (`volumeAvailableCapacityForImportantUsage`). macOS answers 0 on every disk but APFS:

  | Disk | that | bytes free (`volumeAvailableCapacity`) | moves a file only onto a free name |
  |---|---|---|---|
  | APFS | 12.4 GB | 11.1 GB | yes |
  | Mac OS Extended | 0 | 102 MB | yes |
  | exFAT | 0 | 105 MB | no |
  | FAT32 | 0 | 103 MB | no |

- **The mend.** Where that says 0, the bytes free now.
- **exFAT and FAT.** Counting the room alone would have let a file come whole and then fail: such a disk cannot move a file into place only while the
  name is free (`renamex_np` with RENAME_EXCL: ENOTSUP), which is how Sill never replaces a file. A plain move could, so Sill does not try: the folder is not taken in Settings
  ("Sill can't save files in that folder."), and with one chosen before the device hears at once that the Mac couldn't save the files.
- The Sill Folder itself is always in the home folder: not concerned.
