**Unlock a locked Mac with Face ID or Touch ID, never the passcode (2026-12-15, branch `unlock-biometric-080` from main at 43765e5; builds on #506 by mrandika).**
Noah, 2026-12-15: a prompt to unlock with Face ID or Touch ID while Sill shows the lock screen, the password kept on
the device as securely as possible, a switch off by default, a one-time masked dialog, and, on the plan: "Fix the
capital letters getting lost. Add the switch on the Mac. Add the button appearing by itself. Keep the tap before
Face ID." His last word: "no passcode fallback allowed."
- The audit of #506 (next/unlock-080/AUDIT.md in the handoff folder, twelve findings): build on it. Its design is
  kept whole: the device sends, the Mac types only if its fresh witnesses, its settled reading and "not unlocking"
  all say locked at that moment, for a paired session only. #506's commits are merged in, so they keep its author.
- Biometry only: the Keychain item's access control is `.biometryCurrentSet` (`WhenPasscodeSetThisDeviceOnly`, not
  synchronizable), the sheet's fallback button is hidden, no path evaluates the passcode. A face or finger added or
  removed makes it unreadable: the biometry's state is kept beside it, so the device finds the change before any
  sheet, deletes it and asks again. #506's `.userPresence` items (service `me.saffer.sill.unlock`) are deleted at the
  first look, never read. A device with no Face ID or Touch ID set up is not offered it, with its reason. A lockout:
  the device says to type the password on the Mac.
- Capitals (#257): the Mac types real keys of its own layout, Shift and Option pressed as keys around each character,
  the character on the event too (UnlockKeys, UnlockLayout, `InputInjector.typeUnlock`), after #258's LayoutKeys (not
  merged: it changes all typing and conflicts with main; ordinary typing stays as main has it). ⌘A takes the layout's
  own "a" (AZERTY's ⌘A was ⌘Q). A password with a character no key types with Shift/Option at most (a dead key's
  accent, a symbol not on the layout) is refused whole (`untypable`), never sent as text. Only the Mac can know it,
  having the layout; the device says so after the try. Caps Lock on at the Mac: refused (`capsLock`).
  The layout: the session's current keyboard layout (an input method's ASCII-capable one). The lock screen has its
  own input menu; whether it always types with the session's layout cannot be tried here: Noah's step.
- The Mac's switch: Settings › Devices, "Let devices unlock this Mac", below Lock this Mac when the last device leaves,
  off by default (HostConfig.unlockByDevices, `--let-devices-unlock` for the CLI). Off, the lists leave `unlockTyping`
  out (no device offers it) and kind 51 is refused (`off`). Applied at once.
- The device's switch: Settings › This iPhone, "Unlock ‹Mac› with Face ID", one per saved Mac, off until a password is
  kept; turned on, a masked one-time dialog; Change Password…; turned off, the password is deleted.
- The button: by itself at the top middle of the picture while a locked Mac's password is kept (and the session is
  verified, the Mac's switch on, Face ID ready); Face ID starts only from its tap; it goes at the unlock. After a
  typing that left the Mac locked 5 s later: "‹Mac› is still locked · The password may be wrong", Enter Password or
  Try Again; never tried again by itself.
- Sent only over TLS to the saved Mac itself (`UnlockPolicy.verified`: the connection's own signed kind 18 names the
  saved Mac with that key), not on the Mac's word alone. The spacing (2 s) is per device key, across reconnects.
- Speed: no wait anywhere between the passed check and Return. The device sends at once; the Mac decides and posts
  every event in the same turn, back to back (the window server takes them in order from its queue). Loopback numbers
  are in the pull request.
- Checks: unlock-typing (the decision with the switch, Caps Lock and the layout over every combination, UnlockKeys:
  presses, flags, balance, ⌘A's key, untypable anywhere; 40 mutants), unlock-policy (offer with `verified` and the
  biometry, `verified`, `biometryChanged`, the services, every word, never the passcode; 53 mutants);
  `Scripts/lock-check/live.py OUT unlock` on a paired loopback test host, switch on and off.
- Not verifiable here (no agent locks this Mac or types at it; no Face ID on a simulator without its panel): the
  real lock screen taking posted keys with Shift, the lock screen's layout, the closed lid's blind lock screen
  (branch fix-071-headless; this types there too), Face ID's sheet with no passcode button, a biometry change.

**polish-071 (2026-12-16), the combined 0.7.1 tree's known defects.** The Unlock button covered the lock screen's
clock (it sat at the top, below the link's line). Its place is now UnlockPolicy.buttonTop: above the picture where
the letterbox holds it, else in the middle of the band between the lock screen's clock (the picture's top 34 %) and
its account and password field (from 66 % down), never above the link's line nor past the pane's foot (the key row
is under it), in every layout; StreamScreen measures the button and the picture (PictureFit.rect). unlock-policy:
the cases (an iPad's picture filling its pane, a phone's letterboxed one, a card taller than the band), five mutants.

**polish-071: "still locked" only when the Mac knows it.** The button said "still locked" 5 s after a typing by the
device's own clock, also while macOS was only slow to check the password (the device's view of the lock is the
settled list, 2 s behind). The Mac now follows each typing (UnlockTyping.follow, `unlockTyping` 2): four times a
second it reads its own witnesses fresh and says once, to that device, `unlocking` as soon as one reads unlocked, or
`stillLocked` only after 5 s with every one still locked and nothing unlocking (a second UnlockAnswer, `follow`; a
device of 1 reads it as the same answer). The device says "still locked" on that word (UnlockPolicy.macStillLocked),
or 34 s after the typing if the word never came. unlock-typing and unlock-policy: the follow over every input, its
JSON, the phases; the lock-check unlock gate: the follow, `unlocking` once the test screen unlocks.

