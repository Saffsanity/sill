**A test build's tree with HDR and Even Motion, for Noah to compare HLG and PQ on his iPhone Duo (2026-12-23, branch `hdr-test-build`: `settings-open` at f07362883 with `hdr-trial` at 8ef79b851 merged in).**

Not to merge: `hdr-trial` (its own step file) and `frame-pacing` go their own ways. The Mac's side also wants `encoder-ready-rate`; it merges without a conflict.

How HDR's frames and Even Motion go together (`HEVCDisplayView.enqueue`):
- An HDR frame goes to the system's layer alone, with its time like any other: Even Motion's refresh, or when it arrived. So the
  cushion holds it and "shown" counts it truthfully. It is counted as the layer's even in the moment Sill's own renderer is still
  the route (the client takes it away just after the format came); before, such a frame would have been counted nowhere.
- Even Motion's lead is timed on what the layer decodes: `DecodeTimer` decodes an HDR stream into its own 10 bits. Into BGRA, as
  for an ordinary one, the turn into it would have been timed too. A change of curve is a new format, so it is timed again.
- Settings: Color under Virtual Desktop, Even Motion under Picture Smoothing; 47 settings in all.

Verified: both apps typecheck; hdr, settings-menus, frame-pace, settings-pane, settings-look, picture-smoothing, repo-rules. Not
verified: Even Motion with an HDR picture on a device: Stats for Nerds' "shown" on the Duo says it.
