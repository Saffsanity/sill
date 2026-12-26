# Unlocking a locked Mac with Face ID or Touch ID (2026-11-03)

Issue #338 (2026-11-09) asks for Sill to keep a Mac's password behind the Secure Enclave and, after Face ID or
Touch ID, fill it in when the Mac is at its login screen; Noah answered on 2026-11-10 that he would try to get it in before 1.0. This is that: a small chip in
the stream's corner that unlocks the Mac with the device's Face ID or Touch ID instead of typing its password. Scope
taken: the lock screen only; no manual "type password" button for other fields.

## Since 2026-12-15 (branch unlock-biometric-080, on #506; Noah: "no passcode fallback allowed")
What follows this section is #506 as mrandika wrote it; where they differ, this section holds. The audit:
next/unlock-080/AUDIT.md in the handoff folder (twelve findings, all fixed here).
- **Biometry only.** The item's access control is `.biometryCurrentSet` (service `me.saffer.sill.unlock.biometry`,
  `WhenPasscodeSetThisDeviceOnly`, not synchronizable), the sheet's fallback button hidden; no method is the passcode.
  The biometry's state (`LAContext.domainState`, or `evaluatedPolicyDomainState` before iOS 18) is kept beside it: a
  face or finger added or removed is found before any sheet, the password deleted and asked for again. #506's
  `.userPresence` items (service `me.saffer.sill.unlock`) are deleted at the first look, never read. No Face ID or
  Touch ID set up, or no passcode: the switch is off and dimmed, with the reason. Locked out: the button says to type
  the password on the Mac.
- **Real keys** (#257): `UnlockKeys` (pure) on the Mac, with typed text's table (#556's `LayoutKeys`, read by its `LayoutReader`):
  each character's key with Shift and Option pressed as keys, the character on the event too; ⌘A with the layout's
  own "a"; a password with a character no key types (Shift and Option at most, no dead key) refused whole,
  `untypable`, never sent as text; Caps Lock on at the Mac refused, `capsLock`. The dry run's test log says one line,
  never the keys.
- **The Mac's switch**: Settings › Devices, Let devices unlock this Mac, off by default (`HostConfig.unlockByDevices`,
  `--let-devices-unlock`). Off: no `unlockTyping` in the lists, kind 51 refused `off`.
- **The device's switch**: Settings › This iPhone, Unlock ‹Mac› with Face ID, per saved Mac, off until a password is
  kept; on asks once in a masked dialog; Change Password…; off deletes it.
- **The button**: by itself at the top middle of the picture, while a locked Mac's password is kept, the session is
  verified (TLS, the connection's own signed kind 18 naming the saved Mac: `UnlockPolicy.verified`), the Mac's
  switch on and Face ID ready. Face ID starts only from its tap. Still locked 5 s after a typing: Enter Password or
  Try Again; never again by itself.
- **The spacing** (2 s) per device key, across reconnects.
- **Speed**: nothing waits between the passed check and Return: the device sends at once; the Mac decides and posts
  every key event in one turn. The waits that remain: the Face ID sheet itself, the link, and the window server's own
  queue.
- **Open, Noah's to try**: whether the lock screen takes posted keys with Shift (and Option); the lock screen's own
  layout when it differs from the session's; the closed lid's blind lock screen (fix-071-headless).

## What it does
- Settings › This iPad (or iPhone), after the clipboard group: **Unlock ‹Mac› with Face ID** (On/Off). Tap, type the
  Mac's password once into the alert's secure field, Save (or Remove).
- It is kept in this device's Keychain (`UnlockPasswordStore`: a generic password, service `me.saffer.sill.unlock`,
  account the saved Mac's ID, `kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly`, access control `.userPresence`,
  so Face ID/Touch ID with the passcode as the fallback; never synced). Only a saved Mac (a session with a Mac ID)
  whose session the Mac says is paired (`sessionPaired`) shows the row.
- While the Mac says its own screen is locked (`lockWhy == .screenLocked`), a password is kept and the Mac types it
  itself (`WindowList.unlockTyping` 1), a chip in the corner where the clipboard's goes: "Unlock with Face ID — Types
  ‹Mac›’s password." with Unlock (no way to put it away: Noah, 2026-12-20, had its X removed). Unlock asks the system for the check, then (asking again that the Mac
  is still locked and the session paired) **sends the password to the Mac as kind 51** (`UnlockRequest`), never as
  typing. The Mac types it (⌘A, Delete, the password, Return) only if at that very moment its own witnesses read
  fresh say this session's screen is locked, its settled reading says so and nothing is unlocking
  (`UnlockTyping.decide`, `SessionLock.lockScreenUpNow`, `LockPolicy.lockScreenUpNow`), and answers
  (`UnlockAnswer`: typed, or why not: unlocked, offConsole, notPaired, invalid, tooSoon). After a typing the chip
  waits 5 s; a Mac still locked then gets "Still locked — Try again?". A refusal shows its note at once; no answer
  in 4 s says so. One try per tap, no automatic retry, and the Mac types at most once every 2 s per connection
  (macOS counts wrong passwords).
- Why the Mac decides: the device's view of the lock is the Mac's last window list, which says unlocked only after
  the Mac's 2 s settle (LockPolicy.Reader.settle) and the link's delay, and a paired session's input still lands
  meanwhile. Typed from the device, an unlock at the Mac just before the tap put ⌘A, Delete, the password and
  Return into the app in front (a chat would send it). The Mac's fresh read (notify(3)'s screen state and the
  console's user) changes the moment the lock screen goes, so the window shrinks to the few milliseconds between
  that read and the keys.
- A Mac without kind 51 (every Sill for Mac before this) gets no chip; the row's footnote says to update it.
- Never off console (another user): nothing typed reaches the Mac there.
- The chip takes the corner the files' chip, a recording's note and the clipboard's chip share, while it offers:
  they wait, as they wait for each other (`StreamScreen.unlockOffered`). Its state (a password kept, the typing,
  nothing else) follows the Mac's lock, the session's Mac and the Settings panel closing whether or not it shows.
- A password goes when its Mac stops being saved: Forget removes it, and every store of the saved Macs removes
  the password of any Mac no longer among them (`UnlockPasswordStore.keepOnly`, `UnlockPolicy.orphans`: a record
  a re-pairing or a newer key retired, the launch's clearing), as the groups and preview pictures are pruned.
- The Mac logs one line per request ("Unlock from ‹device›: typed its password at this Mac's lock screen." or
  "… refused: this Mac's screen is not locked now; nothing typed."), `unlock.typed` and `unlock.refused` in the
  `[1s]` lines, never the password. DisplayWake counts kind 51 as a person at the device.
- Wire (additive): kind 51 both ways, `WindowList.unlockTyping`. `NSFaceIDUsageDescription` in Info.plist and
  Info-Debug.plist.

## Files
`Sources/StreamProtocol/UnlockTyping.swift` (kind 51's payloads, what the Mac types, its decision;
`Tests/checks/unlock-typing`, with `LockPolicy.lockScreenUpNow` and a model of the race), the host's
`StreamCoordinator.handleUnlock` and `SessionLock.lockScreenUpNow`,
`iOSClient/UnlockPolicy.swift` (pure: offer, mayType, validity, the answer's phases, words; `Tests/checks/unlock-policy`),
`iOSClient/UnlockChip.swift` (the store, `UnlockModel`, `UnlockChip`, `UnlockPasswordRow`), StreamScreen (the chip's
placement, the model's state and who takes the corner), HostSettingsPanel (the row and its footnote),
StreamClient+Remote (Forget, and the sweep in `storeSavedMacs`). pbxproj AB51/FB51 (UnlockPolicy), AB52/FB52
(UnlockChip): main's VersionLabel.swift has AE01/FE01.

## Risks and open
0. **The Mac unlocking just before the keys arrive: closed by kind 51** (above). What is left: the few
   milliseconds between the Mac's fresh read and the window server taking the keys. Verified on loopback against a
   `--synthetic --pairing` host with `SILL_TEST_LOCKED_FILE` and `SILL_TEST_LOCK_IGNORE_MAC`
   (`sillclient.py --unlock=PASSWORD@T`): unlocked, refused; locked, typed (`SILL_TEST_INPUT_LOG`: ⌘A, Delete, the
   characters, Return); the file set to unlocked and a request 0.6 s later, while the device's list still said
   locked: refused before the host's own "Unlocked:" line.
1. **Unverified: macOS's password field may refuse posted keys** (locked-mac-plan, open question 2, never tried).
   If it does, the chip types and nothing happens; it offers "Try again" after 5 s. Test by typing the password by
   hand from the iPad first.
2. The Mac's lock is as strong as the device's check: anyone who passes Face ID on that device unlocks the Mac. The
   footnote says so. Decided 2026-12-15 (Noah): biometry only (`.biometryCurrentSet`), no passcode fallback,
   invalidated when a face or finger is added or removed.
3. Simulator: the Keychain item with a user-presence ACL needs a passcode set and enrolled Face ID (Features ›
   Face ID › Enrolled) to be saved.
4. Public words (support, README, What's New) wait for Noah's device test (decision D3 of the 0.6.0 release).

## Tested by hand
On a Mac mini (M1, macOS 27.2.1) and an iPad Pro (M2, iPadOS 27.0.1), Sill.app and a Debug build carrying this
branch, 2026-12-11. The steps, for anyone checking again:
On the iPhone/iPad with a Debug build against Sill.app: save the password in Settings; lock the Mac (⌃⌘Q); the chip
shows in the corner; Unlock → Face ID → the Mac unlocks ("Unlocking…" then the window back); a wrong password shows
"Still locked" after 5 s; Remove clears the row; Face ID cancelled types nothing; VoiceOver reads the chip; the chip
is hidden under the Settings panel, the drawer and the tour; an unpaired device (Require pairing off) sees no row and
no chip; another user at the login screen: no chip. Forget the Mac: its password is gone (Settings shows Off after
pairing again). A file offer or a recording's note on screen while the Mac locks: the unlock chip in its place. The race by hand:
the Mac locked, tap Unlock and unlock the Mac with its own Touch ID before Face ID passes: "‹Mac› was already
unlocked. Nothing was typed." and nothing in the app in front; Sill.log's "… refused: this Mac's screen is not
locked now". Against Sill for Mac 0.7.x (no kind 51): no chip, and the row's footnote asks to update the Mac.
