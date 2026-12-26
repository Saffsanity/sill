**A microphone output that did not start is tried again (2026-12-25, branch `mic-feed-retry` from main at 91f081a).**

Found by the review of the Mac app of 2026-12-21 (host finding 9), still in main: one failed start and the app on the Mac
heard silence for as long as the device recorded. The rule and why: docs/microphone-plan.md §17.

Verified: `mic-feed` (the tries' times with every try failing, the end of them, the receiver's lines read as text);
MicrophoneReceiver.swift type-checked with its module. Not verified: the five new mutants (listed, patterns found once
each; heavy work waited for Noah's test); a start that really fails, whose cause is not known.

**Run afterwards (2026-12-25, with main at ca88bff merged).** The release build; the five new mutants of `mic-feed`, all
caught; the loopback gates of the microphone (`mic-check` live 10 of 10, engine 16 of 16).
