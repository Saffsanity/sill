**Word Suggestions: three words over Laptop Keyboard for the letters you tap (2026-12-27, branch `tap-suggestions`, #773, from `swipe-typing` at cf947c128, #755, which stands on `laptop-keyboard`, #597).**
Noah, 2026-12-27: "I absolutely love and adore the 3-option autocorrect above the swipe to type keyboard. Is there a way we could just have that on, regardless of if
you're swiping or not". Then: "It should only activate when the user is tapping keys without modifiers, as well as is inside of a text field. … Otherwise, just show the
menu bar. … We can make this a toggle." A draft, not for that week's merges.

**What it does.** While letters are tapped in a text field on the Mac, the three likeliest words stand where Swipe to Type shows its three (`SwipeToType.Place`), with an X at
their end. A tap puts the word and a space in the place of the letters, one message (`InputEvent.text`, backspaces first, only what differs), as a swiped word is swapped. The next space
bar adds none, a comma or a full stop closes up, one delete brings the own letters back. **It only offers**: nothing typed changes without a tap on a word (Noah: "As long as you're not
autocorrecting, but just giving options, why does it matter?").

**The switch.** Settings › Keyboard and Dictation › Keys, under Swipe to Type, only while Laptop Keyboard is on: **Word Suggestions** (`Sill.tapSuggestions`). Until it is touched it goes with
Swipe to Type, whose strip and whose words these are; touched, it is its own, so it can be on without swiping.

**"The menu bar."** In the laptop pose with Laptop Keyboard up nothing stands over the keys: the window bar and the key row are put away with it. On this branch the words therefore lie over the
lowest 34 pt of the picture. With Controls in the Crease (#754) they take that strip's place and its icons come back: whoever joins the two wraps the strip in `SwipeWordsOver`,
as #755's step file says, and nothing more is needed for this.

**No special case for passwords, terminals or code editors** (Noah, the same night: "I wouldn't worry about password fields. Just treat all text fields as text fields. Terminals and code editors, again, it
can stay on."). `TapSuggestions.allows` is the switch and the Mac's `editable`, nothing more. **Nothing changed on the Mac or on the wire.** Swipe to Type itself still stays out of passwords, as before.

**What it knows.** The letters of the word being tapped, in memory, until it ends (`TapWord`); never stored, never logged. The Mac does not say where its cursor stands, so they are forgotten at a click, a
window or menu picked (`StreamClient.onCaretMayMove`, which the keyboard's own keys set off too: `LaptopTyping.marking` tells them apart), a shortcut, a paste; and after an arrow, esc, a character made with
opt, a delete past the word's beginning, a key held until the Mac repeats it (0.22 s; macOS begins at 0.225 at the soonest), half a minute's rest, or the Mac's late word of another field, nothing is
suggested until a new word begins, because what stands before the cursor is not known.

**The controls come back** at once with ctrl, opt, cmd or fn (shift and caps are writing), as the field loses the cursor, 4 s after the last letter (long enough to stop, read three words and take one), and by the X, until the
next letter. Between two words the last three stay for 1.5 s, faded and deaf: gone at each space they would have flashed the controls up once a word. One wait runs, and only while words show.

**Which words** (`SwipeWords.suggestions`): from Swipe to Type's own list. The word finished, the commonest first; with three letters or more that are no word yet, one slip mended: a key beside the right one, a letter left out, two
swapped, and one too many (not asked for, found as cheap). Capitals as typed; "don't" for "dont". A finger that may still be swiping gets none until it lifts, so none flash up under a swipe. Before there is a list nothing shows and the
keys work as ever; the first words are there about a second after the switch goes on. English only: in another language the words are English ones, and the switch is there to turn them off.

| The words | Right word among the three after | One slip in the whole word: among the three, first |
|---|---|---|
| The spelling checker's (29,768, asked on a Mac) | 2.6 of 5.2 letters | 96.1 %, 85.9 % |
| The check's own (3,041) | 3.0 of 5.2 letters | 95.9 %, 82.9 % |

156 words of four letters and more from everyday sentences, 594 and 608 slips made by a program; 0.2 ms a letter, 0.95 at worst, on the Mac. No person's typing was measured.

**The words people read.** The one built first: "Three words show up above the keys while you type in a text field. Tap one to finish your word or fix a typo, and press delete once if you want your own letters back. Nothing changes unless
you tap. It’s English only for now." or "Suggests three words above the keys as you type in a text field. Just tap the one you want. It never changes anything on its own, and hitting delete once gives you back what you typed. English only for
now." The rest: "Suggestions work now. The word list is 40% done, so less common words may still be missing." and "This iPhone has no English dictionary yet, so there are no words to suggest.", both only while Swipe to Type is off; VoiceOver's "hello,
suggestion" and "Hide suggestions".

**Known.** A click in the middle of a word begins a new one: the suggestions know the letters since. Another device's typing, or somebody's at the Mac, is not heard. A field that completes what is typed (an address bar) can keep letters of
its own behind the word. With a Japanese, Chinese or Korean input method on the Mac a suggestion does not fit what stands there: the device is not told. In a password field the three words hint at what is typed to anybody who sees the iPhone.
"i" alone is not offered as "I".

**Verified.** `tap-suggestions` (47,856 cases, 600 random scenes among them, in which a suggestion always replaced exactly the letters before the cursor); see the pull request for the other checks. The app files it changes type-check, Debug
and Release. **Not verified:** any real finger, the app built whole, photos (`Scripts/harness-photos/tap-suggestions-duo.cases`), its 84 mutants.

**For whoever joins #740 (`device-words`)**: one line of this branch belongs in its `said.txt` (tabs between the three parts):

```
iOSClient/TapSuggestions.swift	This iPhone has no English dictionary yet, so there are no words to suggest.	the iPhone Duo's switch only
```

**The way back by hand is an arrow that turns back, not an X (Noah, 2026-12-28)**: he agreed to the button ("that little button to switch back to the
controls is a good idea") and asked that it look "almost like an undo button … that signals that you'll go back". The symbol is `arrow.uturn.backward`;
VoiceOver still says "Hide suggestions", so no sentence changed.

**2026-12-28.** The full run of the mutants caught 83 of 84. The one missed made the faded words answer a tap: nothing was typed even so, but the words
went away and the controls flashed up. The check now says that a tap on them changes nothing at all. The rule itself was right.
