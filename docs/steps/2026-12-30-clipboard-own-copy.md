**What you copy on your iPhone or iPad after leaving Sill is not replaced by a copy on the Mac (2026-12-30, branch `clipboard-own-copy` from main at 6861903).**
Found by reading, not reported by anybody.

The rule was there for Picture in Picture alone (docs/picture-in-picture-plan.md, rule 8: the Mac's copy "would replace what the person
copies in the app in front"), written when nothing else kept a session out of sight. Since then three things do: Stay Connected in the
Background (iOS's 30 seconds), the microphone under its Live Activity (as long as the call), and another window of Sill in front (as long
as Sill runs). In each `receiveClipboard` wrote the Mac's copy over whatever was there.

What it does now (`ClipboardPolicy.keepsOwnCopy`): as a window leaves the front the clipboard's change count is remembered. While the window is
away, the Mac's copy is written as ever, unless the count is neither that one nor the one of the Mac's copy Sill last wrote: then the
person has copied something here meanwhile, and it stands. An empty clipboard and one Universal Clipboard filled hold nothing of theirs.
In front nothing changes: the newest copy wins.

**Decisions.**
- Not "nothing is written while away", which is Picture in Picture's rule: who leaves Sill, copies on the Mac and pastes on the phone has that
  today, and keeps it. Only a copy of the person's own changes the answer.
- The Mac's copy that was not written is dropped, as in Picture in Picture, not kept for the return: the person comes back with their own.
- Whether iOS takes a write from an app in the background is not in our code. In iOS 27.1's pasteboard service (`pasted`, the simulator's)
  nothing was found that refuses one. The mend does not hang on it: with another window of Sill in front the app is active and
  the write lands; and where iOS did refuse, Sill noted the count as the Mac's copy and never offered the person's own to the Mac at the
  return (`landed` ends that).

**Verified.** `clipboard`: 4,319 checks, 15 of them new with 3,000 random stays away, and `rules.py`, that the app asks before it writes. The iOS
file type-checks, Debug and release.
**Not verified.** Nothing ran on a device. To try: Share Clipboard on, a call on the Mac with the phone's microphone, leave Sill, copy a word in
Notes, copy another on the Mac, paste in Notes.
