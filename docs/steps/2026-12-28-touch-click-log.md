**Native Touch's lost clicks: what the logs of every session with it show, a reader that lays Sill's log and macOS's side by side and says where each touch was lost, and the four places that said nothing (2026-12-28, branch `touch-click-log` from main at d46c44fd0).**

No mend: this only counts and says. The one cause shown so far is macOS's own window drag with no finger down
(docs/steps/2026-12-26-native-touch-stops.md); its two mends (docs/steps/2026-12-26-native-touch-ghost.md) are in main, both off, and
nobody has tried them.

## Every session, read on 2026-12-28

Sill's log on Noah's Mac, from the first touchscreen it was given (2026-12-25 17:52): fourteen stretches of use, 74,338 messages with
fingers, 186 touchscreens.

- **Thirteen of them in nine hours**, 2026-12-25 17:52 to 2026-12-26 02:43, by builds that counted only `touch.frames`. In them: no touch
  refused, unreadable or not taken by macOS; four taken back because the device went quiet; one touchscreen turned away (17:46, the
  first build's own fault). Clicks stopped in this stretch. What macOS made of the fingers was read that night, eight drags with no finger down,
  about 410 touches taken away; the table is in 2026-12-26-native-touch-stops.md. It cannot be read again: macOS has dropped the lines.
- **2026-12-27: not one finger came as a touch.** A device asked for the touchscreen twice (06:51, 21:01), and every tap after it came as a click.
  Whether Touch Mode was changed again in between, or the touchscreen was not there as the finger landed, the log does not say.
- **The fourteenth, 2026-12-28 04:38:59 to 04:39:45,** the only one by a build with the counters of 2026-12-26-silent-paths.md: 59 fingers handed to
  macOS, 59 lifted; macOS heard 59, gave 59 to an app and took none away; no window drag. Nothing was lost. No finger landed at a window's
  top, so the line that is to show whether Sill can see such a drag by itself has still never met one. From 04:39:56 on the taps came as
  clicks, and nothing says why.

## Where a click can be lost, and what shows it

| | state | shown | what proves it |
|---|---|---|---|
| 1 | macOS takes the touch away: a window drag it began with no finger down | eight times on 12-25 and 12-26 | "Cancelling" and the drag in macOS's log; Sill's line about the tap before it |
| 2 | Sill drops it | not seen; only the last session's build could have shown it | a counter: `touch.barred`, `touch.notReady`, `touch.takenBack` … |
| 3 | it never was a touch: Direct Touch's click from a device that asks for Native Touch | possible on 12-27 and 12-28, not known | `touch.asPointer`, new here |

Seen once beside the first (2026-12-25 20:30:36, an earlier build): the touchscreen made again under a finger that dragged a window. That is
`touch.takenBack` now, with the new touchscreen's line. Also told apart: a finger handed over that macOS never heard (`touch.landed` against macOS's fingers), one the device took back
(`touch.cancelled`), and one given to an app that did nothing with it.

## What was silent, and says something now

- **Who asks.** "Native Touch: ‹device› asks for it." and "… no longer asks for it: another Touch Mode, or its Sill is not in front."
- **The touchscreen gone** for want of a device, with nothing shown, or as Sill quits. Where another is made, that one's line says it.
- **`touch.asPointer`:** a press that came as the mouse's from a device that asks. A mouse, a trackpad or a Pencil at the device counts too.
- **`touch.neverLanded`:** a finger that left and never landed here, so a whole tap may be gone. It was counted as `touch.same`, fingers at rest.
- `touch.titleNone`: with the trial choice `click`, a finger the device took back before anything was pressed. It had no count.

One comparison for each press, and none for a move; nothing at rest; nothing a person sees; nothing on the wire.

## The reader

`python3 -I Scripts/touch-check/why.py --last 30m` says which of the states it was, with the times. **The same day:** macOS keeps the lines about
fingers for some hours (six at least); after two days they were gone, while its drags were still there. `--save FILE` keeps them.

`macos.py` took every window drag for one with no finger where macOS no longer had the fingers' lines: 14 and 45 "ghosts" for the two days
above, by a second reading. A drag counts as one now only after a finger's lift in the same log, and the last line says when there is none.

## Looked at and left out

- **A count of taps after which the picture did not change.** The Virtual Desktop repaints once a second by itself on Noah's Mac, and a tap on an
  empty place changes nothing either: it would prove neither.
- **Sill reading macOS's log itself:** heavy, and not for an app people install.

## Verified, and not

`native-touch` 390 cases (7 new) with the two readers' selftests (11 and 14), `lost-input` 106 and 6 of 6 rules, `repo-rules`, `wire-registry`, `mac-log`,
`away-quality` and `lock-policy` pass; the four changed host files type-check; all patterns of both mutant lists match (160 and 45, seven new). why.py: twelve changes made to it
by hand, eleven caught, and a case added for the twelfth. It was run on this Mac's own logs for the session of 2026-12-28.

On the board of owed work (`touch-click-log`): the release build, the loopback gate (two verdicts more) and the mutants of both checks.

Whether Sill can see such a drag by itself is still open, as is any mend. Nothing here was tried on a real Mac with a device.
One mutant of `lost-input` ("a new early return as a touch comes") no longer matched its line on main since #723; it does again.
