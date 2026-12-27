# `last-run`

**Checks:** how the last run of Sill for Mac ended, said in its log at the next launch (issue #380): the mark a run keeps on disk, read back, and texts that are none; the four ends (it quit, the Mac restarted, it runs still, it stopped); macOS's crash report cut down to one line (the exception, what the program said, macOS's own reason, the thread, its fourteen innermost calls, an exception's own calls; another process's report, the iPhone app's from the Simulator, and texts that are no report give nothing); the last line of the log before this run began, the lines of every second left out; the words

**Compiles:** `Sources/SillHost/LastRun.swift` and `Sources/StreamProtocol/SafeText.swift` as one module (`module.txt`); `LastRunStore.swift`, which reads and writes the files, is not in it
