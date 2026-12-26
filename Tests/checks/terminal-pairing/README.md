# `terminal-pairing`

**Checks:** pairing from the terminal (`Sill --pair-code`, issue #180, addhumal's PR #187 reworked): which launch is the command and which its help; the messages over the socket both ways; the wrong passwords' count, the door shut for 10 minutes after the third, a right password starting it again, the shut door opening by itself; the order of Sill's checks before a password (the peer, the switch, the shut door, another terminal, Sill starting, the keychain); how the code's end is read from the window's state; that the terminal's leaving closes only a window it opened, and only before its code ended; every word the command prints, its help and the toggle's; the log's lines, which never carry a code; the QR code as half blocks with its quiet zone

**Compiles:** `Sources/SillMenuBar/TerminalPairing.swift` (`build.sh`; Foundation only)
