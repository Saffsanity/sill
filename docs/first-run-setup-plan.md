# The first-time setup of Sill for iPhone and iPad

Noah, 2026-12-26: "I would also like to have an agent spin up a first-time setup for the app, not the device, for the app, that
asks you about which you would prefer and sets those settings, along with other things that would be good for a first-time
configurator. Let's make it look very modern and vibrant". Designed as a mockup he tapped through and approved the same day ("this
is a pretty good start"), for 0.8. It asks for the app's own preferences; it pairs nothing.

## Decided (Noah, 2026-12-26)

- New people start in Direct Touch ("Direct touch should be selected by default"), with a Recommended badge and his sentence;
  Native Touch has an Experimental badge.
- It ends at the connect screen as it always was: "without pairing a Mac. I agree."
- Anyone who already uses Sill never sees it and keeps everything. They can run it: Set Up Sill Again, "next to the tour button and
  the what's new button" (Settings › About and Help).
- Welcome's sentence follows the device. Around the camera is asked on an iPhone Duo and on iPhones with a Dynamic Island alone.
- Dark, as the rest of Sill; the light look is there behind `SetupLook.follows`.

## Who sees it

A device on which Sill has stored nothing: no key of its own that begins with "Sill" and no saved Mac, decided in SillApp.init before
anything else of Sill's runs (`SetupPolicy.launch`). Then `Sill.setup` is 0, owed, until the setup ends, when it is 1. Everyone else gets
1 at once, and nothing else of theirs is written. A setup left by quitting starts again at Welcome; what was confirmed by then stays.
Deleting the app deletes its settings, so whoever installs it again is new. Never on a Mac that runs the iPad app.

## The pages

| Page | Sets (Continue) | Starts on | Where |
|---|---|---|---|
| Welcome | nothing; Not Now ends the setup | | |
| Touch | Touch Mode, `Sill.touchMode` | Direct Touch | |
| Keyboard | Keyboard for Text Fields, `Sill.textFieldKeyboard` | When I Ask | |
| Sound | Mute, this device's, `Sill.soundMuted` | Play It Here | |
| Icon | the Home Screen's icon, once, at Continue | the icon now | where iOS can change it |
| Around the camera | Around the Camera, `SillCameraCorner` | what is drawn now (`CameraCorner.defaultStyle`) | where Settings offers it |
| Find your Mac | nothing; Continue starts the search | | |

Not Now stores nothing and goes on. Back is the arrow, a swipe from the left edge, Esc and VoiceOver's escape gesture. A link or a
file from outside ends the setup as Not Now does and is then handled as ever. From Settings: no Welcome, no Find your Mac, every
page on what is so now, Done on the last, then back in Settings; the arrow on its first page goes back to Settings too.

## The local network

iOS asks for the local network when Sill first looks for a Mac. For a new person `StreamClient.startBrowsing` waits
(`SetupMemory.holdsSearch`) until Find your Mac's Continue, so the page that says why is still on screen behind iOS's question; the
answer, whatever it is, ends the setup. Not Now, or a link, starts the search as the connect screen comes, and iOS asks there. Nobody
else's launch changes.

## How it is drawn

The pictures are Core Animation layers that the render server moves at the screen's full rate, each twice and then over; the colours
drift for six seconds after a page or a pick. Nothing moves at rest, under Reduce Motion or in Low Power Mode. The one thing that goes
on for as long as its page shows is the picked style round the real camera, which is the stream screen's own (`CameraCornerLayer`,
at its resting rate of 30 a second). `SetupLayout` has five arrangements: phone, cover, book, tall, side.

## Noah's to pick, one constant each

1. Native Touch's sentence: `SetupCopy.nativeTouch`, `.touchscreen` (built) or `.interfaces` (his wording).
2. What the Welcome picture stands on: `SetupArt.ground`, `.shadow` (built), `.glow` or `.mirror`.

## What it meets

- #719 (the style round a Dynamic Island): the camera's page must then ask `CameraCorner.offers`; `DuoEnvironment.offersAroundCamera` is the
  one line (`CameraCorner.offers(duo: hinge != .unknown, island: island)`), and `Tests/checks/setup` fails until the two ask the same.
  With the iPhone on its side SetupScreen's `CameraCornerLayer` also wants `safe:`, the safe area on the island's side. Its start (Mac
  Battery) is taken from `CameraCorner.defaultStyle`.
- #720 (Direct Touch for whoever never chose): nothing to change; the page starts on what `TouchMode.stored` says.
- The languages (#701, #709, #711): SetupCopy's sentences need their entries. The Settings drafts (#680, #681): the words "Set Up Sill
  Again" belong in the search's words for the tour's row.
- The first tour card has no form for Native Touch; the setup makes that choice easy to make before the tour.
