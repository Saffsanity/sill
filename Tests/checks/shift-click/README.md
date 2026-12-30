# `shift-click`

**Checks:** Shift held on a hardware keyboard goes with a click whoever types the characters (`ShiftClick`): with a Russian, Chinese or any other keyboard whose Shift is iPadOS's (`KeyTyping.text`) its key goes down on the Mac just before the button and up after it, for a click, a right click and a drag; with an English one, where Shift is down there already, nothing is added; ⌘, ⌃ and ⌥ held with it stay; typed text never finds Shift down; and nothing stays down. What each click carries is judged by the Mac's own rules (`KeyStrokes`), against which 20,000 random sessions compare what the device takes to be down there; and `StreamClient.sendInput` and the input view are read for the calls.

**Compiles:** the files in `module.txt`, as one module (`../module.py`)
