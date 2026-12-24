# `cursor-shape`

**Checks:** a slow cursor read leaves the main queue free, where every device's input is handled (#561). Stopping and restarting the watcher while the reader is blocked discards the old result: only the new shape reaches the callback and the next poll gets its hash. A read of several polls has no other waiting behind it, and the ones after it know its shape. A read out as the Mac locks (the watcher stops) brings nothing, then or after the unlock, whose own read does. The same shape goes out again after a restart. No cursor to read ends nothing. Each shape goes out with its own kind, both kept for a device that joins.

**Compiles:** CursorShapeWatcher, CursorClass, Stats and StreamProtocol's sources together (`module.txt`). A scripted reader supplies the shapes without reading the Mac's cursor.
