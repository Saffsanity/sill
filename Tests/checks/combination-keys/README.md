# `combination-keys`

**Checks:** a combination of the key row or of a latched ⌘, ⌃ or ⌥, sent by its key's character (`InputEvent.combination`, `KeyCombination`, `KeyChord.combination`, `RowTyping.events`) and pressed where this Mac's keyboard layout has it (`CombinationKeys`), on nine of Apple's layouts (`layouts.json`: US, French, German, Dvorak, Dvorak – QWERTY ⌘, Russian, Turkish Q, Spanish, Swiss French): Undo, Close, Quit and the rest by the key each is on; every character a US keyboard has, on every layout, on a key that types it there; Shift and Option added where the layout needs them, never to a digit, never into a screenshot; macOS's own next window and Look Up by the shortcut set on the Mac; every key let go again. And an older peer on either side: a Mac before it is sent the same key events as before, one by one, an older device's keys are pressed as before, and neither meets a case it cannot read

**Compiles:** the files in `module.txt`, as one module (`../module.py`)
