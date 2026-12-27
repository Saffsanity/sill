**Get Files' Open panel in the device's picture, and a notice for each thing the Sill Folder syncs (2026-12-22, branch `files-followups` from test-build-071 at 2eb97483).**

Noah, 2026-12-22, from his iPhone Duo and Mac on the 0.7.1 test build: "Getting files did not show the dialog box on the
active screen", and "When a sync event happens, show a notification on the screen like you do when paste or a file
transfer happens". The design: docs/files-plan.md §7.5 and docs/files-sync-plan.md §12.

Why the panel was not there (his Sill.log, 02:13 that night, the Desktop streaming display 1, then 2): the panel is Sill's
own window, which the Desktop's capture leaves out with every other window of Sill's, and it came up where macOS puts one.
So no picture could show it, wherever it was. That answers spike S0 of docs/files-plan.md.

What changed:
- The panel comes up on the display the devices are shown, in front, and that one window is taken into the Desktop's capture
  (`exceptingWindows`). A window's stream cannot show it, so the Desktop shows for the pick and the window comes back.
  `PickPanel` has the rules, `StreamCoordinator.showFilesPick` the picture, `FilePanels` the panel. The device is told where
  to look (kind 49's `picking`), and `tookTooLong` when nobody chose in 3 minutes, which read as Cancel before.
- `SyncNotices`: events, words, gathering; the chip; Show Sync Notices (on) and Include This iPhone’s Changes (off).
- #587 (security-fixes-071) is merged in first: it changes the same lines of the Sill Folder's and the pick's code.

Decisions, for Noah to confirm: his device's own changes are not said unless he turns that on (the task said to leave them
out; the deletion he tried may have been one); a window's pick shows that display's Desktop rather than moving the panel to
the main screen; the notices' times (5 s, 8 s).

Not verified here: the panel itself (no Sill.app is run by an agent), so whether macOS puts it in front with the keys, lists
its window for the capture and lets the Desktop's filter take it in; a Mac with several real displays; a real device's sync.
What the checks, the gates and the photos gave is in the pull request.
