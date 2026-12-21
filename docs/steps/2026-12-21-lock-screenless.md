**A Mac with no monitor locks when the last device leaves, while a device can always get in again (2026-12-21, branch `lock-screenless` from `test-build-071` at 2eb97483).** Noah's decision of 2026-12-08 on the lock of a Mac whose only display is Sill's (default 18 of docs/steps/2026-11-18-virtual-desktop-2a.md): fix it in 0.7.x.

- **What was wrong.** Lock this Mac when the last device leaves never locked a Mac with no screen (a Mac mini or Studio with
  no monitor): rule 10 counted real screens alone (`PrivacyPolicy.typesAt`), so the Mac stayed unlocked, and Settings ›
  Devices said "This Mac has no display to show its lock screen on, …", though Sill's own display for such a Mac (PR #200,
  in 0.7.0) shows the lock screen to the next device and takes the password.
- **The rule now** (`PrivacyPolicy.typesAt(_:back:)`, `Display`, `WayBack`, `NoDisplay`; docs/privacy-mode-plan.md, rule 10).
  A Mac with a screen: as before, and nothing new is read there (`wayBack` is asked only with no screen). With none, Sill
  locks it only while its Desktop display is there at the wait's end and nothing a returning device needs is missing: Make a
  display when this Mac has no screen on, the guard for #380 clear, Screen Recording, Accessibility, and a paired device in
  the visit (`State.pairedSeen`, told with each departure), one still paired. Never on Sill's stage display or macOS's
  stand-in (#298). Otherwise it stays unlocked and the log says which is missing. Settings › Devices warns only of what a
  person sets right (`Words.noDisplayWarning`); a wait that ended without Sill's display or a paired device is said after it,
  as the last time's (`Words.missed`), because the next session may bring them by itself.
- **First proved from the code: a device that comes back always gets in** (the plan's new section, "A Mac with no screen").
  (1) Sill's display stays with no device: only a real screen that has worked 2 s, another user's session, its switch or
  Quit take it. (2) Taken by macOS or by a restart of Sill, it is made again at a locked screen within 3 s of the next
  device's Desktop, which every device asks for by itself. (3) The connection wakes the sleeping screens at a locked Mac.
  Two needs were found while reading that the task did not name, both conditions now: at a lock screen only a **paired**
  device's keys are posted (LockPolicy), and without **Accessibility** none are. With a monitor a person types there
  anyway; with none, a lock without them would shut everyone out.
- **The glue.** `PrivacyLock.typesAt` (the online displays by role; the coordinator's `wayBack`); StreamCoordinator:
  `wayBackIn` beside the gate that makes the display (`headlessGateAllows`), the departure's `paired:`, and
  `testHeadlessRoles` for a scripted test host. `PrivacyLockStatus.noDisplay` is the reason now, not a yes or no.
- **Also (the census's B13):** macOS's question about external drives (NSRemovableVolumesUsageDescription) named the Apps
  list alone; it names the files folder too (#391). macOS shows it once a Mac, the first time Sill reads such a drive.
- **Beside the other branches of the day.** host-stall (#580) changes `ScreenLocker` and has breadcrumbs in
  StreamCoordinator; neither PrivacyPolicy nor PrivacyLock is in it. This branch adds to StreamCoordinator in three places
  (two lines at `darken.sillDisplayGoes`, one argument, two private members after `headlessGateAllows`).
- **Check `screenless-lock`** (new): a Mac modelled around the real rules, by hand and through 4,000 random lives, each lock
  followed by three ways back in with nobody there; and the wiring as text. `privacy` has rule 10's cases, all 1,024 sets
  of displays and ways back, and the random sessions with Sill's display, paired and unpaired visits (I9).
- **Live gate** `Scripts/privacy-check/live.py`: `screenless`, `screenlessrestart`, `screenlessoff`, `screenlessguard`,
  `screenlessunpaired`, `screenlesstaken`.

**Defaults taken for Noah to confirm:** a paired device and Accessibility are conditions on a Mac with no screen (above);
Turn off its display too acts there as anywhere (the connection wakes Sill's display); a session shorter than Sill's display
takes to come up (about a second) leaves such a Mac unlocked, as it was before that session.

