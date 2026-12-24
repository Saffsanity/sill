**Pairing from the terminal, for a Mac nobody can see (2026-12-15, branch `pairing-cli` from main at 43765e5).**

Noah's 0.8.0 list, 2026-12-15: "Headless pairing from the terminal" (issue #180; the reports #502 and #515 of a
Mac with no monitor that could not show its code). Built on addhumal's PR #187, merged in whole (cae812bc), then
reworked.

What it does. `/Applications/Sill.app/Contents/MacOS/Sill --pair-code`, in Terminal or over SSH, asks the Sill
that is running for a pairing code: after this Mac's password it prints the code and the link's QR code in the
terminal, waits, and says how it ended (paired, ran out, five wrong codes, closed on the Mac). Control-C, or the SSH
session closing, closes the window the command opened, so the code stops working. The pairing window opens on the
Mac's screen too, in front but without taking the keyboard. Settings › Devices has "Pair from the terminal", on by
default. Two small helps from #533's words: the device's home card says what to do when the Mac's screen can't be
seen (a cable, or Show the pairing window to screen sharing), and the menu's "‹device› Wants to Pair" adds "Hidden
from screen sharing." while that switch is off.

#187, judged (what it had, what changed and why):
- Kept: the flag (`--pair-code`), the command running before HostLog so the code never reaches Sill.log, the
  request going to the running Sill.app so the pairing uses its persistent identity and trust list and the same
  window (`pairDevice`), refusing a run with no terminal.
- Changed, the door: #187's request was a distributed notification any process of the user could post, and its
  answer a file (0600) in Application Support that any process of the user could read, left on disk if no command
  read it. So any app running as the user could get a code silently and pair a device of its own, which then has
  Sill's Screen Recording and Accessibility: a way around macOS's permissions. Now: a Unix socket in a 0700 folder
  of the user's; Sill checks the peer's user ID and that the peer is Sill's own program (its code signature
  satisfies Sill's designated requirement), and the command checks the same of Sill before sending the password;
  this account's password, checked by Sill with Open Directory, is required; three wrong passwords shut the door for
  10 minutes; the code goes over the socket only, never to a file; one terminal at a time.
- Changed, the code's life: #187 left the code alive for its 5 minutes after the command exited. Now the command
  waits and the code works only while it does (a window the terminal did not open, the Mac user's or a device's,
  stays when it leaves).
- Changed, where: the rules and words moved out of IdentityStorePlan.swift (the keychain's rule) into their own
  pure file and check; the keychain check is as main has it.
- Same strength as the window by construction: it calls RemoteAccess.openPairing, the menu's call (12 digits from
  SecRandom, 5 minutes, one device, 5 wrong codes, the remote door while it is open as for the menu's window), and
  a pairing lands in the same identity store, so it outlasts a restart. Nothing new on the wire, nothing on the
  network: the socket is a file on this Mac.

Files: `Sources/SillMenuBar/TerminalPairing.swift` (pure rules and words; `Tests/checks/terminal-pairing`),
`TerminalPairingLink.swift` (the command, the socket, Open Directory, the code signatures, the QR code),
AppModel (`pairFromTerminal`, the offer handed on, `pairingShowsQuietly`), PairDeviceWindow (`show(quietly:)`),
HostSettings and DevicesPane (`terminalPairing`), PairingWindowSharing (`requestNote`) and StatusText, iOSClient's
DiscoveryPolicy (`HomeCopy.cantSeeScreen`) and AddMacCard.

Defaults taken for Noah: the password is required (not only a terminal); the switch is on by default; the code
lives only while the command waits; the window also shows on the Mac, without taking the keyboard; the QR code is
printed (`--no-qr` leaves it out); the device's card line names the cable and the screen-sharing switch only, not
the command.

Verified and not verified: see the pull request's description (filled in at the end of this branch's work).
