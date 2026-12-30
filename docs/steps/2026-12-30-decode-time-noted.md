**The Mac's log says how long a device takes to decode a frame, and how long the decoder that times it took to make (2026-12-30, branch `decode-time-noted` from main at 6861903).**
Decoding is the longest single part of the delay (11.3 to 11.5 ms on Noah's iPhone Duo, measured once, on 2026-12-22, outside a session), and nothing a session
leaves behind said it: a Debug build printed it on its own console. Now a paired device tells the Mac's log, as it tells it other things (`noteForMac`): "a
frame decodes in 11.4 ms, Even Motion gives it 16.7 ms; the decoder that timed it took 1.2 ms to make". Once a size, and then only where it changed by a
millisecond or the making took longer than a frame (`FramePace.DecodeNote`).

Why the making is in it. That second decoder is made on the stream's own queue, before the keyframe it is made for goes on to the screen, at a new size and about every 30 s
of motion. On an M2 Pro making one took 1 ms, and 66 the first time a process made one. If an iPhone's are like that, the first
picture of a session comes that much later and the others do not matter. Nobody has measured it there, so this measures and changes nothing.

Tried and left: making it on a queue of its own. The frames that come meanwhile then wait for the second decoder, and have to go through it one after the
other, since each builds on the last. A device that decodes little faster than the frames come never catches up within the 24 frames that are timed, so their times would hold the
wait, and a longer time raises Even Motion's lead at once (up to 25 ms on every frame). If the log shows a long making, make the decoder before it is
needed instead (as a session begins), so that no frame waits for it.

Battery: nothing; one line now and then in a message sent anyway.
