# `mic-feed`

**Checks:** Sill Microphone's feed on the Mac when its sound engine says that its configuration changed (`MicrophoneFeedPolicy`, docs/microphone-plan.md §16), which every new engine says once about its own move from the Mac's output to the feed: an engine that runs is left alone, one that stopped itself is started again where it is, one that stops more than four times in ten seconds rests (5, 15, then 60 s, from the first again after a quiet minute), one that runs and stands still is started again once and then rests, a feed that is gone is read afresh; the night of 2026-12-22 replayed with three kinds of engine, a minute each, beside the rule before (300 recordings a minute and no sound; now one recording and its sound, or three a minute for an engine that never stays up); 20,000 random lives against the limits. And the log's one line on whether the app that records hears the device (`MicrophoneWatch`): the sound, once for each use; a device asked for its microphone that has not started, or records without a sound, after three seconds; a feed that stands still, said and started again

**Compiles:** `Sources/SillHost/MicrophoneFeedPolicy.swift` and `MicrophoneWatch.swift` (`module.txt`)

**Mutants:** 27 in `mutants.py`, among them the rule before
