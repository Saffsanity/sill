**cmd on the key row and a letter of a Russian, Greek, Hebrew or Arabic keyboard is the shortcut (2026-12-30, branch `row-cmd-letters` from main at 68619031d).**
Select a paragraph, tap cmd, tap с for Copy: the paragraph was replaced by "с".

**Cause.** With ⌘, ⌃ or ⌥ latched a typed character becomes a key only when a US keyboard has it (`HIDKey.usage`,
`KeyChord.combination(typed:)`). A Cyrillic letter has none, so `RowTyping.events` was nil and the letter went out as text, over the
selection. The table of 2026-12-22 chose "as text" for é and an emoji; it did not speak of a whole alphabet.

**What changed.** `RowTyping.events` takes the keyboard's language. A letter in `onLatinKeys` (Russian, Greek, Hebrew, Arabic) is the Latin
letter macOS has on the same key, so с is ⌘C, by the character as every combination goes since 0.8: right on any layout of the Mac's,
and an older Mac gets the US key. Any other character between U+0370 and U+10FF (a Russian ї or б, Ukrainian, Bulgarian, Thai…) goes by
itself: a Mac whose own layout has it presses its key, any other presses nothing. None is typed any more.

**Decisions.**
- The Latin letter from the device, not the letter to the Mac alone: that would do nothing on a Mac set to a US keyboard, which is the
  common one.
- Four tables only. Bulgarian and Ukrainian have two common layouts each under one language, and iOS does not say which.
- Arabic by Apple's Mac keyboard. iOS's Arabic keyboard on the screen has seven letters elsewhere (ز ذ و ر د ط ظ): on those the key is the Mac
  keyboard's.
- é, an emoji, whole words, what is dictated and what an input method writes stay text, as chosen on 2026-12-22.

**Verified.** The tables equal macOS 27.3's own layouts, read with UCKeyTranslate (`combination-keys/alphabets.json`), and each letter presses the
same key as its Latin one on nine Mac layouts: `combination-keys`, 16,933 checks. `row-typing`, 50; with the rule taken out three fail, the first
arriving as the text "с". The changed app files type-check, Debug and release. repo-rules pass.

**Not verified.** The mutants (11 new) and the app's build: on this Mac's board. A real Russian keyboard on a device.

**Found, not changed (the Mac's side).** On a Mac with the Hebrew layout ⌘? and ⌘~ from the key row press the keys of . and ; with ⇧: `CombinationKeys.find`
takes the character the key types without Shift for the one it has under ⌘, and Hebrew has its marks elsewhere there.

## One mutant nothing caught (2026-12-30, evening)

"Shift alone a shortcut" (`ofItsKey` taking any latched key, not only ⌘, ⌃ or ⌥) was caught by nothing: the cases with Shift
alone used a Russian letter on a Russian keyboard, which is in the table, and for those KeyChord.combination refuses Shift alone
by itself, so the answer was nil either way. A letter that goes by itself (no table for its keyboard) is where the guard alone
decides. Two such cases added: combination-keys every mutant caught (47 of 47).
