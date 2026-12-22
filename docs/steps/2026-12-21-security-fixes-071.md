**What the security review of 0.7.1's test build found, fixed before the release: the device decides by its own record which Mac it gives anything to, Sill Camera takes its feed only from the Sill that runs, and nine smaller ones (2026-12-21, branch `security-fixes-071` from `test-build-071` at 2eb97483, pull request #587).**

The review (handoff next/security-071/REPORT.md, not in the repository) named eleven faults, all confirmed in the code. No public build
has the Sill Folder, the camera, the microphone or the unlock; 0.7.0 has the clipboard and files.

**1 and 2, one cause: the device believed a Mac's word that they are paired.** The rule now is one, `MacTrust` (docs/COMPATIBILITY.md,
"What a device does for a Mac it has not verified", with a table of what an unverified Mac can still do): a Mac is this device's own by
the key its connection showed in the handshake and nothing else, and every message kind has its place at the two doors everything passes
(SessionLink out, StreamClient.handle in; switches with no default). Found beyond the report, by walking the kinds: a file offered by a
Mac was taken with no pairing test at all (without a question where Ask Before Receiving Files is off), and any Mac's copies replaced this
device's clipboard; both shut now. The unlock's own test (`UnlockPolicy.verified`) became this one.
Share Camera and Share Microphone are on for the Mac they were turned on with (`SharedWith`) and go off when a session starts with another.
Default taken; no switch: turning it on again at the other Mac is one tap.

**3 and 4, Sill Camera** (docs/camera-plan.md §23, with what macOS guarantees and what it does not). The check read the file at the feeding
program's path; it now asks for the code that runs, by the connection's audit token. §20.2 had held that the extension's sandbox refuses that:
it refused only because the look ran before Sill's read pass was taken, and it reads the program's file too. What to show was a property any
program may write; it now comes through the feed itself, in a small buffer (demand `v` 3).
Tried and rejected: the report's "the file has not changed since the process started" (its change time): macOS changes a downloaded app's main
program's own change time at its first launch (18.6, 18.9 and 45.5 seconds after the install for three apps on this Mac), so Sill's feed would be
refused at a first launch.

**5, 7, the unlock**: what the switch, the pairing or the password refuse is answered before the keyboard's table or the lock screen is looked at,
a request over 8 KB is dropped unread, a refusal is a log line once in ten seconds; the log says neither the number of keys nor the milliseconds,
and nothing typed at a locked screen is counted (the counters the log prints each second said it too).
**6, the Sill Folder**: the version a file from the other side replaces goes to the Trash, or Removed from Sill Folder, under its own name; not a
step of one edit (one that itself came from there under ten minutes before).
**8, Sill Microphone's install**: the copy is root's, without anyone's write permission, access lists, set-user-ID bits or quarantine, before its
signature is checked. The report's ditto flags do nothing where ditto clones (tried: the access lists and the quarantine came along), so chmod
and xattr do it.
**9**: a figure of a Mac's too large to count with reads "–"; also a header's time that is none, and a cursor with no size.
**10**: every kind of camera or microphone message is bounded while it waits (`MediaBacklog`), a camera's picture must be the size its format says,
a folder is worked out once in a plan and a device's listings are taken a second apart, a name counts once in ten seconds.
**11**: Send Files keeps the paired key (`FilesMenu.route`): the device's newest connection, or the menu's card says that it left.

Verified (2026-12-21, this Mac, macOS 27.3, Xcode 27.1): `Tests/checks/run-all.sh`, all 138 checks, here and in CI with the Mac side and the iOS
app's Debug and Release builds; new are `mac-trust` (96,598 cases; its last part a Mac on loopback, over the real TLS, that says everything a paired
Mac says and shows its signed kind 18, and gets nothing) and `camera-look` (49, on programs it makes and signs itself, in and out of a sandbox with
a camera extension's process rules). The 160 new and changed mutants, all caught (two only after the check was made to see them: a listing's cost,
and one that waits alone). `Scripts/security-check/live.py`, a hostile device over TLS against synthetic hosts, with the base's SillHost and with
this one: 13 of 21 verdicts before, 21 of 21 after. lock-check `unlock` 13 of 13, files-check `sync` 24, `syncdeep` 25, `give` 18 and `hostile` 11 of theirs, camera-check
`live`, `hostile` and `corrupt` all.
CoreMediaIO's own sample object, in a program of its own (no camera, no extension), carries the words' small buffer through the message it is sent
in, byte for byte, and its client object gives the connection's audit token back by name.
`files-check syncdeep` failed on the base too: its test device was paired by one name and said another; the gate pairs it by the name it says.

Not verified: Sill Camera live (no agent installs an extension), so Noah's first try shows whether its words come through; the device app against a
lying Mac beyond the rule, the doors and the files' code the check runs (its wiring was built and read).

Known and left: any program on the Mac may read which apps use Sill Camera; two of Sill's windows on two Macs share one Share Camera switch, on
where it was turned on.

For the merges: `fix-host-stall` changes CameraSink too: here `writeState` queues a buffer and makes no CoreMediaIO call (its `call(.write)` goes);
the rest of both stands side by side. `fixes-071-ios` changes the microphone's and the camera's files: the switch's own test is
`sharesCamera`/`sharesMicrophone` here.
