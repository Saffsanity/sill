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

**Verified** (2026-12-21; nothing here locked this Mac, slept or made a display, or posted input):
- `privacy` 383 of 383 and `screenless-lock` 57 of 57: in 4,000 random lives Sill locked a Mac with no screen 932 times, and
  in all 2,796 ways back in that followed (1,889 with the display made again) a paired device could type at the lock screen,
  3.1 s after its connection at worst. `lid-lock` 96 of 96 and `darken` 850 of 850, which read or drive these files.
- Mutants: `privacy` 144 of 144 (38 new or changed), `screenless-lock` 29 of 29 (20 of the five rules, 9 of the wiring),
  `darken`'s 8 of PrivacyPolicy.swift. Every other check's patterns on the changed files still match (a text check).
- `swift build -c release`, no new warning. CI on edd008ad (run 50931817825): the build, all 137 checks, both iOS builds.
- `Scripts/privacy-check/live.py all` (23 cases) and `Scripts/headless-check/live.py`'s `screenless`, `kept`, `switchoff`,
  `guard`, `offconsole` and `lidlock` on loopback; the previews `pane-devices-lockscreenless-*` from the bare binary, looked
  at in light and dark. The last numbers are in #584's description.

**Not verified:** a real Mac with no monitor (the steps below), so whether macOS takes the right password on Sill's display
there; it did on a MacBook with its lid closed (2026-12-15). macOS's question with its new words.

**Known:** a device connected for less than about a second, before Sill's display is up, leaves such a Mac unlocked, as it was
before that session, and Settings says why. A Mac that may sleep by itself sleeps soon after it locks (macOS turns a locked
screen off within a minute), and with no screen no key wakes it: "Prevent automatic sleeping when the display is off" on.

**Proposed words, for the release that ships it** (no page is changed here): support.html, "A Mac with no screen", after "You
see the login screen and can type your password.": "With Lock this Mac when the last device leaves on, your Mac locks there
too, and your paired device unlocks it with your password." What's New for Sill for Mac: "A Mac with no monitor now locks when
your last device leaves, too."

**For Noah** (the same list is in #584):

These need Sill for Mac built from this branch. Steps 2 to 5 need a Mac with no monitor: a Mac mini or Mac Studio, or any desktop Mac with its monitor unplugged. A MacBook with its lid closed won't do.

**1. Your own Mac locks as before (under two minutes).** Nothing should have changed on a Mac with a screen. In Sill's Settings › Devices, turn on Lock this Mac when the last device leaves, and set Wait before locking to 5 seconds. Connect your iPhone, disconnect it, and wait 10 seconds.
- Right: your Mac locks, as in 0.7.0.
- Wrong: it stays unlocked, or orange text shows under the switch.

**2. A Mac with no monitor locks, and your iPad gets back in (about five minutes).** This is the point of the work. Before you start, make sure you have a second way in: turn on Screen Sharing on that Mac (System Settings › General › Sharing) and try it once from your MacBook. Also turn on "Prevent automatic sleeping when the display is off" (System Settings › Energy), or the Mac falls asleep soon after it locks.
   1. Connect your iPad to it. In Sill's Settings › Devices there, turn on Lock this Mac when the last device leaves. No orange text should show under it.
   2. Tap Disconnect on the iPad and wait 40 seconds.
   3. Connect again. The Mac's lock screen should show within about 4 seconds.
   4. Type your password on the iPad and press Return. The Mac unlocks and stays unlocked.
- Wrong, and the one to watch for: the right password is refused (the field shakes). Get in with Screen Sharing and turn the switch off.
- Wrong: the desktop shows instead of the lock screen, so it never locked.
- Wrong: the picture stays black. Tap it once; if it is still black after 10 seconds, use Screen Sharing.
- For any of these, send me what this prints on that Mac: `grep -E "Privacy:|Locked:|Unlocked:|Displays:|Headless display:|Woke" ~/Library/Logs/Sill/Sill.log | tail -40`

**3. The switch it depends on (about two minutes).** Sill must not lock a Mac it couldn't show again. On that Mac, turn off Settings › Displays › Make a display when this Mac has no screen, then open Settings › Devices.
- Right: orange text says that switch is off, so Sill won't lock it. Disconnect, wait 40 seconds and connect: the Mac is still unlocked. Turn the switch on again.
- Wrong: no orange text, or the Mac is locked.

**4. After a long time (20 minutes, most of it waiting).** macOS may take Sill's display away while everything sleeps. Do step 2 again, but wait 15 minutes or more before you connect.
- Right and wrong as in step 2.

**5. Sill restarted while the Mac is locked (about five minutes; needs Remote Login on).** An update restarts Sill, so it has to work then too. With the Mac locked after step 2's disconnect, run this from your MacBook: `ssh YOU@THAT-MAC.local 'killall Sill; sleep 3; open -a Sill'`. Then connect the iPad and type your password.
- Right: the lock screen within about 4 seconds, and your password works.
- Wrong: the iPad doesn't find the Mac, the picture stays black, or the password is refused. Get in with Screen Sharing.
