**The key row's shift capitalizes what is typed, and dictated lines arrive once (2026-12-22, branch `typing-bugs` from test-build-071 at 2eb97483).**
Noah, 2026-12-22, on his iPhone Duo with the 0.7.1 test build. B27: "holding shift button until it shows locked, letters
were still lowercase. Only when the iOS keyboard became uppercase did any letters show as uppercase." B28: "Message
lines show up twice? New lines worked without sending but repeated twice ABAB."

**1. Shift on the key row.**
- Cause: `InputOverlayView.insert` used the row's shift for Return and Tab only. Its comment said a shift latch needs
  nothing more because the software keyboard shifted already; it had not, the row's shift is Sill's own. Beside it:
  with ⌘, ⌃ or ⌥ a character typed with Shift (+ ? _) had no key and went as text, the shortcut lost, and a hardware
  arrow or ⌘S ignored the row's modifiers.
- Rule: a modifier tapped on the row applies to the next key that goes to the Mac, a locked one to every key while it
  is locked, whatever made the key (`iOSClient/RowTyping.swift`, pure). A letter goes as its capital, as text, right
  on every layout of the Mac's; #556 then presses Shift around it.

| On the row | Typed | The Mac gets |
|---|---|---|
| nothing | a, then the iOS keyboard's A | a, A |
| shift tapped | abc | Abc |
| shift locked | abc | ABC |
| shift locked | A (iOS shift or caps lock too) | A |
| shift locked | 1 - space | ⇧1 ⇧- ⇧Space as keys: the Mac's layout says (US: ! _ and a space) |
| shift locked | ! ? (the iOS keyboard's own marks) | ! ? |
| shift locked | Return, Tab, an arrow, a hardware → | ⇧Return, ⇧Tab, ⇧arrow (Return, Tab and the row's arrows as before) |
| shift locked | delete | delete |
| shift locked | a swiped word, dictation, an input method's Latin text | in capitals; digits as they are |
| shift tapped | a swiped word | its first letter a capital |
| ⌘ (⌃, ⌥) | s, the iOS keyboard's S | ⌘S (never ⇧⌘S) |
| ⌘ and shift | s | ⇧⌘S |
| ⌘ (⌃, ⌥) | + ? _ | ⇧⌘= ⇧⌘/ ⇧⌘- (⌘+ ⌘? ⌘_) |
| ⌘ | é, an emoji (no key) | the character, as text |
| shift locked | ж ω é, Turkish i | Ж Ω É, İ |
| shift locked | 你 か 한, ß | themselves |
| anything | keys while an input method composes | the input method's; what it hands over follows the rows above |
| ⌘ | a hardware ← | ⌘← (before: ←) |

- Defaults taken: a mark with shift goes as a US keyboard's key, as ⌘ with a mark does already, so on a German or
  French Mac ⇧ with a mark types what that key has there. ⇧Space is ⇧Space, as on a keyboard with Shift held.

**2. Dictated lines twice.**
- Cause, read in iOS 27.1's own UIKitCore (the simulator runtime's; read, not run): dictation inserts a phrase's first
  partial result, replaces the whole of it with each later one, and finishes by taking the whole phrase back
  (`replaceRange` with "") and handing the finished text over (`insertDictationResult`). Once "new line" had gone as
  ⇧Return, what came before it was final (`TextComposition.fence`), so the removal was refused and the finished text
  typed after what it was to replace: ABAB. In Terminal "echo one" ran twice. A model of those calls against the code
  before gives exactly "hello there⏎how are youHello there⏎how are you".
- Rule (`iOSClient/DictatedLines.swift`, pure; only with the switch on): the text system's document is always as the
  text system writes it; lines the Mac has for good stay as first typed; of a text written over them only what follows
  them is typed. What was taken back waits up to 0.25 s for the finished text, so the Mac gets one edit, or none where
  nothing changed. In a chat box the Mac knows (kind 56) the whole finished text goes, capitals and full stops too.
- The dictation record says "A LINE SENT AGAIN" with the count of its letters when a line goes to the Mac a second
  time within a minute (a hash kept in memory, never the words; Debug builds only).
- The switch off is untouched, as asked: there "new line" still sends, and the same doubling happens.

**Verified (2026-12-22).** Pure checks: dictated-lines 34 of 34 (its model against the code before: 16 fail, his two
phrases with exactly his ABAB), row-typing 38 of 38, soft-newlines 91 of 91, text-composition 221 of 221,
dictation-record 24 of 24. Loopback: `Scripts/typed-keys-check/row.py`, 12 keys of a scripted session with the row's
shift and ⌘, as a test host would post them. The iOS app's sources typecheck. Mutants, the app builds and run-all: the
pull request says.

**Not verified.** Any real dictation: how iOS 27.1 calls the view was read, not watched. His Duo. A German or French Mac.

**Known.** Where the Mac does not say the field is a chat box, the first line keeps its first capitals and has no full
stop, and a second phrase with a line break of its own begins with no space before it (iOS types that space only at the
end, when its line is already sent).
