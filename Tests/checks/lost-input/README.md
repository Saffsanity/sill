# `lost-input`

**Checks:** that a device's input never goes nowhere without a word: every way out of the functions it passes through, on the Mac and on the device, counts what it drops or stands in `passes.txt` with why nothing is lost there; every counter is in docs/BUILD-AND-RUN.md's table, and every case is used; each cause's line is said once a session, its counter every time; Native Touch's rules name each touch they drop, and an Apple Pencil's say when another device draws

**Compiles:** `Sources/SillHost/LostInput.swift`, `LostInputs.swift`, `Stats.swift`, `NativeTouchPolicy.swift`, `TouchscreenReports.swift`, `CaptureScale.swift`, `LockPolicy.swift`, `PenTablet.swift` and `iOSClient/UnsentInput.swift` with `Sources/StreamProtocol/` as one module (`module.txt`); `scan.py` reads the rest as text

When it fails on your branch: you added a `return`, `continue` or `break` to a function of `scan.py`'s `PATHS`. Does something of a
device's go nowhere there? Then give it a case in `LostInput` (`UnsentInput` on the device), count it, and add its row to the table.
Is nothing lost? Then its line goes into `passes.txt`, with why. `python3 -I scan.py ROOT --list` prints every way out as the scan
reads it. It cannot see a drop with no way out of its own (an `if` without its `else`).

A case the host says at more than one place (`PLACES` in scan.py: `forwardLate`, twice since 2026-12-30) is said at each of them:
with two places, taking one away left the case "said somewhere", and nothing failed.
