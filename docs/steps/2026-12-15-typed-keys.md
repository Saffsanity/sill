**Typed text as the Mac's own keys, building on #258 (2026-12-15, branch `typed-keys` from main at 43765e5).**
Noah, 2026-12-15: "Use mrandika's captial letter fix after auditing/evaluating" and "I do want the caps fixed in this
version". #258 (mrandika, head 0fa22ca7, for #257) is merged whole; the audit is in the handoff
(next/typed-keys/AUDIT.md) and the pull request's description.
- What: a character a device types goes out as the key of the Mac's layout that types it, plain or with Shift, with
  the character still on the event; Shift is its own key, one press around a run of capitals, let go before Return,
  Tab, Delete, a key-0 character and the end. Anything no key types that way (Option characters, a dead key's
  accents, emoji, Chinese) is key 0 and the string, as before, and so is everything while an input method is the
  Mac's input source, but not at the lock screen. Return, Tab and Delete as before (TypedText).
- Why: what reads key codes and the Shift key (the iOS Simulator, VMs, remote desktops, games, `event.code`) got
  key 0 (`a`) with no Shift for every character, and the lock screen's password field lost capitals (mail of 10-16
  and 10-27). AppKit reads the string, so ordinary apps type the same text as before.
- Decisions: the string stays while an input method is selected (a real key would be composed again there; not
  testable here); no switch (a fix: the old way is kept wherever it is the right one); Option is never pressed for
  typed text (Alt to a Windows guest; #553's password does press it). LayoutKeys is the one table for both paths:
  what #553's merge needs is in the audit.
- Pure: LayoutKeys (the table, keys or string), TypedKeys (the events in order), `Tests/checks/typed-keys` with
  31 mutants. Glue: LayoutReader (Text Input Sources, read once a text), InputInjector.type. TEST ONLY: the input
  log's "Test input: typing "H"" line, `Scripts/typed-keys-check/live.py`.
- Untested here (nothing may be typed into this Mac, its input source may not change, it may not be locked): the
  lock screen, an input method on the Mac, a layout change while streaming, the Simulator and a VM: Noah's steps in
  the pull request.
