# `keyboard-check`

- `live.py`: what the host would post for a device's keys, on synthetic hosts (docs/BUILD-AND-RUN.md).
- `macos.py`: what the Mac's text focus and input really did, read afterwards from macOS's own log and Sill's, on one clock with
  the device's record of its keyboard. This page is about it.

It reads; it asks for no permission, changes nothing and sends nothing. A key is counted, never named: neither log says which it was.
It names no cause.

```
python3 -I Scripts/keyboard-check/macos.py --last 2h
python3 -I Scripts/keyboard-check/macos.py --last 8h --device keyboard-flash.log --around 10
```

## What it lists

| Line | From |
|---|---|
| `Mac  in front: …` | launchservicesd, as an app comes to the front. |
| `Mac  the keyboard goes to …, not to the app in front` | The window server's rules for the keyboard (a search panel, a system prompt). |
| `Mac  text cursor on, in …` / `off` | macOS's own text cursor service, which an app tells of its cursor. |
| `Mac  49 key events to …; Sill typed in those seconds` | The window server, a line for each press and each release; Sill's per-second counts beside it. |
| `Sill told the device: editable / none / a tap in a text field` | Sill.log: every message of text focus (kind 64) that went out, and since 2026-12-26 why, in brackets (docs/BUILD-AND-RUN.md). The end counts the reasons. |
| `DEVICE …` | With `--device`: the record a development build keeps (Documents/keyboard-flash.log). Its refresh lines (`f …`) are for the record's own reader. |

The counts come last, with two lists of moments to look at, no more than that:
- **"None" while macOS's cursor was on and nothing of macOS's had moved.** The device puts away a keyboard that came up by itself
  when it hears "none". Which of the two was right neither log says: an app can also leave macOS's cursor on.
- **One word and then the other within 2 s** (the word a device gets as it connects is left out).

## The two clocks

The device's times are moved onto the Mac's. "A tap in a text field" is heard after it was sent, and the device going to the
background is noticed on the Mac after it happened: each such pair bounds the difference from one side. The first line gives both
bounds (-72 and -2 ms in the record this was made with) and the middle is used: finer than that, the order of a Mac line and a device
line is not known.

## How long the lines last

macOS's: about eight hours on a busy Mac. **Read, or `--save`, the same day**; after that only Sill's lines are left, and the end
says so. Such a file holds app names, device names, window titles and the times keys were pressed: it is for this Mac, not for GitHub.

## Not in any log

Which field had the cursor, but for the role Sill read of it as it told a device; why a Sill before 2026-12-26 said "none"; the
keyboard on the device's screen (its record has that, and nothing for a device without one).
