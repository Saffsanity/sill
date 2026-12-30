# `encoder-mailbox`

**Checks:** HEVCEncoder's frames on their way into VideoToolbox (one inside, or two where EncoderSecondPlace gives a session a second place, the one-slot mailbox, the watchdog's clock, a session that answers with errors alone (given up on, its last picture asked for again) and what is not one, timestamps, keyframe requests, `abandon`, the teardown) through a copy of HEVCEncoder's glue around a stand-in for VideoToolbox, in virtual time; a binary that links VideoToolbox is refused

**Compiles:** `Sources/SillHost/EncoderMailbox.swift`, `Sources/SillHost/EncoderSecondPlace.swift`
