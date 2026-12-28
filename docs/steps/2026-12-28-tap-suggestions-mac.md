**Word Suggestions put in by the Mac, after a look at what stands before its cursor (2026-12-28, branch `tap-suggestions-mac`, from `tap-suggestions` (#773) at cfab723 with `ios-suggestions` (#774) at 2baf175 merged in).**
Noah, 2026-12-28, about #773's known fault: "Is there a way to fix in the address bar that completes for you a few of its letters can stay behind in your word, or no?" The answer
was yes, if the Mac does the replacing after a look, with the checked edit #774 builds; he said "go." A draft that stands on both.

**What it does.** A tapped suggestion goes to the Mac as one checked edit (kind 56, `DictatedBreak.after`): "these letters stand before your cursor; put this in their place". The Mac reads as many characters
before its cursor and compares. The same: the letters go and the word and its space come. A field that finished the word by itself and selected what it added (an address bar) loses that first, with one backspace, so
no letter of it stays. What follows a suggestion and counts on its space goes the same way: the space bar, a comma, a return, and the one delete that brings the own letters back.

**When the look says no.** Two cases, two answers.
- *It read the field and something else stands there* (somebody typed or clicked at the Mac): nothing is replaced. The words over the keys go at once instead of fading, the letters stay as they are in the picture, and the
  iPhone taps the hand twice (the warning haptic). No sentence. Nothing is suggested until the next word.
- *It cannot read the field at all* (an app that says nothing of its text, a password field, a page's hidden text area) or it is a terminal: the word goes in as #773 does it, with backspaces, unchecked. The other choice was
  no suggestions there, and Noah had said terminals and code editors stay (2026-12-27). A terminal counts as unreadable, though it can be read, because its text is a picture of what a program drew, whose own cursor may be
  elsewhere: a look there would say no to good words. An app that gives no answer in time, a locked Mac and another app in front are not this case: nothing is typed.

**Which selection is a completion** (`CaretCheck.isCompletion`): in a field of one line, begun where the letters end and going to the end of the text; in a browser's address bar whatever its end, as it may tell Accessibility more than
it shows. Any other selection is a person's, and nothing is replaced. The next letter typed would have replaced a completion all the same.

**The space before the word** is looked for with the letters where the device typed it right after another word: so "a" is not taken for the end of "banana" after a click at the Mac. Not after a mark: "- " becomes a list in some apps.

**On the wire** #774's message was enough but for one thing: the Mac could not know that a word picked by hand may go in where it cannot read, when a correction may not. So one optional field, `blind`, and the window list's `dictatedBreaks` says 3. To
a Mac that says less (every older one, one with #774 alone) all goes as #773 sends it. The rule that a checked edit takes back at least one character stays: "hel" to "hello " takes the last l back and types it again.

**Added to #774's path on the Mac**, for its corrections too: the completion; Spotlight and other panels read as what has the keyboard, not the app behind them; a streamed window's app brought to the front before the look, as for typed text (before, what was
pressed with a refused correction could go to another app); a checked edit that comes while input is held waits its turn (before, it was dropped, so a comma sent right behind a suggestion on a slow link kept the space). The look's times, its 0.3 s, its queue off the
main thread and what is kept of the text (nothing) are #774's. TEST ONLY: the made-up fields take text as it is typed on the Mac, not as it arrives, or text sent right behind a correction was there before the look.

**#773's known faults.** Ended, where the Mac can read the field: letters of a completion left behind; typing at the Mac, or on another device, before the tap; a click at the Mac. Staying: a click into the middle of a word begins a new one there (only the letters typed since
are replaced; telling the device what stands before them would send it text of the Mac's); all of it in terminals and fields that cannot be read; an input method on the Mac. A completion that comes between the look and the typing, some thousandths of a second, would
still leave a letter. Swipe to Type's own three words are sent as before.

**Not verified:** any real app's address bar (how Safari and Chrome tell Accessibility of their completion is from their documentation and code as remembered, not tried), the Mac's release build, the loopback gate (`Scripts/focus-check/live.py`, `picks`), the app built whole, the mutants. The pull request has the numbers.
