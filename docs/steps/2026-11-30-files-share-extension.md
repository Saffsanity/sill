**Share Extension (#466, Wangnov, begun 2026-11-30, rewritten on 0.8.0 at 68619031).**

Noah chose the widgets’ App Group on 2026-12-16. Photos, screenshots and files can now wait for Sill to open.
The extension writes a manifest last and moves a whole selection into `ShareInbox/pending`. A notification
lets a visible iPad window look immediately. The files survive a quit until Send or Cancel.
A connected window asks about the oldest selection by Mac name. Only Send moves it to Sill’s outbox.
Pairing stays in the app. No change on the wire.

`Tests/checks/share-handoff` covers the disk protocol and names. On a signed device, share twice with Sill
closed, connect, cancel the first question and send the second. Reopen and check that neither returns.
