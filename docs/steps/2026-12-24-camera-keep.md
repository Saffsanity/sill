**An update of Sill keeps the Sill Camera that is installed, and a Sill Camera macOS did not start is said with what to do (2026-12-24, branch `camera-keep` from `test-build-071-fixes-4` at 5590de9a8).**

Noah, 2026-12-24, after the update from 3105 to 3197 left Sill Camera out of every app until he turned its switch off and on
in System Settings: "this fixed it but I need it to not happen. Users won't know." macOS had said "activated" and never
started the new one; it had been replaced only because its version is the app's build number (docs/camera-plan.md §25).

- **Kept unless it changed.** `Scripts/camera-stamp.sh` hashes what Sill Camera is built from; make-app.sh writes it into the
  extension (`SillCameraStamp`) and compares it again once signed. At an update `CameraExtensionPolicy.keeps` answers `.cancel`
  where the installed one's stamp is the same, and the cancelled request is read as active: "Camera extension: unchanged since
  build 3105, kept." The first update to a Sill with this still replaces once: the installed one has no stamp yet.
- **Said where a person looks.** Ten seconds after "activated" with no program listing it: Settings › Streaming's line and Open
  System Settings…, the Permissions row (it said Allowed), "Sill Camera Didn’t Start" in the menu with the menu bar icon's
  dot. The switch first, a restart only after it. The device's own words already sent people to Streaming; no change there.
- **After its switch**: looked for at once and every second for 15 s, never while macOS is replacing it.
- **A cure alone** only for a kept one that never starts: replaced after 30 s, once. For one just replaced Apple documents
  nothing that would (the research: docs/camera-plan.md §25.4).
- Found on the way: Scripts/camera-check/package.sh's part without Sill Camera had judged "no Contents/Library" since before Sill
  Microphone's driver lives there; it now judges SystemExtensions.

**Verified**: `camera-app` (4,966 checks) and `camera-stamp` (new; 73 checks, 21 of 21 mutants); the menu bar app's sources
typecheck. `camera-app`'s mutants, package.sh and run-all: the pull request says.
**Not verified**: anything a real Mac has to show (docs/camera-plan.md §25.5). No extension was installed or switched, no Sill
run, no preview drawn.
