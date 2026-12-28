**Autocorrect and Suggestions: iOS's own keyboard corrects and suggests in Sill, behind a switch (2026-12-27, branch `ios-suggestions` from main at dae186e).**

Noah, 2026-12-27: "For autocorrect on the iOS keyboard, can you build in fixes for the 4 challenges that you discussed? Maybe we
can make this a toggle in settings. We also have to make sure that anything that moves the bar and keys menu and everything else up
still moves everything to the right height and properly with this setting." A draft, not for that week's merges.

The switch: Settings › Keyboard and Dictation, Autocorrect and Suggestions, this device's own (`Sill.systemSuggestions`), off by
default. Off, the keyboard is asked for exactly as before and nothing new goes on the wire.

**The four, and their cures**
1. *A correction comes after the word was typed.* iOS replaces the word, or deletes it letter by letter and types it again, then
   types the space. `SystemSuggestions.Turn` makes one edit of one turn of the main run loop, from the first letter that differs.
   `TextComposition` keeps it inside what was typed since the Mac's caret last moved, as ever. To a Mac of this branch it goes as
   kind 56's checked correction: the word as it was typed goes with it, the Mac reads as many characters before its cursor
   (`TextFocusReader.before`) and types the correction only if they are the same (`CaretCheck`: at once, then again for 0.24 s, as
   the keys sent just before may not have reached the app; other input waits behind it, at most 0.3 s). Else the space alone is
   typed, and the device forgets what it typed. The Mac's answer to "what stands before the caret" is so a yes or a no: no text of
   the Mac's comes to the device.
2. *Places where it is wrong.* The Mac says one word for the place (`TextFocus.place`, only to a device that asks): text, search,
   code, closed; a password field as before. `TextPlacePolicy` decides: terminals and code editors by bundle identifier; search
   boxes, Spotlight, a browser's address bar; `closed` where the app does not say where its cursor is (a correction could not be
   checked) and for a page's hidden text area. Corrections in `text` alone. A search box gets none: names, addresses and half words
   are what one types there, and the list under it follows each letter. In a password field iOS's own password keyboard comes
   (`isSecureTextEntry`: it learns nothing) and what was typed is forgotten after each key. A person's own lists:
   `SuggestionsOffApps` and `SuggestionsOnApps` in Sill for Mac's defaults (docs/BUILD-AND-RUN.md); no control for them yet, as a
   new control needs a mockup first.
3. *The Mac's app corrects too.* The same look: what stands there is no longer what was typed, so the device's is dropped and the
   Mac's stays. Worst case: the app corrects after the device did (its own idea of the word at the space), and the word changes twice.
4. *Capitals.* iOS puts one at the start of a text, and the device's text starts anew at every click. So iOS is told that two
   characters, ", ", stand before it (`SentenceLead`; never sent), and makes none, but where the Mac says the field is empty. After
   a full stop typed on the device iOS makes one as always. A sound rule, so no switch of its own.

An older Mac says no kind of place and cannot look: corrections everywhere, password fields among them, as one plain edit, and the
row says so. An older device never asks: it is sent what it was sent before.

Not with a hardware keyboard (its keys are the Mac's, KeyTyping), not through an input method (Korean, Chinese, Japanese,
Vietnamese: their own candidates, as before), not dictation's own corrections (as before).

**What reads the keyboard's height**, and what each does as the suggestions come and go under it. All of it goes by the frame iOS
reports (`KeyboardFrameMonitor`); nothing has a height of its own for this:
- An iPhone upright and the Duo's cover (`PhoneKeyboardLift`: row 1, thumbnails, key row, trackpad, the picture's room): the lift
  grows and shrinks by what the bar covers; phone-keyboard-lift, new cases at each phone, both arrangements, 44, 45 and 52 pt.
- Larger Picture's planned keyboard (`PhonePortraitLayout.keyboardHeight`): an estimate, lifted over by the same rule.
- The Duo open flat upright (`DuoPane.glass`, `DuoPosture.keyboardStandIn`): the key row stands 4 pt over the glass. The last
  height it assumes while iOS reports the laptop pose's page is now kept by itself for the keyboard with the bar (`assumedFlat`).
- The Duo's laptop pose, where iOS says nothing and Sill reads: a change of place is a change like a switch of keyboards, read the
  same way, and the heights remembered (`KeyboardHints`) are kept apart. With the bar there is no room for the key row under the
  fold (about 15 pt), so the Keyboard toggle stands in for it, as with the emoji keyboard.
- On its side, any device (`TextFieldLift`): the picture moves up 44 pt more where the tapped field needs it.
- An iPad: its halves do not move for the keyboard; afloat or split it moves nothing (TextFieldLift's rule); a hardware
  keyboard's slim bar stays as it is, since the traits are Sill's own then.
The traits change by `reloadInputViews`, never inside the keyboard's own animation, nor while something is composed or dictated
(`KeyboardFrameMonitor.follow`), and only as the kind of place changes, so with the letters-over-the-picture fault still open this
adds a reload only there. A caret that merely leaves a field keeps the bar 0.6 s.

What was verified and what was not: the pull request's text and the handoff's next/ios-suggestions/PROGRESS.md.

**2026-12-28.** The mutants' first full run missed one and could not compile another. The one missed took out `Turn.flush`'s line for text with nothing
deleted, and changed nothing: the rule after it (no character to take back: it goes as text) says the same. So that line is gone, not a case added.
`line-break-field`'s "kind 57" had stopped compiling when native touch took 57 (on main too): it is "kind 250" now, one of the numbers the
wire's registry keeps for the mutants (250 to 254).
