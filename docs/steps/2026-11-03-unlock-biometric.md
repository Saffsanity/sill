**Unlock a locked Mac with Face ID or Touch ID (2026-11-03, branch `unlock-biometric` from main; for #338).**
The device keeps the Mac's password in its own Keychain behind Face ID or Touch ID, and while the Mac's own screen
is locked a chip in the stream's corner offers to unlock it. The device sends the password; the Mac types it.
- What: the plan, the files and the risks are in docs/unlock-biometric-plan.md. On the wire, kind 51 `unlockTyping`
  (device → host `UnlockRequest`, host → device `UnlockAnswer`) and `WindowList.unlockTyping` (1), both in
  Sources/StreamProtocol/UnlockTyping.swift and Switcher.swift. The device sends kind 51 only to a host whose window
  list says 1; older devices never see it, and an older Mac offers no chip.
- Why the Mac types and not the device: the device's view of the lock is the Mac's last window list, which says
  unlocked only after the 2 s settle plus the link. Keys typed from the device in that gap would land ⌘A, Delete, the
  password and Return in whatever app is in front. The Mac types only if its fresh witnesses (console user and the
  notify(3) screen state), its settled reading and "not unlocking" all say locked (`UnlockTyping.decide`,
  `LockPolicy.lockScreenUpNow`, `SessionLock.lockScreenUpNow`), at most once every 2 s per connection, and it never
  logs the password.
- Checks: new `Tests/checks/unlock-typing` (the decision, the keys, the wire, and a model of the race: 5791 of 30536
  taps landed in an unlocked Mac with device-side typing, 0 with this; 26 mutants), `unlock-policy` (the chip, the
  Keychain's housekeeping; 39 mutants), and kind 51 added to compatibility, protocol, pointer-control and display-wake.
- Verified: `swift build -c release`; `Tests/checks/run-all.sh`, all passed; the iOS app for the simulator (Debug and
  Release) and for a device; a loopback host typed only at a locked test screen and refused 0.6 s after an unlock
  that the device had not yet heard of. By hand on a Mac mini (M1, macOS 27.2.1) and an iPad Pro (M2, iPadOS
  27.0.1), 2026-12-11.
- Not done: no public words (support, README, What's New); the passcode fallback of `.userPresence` stays, which
  is open in the plan's risks.
