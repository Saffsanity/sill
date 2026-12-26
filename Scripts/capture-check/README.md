# `capture-check`

- `live.py`: the capture restart's gate, on synthetic hosts (docs/BUILD-AND-RUN.md).
- `macos.py`: what macOS's capture service really did, read afterwards from macOS's own log and Sill's. This page is about it.

It reads; it asks for no permission, changes nothing, captures nothing and sends nothing. It says what was asked and when the
next line about it came, and names no cause.

```
python3 -I Scripts/capture-check/macos.py --last 8h
python3 -I Scripts/capture-check/macos.py --start "2026-12-25 02:46:00" --end "2026-12-25 02:48:00" --all
```

## What it lists

| Line | From |
|---|---|
| `HELD 58.6 s: a start of display 163, after “…”; then “…” at …` | A start that stood for 1 s or longer, the last step before and the first after. "nothing more of it came" if none did. |
| `meanwhile 4 other starts went through` | Starts asked for and begun while that one stood. |
| `REFUSED` | The window server made no stream of it (Sill's log then says "The stream is nil"). |
| `NEVER TAKEN UP` | It reached the service and nothing more of it came: it waits behind another. |
| `Sill asked for a picture start; the late answer: …` | Worked out from Sill's own "answered a start 53.7 s late": Sill writes no line as it asks. |
| `the service heard of 17 display changes up to 13.6 s after WindowManager had` | Both write each change with its number; the service's writing stood still. |
| `coreaudiod ENDED with sound tap … open` | From powerd, which notes each sound tap's hold on sleep. |
| `Sill: …` | Sill.log's lines about capture, sound and the lock. |

`--all` adds every start and stop, macOS's sound recording sign, and each sound tap let go. `--steps` tells where a start's time
goes. The counts come last.

## A start's steps, in macOS's order (27.3.1; not documented by Apple, an update may change the lines)

asked (Sill's process) → arrived (replayd) → taken up → the privacy check done → allowed → **the window server's stream made** → its
sound setting read → the app's processes listed → sound being set up → the sound tap made → the sound device's clock made → the
clocks set → **the window server's stream started** → the sound asked to start → the sound device asked to start → the sound device
answered → the sound started → answered. A picture without sound goes the same way, the sound device's clock included, without the
sound's own steps.

## How long the lines last

- The service's own lines (replayd, ScreenCaptureKit): about eight hours on a busy Mac. **Read, or `--save`, the same day.**
- The window server's lines inside the service (the two steps in bold), display changes, the sound sign, powerd's: days.
- So in older time a start is only "made" and "started", with no asker, and nothing after "started" can be seen: a hang of the
  sound device itself would not show there.

`--save FILE` keeps the lines, macOS's and Sill's; `--from FILE` reads them later. Such a file names apps, devices and window titles:
it is for this Mac, not for GitHub. `--command` prints the command that keeps macOS's lines (they name no window and no app) on a
Mac that has the fault and not this repository.

## Not in any log

What the service waits for inside a step; coreaudiod's own work; who asked for a start in the older lines; when Sill asked, unless
the answer was late or macOS's own line is still there.
