# Sill

Any window from your Mac, on your iPhone and iPad.

Sill shows a window from your Mac, or the whole desktop, on your iPhone or
iPad. You use it there with touch, a trackpad, a keyboard or Apple Pencil.
Sill for Mac captures the window, encodes it as HEVC video and sends it to the
Sill app on your device. Your taps, clicks, scrolls and keys go back to your
Mac. Your Mac and your device connect on the same network, over a USB cable,
with Direct Wireless Connection when they share no network, or through your
own VPN, such as Tailscale, with Remote Access. There is no account and no
server in between.

**[getsill.app](https://getsill.app)** ·
[Download for Mac](https://getsill.app/download) ·
[Support](https://getsill.app/support) ·
[Privacy](https://getsill.app/privacy) ·
[Terms](https://getsill.app/terms)

[![CI](https://github.com/Saffsanity/sill/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/Saffsanity/sill/actions/workflows/ci.yml)

[![Download on the App Store](https://tools.applemediaservices.com/api/badges/download-on-the-app-store/black/en-us?size=250x83)](https://apps.apple.com/app/id6816359860)

Sill for Mac is a free, notarized download from
[getsill.app](https://getsill.app/download); with [Homebrew](https://brew.sh),
`brew install --cask saffsanity/sill/sill` installs the same download from
Sill's own [tap](https://github.com/Saffsanity/homebrew-sill). Sill for iPhone
and iPad is free on the [App Store](https://apps.apple.com/app/id6816359860),
and you can also build it from source (below).

From 0.6.2 on, Sill for Mac updates itself from Settings › General with Update Now, or by
itself when you turn on Automatically update Sill (off unless you do; it installs
only while no iPhone or iPad is connected). Either way it checks a new version two
ways before installing it: Apple's signature and notarization for Sill's
developer, and the release signed with Sill's own update key.

To try the next version before it ships: Sill for iPhone and iPad has a
[public beta on TestFlight](https://testflight.apple.com/join/6v7nqyn3), and Sill for Mac
has [nightly builds](https://github.com/Saffsanity/sill/releases/tag/nightly) on
GitHub, notarized like a release but not supported. Your devices stay paired
(a nightly uses the release's identity). Sill offers a nightly as an update only
with Use nightly builds on: otherwise the release above is the one to use.

## Screenshots

These are the iPad screenshots from the App Store; on iPhone and iPhone Duo,
Sill has layouts of its own.

| [!["Your Mac, on your iPad." The Mac's Weather app on an iPad held sideways, under Sill's bar of window thumbnails and buttons.](design/screenshots/ipad-1.jpg)](design/screenshots/ipad-1.jpg) | [!["Laptop mode." An iPad held upright, with the Mac's Clock app on top and Sill's bar, a row of keys and a trackpad below it.](design/screenshots/ipad-2.jpg)](design/screenshots/ipad-2.jpg) | [!["Pair once. Private always." Sill's Connect to a Mac screen on an iPad, with a Mac listed as Wired and Add a Mac below it.](design/screenshots/ipad-4.jpg)](design/screenshots/ipad-4.jpg) |
| :---: | :---: | :---: |
| [!["Launch any Mac app." Sill's Apps list on an iPad held sideways, with a search field, the apps open now and every app installed on the Mac.](design/screenshots/ipad-5.jpg)](design/screenshots/ipad-5.jpg) | [!["Every window, one tap away." On an iPad held sideways, a window's thumbnail held in Sill's bar shows Close, Minimize and Full Screen.](design/screenshots/ipad-6.jpg)](design/screenshots/ipad-6.jpg) | |

## Requirements

- A Mac with Apple silicon or an Intel processor, on macOS 14 or later.
- An iPhone or iPad with iOS 17 or iPadOS 17 or later.
- On your Mac, Sill asks for Screen Recording, to show your windows, and
  Accessibility, to click, scroll and type for you and to move and size the
  window it shows. On macOS 15 or later, also allow Local Network. macOS may
  also ask once about removable volumes, so the Apps list can show the apps on
  your Mac's other disks, and Silence this Mac's speakers too asks for System
  Audio Recording. On your
  iPhone or iPad, Sill asks for Local Network, to find your Mac, and for the
  camera when you scan your Mac's pairing code (you can type the code
  instead). If you turn on Share Camera or Share Microphone, it asks for
  those too: apps on your Mac can then use them, and they go to your Mac and
  nowhere else.
- Your Mac and your device on the same network, joined by a USB cable, or near
  each other with Direct Wireless Connection on. Away from home, your own VPN,
  such as Tailscale, with Remote Access on.
- Both apps are in English and partly in Japanese, following each device's
  language; what isn't translated yet shows the English.

## How it works

- **Sill for Mac** lives in the menu bar. When your device picks a window, or
  the whole desktop, Sill captures it with ScreenCaptureKit and encodes it as
  HEVC with VideoToolbox, on the hardware video encoder in your Mac (or, while
  that is busy, in software). It captures nothing while no device is connected.
- **The picture** goes over an encrypted connection (TLS 1.3) straight to the
  Sill app on your iPhone or iPad, which decodes and shows it. When the
  encoder or the link falls behind, Sill drops frames rather than queue them,
  so the picture stays current.
- **Your input** goes back the same way: taps and clicks, scrolls with
  momentum, the on-screen trackpad, keys and typed text, and Apple Pencil as
  the pointer. Sill for Mac turns it into mouse and keyboard events, which
  needs Accessibility. A keyboard attached to your device types on your Mac as
  soon as the picture shows, Esc included, and a trackpad or a mouse scrolls
  the window under its pointer. Chinese, Japanese, Korean and other languages
  whose input methods compose text are typed with the keyboards you set up on
  your device: you compose and choose there, and what you choose is typed on
  your Mac. Dictation types on your Mac too. Turn on Keyboard for Text Fields, in
  Settings, and your device's keyboard comes up by itself when you tap a text
  field on your Mac, and goes away when you leave the field. Reverse
  Scrolling, in Settings, turns a finger's scroll and the on-screen trackpad's
  the other way.
  A finger held a moment on the picture and then moved drags what's under it,
  a window, a slider or a selection, and one lifted without moving right-clicks;
  with Hold, Then Drag off, in Settings, a hold right-clicks at once.
  Three fingers swipe and pinch as on a Mac's trackpad: Mission Control, App
  Exposé, the Spaces, Apps and Show Desktop, through the keyboard shortcuts
  your Mac has for them.
  Pinch the picture to zoom it, up to 5×, around the point between your
  fingers; two fingers move a zoomed picture, and a pinch all the way out
  shows the whole picture again. Touch Mode, in Settings, makes the
  whole picture your Mac's trackpad instead: drag to move the pointer, tap to
  click, tap with two fingers to right-click, and drag two fingers to scroll;
  Apple Pencil still clicks where it touches. Native Touch (experimental), under
  Touch Mode too, hands your fingers to the apps on your Mac as touches, so you
  can pinch inside of apps. It needs macOS 27.3 or later on your Mac, and some
  apps don't act on touches. If your touches ever stop working, switch Touch
  Mode to Trackpad, click once in your Mac's menu bar (tap Desktop to see it),
  and then switch back.
  Pinch, in Settings, can send a
  pinch to the app under your fingers on your Mac instead of zooming the
  picture. On iPad, with Pencil Pressure and Tilt on, Apple Pencil reaches your
  Mac as a tablet pen, with its pressure and tilt, for drawing apps that read
  them. Hold to Lock Modifiers keeps ctrl, opt, cmd or shift on after you hold
  it a second, and on iPhone, Arrow Keys adds the arrows to the key row. Each
  is off unless you turn it on, and the pinch and the Pencil's pressure need
  Sill for Mac 0.7.0 or later.
- **On iPhone**, held upright, the picture is on top with buttons, keys and a
  trackpad below. Larger Picture, in Settings, gives a window's
  picture the room of the window thumbnails, down to where the keyboard comes
  up; the Desktop keeps the usual layout. With the virtual display (on unless
  you turn it off in Sill for Mac), your Mac makes a window fill the taller
  picture; with it off, once you set the window's text size with Aa.
  With Follow the Pointer on, in Settings, moving the pointer with
  the trackpad near an edge of a zoomed picture moves the picture to keep it in
  view, and zooming in slows the trackpad’s pointer movement in proportion, for
  finer control.
- **The clipboard** goes both ways while Share Clipboard is on, in both apps:
  text you copy on your Mac is ready to paste on your device, and Paste in
  Sill pastes what you copied on your device where your Mac's cursor is (with
  Paste on … Right Away off, it only goes to your Mac's clipboard, where you
  press ⌘V). Images go too once you turn on Include Images under it on your
  device (Include images in Sill for Mac is on unless you turn it off). Sill
  never reads your device's clipboard by itself.
- **Sound from your Mac** is a beta, on by default; Send Audio (Beta) in the
  Sill menu or Sill's Settings on your Mac, or in Settings in Sill on
  your iPhone or iPad, turns it off and on. Sill for Mac captures the sound of
  the window's app, or of every app for the Desktop, and every connected device
  plays it a moment behind the picture, never ahead of it. Your Mac keeps
  playing it too. A tap on Sound in the key row, or Mute in a device's Settings,
  silences it on that device alone.
- **On iPhone Duo**, Sill follows the hinge: open it flat and your Mac fills
  the inner display; half open, the picture is above the fold with a trackpad
  and keys below; closed, Sill runs on the cover display. Nothing you touch
  sits on the fold.
- **The Desktop** on a Mac with more than one screen: tap Desktop while it
  shows to step to the next screen, starting from your main one. The button
  shows which screen is up.
- **The Virtual Desktop** gives your device a desktop of its own, after your
  Mac's screens: turn on Add a desktop for your devices in Sill's Settings ›
  Displays on your Mac (off unless you turn it on), or Virtual Desktop in
  Settings on a device you paired, then tap Desktop to step to it, or turn on
  Start on the Virtual Desktop there to connect straight to it. It takes
  your device's size and refreshes as fast as its screen (120 Hz or 60; at
  90 fps it refreshes at 90, and every frame it draws is sent; with a faster device
  beside it, it runs at that one's rate and each gets its own), follows it as it turns, stays while your device is connected so the windows on it
  don't move, and goes 30 seconds after it disconnects (or, with Remove it when
  no device shows it, 30 seconds after you look at something else). An app you open from Apps while you're
  there opens on it, unless you turn off Bring Windows to the Desktop there.
  A Mac with no working screen, such as a MacBook with its lid closed or a Mac
  mini with no monitor, gets a display of Sill's own when a device shows the
  Desktop, so even its login screen streams (Make a display when this Mac has
  no screen, in the same place, is on unless you turn it off).
- **Recording**: Start Recording, in Settings on your device, saves the
  picture your Mac sends as a video in Files › On My iPad (On My iPhone) ›
  Sill › Sill Recordings, with its sound while Send Audio and Record Sound are
  on. Sill for Mac shows in its menu that a device is recording.
- **Files and photos** go from your device to your Mac: Send Files and Send
  Photos in Settings, or Sill in another app's share sheet. They land in
  Downloads › Sill, or a folder you choose, marked as downloaded so macOS
  checks them before they open, never while your Mac is locked. Share files
  with devices, in Sill's Settings › General on your Mac, is on unless you
  turn it off. Both apps need 0.7.0 or later. Get Files, beside Send Photos,
  brings files from your Mac to your device.
- **Your Mac, kept private**: in Sill's Settings › Devices on your Mac, Darken
  this Mac's screen keeps every display black while a device uses it, and a
  key or click there locks it; Lock this Mac when the last device leaves locks
  it 30 seconds after your last device disconnects. Both are off unless you
  turn them on.
- **The menus** of the app you use reach your device too: in the iPad's own
  menu bar on iPadOS 26 or later, and behind the Menus button in Sill's bar.
  Sill for Mac reads each menu from the app as you open it and chooses the
  item you pick, through Accessibility. When someone moves the mouse at your
  Mac, your device shows the pointer where it is.
- **The connect screen** on your device shows each Mac as a tile, a paired Mac
  with its screen as your last session with it ended. The picture stays on
  your device until you remove it or forget the Mac. The button beside
  "Connect to a Mac" lists them instead, and Sill remembers which you chose.
- **The first time you open Sill** on an iPhone or iPad, a few pages ask how
  you want to touch your Mac, when the keyboard comes up, whether its sound
  plays on your device and which icon Sill has; on an iPhone Duo, also what is
  drawn around the camera. Not Now on any of them leaves it as it is. If you
  already use Sill, nothing asks and nothing changes; Set Up Sill Again, in
  Settings › About and Help, asks again.
- **A short tour** shows Sill's controls the first time your device shows a
  Mac's picture, one part of the screen at a time; after an update, What's New
  shows once what it adds and where to turn it on. Take the Tour and What's New,
  in Settings › About and Help, show them again.
- **Nearby**, your device finds your Mac with Bonjour on your local network.
  Over a USB cable, your Mac shows as Wired and the connection uses the cable.
  If your Mac is on both Ethernet and Wi-Fi, your device uses its Ethernet.
  With no shared network, Direct Wireless Connection (off by default) connects
  over peer-to-peer Wi-Fi, the way AirDrop does.
- **Pairing**: you pair each iPhone or iPad with your Mac once. Tap your Mac on
  the device, and your Mac shows a code: scan it, or type its 12 digits. Over
  a USB cable there is no code: click Allow on your Mac. From then on each end knows the
  other's key, and every connection, nearby or away, is pinned to those keys.
  In Sill's Settings on your Mac, Devices lists the devices you paired, and
  you can remove any of them there. If you use your Mac through Screen Sharing
  or another remote desktop app, as you would a Mac without a display, Sill's
  pairing window doesn't show there until you turn on Show the pairing window
  to screen sharing in the same place. It is off by default: while it is on,
  anyone who can see your Mac's screen remotely can read the code.
- **Away from home**, Remote Access (off by default) lets the devices you
  paired reach your Mac through your own VPN or a port you forward on your
  router; a device learns how the next time it connects at home with Remote
  Access on. A device away from home gets a quality of its own, Low at Standard
  resolution until you pick another there or in Sill's settings, so a slow
  connection never starts at your home quality; your home quality comes back
  as soon as a device at home connects. A device that reaches your Mac through
  a relay or tunnel running on the Mac itself, such as a userspace Tailscale
  node or an SSH tunnel, counts as away too. When your device comes home and your
  network lists your Mac, the session moves to your network by itself.
  Away from home your device asks for up to 60 fps. On an iPhone or iPad with
  ProMotion, **High Frame Rate Away** in Sill's Settings, under **Connection and
  Security**, asks for up to 120. That uses up to twice the data, and on a slow or
  unsteady connection the picture can stutter or lag more. The Mac's Frame Rate and
  Low Power Mode still hold it.
- **When the link can't keep up**, Sill for Mac notices that it is holding
  frames back and tells your device, which says so over the picture and, in
  its Settings, offers a quality the link can carry.
- **Text size**: Aa on your device resizes the window you stream, through
  Accessibility, so its text shows at the size you pick, and keeps it at that
  size while it streams, on the virtual display or, with that off, on your
  Mac's screen. The window goes back to its own size and place when Sill stops
  showing it: you pick another window or the Desktop, your last device
  disconnects, or you quit Sill. With the virtual display off, a window you
  moved on your Mac meanwhile keeps its new place, and Aa starts at Off, which
  leaves the window as it is: slide Aa back to Off and a window Sill resized
  goes back at once. Aa sizes a window, so it's hidden while the Desktop shows,
  or just dimmed with Hide Aa When It Can't Be Used off (Settings, Look).
- **The virtual display**, on unless you turn it off in the Sill menu or in
  Sill's Settings on your Mac, or in Settings in Sill on your iPhone
  or iPad, moves the window you stream onto a display of
  its own on your Mac, sized for your device, so it keeps updating when other
  windows cover it. The window leaves your Mac's screen while it streams and
  comes back where it was. That is for a window shown without the rest of the
  Desktop: with Bring Windows to the Desktop on, in Settings on your device, a
  window you pick comes to your Desktop instead. The display uses a private macOS API, which is one
  reason Sill for Mac comes from the website and not from the Mac App Store; if
  a macOS update breaks it, Sill streams the window where it is.

Good to know: Sill shows one window, or the whole desktop, at a time, and it
plays your Mac's sound on your device as a beta, on by default. While the
virtual display is on, the window your device shows isn't on your Mac's screen
until you stop. The clipboard carries text up to 256 KB and, with Include Images on, images up to
8 MB, 2 MB away from home (a bigger one is made smaller to fit), and only between apps that both
have it. Your Mac needs to be awake, with Sill
open. Sill may not be able to wake it. After a restart Sill opens only once
someone logs in, with Launch at Login on.
Only the iPhones and iPads you paired can connect, unless you turn off Require
pairing in Settings › Devices; then any device on your network can, still
encrypted. Pairing at home came with Sill for Mac 0.4.0 and Sill for iPhone and
iPad 0.5 (2), and each needs the other: the iPhone and iPad app shows an older
Sill for Mac as "Update Sill", and an older iPhone and iPad app can't connect
to Sill for Mac 0.4.0 or later at home. Since 0.5.1 the two apps share one
version number for each release. With Sill for Mac 0.3.1 or earlier,
connections on your local network, over the cable and over Direct Wireless
Connection are not encrypted, and anything that reaches your Mac there can
connect without pairing: update it.
Nightly builds: every night main changes, a notarized Sill for Mac built from it
goes to the [nightly pre-release](https://github.com/Saffsanity/sill/releases/tag/nightly),
and Sill for iPhone and iPad to TestFlight's testers. A nightly is tested less
than a release and can break, and going back from a nightly Sill for Mac to the
release keeps its settings and paired devices.
Or turn on Use nightly builds in Sill for Mac's Settings › General (0.6.2 or later): Sill then
offers each night's build too, built and signed by GitHub from Sill's newest code with nobody
looking at it first. A nightly installs only when you click Update Now; Automatically update Sill
installs releases only. A nightly is offered the release it led up to once that is out.

## Tips

Sill is free, with no ads, no tracking and no subscription. If it is useful to
you, a tip through [GitHub Sponsors](https://github.com/sponsors/Saffsanity),
[Buy Me a Coffee](https://buymeacoffee.com/noahsaffer) or
[Ko-fi](https://ko-fi.com/saffsanity) helps pay for the developer account. A tip unlocks nothing: every feature is
free. Who sponsors Sill, who has contributed, and how to join
them: [getsill.app/contribute](https://getsill.app/contribute).

## Building from source

You need a Mac with Xcode (Sill is built with Xcode 27; the iPhone and iPad
app needs Xcode 27.1 or later, for the iPhone Duo's hinge and fold), selected
as the active developer directory, with its license accepted.

Sill for Mac, from the repository's folder:

```
Scripts/make-app.sh --install --open
```

This builds Sill.app with SwiftPM, signs it with your Apple Development
identity, replaces /Applications/Sill.app and opens it. If that was the Sill
for Mac you downloaded, grant Screen Recording and Accessibility again and
pair each device again: the download keeps its key and paired devices in the
data-protection keychain, which only a Developer ID build with the project's
provisioning profile reads, and a build of your own keeps them in your login
keychain. Without `--install` it only builds `.build/Sill.app`. With no Apple
Development identity it signs ad hoc, and then Screen Recording and
Accessibility have to be granted again after every build.

For work on the host itself, `swift run -c release SillHost` runs the same
host on the command line, with one difference: unless you add `--pairing`, its
home door is plain and open, with no pairing and no encryption, and any device
on your network can connect to it, so run it only while developing. The App
Store's Sill for iPhone and iPad never dials such a door ("Update Sill"); a
Debug build from this repository can ([docs/DEVELOPMENT.md](docs/DEVELOPMENT.md),
Pairing at home). With `--synthetic` it streams a test pattern with no Screen
Recording needed.

The iPhone and iPad app:

1. Open `iOSClient/Sill.xcodeproj`.
2. In the Sill target's Signing & Capabilities, pick your team, and change the
   bundle identifier `me.saffer.sill` to one of your own.
3. Run it on an iPhone or iPad on the same network as your Mac, and tap your
   Mac. The first time, a Sill for Mac built from this repository asks you to
   pair: scan the code it shows, or connect the device with a USB cable and click
   Allow on your Mac.

[docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) has the rest: every command-line
flag, the test tools and the simulator harness, permissions and how to reset
them, Remote Access, troubleshooting and releases.

## Contributing

Issues are welcome: bug reports, questions and ideas. For a pull request, keep
to the conventions and decisions in [CLAUDE.md](CLAUDE.md): Swift and Apple
frameworks only, no third-party dependencies, nothing that needs a server, and
latency before picture quality. Open an issue before starting anything large.
Before a pull request, `Tests/checks/run-all.sh` runs the same pure checks as
CI, in about five minutes and with no device.
Contributions are accepted under the project's license. Please report a
security problem privately, as [SECURITY.md](SECURITY.md) says, not in a
public issue. These rules, with the sponsors and the contributors, are at
[getsill.app/contribute](https://getsill.app/contribute).

## License

Sill is licensed under the [Apache License 2.0](LICENSE).
Copyright 2026 Noah Saffer.
