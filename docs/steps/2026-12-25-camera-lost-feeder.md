**Sill notices when Sill Camera lost its feed, and feeds it again (2026-12-25, branch `camera-lost-feeder` from main at 91f081a).**

Found by the review of the Mac app of 2026-12-21 (Mac findings 4 and 15), still in main. When macOS stopped the feed to
Sill Camera by itself, Settings went on saying Ready while every app saw "Open Sill on this Mac…", until the switch was
turned off and on. And Sill Camera's queue held ten frames where the rules count on two. docs/camera-plan.md §26 has the
rule and what was left alone (the frames that may stay in the queue as the feed stops).

`CameraSinkPolicy.swift` is Sill for Mac's side alone, so Sill Camera's stamp does not change and no installed Sill Camera
is replaced by this.

Verified: `camera-app` (the new rows), `main-watch` and `camera-stamp`; `CameraSink.swift` type-checked with its module.
Not verified: the new mutants (listed, patterns found once each; heavy work waited for Noah's test); a real Sill Camera
whose feed macOS stops: nothing here can make that happen but a user switch or a sleep on Noah's Mac.

**Run afterwards (2026-12-25, with main at ca88bff merged).** The release build; the nine new and changed mutants of
`camera-app`, all caught.
