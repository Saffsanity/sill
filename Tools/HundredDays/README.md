# 100 days

The film "100 days of Sill-mas": about 93 seconds, one camera that never cuts, a dark wall of 100 windows, one for each day since the first commit. As a day goes by its window glows white, then it is as bright as what was built that day. Blue windows are changes somebody else sent in, and their names come up at the top as they light. A release lights the sill under its window, GitHub's star count climbs along the bottom, and the tune is a music box played by the same numbers. Then the wall turns out to be a window on a Mac, on an iPad, on a sill; further along that sill are the thanks, and New Year's Eve.

Everything in it is made here from the repository's own history. Run it on another day and it is another film.

```
Tools/HundredDays/finish.sh          # the whole film, 4K and small copy, stills, thumbnail, captions, description
Tools/HundredDays/finish.sh --draft  # the 1080p copy only, to look at
Tools/HundredDays/finish.sh --review --hdr --hdr-grade distinct  # one 1080p film of each ending in HDR, checked, with stills; without --hdr the ordinary picture
Tools/HundredDays/finish.sh --facts-only  # read the numbers and names now, say what they would change; make nothing
Tools/HundredDays/finish.sh --help   # how the numbers and the days are shown, names on or off, another day, other folders
```

## The publishing kit

`finish.sh` ends by handing its thumbnails, words, captions and facts to [ReelRenderer](https://github.com/Saffsanity/ReelRenderer), which writes `kit/` beside the film: open `kit/start-here.html`. It has the film, three thumbnails to test and a spare, three titles, the description, the captions, a pinned comment, and the steps for the upload and the test. Its words are in `words.json` under `kit`; which thumbnail goes with which title, and in which order, is `kit.test` there. The captions in the kit say fewer words (`captions.brief`) where the tune leaves no time to read them all; `Sill-100-days.vtt` beside the film has every word. ReelRenderer has to be built once (`--reel DIR` says where it is); `--kit off` does without.

## Nothing to build

The films before this one were made by a Swift package. This one is drawn by scripts that macOS already runs: `osascript` (JavaScript) drives Core Graphics for the type and the devices, Metal for the wall, and AVFoundation for the files, and `jsc` makes the sound. So changing a word or a time needs no compiler, day 100 needs no working toolchain, and nothing waits for a build. Apple's frameworks only: no downloads, no samples, no other tools.

| File | What it is |
|---|---|
| `finish.sh` | the one command: facts, sound, picture, files, checks |
| `clip.sh` | a few seconds of the film with their sound, to look at one moment or one other way of showing it |
| `facts.py` | reads every number from git and `gh api`, and writes `facts.json` and `FACTS.md` (where each came from and how it was counted) |
| `words.json` | every word on screen, in the captions and in the description |
| `film.js` | the film: the tempo, the camera, the lights, the words, and what is on screen when |
| `devices.js` | the iPad, the iPhone and Sill's interface on them, in the app's own points (released 0.7.0) |
| `party.js` | New Year's Eve: the bottle, the popper, the confetti of small lit windows, and the year they come together as |
| `looks.js` | the publishing kit's thumbnails |
| `marks.js` | Sill's icon, and the marks of the films' usual close |
| `wall.metal` | the wall as a small ray-traced scene, the bloom, the finish |
| `score.js` | the music, synthesized |
| `host.js` | the hands: drawing, GPU passes, stills, film files, checks |

## The numbers

`facts.py` counts everything on one clock, New York's. A number it cannot read is left out of the film; nothing is guessed, carried over or typed in. It reads `gh api` for the pull requests, the bug reports, the stars (only their dates), the forks and the sponsors, and one line of the owner's public GitHub profile for the App Store rating, the channel's views, the users and the downloads. It opens no key and no secret file.

`finish.sh` reads them all at its start, whatever was read before, prints what changed since the last time (`--facts-only` does that alone), and stops if one could not be read (`--with-gaps` goes on without it) or if the names no longer fit at 30 points of the frame, which are 11 on an iPhone held sideways, the least Apple's guidelines allow. On the facts of December 28 they are 40 in the thanks and 31 at the top.

The names at the top stand in one row (40 points down to 34), or in two (34 down to 30), or, when two are too long at 30, in three; then "100 days." stands 24 points lower to make room. The last stretch, day 92 on, has 18 names as of December 28 and takes about nine more of nine letters, or six of sixteen; past that `words` stops the film. Each new name also keeps "100 days." up for the time it takes to read: about half a second for nine letters.

A day's light and note come from its commits, by a curve that keeps a one-commit day visible beside a 260-commit day.

A sponsor is named only if their sponsorship is public on GitHub, and by their handle, as the contributors are; of the private ones only the number is asked for. Ko-fi and Buy Me a Coffee cannot be read without signing in, so their number, and the names of those who may be named, are the owner's to write into `sponsors-to-add.txt` beside the film. `finish.sh` makes that file the first time and reads it every time.

## The sound

The mapping is written out at the top of `score.js`, in plain words. `score.txt` (delivered as `SOUND.txt`) lists every note with its reason, the loudness, and how often two loud notes are a semitone apart.

## The two endings

`--ending blue`, the one to publish: the year lands, turns amber, and three strokes of its own windows turn blue, one after another, each with a note; the words are "More coming soon." `--ending plain` is the fourth cut's: the year as it lands, and "Much more to come in 2027." `finish.sh` makes both unless told otherwise. Up to the first window that gathers they are one film and share every piece, so the second costs its last ten seconds. The plain one's files have `-plain` in their names.

## HDR

`finish.sh --hdr` makes one file more, `Sill-100-days-HDR-4K.mp4`; the ordinary film is made as always, to the byte. It is the ordinary picture, read as an Apple screen reads it and set down with its white at 203 nits, with one thing added: the lamps in the days' windows are not squeezed, so a day is as bright as it was busy. On the facts of December 26, the brightest part of a window on the finished wall, in nits (ordinary film, then HDR):

| Day | Commits | Ordinary | HDR |
|---|---|---|---|
| 57 | 1 | 39 | 40 |
| 37 | 19 (the middle of the lit days) | 69 | 89 |
| 85 | 122 | 130 | 375 |
| 6 | 260 (the most) | 161 | 643 |
| the type | | 182 | 181 |

The rest of the way to 1,000 nits is for the instant a day lights up (874 at the most). `--hdr-rest` and `--hdr-peak` make it brighter: the light of the busiest day on the finished wall, and the light no channel of a pixel passes. They are a trial in these scripts, until ReelRenderer has an HDR path. Drawn frames, in nits:

| `--hdr-rest` `--hdr-peak` | 1 commit | 19 | 122 | 260 | the type | brightest instant, 38.6 to 48.6 s |
|---|---|---|---|---|---|---|
| 643 1000 (as it is) | 40 | 90 | 377 | 643 | 181 | 857 |
| 1000 1600 | 40 | 90 | 445 | 998 | 181 | 1563 |
| 1600 2000 | 40 | 91 | 567 | 1596 | 181 | 1990 |

`--hdr-grade distinct` is the grade Noah asked for ("a 2,000 nit flash … that lowers in at around … 1,000 nits", and a scale that is "more distinct"): 1,000 and 2,000 with a third setting, `--hdr-spread 1`, for the days between. There a day's light goes by what the eye tells apart: each doubling of a day's commits is the same step up in PQ, from the ember of one commit, which stays as it is, to the busiest day. PQ is the measure because it is built of steps that are just seen, and the file is written in it anyway; equal ratios would put the middle at almost the same place (200 nits, PQ 215). Commits spread over the days by doublings too, so the lit days come out about even. A spread over 1 keeps the middle darker, under 1 lifts it. Every window flashes over its own light as it comes up, and only the busiest reaches 2,000 (its red; as light 1,890). The windows that draw a number are type, and stay as they are without it. On drawn frames at 48.4 s, the brightest part of a window:

| Commits | 1 | 5 | 19 | 46 | 54 | 122 | 208 | 260 |
|---|---|---|---|---|---|---|---|---|
| as it is | 39 | 56 | 89 | 136 | 145 to 152 | 374 | 584 | 643 |
| `distinct` | 39 | 111 | 226 | 399 | 404 to 422 | 639 | 910 | 998 |

| Nits (five equal steps to the eye) | to 80 | 80 to 154 | 154 to 291 | 291 to 542 | over 542 |
|---|---|---|---|---|---|
| lit days as it is, of 71 | 35 | 17 | 7 | 9 | 3 |
| lit days, `distinct` | 14 | 17 | 12 | 16 | 12 |

What `--hdr-rest` adds by itself grows with the square of a lamp's own light, so it goes to the busy days; up to the project's numbers no pixel outside a day's window changes at all (the windows that draw the numbers get brighter with the days'). A lamp is warm, so its red stands about 11 % over its light: that is why 1,600 nits at rest need a limit above 1,600.

Why it is made this way:

- **PQ, not HLG.** PQ says how many nits a pixel is; HLG leaves that to the screen. Graphics white is 203 nits by [ITU-R BT.2408](https://www.itu.int/pub/R-REP-BT.2408), and Core Image on this Mac reads PQ's 203 nits as exactly its own white (0.999), so the type is as bright as an ordinary window's beside it. YouTube takes both.
- **1,000 nits at the most.** What [a MacBook Pro's screen](https://support.apple.com/en-us/111340) holds over its whole area, so no part of it is left to a screen's own judgement there. Without the metadata [YouTube](https://support.google.com/youtube/answer/7126552) would assume a studio monitor. The average of a whole frame stays under 25 nits, so no screen has to dim for it.
- **Ten-bit HEVC (Main 10), BT.2020 primaries and matrix, with the mastering screen and the light levels in the file.** [Apple](https://developer.apple.com/av-foundation/High-Dynamic-Range-Metadata-for-Apple-Devices.pdf) asks for exactly these for HDR10, and YouTube recommends HEVC among others and asks for both pieces of metadata with PQ. 66 to 85 Mbit/s, YouTube's own range for 4K HDR at 60.
- **People without an HDR screen** get an ordinary version that YouTube makes by itself from the HDR one. It is not our ordinary film. YouTube takes a lookup table as a hint; there is none yet.
- **In the code.** `wall.metal` draws the lamps' extra light into a second float texture beside the wall (`beyond`), and `finishHDR` adds it under everything that lies over a window; `host.js` renders into 10-bit RGB buffers (`l10r`) and Apple's software HEVC encoder does the rest. The confetti, the year and the small windows beside the names are drawn with the type and stay at white.
- **The checks** turn an HDR frame back into an ordinary film's levels first, where white is 255 and a bright window is over it, so the limits are the same; a step in a window brighter than ordinary ones counts as a share of its light. `nits` measures windows and type in a file, `light` finds the brightest pixel and frame, drawn or in a file.

## Stills, clips, checks, pieces

```
W=~/Downloads/sill-handoff/next/video-100-days-2/work; F=$W/facts.json
osascript -l JavaScript host.js stills <dir> 3.6 17.7 --facts $F            # frames as drawn (--scale 2 for 4K)
osascript -l JavaScript host.js stills <dir> 67 --facts $F --stats keys     # the numbers shown another way
./clip.sh $W <out.mp4> stats-1.5 statsEnd+1.6 --stats keys                  # the same, moving, with its sound
./clip.sh $W <out.mp4> 10.4 15.4 --days frame                               # the days passing another way
osascript -l JavaScript host.js words --facts $F                            # can every line be read, and does no type overlap?
osascript -l JavaScript host.js grab <film.mp4> <dir> 3.6 17.7              # frames as the file plays them
osascript -l JavaScript host.js verify <film.mp4> --facts $F                # frames, timing, length, sound
osascript -l JavaScript host.js compare <film.mp4> 17.5 57 --facts $F --scale 2   # decoded against drawn
osascript -l JavaScript host.js beside <dir> Sill-100-days --only thumbnail --facts $F   # the thumbnail alone
osascript -l JavaScript host.js sheet <out.jpg> 5 480 <picture>…            # pictures side by side
osascript -l JavaScript host.js motion <film.mp4> --facts $F                # a window's light followed through every camera move
osascript -l JavaScript host.js pops <film.mp4> --facts $F                  # anything that comes or goes in one frame, unexplained
osascript -l JavaScript host.js pops <film.mp4> --facts $F --from 3000 --to 3300   # only those of the film's frames
osascript -l JavaScript host.js nits <film.mp4> 48.6 57 37 6 --facts $F     # the light of days 57, 37 and 6, and of the type, in nits
osascript -l JavaScript host.js pops drawn --start 5440 --facts $F          # the same (motion and year too) on the frames as they are drawn, before anything is encoded
```

The tune keeps one pace, the first cut's: a day is 21 frames, and it waits only on the day of the first community change and on the newest big release. The words fit into that; the tune is never slowed for a line.

A line starts a tenth of a second before its cue (the note, the chord or the picture it comes with) and is fully up two tenths after it, so it is seen with it. One that has an `in` of its own, such as the names on their notes, starts on its cue.

`words` has one rule for reading: somebody who reads everything in the order it comes, at 19 characters a second, finishes every line before it starts to leave. (Subtitles for adults allow 20.) Up to the thanks, where the tune sets the time, it finds how quick a reader the lines ask for, prints it, and stops over 25 (`--quick`). A name counts the first time only; the two lists of the thanks are looked through, not read, and stay at least two seconds with everybody in them; the close's small print is the films' usual card.

`pops` lets confetti burst: from the cork on it asks `party.js` where every flying piece is, and lets off only the cells those pieces cover. Everything else in the frame still counts, and so does a window of the year from the moment it has landed. `verify` looks at the year too: every window lit, and the blue ones the strokes' own.

A check that reads a film gives every frame back before it asks for the next, so a 4K film takes it under 1 GB in HDR and under 4 GB otherwise. Should it come to hold over 8 GB with its decoder (`--most-memory`), or should less than 14,000 MiB of the disk be free (`--least-disk`), it stops itself and says after how many frames.

`finish.sh` draws the film in pieces of five seconds and keeps the finished ones, so a stop costs a minute. A piece is reused only while the facts, the words, the code and the options are the same.

## The thumbnail

The finished wall, with a gift on the sill of every window somebody else lit, so the gifts are as true as the blue is. Its words are in `words.json`.

## The rules it keeps

- The video encoder is Apple's software one, always: Sill streams on the Mac's one hardware encoder. Pieces run at low priority, and none starts while a device is connected to Sill (`Scripts/encoder-check/no-device.sh`).
- Plain bezels on every device: no camera, no sensor.
- Only what released Sill has on screen.
- Contributors' handles come from merged pull requests alone, spelled as GitHub spells them. `--names off` makes the film without any name, sponsors' included, and `--without a,b` leaves out whoever asked, everywhere.
- A mark (the App Store badge, GitHub's, Homebrew's) is drawn as its owner draws it and only ever fades. No emoji's artwork is used: the popper and the bottle are drawn here.
- Nothing moves on whole pixels: every edge of the wall is found by rays, every letter is an outline drawn where the motion puts it, and a moving camera blurs as a real one does.
