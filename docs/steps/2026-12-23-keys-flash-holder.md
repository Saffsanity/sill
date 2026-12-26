**The keyboard's letters at the top of the screen: an experiment that holds a keyboard placed (2026-12-23, branch `keys-flash-holder` from `test-build-071-fixes-2`).**

What: `-SillKeyboardHolder N` (KeyboardShowPath.holder; 0 and off unless asked, in any build). While the input view holds the
keyboard with nothing drawn (the standing hold, or a hardware keyboard's), its input view is N points tall and clear instead of
empty and zero tall. KeyboardFrameMonitor takes every report that comes while the holder holds as no keyboard, so nothing of
Sill's moves for it.

Why: the recorder on Noah's Duo (KeyboardRecorder, 2026-12-23 01:24 to 01:29, standing hold on, 38 openings by the Keyboard
button): a swap to the person's keyboard began at the screen's bottom only when it came within about 0.4 s of the last hide,
while the keyboard that had gone was still there (begin `0,951 669×327` or `0,669 951×241`); 22 swaps came 0.5 s or more after
the hide and began at `0,0 0×0` (two at `0,567 935×0`), as after a keyboard that has gone. That is the begin the letters at the
top came with on 2026-12-21. He saw the flash once in that session, so such a begin does not always flash: iOS's keyboard draws
before it is placed only sometimes. The standing hold's header claimed a swap begins at the bottom; that holds only for the
quick ones. With something of a height held, iOS has a keyboard placed at the bottom to begin from: that is the idea, NOT yet
tried on any device.

What to read after a run on a device: Documents/keyboard-flash.log. Its first line says `holder 1 pt`; every
`report WillShow` after a Keyboard-button line should begin near the bottom (`0,668 951×1` or the like) and none should say
FROM THE TOP. If they do, the idea is wrong. If none does and the letters still flash, the begin frame is not the cause.

Unverified, all of it for Noah's Duo: the begin frames with the holder; that the holder draws nothing (a plain clear view, no
keyboard backdrop expected); the home indicator's strip under it; the Duo's laptop pose, whose keyboard readings reload the
input views; an iPad's floating keyboard; a hardware keyboard attached. Verified: the iPhone and iPad app builds for a device.
