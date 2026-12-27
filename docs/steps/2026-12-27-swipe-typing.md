**Swipe to Type, a trial: a finger that goes from letter to letter over Laptop Keyboard types the word (2026-12-27, branch `swipe-typing` from `laptop-keyboard` at a4537956, #597).**
Noah, 2026-12-27, after his first try of Laptop Keyboard: "it would be really nice if you could swipe across this keyboard to type the same way
that you can on the iOS keyboard." Then, of the study: "Continue working on swipe texting, but we don't have to push for that in this current
release. But let's see when you finish and how it works." So this is for him to try, not for the release, and does not merge before he has.

**What it does.** Settings › Keyboard and Dictation › Keys, under Laptop Keyboard while that is on: **Swipe to Type**, marked Experimental, off unless
turned on (`Sill.swipeToType`). On, a finger that lands on a letter, leaves its key by 14 pt within 0.35 s and reaches another letter swipes: a line
follows it, and as it lifts the word and a space go to the Mac. The three likeliest words stand in a row of 30 pt over the keys until the next key; a tap
swaps the word, one delete takes it back with its space, a comma or a full stop closes up. The row keeps its place while the switch is on, so the
keys never move under a hand; the trackpad gives 37 pt for it (192 to 155).

**Only in a text field, never in a password** (`SwipeToType.allowed`), by the Mac's word (kind 64), asked as the finger lands and again as it lifts.
With Keyboard for Text Fields off the device used to tell the Mac to stop looking; now it goes on while Swipe to Type is on and the Duo is folded like a
laptop, and iOS's keyboard stays away all the same. On the Mac one line changed: a terminal's text is `secure` while the terminal keeps what is typed from
every other app (its Secure Keyboard Entry, or what some do at a password's prompt). Terminal at `sudo` with that off looks like any text to Sill.

**A tap is a tap.** The first letter goes to the Mac as the finger lands, as before; the word goes on from it, or takes it back where the finger landed one
key off (1 swipe in 10). The rest is `InputEvent.text`, so no wire changed. None of these is a swipe, and the letter stays: a start on another key, ctrl, opt, cmd
or fn, another finger on the keys (but one holding shift), a finger that rests on its key first (it would repeat on the Mac), one that leaves the
keys for the trackpad, no word like it.

**The matcher** (`SwipeMatcher`) is the study's, plain Swift, the method published in 2004 (SHARK2, Kristensson and Zhai). Apple's own slide-to-type cannot be used in an app's keyboard.

**The words: nothing ships.** iOS's own spelling checker (`UITextChecker.completions`, Apple's documented use) is asked on the device for what
begins with each letter, two and three (`SwipeWordHunt`), a question at a time with rests, none while someone types; what it says stays in the app's caches.
English alone. App size: 0. Licence: none needed. Other lists were left out: Google Books' counts (CC BY 3.0, bookish), Android's (whose permission it is stays
unclear), wordfreq (share-alike), web2 (1934, no frequencies). The checker's own order had "Or" before "or" and no "Friday": a word found both ways is
written small, and the days and months are always in.

**The numbers, on the keys' real places** (641 pt wide, 44.6 from letter to letter), made-up swipes of everyday sentences, 2,056 a hand, the word as written:

| The words | Careful hand: first, among three | Usual hand | Sloppy hand |
|---|---|---|---|
| The spelling checker's, all three rounds (29,768, 513 KB, asked on the Mac) | 98.7 %, 100.0 % | 88.0 %, 97.8 % | 68.8 %, 86.1 % |
| The check's own (3,041 of Sill's documents) | 98.0 %, 100.0 % | 91.2 %, 99.3 % | 79.3 %, 94.0 % |

0.3 ms a swipe, 4.3 at worst, on the Mac. The study's 91 and 98 % were with 8,956 counted words that may not ship. No person made a swipe: real ones decide.

**A Debug build keeps the shape of each swipe** (`SwipeRecorder`, points and times; the word only where a tap on a choice said it; whether it was taken back) in
`Library/Application Support/SwipeRecordings.jsonl` on the device, so that they can be measured: `Tests/checks/swipe-typing/run.sh --recording FILE LIST`. Nothing typed key by key is in
it, nothing is sent, a Release build has none of it, and Settings says so in that build. Copied off on Noah's word alone.

**With the strip of controls in the crease** (another branch): `SwipeDesk.typing.choices` is empty but for a word just swiped. Joined, the strip shows the
three choices while it is not, its icons else, and this row and its 37 pt go.

**The words people read**, the one built first: "Swipe across the keys to type a whole word, the same way you can on the iOS keyboard. It’s English only for now, and it works in text
fields but never in passwords." or "Slide your finger from letter to letter on Laptop Keyboard and it types the word for you. English only for now, in text fields but not in passwords."; "Not the word you
wanted? Tap another one above the keys, or press delete once to take it back." or "Wrong word? The other two are right above the keys, or hit delete once and it’s gone."; "Getting the
word list ready. This takes a few minutes the first time." or "Your iPhone is putting the word list together. Give it a few minutes."; "This iPhone has no English dictionary yet, so there are no words to
swipe." or "There’s no English dictionary on this iPhone, so this can’t work yet."; and in a Debug build "This test build saves the shape of your swipes on this iPhone so they can be
measured. Nothing gets sent anywhere." or "This is a test build, so it keeps the shape of your swipes on this iPhone. It doesn’t send them anywhere."

**Known.** A capital at a sentence's start needs shift. A field that completes what is typed (an address bar) can keep a wrong first letter. A finger that lands beside a or q on caps or tab does what
those do. While the Mac's input method is Japanese, Chinese or Korean a swipe types Latin letters: the device is not told.

**Verified.** `swipe-typing` (12,044) and the 21 other checks that read the changed files (`laptop-keys`, `laptop-keyboard`, `text-field-keyboard`, `text-focus`, `settings-menus`, `protocol`, …); nine app files type-checked, Debug and Release. **Not verified**: any real finger, the app
built whole, photos, iOS's own list (its words and how long the asking takes there: the photo case `words` prints them), the mutants (62 of `swipe-typing`, three of `laptop-keys`, two of `text-focus`). See the pull request for what has run since.

**Main merged in (2026-12-27)**, by way of `laptop-keyboard`, with the Touch Controller's trackpad (#671): no conflict. A mutant of `laptop-keys` that had
matched nothing since `LaptopKeys` got `.silent` names today's line again. The check `device-words` (#740, in neither main nor this branch yet) will want
three lines of this branch in its `said.txt`, beside the four in Laptop Keyboard's step file (tabs between the three parts):

```
iOSClient/SwipeToType.swift	Swipe across the keys to type a whole word, the same way you can on the iOS keyboard. It’s English only for now, and it works in text fields but never in passwords. Not the word you wanted? Tap another one above the keys, or press delete once to take it back.	the iPhone Duo's switch only
iOSClient/SwipeToType.swift	This iPhone has no English dictionary yet, so there are no words to swipe.	the iPhone Duo's switch only
iOSClient/SwipeToType.swift	This test build saves the shape of your swipes on this iPhone so they can be measured. Nothing gets sent anywhere.	the iPhone Duo's switch only
```
