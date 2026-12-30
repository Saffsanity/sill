**A drag cut off by a lost connection lets go of the mouse button (2026-12-30, branch `fix-button-after-drop` from main at 6861903).**
A device that dropped off in the middle of a drag (Wi-Fi gone, Sill closed on it, the Mac giving a silent device up)
left the Mac's mouse button down: only a device cut off by the Mac's user let go of it
(docs/steps/2026-10-29-sec-revoked-input.md, item 1 of its review), and its lift went into the dead connection. Every
later move, any device's, was then a drag, and the next tap dropped whatever had come along. Found by reading, in the
bug hunt of 2026-12-30. Host only; nothing on the wire, nothing on the device, no words a person reads.
- The rule is `HeldButtons` (KeyStrokes.swift, pure). A button outlives the last word of its connection by at most two
  seconds (a device pings four times a second): it goes up by itself then, or before another device's move or click
  lands. A device that reconnects before the Mac has noticed the old connection is gone (four seconds at home, eight
  away) is met the same way: what the quiet one holds, its keys too, goes up before the new input lands.
- A drag whose session moves (to the cable, to Wi-Fi, home) goes on, as before: the new connection of the same paired
  key, there for ten seconds at most, takes the button as the old one closes, or with its first move. A new press on
  it lets go instead. Two unpaired devices cannot be told from one that moved, so an unpaired device that connected
  less than ten seconds before counts as the same one.
- Looked at, and already right: a device's keys and modifiers as it leaves, its Pencil, its pinch, its scroll, its game
  controllers, its touches; a lock; Sill quitting. A device that goes to the background lifts first (UIKit cancels the
  touch, and its end sends the up).
- Counted in Sill.log's one-second line: `in.buttonLetGo`.
- Known: a device whose link broke and that is back and moving within two seconds of its last word, in a new session, is
  taken for one that moved: its button stays down until its next tap, as before.
- **Untested, for Noah:** the Mac on Wi-Fi alone; in Terminal `sleep 15; networksetup -setairportpower en0 off; sleep 20;
  networksetup -setairportpower en0 on`; meanwhile drag a Finder window by its title bar on the iPhone's trackpad and keep
  the finger down until the picture stops. Connect again and move the pointer without pressing: the window must stay.
