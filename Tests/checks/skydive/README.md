# `skydive`

**Checks:** The Skydive launcher shortcut, activation, cancellation, timeout and stable mute confirmation, using synthetic observations. No keys, audio, Accessibility queries or app launches.

**Compiles:** `Sources/SillHost/SkydiveVoice.swift` with this check’s `main.swift`.

Also checks that a live launcher alone cannot indicate Listening and that the
audio indication expires on a stall and returns when scheduling resumes.

Checks hidden-launcher recovery after sustained input shutdown, interrupted
readings, missing process evidence and a single summon per explicit retry.
