**The Paste chip only for something new copied on the device (2026-12-22, branch `clipboard-chip` from test-build-071 at 2eb9748).**
Noah, on his iPhone Duo: "I think the paste button shows up sometimes when nothing new is added to the clipboard on iOS?"

- The rule was "the change count is not the handled one, and there is text". Ways that showed the chip for nothing new,
  from the code: (1) the Mac's own copy back through Universal Clipboard, a new count with text (known since October);
  (2) the same copy again at every return: a chip seen for less than its 20 s when Sill was left was forgotten with the
  session, and offered afresh; (3) an old copy once iOS counts from the start again (his log: "change 38, handled 41"),
  and at Sill's first look; (4) a chip still up for a copy gone since (a code that expired, another app's image): a look
  that offered nothing never took it away; (5) Sill's own Copy buttons (the version, Stats for Nerds); (6) text over the
  cap, offered again after "Too long to send".
- Now `ClipboardPolicy.chipLook` (docs/clipboard-plan.md, "The chip"): each has its reason, printed by a DEBUG build:
  "clipboard: chip: change 42 > handled 41, local, text (…; kinds: …)" or "…: no chip: ‹why›".
- What is read: the change count at each look, and for a new one the kinds (`types`, then `hasStrings`, `hasImages`),
  which Apple's UIPasteboard page lists as never announced. The content only on a tap of Paste, as before.
- Universal Clipboard is known by the type `com.apple.is-remote-clipboard`, as on the Mac. Not documented by Apple; a
  report on Apple's forums (thread 654700, iOS 14) shows it on an iPhone for text copied on a Mac, and iOS 27.1's
  frameworks still hold the name. Only two real devices can show it now.
- Local-only copies cannot be told from others by an app; a secret only when its app marks it.
- The proof: `-SillClipboardScript` plays each way on a pasteboard of the app's own in the harness
  (`Scripts/harness-photos/clipboard-chip-duo.cases`, `--log`), against 3696b87, the script on the old rule.
- **Results of the first run (2026-12-22).** On the agents' Duo (iOS 27.1), 6 cases on the new rule and on 3696b87: the old one
  shows the chip for an old copy at the first look, for Universal Clipboard's, for a secret, for an old copy with the count
  below the handled one, after a text too long to send, again after 6.5 s on screen, and keeps it up for a code that is gone;
  the new one for none of them, and still for a new copy and a link (NAME.log). `clip-chip-code-gone` was photographed before its last step: longer now.
- The check failed 12 of its random looks. The rule was as meant: after iOS starts its count again, a copy whose count lands
  on the handled one by chance is missed once; the model took it for a baseline from then on. The model says so now.
- **Found in those logs, and fixed:** when a copy with an end date goes, its pasteboard's count goes back (3, then 1). Every
  copy from the Mac has one (ten minutes), so "a lower count is iOS starting again" would have missed a real copy made
  after the Mac's was gone. `ownIsGone` (kept beside the handled count, `Sill.clipboardWroteUntil`): then what is there is new.
- Known: the same going back after another app's expiring copy (a code, a password) that Sill had already dealt with: the next
  copy can be missed once. Settings' Paste sends it, and the copy after it is offered.
