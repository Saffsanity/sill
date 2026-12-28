# The first-time setup of Sill for iPhone and iPad

Noah, 2026-12-26: "I would also like to have an agent spin up a first-time setup for the app, not the device, for the app, that
asks you about which you would prefer and sets those settings, along with other things that would be good for a first-time
configurator. Let's make it look very modern and vibrant". Designed as a mockup he tapped through and approved the same day ("this
is a pretty good start"), for 0.8. It asks for the app's own preferences; it pairs nothing.

## Decided (Noah, 2026-12-26)

- New people start in Direct Touch ("Direct touch should be selected by default"), with a Recommended badge and his sentence;
  Native Touch has an Experimental badge. Recommended is green, Experimental amber, in one form, as beside Touch Mode in Settings (2026-12-27).
- The Desktop page is the fifth of eight: "Which desktop for this iPhone?", "A Virtual Desktop" first and selected ("should be the default
  option and on the top selected"), then "Just Your Mac’s Screens". The Virtual Desktop then "should show first": Sill does that today with a
  device's own Start on the Virtual Desktop, which is off by default, so Continue turns it on for this device; nobody else's changes.
- The one selected at the start is the first, at the top: Direct Touch, By Itself ("by itself should be the top option and selected"). A new
  person who continues gets the keyboard by itself in text fields; Sill's own default stays off, for Not Now and for everyone who uses Sill.
- It ends at the connect screen as it always was: "without pairing a Mac. I agree."
- Anyone who already uses Sill never sees it and keeps everything. They can run it: Set Up Sill Again, "next to the tour button and
  the what's new button" (Settings › About and Help).
- Welcome's sentence follows the device. Around the camera is asked on an iPhone Duo and on iPhones with a Dynamic Island alone.
- Native Touch's sentence is his: "Uses Apple’s limited touchscreen APIs to allow pinching inside of apps." The Welcome picture stands
  on its reflection ("I think I like the reflection the best").
- Dark, as the rest of Sill; the light look is there behind `SetupLook.follows`.

## Who sees it

A device on which Sill has stored nothing: no key of its own that begins with "Sill" and no saved Mac, decided in SillApp.init before
anything else of Sill's runs (`SetupPolicy.launch`). Then `Sill.setup` is 0, owed, until the setup ends, when it is 1. Everyone else gets
1 at once, and nothing else of theirs is written. A setup left by quitting starts again at Welcome; what was confirmed by then stays.
Deleting the app deletes its settings, so whoever installs it again is new. Never on a Mac that runs the iPad app.

**A first opening by a Mac's pairing code** (or by a file shared into Sill) goes on untouched: the setup gives way, `Sill.setup` becomes -1,
put off, and it shows at the next opening of Sill's own (`SetupPolicy.opens`): the next launch, or Sill coming back after a minute or more
out of sight. Never over a session, a connection being made or got back, a pairing, or a link or file that waits, in any window
(`StreamClient.busyForSetup`); an opening by another code puts it off again. Then it is over for good, as any other. Whoever was at its last
page has had every question and is sent to that code by it: over, not put off. iOS was asked for the local network as the setup gave way, so
one put off holds no search. Find your Mac then shows the Mac this device is paired with as found, in Sill for Mac's row.

## The pages

| Page | Sets (Continue) | Starts on | Where |
|---|---|---|---|
| Welcome | nothing; Not Now ends the setup | | |
| Touch | Touch Mode, `Sill.touchMode` | Direct Touch | |
| Keyboard | Keyboard for Text Fields, `Sill.textFieldKeyboard` | By Itself | |
| Sound | Mute, this device's, `Sill.soundMuted` | Play It Here | |
| Desktop | `Sill.setupDesktop`, for the Mac; with A Virtual Desktop this device's Start on the Virtual Desktop too | A Virtual Desktop | |
| Icon | the Home Screen's icon, once, at Continue | the icon now | where iOS can change it |
| Around the camera | Around the Camera, `SillCameraCorner` | what is drawn now (`CameraCorner.defaultStyle`) | where Settings offers it |
| Find your Mac | nothing; Continue starts the search | | |

Find your Mac with a Mac paired already (a setup put off): "Sill found your Mac", its name in the row, and Continue ends the setup.

Not Now stores nothing and goes on. Back is the arrow, a swipe from the left edge, Esc and VoiceOver's escape gesture. A link or a
file from outside ends the setup as Not Now does and is then handled as ever. From Settings: no Welcome, no Find your Mac, every
page on what is so now, Done on the last, then back in Settings; the arrow on its first page goes back to Settings too. It stands over the
stream there, which reports no home bar, so it is told of it (`bottomInset`): its buttons stand where the first run has them.

**The Desktop page from Settings** is this Mac's own Virtual Desktop switch: it starts on what the Mac has now and is there where Settings' switch
can be turned (`SetupPolicy.desktopNow`). Continue changes the Mac at once if the other card was picked, and nothing if not; with A Virtual
Desktop newly picked this device's Start on the Virtual Desktop goes on too. The answer that waits for the next Mac changes with it only
where the first run left one, so nobody's other Macs are asked anything new.

## The local network

iOS asks for the local network when Sill first looks for a Mac. For a new person `StreamClient.startBrowsing` waits
(`SetupMemory.holdsSearch`) until Find your Mac's Continue, so the page that says why is still on screen behind iOS's question; the
answer, whatever it is, ends the setup. Not Now, or a link, starts the search as the connect screen comes, and iOS asks there. Nobody
else's launch changes.

## The desktop, on its way to the Mac

The Virtual Desktop is the Mac's setting, one for all its devices, so the answer waits on the device (`Sill.setupDesktop`) and goes to each
Mac once (`SetupCarry`, `StreamClient+Setup`; the wire in docs/COMPATIBILITY.md). In short:

- **Only where nobody chose.** Sill for Mac says so in kind 16 (`unchosen`): it never saved the setting, from its own Settings or menu nor
  from a device. A registered default or a launch argument is no choice. No update turns it on for anyone.
- **It waits:** for a paired session; for the Virtual Desktop, until the Mac can make it (Screen Recording allowed, this user in front); and for
  a Mac with an older Sill, which is sent nothing, told nothing and asked again at each connection, so it takes the answer once updated.
- **Every Mac once** (`SavedMac.setupSettled`): the answer stays on the device, so a Mac paired later takes the same.
- **The first answer counts,** an off as well: the Mac writes it down even where it is the default, so the next new device does not turn it round.
- **The Virtual Desktop shows first.** The Mac shows it at once to the device that turned it on, as it does for the switch in Settings, but not
  over another device's stream; the device's own first ask for the Desktop waits for that, a second at most for the Mac's word and three for its
  picture. From the next connection on the device's Start on the Virtual Desktop does it, which Continue turned on.
- **One notice,** after the tour, only to who picked A Virtual Desktop where somebody had chosen none: "‹Mac› kept its own setting". It
  stays until it is closed and never comes back.
- **Nothing else travels so,** whatever a device sends: no setting of who reaches the Mac, no security, no pairing.

## How it is drawn

The pictures are Core Animation layers that the render server moves at the screen's full rate, each twice and then over; the colours
drift for six seconds after a page or a pick. Nothing moves at rest, under Reduce Motion or in Low Power Mode. The one thing that goes
on for as long as its page shows is the picked style around the camera, on that page alone: round the closed Duo's real one
(`CameraCornerLayer`) and on the devices in the picture (`CameraCornerPicture`), all the stream screen's own layers at their resting rate
of 30 a second. `SetupLayout` has five arrangements: phone, cover, book, tall, side.

- **The device in the pictures is the one in the hand** (`SetupDevice`): an iPhone with its island, notch or Home button, the Duo in its pose,
  an iPad of its own size; upright or on its side, its top at the end where it is held. A turn or a fold while a page shows draws it anew. An
  island is told from a notch by what iOS keeps at that edge (59 points and more against 50 and less), never by a list of models; an iPad by its
  screen's pixels. Only two things are read from the model: the wide notch (up to the iPhone 12), and the 12.9-inch iPad Pro of 2017, which has
  a Home button and the pixels of those without one.
- **Every iPhone and iPad is drawn as itself too** (`DeviceBody`; Noah, 2026-12-27: "Make sure you look at all of the other device types and ensure
  that they are accurate as well."). Points of each one's screen, upright; "front" is what is round the screen, from Apple's sizes in
  millimetres (apple.com/iphone-17/specs, support.apple.com/en-us/111850 the iPhone 14, /111866 the iPhone SE, /111898 the 9th generation iPad,
  apple.com/ipad/compare), the screens' corners and the buttons from Xcode's Simulator:

  | Drawn as | Stands for | Screen, corner | Front | Buttons |
  |---|---|---|---|---|
  | `iPhone(.island)` | iPhone 14 Pro to 18 Pro Max, Air | 402 by 874, 62 | 15 | three left, one right |
  | `iPhone(.notch)` | iPhone 13, 14, 16e, 17e | 390 by 844, 47 | 21; notch 162 by 34 | three left, one right |
  | `iPhone(.wideNotch)` | iPhone XR to 12 | 390 by 844, 47 | 21; notch 208 by 32 | three left, one right |
  | `iPhone(.home)` | iPhone SE | 375 by 667, square | 28, 111 above and below | three left, one right |
  | `iPad(.mini)` | iPad mini from the 6th generation | 744 by 1133, 21.5 | 60 | all three on top |
  | `iPad(.eleven)` | iPad 10th generation, A16; Air 10.9 and 11-inch; Pro 11-inch to 2022 | 820 by 1180, 18 | 54 | volume right, one on top |
  | `iPad(.elevenPro)` | iPad Pro 11-inch from 2024 | 834 by 1210, 30 | 44 | volume right, one on top |
  | `iPad(.thirteen)` | iPad Air 13-inch, Pro 12.9-inch from 2018 | 1024 by 1366, 18 | 46 | volume right, one on top |
  | `iPad(.thirteenPro)` | iPad Pro 13-inch from 2024 | 1032 by 1376, 30 | 44 | volume right, one on top |
  | `iPad(.home)` | every iPad with a Home button | 810 by 1080, square | 47, 111 above and below | volume right, one on top |
- **The Duo is drawn as itself** (`DeviceBody`; Noah, 2026-12-27: "The duo has one edge that's squared and one edge that's rounded … as similar
  to the duo as possible, including the front screen."): one body for every picture, from measures and never from a picture of it. Closed, in
  points of the cover (466 by 678): its screen's corners 8 at the hinge and 59 where it opens, a frame 14 wide (12 at the opening side), the
  frame's corners 2 and 73, the hinge's spine 11 wide along the square side, the camera where iOS reports it. Open (669 by 951): the screen's
  corners 55, a frame 16 wide with corners of 69, the hinge's line at its two edges. The numbers are the iPhone Duo's of Xcode 27.1's
  Simulator. On its side the hinge is at the bottom, as Hinge Down When Sideways has it; held the other way, at the top. Half open like a
  book both halves turn to you; as a laptop the lower half lies towards you.
- **The camera's page shows both ways** (`SetupCamera`): the device upright and, before it, on its side, on screens of their real size
  scaled as a whole, the style where `CameraCorner.placement` puts it. On its side it is small, so its place is shown closer as well.
  The tiles are Settings' own (`CameraCornerPreview`). Nothing of a style is drawn by the setup itself (`Tests/checks/setup/rules.py`).
- **No page scrolls at the ordinary text size, on any device or pose** (Noah, 2026-12-26, of the Duo open upright: "you shouldn't have to
  scroll"). The picture gives way first and is left out under 64 points; on an iPad and a Duo that stand flat a longer question starts
  above the middle. Then a page says less at once, the first form that fits (`SetupLayout.Fit`): as drawn; in smaller steps; the names
  alone with the picked one's sentence in the line under them; on the lowest screens alone (an iPhone SE on its side)
  that line gone. With larger text it keeps every sentence and scrolls, fading out over the two buttons, which are outside what scrolls
  and whole on every screen. Measured off screen with every page and choice on 33 screens; a longer sentence, a language's for
  one, takes the next form by itself.


## What it meets

- #719 (the style round a Dynamic Island): joined here (branch `first-run-island`). The camera's page asks `CameraCorner.offers`, as Settings
  does; an iPhone with an island is drawn upright and on its side as the Duo is (`SetupCamera.island`, with an iPhone 17's island), its
  own island has the picked style too, and the page starts on the Mac Battery (`CameraCorner.defaultStyle`).
- #720 (Direct Touch for whoever never chose): nothing to change; the page starts on what `TouchMode.stored` says.
- The languages (#701, #709, #711): SetupCopy's sentences need their entries. The Settings drafts (#680, #681): the words "Set Up Sill
  Again" belong in the search's words for the tour's row.
- The first tour card has a form for Native Touch, "The Picture Is a Touchscreen" (`TourFeatures.nativeTouch`), since the setup makes
  that choice easy to make before the tour: the app decides what a finger does, and a pinch goes to it and doesn't zoom the picture.
- The camera's page on iPhones with a Dynamic
  Island: `first-run-island`, stacked on this one and #719.
