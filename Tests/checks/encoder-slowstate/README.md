# `encoder-slowstate`

**Checks:** when a hardware stream's session has settled in the encoder's slow state and gets a new one, and how the new one is judged: the rule at its edges (25 ms a frame, or the capture's own interval while the session loses frames), and streams in virtual time against a scripted engine; a binary that links VideoToolbox is refused

**Compiles:** `Sources/SillHost/EncoderSlowState.swift`
