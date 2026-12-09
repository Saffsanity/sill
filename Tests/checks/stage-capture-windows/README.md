# `stage-capture-windows`

**Checks:** the production `StageCaptureWindows` policy (#331): when two running instances of one app share a bundle identifier, the stage captures only the selected instance's windows, found by PID, with its auxiliary windows (sheets, popovers) and nothing of the other instance or an unrelated app; a window with no known owner captures only itself; a single instance, different bundle identifiers, repeated entries for one PID or empty bundle identifiers keep plain app filtering; and membership is compared as a set, so a reordered catalog is not a change that restarts capture while an owned window opening or closing is

**Compiles:** `Sources/SillHost/StageCaptureWindows.swift` with `main.swift` (`swiftc -O`, `run.sh`)
