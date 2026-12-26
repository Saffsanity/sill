# `cursor-shape`

**Checks:** a slow cursor read leaves the main queue free, where every device's input is handled (#561). Stopping and restarting the watcher while the reader is blocked discards the old result: only the new shape reaches the callback and the next poll gets its hash. A read of several polls has no other waiting behind it, and the ones after it know its shape. A read out as the Mac locks (the watcher stops) brings nothing, then or after the unlock, whose own read does. The same shape goes out again after a restart. No cursor to read ends nothing. Each shape goes out with its own kind, both kept for a device that joins. The scenarios say that somebody uses the Mac, so its looks come twenty times a second (`CursorPace`, whose own cases are in `pen`).

`scan.py` reads the source: Sill for Mac asks for the pointer it shows in two places, the watcher's read and, for a click, whether it is the text cursor (`showsTextCursor`, in the look of `TextFocusReader`), each on a queue of its own and never on the main one; a look skipped for a slow read is counted (`cursor.waits` in the log's line of the second) and is no read to `CursorPace`.

**Compiles:** CursorShapeWatcher, CursorClass, Stats and StreamProtocol's sources together (`module.txt`). A scripted reader supplies the shapes without reading the Mac's cursor.
