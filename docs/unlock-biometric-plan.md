# Unlocking a locked Mac with Face ID or Touch ID (2026-11-03)

Noah's wish: a small pop-up in the stream's corner that unlocks the Mac with the device's Face ID or Touch ID
instead of typing its password. Scope taken (his yes, 2026-11-03): the lock screen only; no manual "type password"
button for other fields.

## What it does
- Settings › This iPad (or iPhone), after the clipboard group: **Unlock ‹Mac› with Face ID** (On/Off). Tap, type the
  Mac's password once into the alert's secure field, Save (or Remove).
- It is kept in this device's Keychain (`UnlockPasswordStore`: a generic password, service `me.saffer.sill.unlock`,
  account the saved Mac's ID, `kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly`, access control `.userPresence`,
  so Face ID/Touch ID with the passcode as the fallback; never synced). Only a saved Mac (a session with a Mac ID)
  whose session the Mac says is paired (`sessionPaired`) shows the row.
- While the Mac says its own screen is locked (`lockWhy == .screenLocked`) and a password is kept, a chip in the
  corner where the clipboard's goes: "Unlock with Face ID — Types ‹Mac›’s password." with Unlock and Dismiss. Unlock
  asks the system for the check, then (asking again that the Mac is still locked and the session paired) sends the
  password as typed text and Return down/up through `sendInput`: the typing a paired session may already do at a
  locked screen. After a typing the chip waits 5 s; a Mac still locked then gets "Still locked — Try again?".
  One try per tap, no automatic retry (macOS counts wrong passwords).
- Never off console (another user): nothing typed reaches the Mac there.
- The chip takes the corner the files' chip, a recording's note and the clipboard's chip share, while it offers:
  they wait, as they wait for each other (`StreamScreen.unlockOffered`). Its state (a password kept, the typing,
  a dismissal) follows the Mac's lock, the session's Mac and the Settings panel closing whether or not it shows.
- A password goes when its Mac stops being saved: Forget removes it, and every store of the saved Macs removes
  the password of any Mac no longer among them (`UnlockPasswordStore.keepOnly`, `UnlockPolicy.orphans`: a record
  a re-pairing or a newer key retired, the launch's clearing), as the groups and preview pictures are pruned.
- No wire change, nothing on the Mac. `NSFaceIDUsageDescription` in Info.plist and Info-Debug.plist.

## Files
`iOSClient/UnlockPolicy.swift` (pure: offer, mayType, validity, steps, words; `Tests/checks/unlock-policy`),
`iOSClient/UnlockChip.swift` (the store, `UnlockModel`, `UnlockChip`, `UnlockPasswordRow`), StreamScreen (the chip's
placement, the model's state and who takes the corner), HostSettingsPanel (the row and its footnote),
StreamClient+Remote (Forget, and the sweep in `storeSavedMacs`). pbxproj AB51/FB51 (UnlockPolicy), AB52/FB52
(UnlockChip): main's VersionLabel.swift has AE01/FE01.

## Risks and open
0. **The Mac unlocking just before the keys arrive.** The device's "still locked" is the Mac's last word, which
   comes 2 s after an unlock (LockPolicy's settle), and a paired session's input still lands meanwhile. Unlocked at
   the Mac itself while Unlock is tapped, ⌘A and Delete then reach the app in front, then the password and Return
   (a chat would send it). Closing it needs the Mac to refuse the unlock's typing unless its lock screen is up (its
   raw `unlocking`): an additive wire change, not made here.
1. **Unverified: macOS's password field may refuse posted keys** (locked-mac-plan, open question 2, never tried).
   If it does, the chip types and nothing happens; it offers "Try again" after 5 s. Test by typing the password by
   hand from the iPad first.
2. The Mac's lock is as strong as the device's check: anyone who passes Face ID (or the passcode fallback) on that
   device unlocks the Mac. The footnote says so. Alternative: biometry only (`.biometryCurrentSet`), no passcode
   fallback, invalidated when a face/finger is added.
3. Simulator: the Keychain item with a user-presence ACL needs a passcode set and enrolled Face ID (Features ›
   Face ID › Enrolled) to be saved.
4. Public words (support, README, What's New) wait for Noah's device test (decision D3 of the 0.6.0 release).

## Untested, for Noah
On the iPhone/iPad with a Debug build against Sill.app: save the password in Settings; lock the Mac (⌃⌘Q); the chip
shows in the corner; Unlock → Face ID → the Mac unlocks ("Unlocking…" then the window back); a wrong password shows
"Still locked" after 5 s; Remove clears the row; Face ID cancelled types nothing; VoiceOver reads the chip; the chip
is hidden under the Settings panel, the drawer and the tour; an unpaired device (Require pairing off) sees no row and
no chip; another user at the login screen: no chip. Forget the Mac: its password is gone (Settings shows Off after
pairing again). A file offer or a recording's note on screen while the Mac locks: the unlock chip in its place.
