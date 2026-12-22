# 100 days

The film "100 days of building a Mac app in the open": 75 seconds, one camera that never cuts, a dark wall of 100 windows, one for each day since the first commit. A day's window is as bright as what was built that day. Blue windows are changes somebody else sent in, a release lights the sill under its window, GitHub's star count climbs along the bottom, and the tune is a music box played by the same numbers. Then the wall turns out to be a window on a Mac, on an iPad, on a sill.

Everything in it is made here from the repository's own history. Run it on another day and it is another film.

```
Tools/HundredDays/finish.sh          # the whole film, 4K and small copy, stills, thumbnails, captions, description
Tools/HundredDays/finish.sh --draft  # the 1080p copy only, to look at
Tools/HundredDays/finish.sh --help   # how the numbers are shown, names on or off, another day, other folders
```

## Nothing to build

The films before this one were made by a Swift package. This one is drawn by scripts that macOS already runs: `osascript` (JavaScript) drives Core Graphics for the type and the devices, Metal for the wall, and AVFoundation for the files, and `jsc` makes the sound. So changing a word or a time needs no compiler, day 100 needs no working toolchain, and nothing waits for a build. Apple's frameworks only: no downloads, no samples, no other tools.

| File | What it is |
|---|---|
| `finish.sh` | the one command: facts, sound, picture, files, checks |
| `facts.py` | reads every number from git and `gh api`, and writes `facts.json` and `FACTS.md` (where each came from and how it was counted) |
| `words.json` | every word on screen, in the captions and in the description |
| `film.js` | the film: the tempo, the camera, the lights, the words, and what is on screen when |
| `devices.js` | the iPad, the iPhone and Sill's interface on them, in the app's own points (released 0.7.0) |
| `marks.js` | Sill's icon, and the marks of the films' usual close |
| `wall.metal` | the wall as a small ray-traced scene, the bloom, the finish |
| `score.js` | the music, synthesized |
| `host.js` | the hands: drawing, GPU passes, stills, film files, checks |

## The numbers

`facts.py` counts everything on one clock, New York's. A number it cannot read is left out of the film; nothing is guessed, carried over or typed in. It reads `gh api` for the pull requests, the stars (only their dates) and the forks, and one line of the owner's public GitHub profile for the App Store rating, the channel's views, the users and the downloads. It opens no key and no secret file.

A day's light and note come from its commits, by a curve that keeps a one-commit day visible beside a 260-commit day.

## The sound

The mapping is written out at the top of `score.js`, in plain words. `score.txt` (delivered as `SOUND.txt`) lists every note with its reason, the loudness, and how often two loud notes are a semitone apart.

## Stills, checks, pieces

```
F=~/Downloads/sill-handoff/next/video-100-days/work/facts.json
osascript -l JavaScript host.js stills <dir> 3.6 17.7 --facts $F            # frames as drawn (--scale 2 for 4K)
osascript -l JavaScript host.js stills <dir> 57 --facts $F --stats keys     # the numbers shown another way
osascript -l JavaScript host.js grab <film.mp4> <dir> 3.6 17.7              # frames as the file plays them
osascript -l JavaScript host.js verify <film.mp4> --facts $F                # frames, timing, length, sound
osascript -l JavaScript host.js compare <film.mp4> 17.5 57 --facts $F --scale 2   # decoded against drawn
osascript -l JavaScript host.js sheet <out.jpg> 5 480 <picture>…            # pictures side by side
osascript -l JavaScript host.js motion <film.mp4> --facts $F                # a window's light followed through every camera move
osascript -l JavaScript host.js pops <film.mp4> --facts $F                  # anything that comes or goes in one frame, unexplained
```

`finish.sh` draws the film in pieces of five seconds and keeps the finished ones, so a stop costs a minute. A piece is reused only while the facts, the words, the code and the options are the same.

## The rules it keeps

- The video encoder is Apple's software one, always: Sill streams on the Mac's one hardware encoder. Pieces run at low priority, and none starts while a device is connected to Sill (`Scripts/encoder-check/no-device.sh`).
- Plain bezels on every device: no camera, no sensor.
- Only what released Sill has on screen.
- Handles come from merged pull requests alone, spelled as GitHub spells them, and `--names off` makes the film without any.
- A mark (the App Store badge, GitHub's, Homebrew's) is drawn as its owner draws it and only ever fades.
- Nothing moves on whole pixels: every edge of the wall is found by rays, every letter is an outline drawn where the motion puts it, and a moving camera blurs as a real one does.
