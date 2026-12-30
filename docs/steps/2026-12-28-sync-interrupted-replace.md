**A version the Sill Folder is replacing when Sill ends is kept, not deleted as half written (2026-12-28, branch `sync-interrupted-replace` from main at cde2541).**

`SyncDisk.place` changes places with the version it replaces, so for a moment that version is only in the hidden staging folder, while it is read and sent to the Trash (on the device, to Removed from Sill Folder). If Sill ended in that moment, the next cleaning deleted it with the half-written files. It could be a file saved here just then, and the only copy. Ended a little later, it stayed for good in a hidden folder nobody looks in. A crash or a kill does it, and so can a quit, which waits a second for files.

The received file now goes into a folder of its own in the staging folder, `old-…`, before the two change places. That folder was made before too, but only after the old version had been read. `SyncDisk.rescue` sends what it finds in such a folder where a replaced version goes: on the device at launch, on the Mac at a device's next listing. Half-written files are deleted as before. If Sill ends just before the two change places, what is kept is the received file, a copy too many, which the next round brings again.

A version saved here that cannot go to the Trash now waits there too. It was deleted before.

`folder-sync` copies the folder at the moment Sill would end and cleans that copy as the next launch does. A program that ended for real there lost the file on main. `file-hub` (158) and `device-files` (184) check the Mac's and the device's own cleaning. The mutants of `place` and `rescue`, 22 in `folder-sync`, one in `file-hub` and two in `device-files`, are caught. Not seen between a real Mac and an iPhone or iPad.
