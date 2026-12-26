# `filter-signs`

**Checks:** what macOS's own log of Sill's process says of its network filter when devices' connections stall (issue #314): which three lines tell a failure and that no other of the filter's does, each counted by itself, and Sill.log's one line: found, with how often each; none found; the log not read; each says what was read and claims no more. What macOS's log is asked for: the three lines alone, so that the filter's other lines never use up the most that one read takes. Read as text: that only this process's entries are read, from the time asked and no more than 5,000, on a queue of its own, with counts and never a line of macOS's log leaving it, and that the door asks once a run, after the line that says the run

**Compiles:** `Sources/SillHost/FilterSigns.swift` (`-package-name sill`; mutated); reads `Sources/SillHost/FilterLog.swift` and `Sources/SillHost/Door.swift` as text (mutated)
