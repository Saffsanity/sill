**A video frame copied once and an input decoded once on the Mac (2026-12-29, branch `frame-one-copy` from main at 4bb0e6e5).**
Issue #817 (sudosebastian, who offered the pull request too). Nothing changes on the wire.

- **The frame.** `HEVCEncoder` copied each access unit out of VideoToolbox's buffer, and `StreamMessage.serialized` copied it
  again to put 14 bytes before it. `StreamMessage.framed` makes the message with room for the payload and lets the encoder
  copy straight into it. `onEncoded` hands on that whole message; the coordinator reads it back with `StreamMessage(framed:)`,
  whose payload is a slice of the same bytes, and `broadcast(framed:)` sends them as they are. A frame's timestamp is taken
  just before that copy now, not just after.
- **The input.** Kinds 8 and 45 were decoded on the network queue (does it move the pointer?) and again on the main actor.
  The network queue decodes them once and hands the result on with the message (`StreamServer.Input`). What does not decode
  still moves nothing and still hands its device the pointer. `movesPointer(payload:)` is gone from both rules; their checks
  decode as the server does. The Pencil's no longer checks a message the server has just checked.
- **Verified:** `protocol` (a framed message is byte for byte what `serialized` makes, 0 to 70,000 bytes), `pointer-control`,
  `pen`, `catalog-hold`, `lost-input`, `hdr` (its quoted line follows the new call) and the others that build these files; a
  synthetic host on loopback with the software encoder: 58 fps, a keyframe on request, a move, a tap and a key as the dry run
  posts them. `Scripts/encoder-check/run.sh encoder` fails three of its re-check cases here, the same three on main.
- **Not measured:** what it saves. Expect little at usual frame sizes; the largest saving is on keyframes of 1 to 2 MB.
- **Not run:** the hardware encoder, `Scripts/hdr-check` (its reader of the frame changed with it) and the pacing harness.
