# `player-start`

**Checks:** that starting a player of the sound can never end the app (`PlayerStart`): where AVAudioPlayerNode's `play()` cannot start it raises an exception, which Swift cannot catch, as the output stalls while headphones come or go. A real AVAudioEngine that renders into memory, no audio device opened: one that runs plays, one stopped between its start and its player's is said and plays once started again, each way there is (as the apps call it, before iOS 27, from iOS 27), and a player `play()` would raise for is said too (one connected to nothing: a stalled output cannot be brought about here). The two files with a player are read: neither calls `play()` itself, and each start goes through the rule

**Compiles:** `Sources/SillAudio/PlayerStart.swift`; reads `iOSClient/AudioOutput.swift` and `Sources/SillHost/SillMicrophoneFeed.swift`
