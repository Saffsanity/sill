# `last-close`

**Checks:** how the last run of Sill on an iPhone or iPad ended when nobody ended it (issue #526): what a run says of itself as it goes (on the screen, its network, under a VPN too, a dial, a session and how far it got, its end's first reason, iOS's memory warnings), each change once; which ends count (on the screen, not one the person made, not one in the background), what is kept and until when; iOS's report of a crash cut down to one line (the exception, the signal, iOS's own reason, the calls of the thread that crashed), taken by the run it is about and no other; the words copied, whole, and the line for the Mac's log, short enough for it and once; what is stored read back; 20,000 random runs

**Compiles:** `iOSClient/LastClose.swift` and `Sources/StreamProtocol/SafeText.swift` as one module (`module.txt`); `LastCloseKeeper.swift`, which hears iOS and writes, is not in it
