# Sill on the App Store: metadata and review material

Everything App Store Connect asks for the iOS app, in the order it asks, ready
to paste, and what App Review needs to try it: the review notes, the demo video
and the screenshots. Only the iOS app (bundle ID `me.saffer.sill`) goes through
App Store Connect. Sill for Mac ships outside it, as a Developer ID download.

Every text block below was measured against its limit (see "Checked for this
file" at the end). Paste blocks keep their line breaks.

**The next version.** The paste blocks are drafts for the version after 0.7.0, written 2026-12-24
against main at c325b0cff and read again 2026-12-26 against 8ac07f8d3. Two placeholders stand in them and must be filled before pasting:
`{VERSION}`, the version's name (Noah's to choose), and `{MAC-DOWNLOAD}`, the address where a
reviewer gets a Sill for Mac that has the new parts. `grep -n '{[A-Z-]*}'` finds them. 0.7.0's
blocks are in this file's history (`git show v0.7.0:docs/app-store-metadata.md`).

## Values this file assumes

Noah confirmed the site and the contact address on 2026-09-25; Remote Access
is in every version since 0.5. The paste blocks below repeat them literally,
and the command under the table changes every copy in this file.

| What | Value | Status |
|---|---|---|
| Site | `https://getsill.app` | Noah's (bought 2026-09-25); the site is live. |
| Support URL | `https://getsill.app/support` | The page is `site/support.html`, which gives the contact address. The same link as `SillLinks.support` in the app (guideline 1.5). |
| Privacy Policy URL | `https://getsill.app/privacy` | `site/privacy.html`; the same link as `SillLinks.privacy` in the app. |
| Mac download | `https://getsill.app/download` | `site/download.html`; the same link as `SillLinks.download` in the app. |
| Contact address | `support@getsill.app` | Noah's: Cloudflare Email Routing forwards it to his mailbox (2026-09-25). |
| Mac requirement | macOS 14 or later, Apple silicon or Intel | Sill.app is universal (arm64 and x86_64) from 0.6.0 on (#62; release.yml's publish job sets `SILL_UNIVERSAL=1`, as the nightlies do); `LSMinimumSystemVersion` is 14.0. The description says "a Mac with macOS 14 or later" and the review notes "A Mac with Apple silicon or Intel and macOS 14 or later" (0.5.1's both said "with Apple silicon"). |
| App Store Connect record | "Sill – Mac Streaming", Apple ID 6816359860, SKU `sill-ios` | Created 2026-09-26 (section 1). Builds 0.5 (1) to (3) went to TestFlight; 0.5 (3) went to App Review as the first version, live 2026-10-08; 0.5.1 (4), the version both apps share from Sill for Mac 0.5.1 on, live 2026-10-10 (section 5). |
| Remote Access | In every version since 0.5, and in Sill for Mac since 0.3.0 (PR #13) | The live listing names it; the Remote Access switch below is only for a build without it. |

To change the domain or the contact address in this file, with both values
filled in (the address first: the domain's expression would change it too):

```sh
sed -i '' -e 's#support@getsill\.app#THE.REAL.ADDRESS#g' -e 's#getsill\.app#NEW.DOMAIN#g' docs/app-store-metadata.md
```

The app's own copy of the site and of the download, support and privacy links
is `iOSClient/SillLinks.swift`.

**Remote Access switch.** The blocks below describe the app as shipped since
0.5, with Remote Access; for a build without it, make every one of these cuts,
since guideline 2.3.1(a) forbids describing what the build lacks.
Pairing and the camera stay either way: since pairing at home (PR #37, Sill for
Mac 0.4.0 with build 0.5 (2)) every device pairs, at home too.

| Where | Cut |
|---|---|
| Description | Delete the bullet that starts "Away from home". |
| Keywords | Use the local-only line. |
| Review notes | Delete the REMOTE ACCESS (optional) paragraph (the local-only size is given). |
| What's New | Use the local-only line. |
| Demo video | Skip shot 11. |
| Site | Delete every block marked `<!-- Remote Access`. Step 3 of the release checklist has the check. |
| Export compliance | Nothing changes: the key stays NO either way. |

## Before you submit

These texts are only true once these are:

- For the next version: Sill for Mac at `{MAC-DOWNLOAD}` has Sill Camera, Sill Microphone and the
  controllers' permission. 0.7.0 has none of them. Releases and nightlies are built with them since
  2026-12-25 (#648; neither ships with a part missing), so the next release's own page will do, published
  before the submission as 0.7.0's was. Until then the nightly page does, which says of itself that it can break.
- The blocks say what main does at 8ac07f8d3. Read "What changes in these blocks when more lands"
  (below, before section 6) against what the build really has, and take in the words of each part it has.
- The site's privacy and support pages carry the new version's words, published before the
  submission: App Review opens the privacy page.
- The paste blocks match the build. They describe the app as shipped since
  0.5, with Remote Access; for a build without it, make every cut in the
  Remote Access switch above, the site's included.
- The support, privacy and download URLs load in a private window, signed out.
  The support page shows a way to reach you (guideline 1.5).
- Sill for Mac at the download URL is Developer ID signed, notarized and
  stapled, and opens on a Mac that never had it.
- Guideline 4.2.7 (as Apple published it on 2026-09-27) binds a remote desktop
  app that mirrors specific software rather than the whole host: the local
  network only (a), and software rendered on the host (b). Sill mirrors the
  whole Mac (the Desktop, any window, an Apps list of what is installed),
  which is how the audit of 2026-09-25 read it. A reviewer who reads it the
  other way would question Remote Access and the Mac's menus shown in the
  device's own menus (PR #36): the review notes say plainly that the device
  shows the Mac app's menus and that the Mac runs them.
- Sill for Mac at the download URL has pairing at home (PR #37: 0.4.0 and
  later; 0.3.1, the download until 2026-09-27, does not). A Release build of
  the iOS app never connects to an older Sill for Mac: its row reads "Update
  Sill", and App Review could not connect at all. For 0.5.1, Sill for Mac
  0.5.1 is the download first: the away quality and the notice when the link
  can't keep up, which the description and the review notes name, come from
  the Mac.
- The build carries `PrivacyInfo.xcprivacy` and the export compliance key
  (section 6).
- The version record's Version is the build's: the first App Store version
  is 0.5 (Noah, 2026-09-26; `MARKETING_VERSION` in both configurations of
  the Sill target since PR #19). App Store Connect names a new app's first
  version 1.0, and only a build whose version matches can be added to it, so
  set the record's Version to 0.5 (section 5). The second version is 0.5.1,
  the number both apps share from this release on (Noah, 2026-10-09): App
  Store Connect adds a version only once the current one is Ready for
  Distribution (the + beside iOS App), and copies its metadata into it. The
  third is 0.6.0 (main said 0.5.5 from 2026-10-29, the pre-release number of its TestFlight builds and nightlies, and 0.6.0 since 2026-10-31), so its
  TestFlight builds went to the version 0.6.0 (0.5.1's is closed now it is
  released). The fourth is 0.6.1, which main said from App Review's approval of
  0.6.0 (the approval closes 0.6.0's train) until its own, so the nightlies' builds went to it.
  The fifth is 0.6.2, which main said from App Review's approval of 0.6.1 (2026-11-12: that night's
  upload of 0.6.1 (1527) was refused, "The train version '0.6.1' is closed for new build
  submissions") until its own, so the nightlies' builds went to it.
  The sixth is 0.6.3, which main says since App Review approved 0.6.2 (on the App Store since
  2026-11-17; no nightly's upload was refused, since the scheduled nightly of 2026-11-17 built
  nothing, main being still the last nightly's commit), so the nightlies' builds went to 0.6.3 until 2026-12-08.
  0.6.3 was never released: the next is 0.7.0, the feature release, which main says since 2026-12-08 (branch
  `version-0-7-0`), so the nightlies' and the public beta's builds go to 0.7.0 from then on. TestFlight makes
  the 0.7.0 train at its first upload, and its first build for the public beta group goes through Beta App
  Review in full; the 0.6.3 builds already there stay installable until they expire.
  The seventh is 0.7.1, which main says since 2026-12-09 (branch `version-0-7-1`): 0.7.0 (2298) went to App
  Review that day, and once a version is approved its train takes no more uploads, so the nightlies' and the
  public beta's builds go to 0.7.1, whose first build for the public beta group goes through Beta App Review.
- Every claim in the description has been seen working on a device. Still
  open: pairing at home (PR #37's P1 to P16: the code over Wi-Fi, the cable
  pairing by itself, Remove), three-finger gestures (PR #38's P1 to P13), the
  menus (PR #36's P1 to P13: the Menus button, the iPad's menu bar
  on iPadOS 26), the Mac's pointer on the device (PR #31's P1 to P12), the
  first-run tour (PR #35's P1 to P16), away from home (PR #39's P4 to P13:
  Low · Standard, the link's callout, the move home), the USB cable on an
  iPhone (verified on the iPad mini only; if it fails, write "a USB cable
  (iPad)"), sound from the Mac, a beta (docs/audio-plan.md's P1 to P16:
  heard on the device in step with the picture, the Send Audio and Mute
  switches, headphones and AirPods, the silent switch; until they pass, leave
  its bullet and its What's New paragraph out, but delete "Sill doesn’t play
  sound from your Mac." all the same from any version whose build carries the
  sound: a device plays it once Send Audio is on), Apple Pencil hover, and 120
  frames per second, which no device has shown yet (the iPad mini is 60 Hz).
  For that one, stream a moving window, then the whole desktop, to a
  ProMotion iPhone or iPad. Sill.app's log should say
  "Streaming … 120 fps", and its `client …` lines for the device, or the
  device's row in the Sill menu, should stay near 120 fps. If they don't,
  delete the bullet "Up to 120 frames per second…". If 120 holds only for
  some sources, say which in the bullet.
- The screenshots come from the build you submit.

The app record (section 1) exists since 2026-09-26: "Sill" was taken, so it
holds "Sill – Mac Streaming".

## 1. New app record

Apps › + › New App:

| Field | Value |
|---|---|
| Platforms | iOS |
| Name | `Sill – Mac Streaming` (Noah’s pick on 2026-09-26; "Sill" was taken in App Store Connect; section 2) |
| Primary Language | English (U.S.) |
| Bundle ID | `me.saffer.sill` (Xcode's automatic signing on team 9B2KKVM937 should have registered it; if the menu lacks it, add it under Certificates, Identifiers & Profiles. It can't change after the first upload.) |
| SKU | `sill-ios` (never shown; can't change) |
| User Access | Full Access |

## 2. App Information

### Name

```text
Sill
```

No live app is called exactly Sill (the audit searched the App Store on
2026-09-25; the closest is "Sill Notes", released 2026-09-15), but a name held
by an unreleased app record doesn't show in search. If App Store Connect
refuses it, use this (2 to 30 characters, no Apple product name in the name
itself):

```text
Sill – Mac Streaming
```

(Noah chose "Sill – Mac Streaming" on 2026-09-26; "Sill – Window Streaming" was the
fallback this file first proposed.)

The dash is an en dash (U+2013). The Home Screen label stays "Sill" whatever
the store name is (`CFBundleDisplayName`). Keep other apps' names, Sidecar
included, out of the name, the subtitle and the keywords (2.3.7), and keep
"Windows" out of the name: in a remote display app it reads as Microsoft's
(5.2.1).

### Subtitle (30 characters at most)

```text
Remote display for your Mac
```

The App Store shows "Remote Mac window management" (28 of 30) with 0.5.1,
which reads like a window-tiling utility; paste this one at the next version
(the subtitle changes only with a version).

### Category

- Primary: Utilities
- Secondary: Productivity

### Content Rights

"Does your app contain, show, or access third-party content?" **No.** Sill
ships no third-party content. What it shows is the user's own Mac, drawn by
apps the user runs there. ("Yes, and I have the rights" would also be
defensible; don't change the answer later without a reason.)

### Age rating

App Information › Age Ratings › Set Up Age Ratings. Every answer is none, which
gives **4+**:

| Step | Item | Answer |
|---|---|---|
| In-App Controls | Parental Controls, Age Assurance | Leave unchecked |
| Capabilities | Unrestricted Web Access | Leave unchecked (see below) |
| Capabilities | User-Generated Content, Social Media, Messaging and Chat, Advertising | Leave unchecked |
| Mature Themes | Profanity or Crude Humor, Horror/Fear Themes, Alcohol, Tobacco, or Drug Use or References | None |
| Medical or Wellness | Medical or Treatment Information, Health or Wellness Topics | None |
| Sexuality or Nudity | Mature or Suggestive Themes, Sexual Content or Nudity, Graphic Sexual Content and Nudity | None |
| Violence | Cartoon or Fantasy Violence, Realistic Violence, Prolonged Graphic or Sadistic Realistic Violence, Guns or Other Weapons | None |
| Chance-Based Activities | Gambling, Simulated Gambling, Contests, Loot Boxes | None (No) |
| Age Categories and Override | | Not Applicable |
| Age Suitability URL | | Leave empty |

Unrestricted Web Access: Sill has no browser of its own. It shows the user's
own Mac, and a browser there is the Mac's app. That is how the category
answers: Jump Desktop, RealVNC Viewer, Screens 5, AnyDesk, TeamViewer, Windows
App and Mirage were all 4+ on 2026-09-25. Checking the box would make Sill 16+.
Either passes review; pick one and keep it across updates.

### EU Digital Services Act (trader status)

Business › Agreements › Compliance › Digital Services Act › Complete Compliance
Requirements (Account Holder or Admin). Every developer declares a status, even
one who skips the EU, and Apple can't decide it for you.

- For 1.0 (free, no in-app purchase, no ads), "This is not a trader account"
  is defensible. Apple's own example of a likely non-trader is a hobbyist who
  made the app with no intent to commercialize it. EU customers are then told
  that EU consumer rights don't apply to contracts with you.
- Look again when the tip jar arrives. Revenue from in-app purchases is the
  first factor Apple lists. A trader's address or P.O. box, phone number and
  email are verified and shown on EU product pages, so set up a P.O. box and a
  project address (the support address) before switching.
- Not legal advice. The factors are on Apple's "Manage European Union Digital
  Services Act trader requirements" page.

## 3. Pricing and Availability

- Price: Free.
- Availability: all countries and regions. The export compliance answer needs
  no French declaration (section 6).
- iPhone and iPad Apps on Apple Silicon Mac: **uncheck** "Make this app
  available". Otherwise the iPad app shows up in the Mac App Store, where
  people look for Sill for Mac, and on a Mac it would only stream that Mac to
  itself.
- iPhone and iPad Apps on Apple Vision Pro: **uncheck** "Make this app
  available on Apple Vision Pro". Nobody has tried it there.

## 4. App Privacy

- Privacy Policy URL: `https://getsill.app/privacy`
- User Privacy Choices URL: leave empty.
- Get Started › "No, we do not collect data from this app" › Save › Publish.
  The product page then says **Data Not Collected**.

Why that is the right answer. Apple: "'Collect' refers to transmitting data off
the device in a way that allows you and/or your third-party partners to access
it for a period longer than what is necessary to service the transmitted
request in real time." Sill sends data only to the user's own Mac, which the
developer can't reach:

- Once a second, a stats report: frame rate, frame age, round trip, and the
  device's name and model, for example `iPad (iPad14,1)`. iOS gives apps a
  generic name ("iPad"), so the model is what tells devices apart. It goes to
  the Mac the device is connected to, which shows it in its menu and writes it
  in its own log on that Mac (`~/Library/Logs/Sill`).
- Taps, pointer moves, scrolls, three-finger gestures, keys, typed text, the
  menu items chosen and the panel size go to the same Mac. The Mac sends back the picture, window
  titles, thumbnails, app icons, its name, the menus of the app in use (their
  titles, and a menu's items when the device opens it) and where its own
  pointer is over the picture.
- The clipboard (from the version after 0.5.1, docs/clipboard-plan.md), while
  Share Clipboard is on in both apps: text copied on the Mac comes to the
  device's clipboard (local only, for 10 minutes), and text the person sends
  with Paste goes to the Mac's (with Paste on ‹Mac› Right Away on, the default
  since 2026-10-29, the device then presses ⌘V there, a key like the person's
  own). Only to and from the user's own Mac, so the answer stays the same; the
  app reads the clipboard only through the system's Paste control, never by
  itself.
- The sound (from the version after 0.5.1, a beta; docs/audio-plan.md), while
  Send Audio is on (Sill for Mac's switch, or a device's Settings panel's, which
  turns it on for every device): the Mac sends
  the sound of what streams (the window's app, or every app for the Desktop),
  which the device plays as it arrives and never records or saves, and the
  device's once-a-second report also says how far the sound trails the
  picture and how many of its packets came too late. Only to and from the
  user's own Mac, so the answer stays the same.
- Pairing (once per device, at home or for Remote Access) sends the device's
  public key, name and model to that Mac, which keeps them in its list of
  paired devices (Sill for Mac's Settings › Devices, where they can be
  removed).
- Kept on the device only: each Mac's thumbnail order, the names of Macs
  seen with Direct Wireless Connection on, which steps of the first-run
  tour were seen (or that it was skipped), whether three-finger gestures,
  Share Clipboard and Paste on ‹Mac› Right Away are on, whether the sound from
  the Mac is muted, and the clipboard's change count Sill last handled (never
  its contents); the
  device's key and the paired
  Macs, each with its key's fingerprint, its name and, with Remote Access, its
  addresses (Keychain and app storage). Camera frames read for the pairing code
  are never saved or sent.
- From the next version on, also only to and from the user's own Mac, so the answer stays the same:
  - Share Camera and Share Microphone (`CameraPolicy`, `MicrophonePolicy`): while the switch is on, Sill
    is in front and an app on the Mac uses Sill Camera or Sill Microphone, the camera's picture or the
    microphone's sound goes to that paired Mac. Off at every launch, never saved by either app.
  - Unlock with Face ID or Touch ID (`UnlockPasswordStore`): the Mac's password, kept in the device's
    Keychain (`WhenPasscodeSetThisDeviceOnly`, `.biometryCurrentSet`, not synchronizable), goes to the
    saved Mac whose key the connection proved, after a tap and the check. The Mac types it and keeps
    nothing. Sill learns only whether the check passed: Apple's biometry gives an app no face data.
  - A controller's buttons and sticks; files and photos both ways and the Sill Folder; the device's name
    if the person gives it one; a Connection Test's data.
  - Kept on the device: files from the Mac, the Sill Folder, the last Connection Test's result, favorite
    apps and names for Macs. Photos the Mac sends are added to the library with add-only access.
- The tip jar is not in the iOS app: no in-app purchase, no StoreKit, no link to tip. TestFlight's crash
  reports and feedback are collected by Apple's service from people who test, not by the app.
- No analytics, crash reporting, ads, third-party SDKs or servers, and no
  tracking. The iOS app makes no request of its own to anything but the Mac:
  there is no `URLSession` and no web view in it or in StreamProtocol, on main
  or on the remote-access branch. Its web links (`SillLinks`) open in Safari.

Keep three things saying the same: this label, `PrivacyInfo.xcprivacy`
(tracking false, no collected data types) and the privacy policy page. Answer
again before adding crash reporting, analytics, a server of any kind, or
anything that sends data somewhere other than the user's Mac.

## 5. The version page

### Promotional text (170 characters at most; editable any time without review)

```text
Free, with no account and no servers. Use any window on your Mac, or the whole desktop, from your iPhone or iPad with touch, a trackpad, a keyboard or Apple Pencil.
```

### Description (4,000 characters at most)

The next version's description (3,944 characters). Against 0.7.0's: a new group, "Your device, on
your Mac" (camera and microphone, controllers, unlocking); files "both ways, or keep one folder the same
on both"; closed, the Mac "fills" the Duo's cover display. To make room, the tour's bullet, the Mac's own
pointer, Larger Picture's sentence and part of the sound's went. The new group needs a Sill for Mac of the
same version.

0.7.0's description, as App Store Connect had it with 0.7.0 (3,951 characters; the draft is
sill-handoff's `next/release-070/description-0.7.0.txt`). Against 0.6.0's (entered 2026-11-02, 3,350
characters, kept through 0.6.2), "Made for touch" adds the hold then drag to its first bullet, the Trackpad
bullet after it (Touch Mode) and the Pencil's pressure and tilt to its bullet; "Smooth and sharp" adds the
recording's bullet; and a new group, "More room", has the Virtual Desktop, a Mac with no screen, and files
and photos sent to the Mac (from the device only: 0.7 sends nothing the other way). The Virtual Desktop, the
files and the Pencil's pressure need Sill for Mac 0.7.0, the download from that release on. Noah, 2026-12-08:
the Pencil's pressure and tilt stays in the description as written, though no real iPad had drawn with it
before the release. Before it, 0.6.0's description, as entered in App Store Connect on 2026-11-02 (3,350 characters; 0.5.1 had
another, 3,302 characters, beginning "Sill shows a window from your Mac, or its whole desktop…", which
this file doesn't hold). Against the 0.5.1-era block this file held before, it has the clipboard's
bullet in "Made for touch" (after "Type with"; docs/clipboard-plan.md), the sound's in "Smooth and
sharp" (after "Set quality"; PR #94, docs/audio-plan.md: Noah's D2 of 2026-11-02 kept the sound in
0.6.0's words), no "Sill doesn’t play sound from your Mac." in "Good to know", and "a Mac with macOS
14 or later" without "Apple silicon and" (D1: Sill for Mac is universal from 0.6.0). Both bullets
need Sill for Mac 0.6.0, the download since that release. "Beta" goes on the sound, never on the
app: guideline 2.2 keeps betas and trials of an app off the App Store (TestFlight is for those).

```text
Sill puts your Mac on your iPhone and iPad. Pick any window, or the whole desktop, and use it with touch, a trackpad, a keyboard or Apple Pencil. Your apps keep running on your Mac. Sill shows them and sends back what you do.

Sill needs the free Sill for Mac on the Mac you want to use. Get it at getsill.app. It runs on a Mac with macOS 14 or later.

Get started
• Open Sill for Mac and allow Screen Recording and Accessibility.
• Open Sill on your iPhone or iPad. Your Mac shows up. Tap it. The first time, scan the code your Mac shows.
• Pick a window from the Apps list, or tap Desktop to see the whole screen.

Made for touch
• Tap to click. Touch and hold to right-click. Drag to scroll. Touch and hold, then drag, to move a window, a slider or a selection.
• Or choose Trackpad in Settings, and the whole picture works as your Mac’s trackpad.
• Apple Pencil works as a mouse, with hover on iPad models that support it. Turn on Pencil Pressure and Tilt to draw in apps on your Mac that read them.
• Hold your device upright for a laptop layout: the picture on top, a trackpad and a row of keys below.
• On iPhone Duo, open it flat and your Mac fills the inner display. Half open, it’s a laptop: the picture above the fold, a trackpad and keys below. Closed, your Mac fills the cover display.
• Type with the on-screen keyboard, or on a hardware keyboard as soon as you connect, with shortcuts and Esc. A trackpad or a mouse scrolls the window under the pointer.
• Copy text on your Mac and paste it on your iPhone or iPad. To paste on your Mac what you copied on your device, tap Paste in Sill: it goes where your Mac’s cursor is.
• Swipe and pinch with three fingers for Mission Control, App Exposé, Spaces, Apps and Show Desktop.
• Use the menus of the app you’re in: tap Menus in the bar, or on iPad with iPadOS 26 or later, use the menu bar at the top of the screen.
• Switch windows from live thumbnails in the bar. Touch and hold one to close, minimize or go full screen. Drag it to reorder.
• Aa makes text larger or smaller.

Smooth and sharp
• Up to 120 frames per second on displays that support it.
• Set quality, resolution and frame rate from your iPhone or iPad.
• Hear sound from your Mac in step with the picture, a beta feature. Mute it in Sill’s settings.
• Record what you stream as a video in the Files app.

More room
• Give your iPhone or iPad a desktop of its own: turn on the Virtual Desktop and your device gets a screen at its own size, after your Mac’s.
• A Mac with no screen, such as a Mac mini without a monitor, gets a display of Sill’s own, so even its login screen shows.
• Send files and photos both ways, or keep one folder the same on both.

Your device, on your Mac
• Use your iPhone or iPad as a camera and microphone for apps on your Mac, a beta feature.
• Play games on your Mac with a controller connected to your iPhone or iPad, or with one on its screen, a beta feature.
• Unlock your Mac with Face ID or Touch ID, if you turn it on.

Your Mac, your network
• Connect over Wi-Fi, or over a USB cable.
• Mac nearby but on another network? Turn on Direct Wireless Connection on the Mac and connect straight to it.
• Pair each device with your Mac once by scanning a code, or over a USB cable. By default your Mac lets in only the devices you paired, and every connection is encrypted.
• Away from home, reach your Mac through your own VPN. Sill starts at a quality a slower connection can carry, tells you when the connection can’t keep up, and moves back to your home network by itself when you get home.

Private
• No account, no ads, no tracking.
• Sill has no servers and collects no data. What you see, type and share goes between your devices and your Mac, and to no one else.
• Sill is free and open source (Apache 2.0): https://github.com/Saffsanity/sill

Good to know
• Sill shows one window, or the whole desktop, at a time.
• Sill for Mac comes from getsill.app, not the Mac App Store.
```

Local-only build: delete the bullet that starts "Away from home".

The source is public under the Apache License 2.0 (since 2026-09-26), so the
listing may call Sill open source, as the live description does and the last
bullet of "Private" does.

The pairing bullet says "By default" because Require pairing, in Sill for
Mac's Settings › Devices, can be turned off: then any device on the Mac's
network can connect, still encrypted. Before pairing at home (PR #37) a bullet
here said that any iPhone or iPad with Sill on the same network could connect;
this text is for a build with pairing at home, the first one to App Review, with
a Sill for Mac that has it at the download URL (Before you submit).

Apple's trademark rules keep its product names singular and never possessive
in public copy, here and on the site: "sound from your Mac" and "Mac computers
with Apple silicon or Intel", not "your Mac’s sound" or "Macs". The review notes aren't
public.

### Keywords (100 bytes at most, commas, no spaces)

```text
desktop,screen,window,streaming,mirror,control,access,trackpad,keyboard,pencil,webcam,mic,usb,vpn
```

Local-only build: `cable` in place of `vpn`. Against 0.7.0's (95 bytes), `webcam` and `mic` took the
place of `wireless`.

The name, the subtitle and the developer name are already searchable, so
"Sill", "remote", "display" and "Mac" aren't repeated. No other app's or
company's name.

### Other version fields

| Field | Value |
|---|---|
| Support URL | `https://getsill.app/support` |
| Marketing URL (optional) | `https://getsill.app` |
| Version | `{VERSION}` for the next one, the seventh, the same number as its Sill for Mac: replace the description, keywords, What's New and the review notes with this file's. 0.7.0 for the sixth version, the same number as Sill for Mac 0.7.0 (main says it since PR #490, 2026-12-08; the 0.6.3 train was never released). App Store Connect adds it with the + beside iOS App, 0.6.2 being Ready for Distribution, and copies 0.6.2's description, keywords, screenshots and App Review Information into it: replace the description, What's New and the notes with this file's, and delete the "Sharp and smooth" screenshot from both sets (section 9). 0.6.2 was the fifth, the same number as Sill for Mac 0.6.2 (main says it since App Review approved 0.6.1, 2026-11-12, PR #364). App Store Connect adds it with the + beside iOS App, 0.6.1 being Ready for Distribution, and copies 0.6.1's description, keywords, screenshots and App Review Information into it. 0.6.1 was the fourth, the same number as Sill for Mac 0.6.1 (main said it since App Review approved 0.6.0; docs/release-checklist.md, part 2's first item). App Store Connect adds it with the + beside iOS App, 0.6.0 being Ready for Distribution (live since 2026-11-02), and copies 0.6.0's description, keywords, screenshots and App Review Information into it. 0.6.0 (1276) was the third, shipped, the same number as Sill for Mac 0.6.0 (main said it from 2026-10-31; 0.5.5 was its pre-release number, carried by the TestFlight builds and the nightlies before the release), created in App Store Connect on 2026-11-02. 0.5.1 was the second, the same number as Sill for Mac 0.5.1. The first was 0.5 (App Store Connect proposed 1.0 for a new app; the build said 0.5) |
| Copyright | `2026 Noah Saffer` (App Store Connect adds the ©) |
| App Previews | None for the first version. They are optional, and the sizzle reel can't be one: 2.3.4 allows only captures of the app itself, and previews run 15 to 30 seconds. |
| Screenshots | Section 9 |
| Version Release | Manually release this version, so an approval can't go live before the Mac download and the site are up |
| Build | 0.7.0 (2298) for 0.7.0: built from main at 1d4cbe30 (commit count 2298) by the public beta's run of 2026-12-08 (sill-handoff's `next/release-070/RUNBOOK-BETA.md`), on TestFlight's Public Beta. It is the build for App Review as long as only words (this release's pull request and its like) land between 1d4cbe30 and the tag, as 0.6.2 (1607) was for 0.6.2; a code change after it means a new nightly and that commit's build. Never `--bump`. 0.6.2 (the commit count of its tagged commit) for 0.6.2, uploaded by that commit's nightly before the tag (Noah's choice between that and an upload from the tag: docs/steps/2026-11-15-release-0.6.2.md), never `--bump`. 0.6.1 (the commit count of its tagged merge commit, the release pull request's) for 0.6.1, uploaded by that commit's nightly before the tag, or from a clean checkout of it on this Mac with `Scripts/release-ios.sh --build-number "$(git rev-list --count HEAD)" --upload`; never `--bump`. 0.6.0 (1276) for 0.6.0: the commit count of the tagged merge commit a39084f4 (PR #274), uploaded by that commit's nightly (run 41419194155), never `--bump`. 0.5.1 had 0.5.1 (4), 0.5 had 0.5 (3): each the Release archive with the privacy manifest and the export compliance key |

### What's New

App Store Connect doesn't show this field for an app's first version; it is
required from the second on, so 0.5.1 (4) is the first to have it: what
changed since 0.5, as the release notes say it. TestFlight asks for What to
Test for every build (the build › Test Details): for a later build, say what
changed since the build before.

```text
Made for iPhone Duo. Open it flat and your Mac fills the inner display. Half open, it’s a laptop: the picture above the fold, a trackpad and keys below. Closed, Sill runs on the cover display. Nothing you touch sits on the fold.

Away from home, Sill now starts at a quality a slower connection can carry, tells you when the connection can’t keep up and offers a quality it can, and moves your session back to your home network by itself when you get home. Also fixed: if your Mac showed twice away from home after Sill for Mac 0.4.0 gave it a new key, the row that didn’t work now connects, and the other goes. For the away quality and the notice, update Sill for Mac to 0.5.1 from getsill.app: from this release on, both apps share one version number.
```

Local-only build (0.5.1's other changes are all away from home's):

```text
Made for iPhone Duo. Open it flat and your Mac fills the inner display. Half open, it’s a laptop: the picture above the fold, a trackpad and keys below. Closed, Sill runs on the cover display. Nothing you touch sits on the fold.

Sill for iPhone and iPad and Sill for Mac now share one version number: this is 0.5.1, with Sill for Mac 0.5.1 from getsill.app.
```

0.6.0's, as entered in App Store Connect on 2026-11-02 (3,395 characters): what changed on the
device since 0.5.1 (4), as its release notes say it, a paragraph a change (the same in the local-only
build). Noah's D2 kept the sound's paragraph, and D3 left out a sentence on typing the Mac's password
from the device.

```text
Larger Picture, in Settings on iPhone: held upright, a window’s picture takes the place of the window thumbnails and reaches down to where the keyboard comes up. Set a window’s text size with Aa and your Mac makes it as tall as the picture. The Desktop keeps the usual layout.

With a keyboard attached to your iPhone or iPad, what you type goes to your Mac as soon as its picture shows, Esc included, without the Keyboard button. Two fingers on a trackpad, or a mouse’s scroll wheel, now scroll the window under the pointer.

Reverse Scrolling, in Settings: a finger dragged over the picture, or two fingers on the trackpad below it, scroll the other way. A trackpad or mouse connected to your iPad keeps following its Natural Scrolling setting.

Pinch to zoom: two fingers zoom the picture up to 5× around the point between them, and move it while it’s zoomed. Taps, clicks and scrolls land on what you see under your finger. Pinch all the way out to see everything again.

Hold a window’s thumbnail and its close, minimize and full-screen controls now show after half a second, not a second and a half. To hold longer or shorter, from 0.2 to 2 seconds, use Hold to Show Window Controls in Settings.

Fixed: after Sill sat in the background for hours, it could stop finding your Mac until you closed and reopened it. Sill now looks again when you come back, keeps trying for a few minutes while your Mac doesn’t answer (when it’s asleep, say), and connects when it does.

Type in Chinese, Japanese, Korean and other languages that compose their text, and dictate: you compose and choose on your iPhone or iPad, with the keyboards and dictation languages you set up in Settings, and what you choose is typed on your Mac.

Your Mac computers now show as tiles, each with its screen as you last left it. Touch and hold one to put it in a group, such as Home or Work. To list them instead, tap the button beside Connect to a Mac; Sill remembers your choice.

Copy and paste between your Mac and your iPhone or iPad: text you copy on your Mac is ready to paste here, and Paste in Sill pastes what you copied here where your Mac’s cursor is. Share Clipboard, in Sill’s settings on either, turns it off and on. It needs Sill for Mac from this release.

Sound from your Mac, a beta feature: your iPhone or iPad plays the sound of the window you’re using, or of every app for the Desktop, a moment behind the picture. Send Audio in Sill’s settings on your iPhone or iPad, or in the Sill menu on your Mac, turns it off and on for every device, and Mute in Sill’s settings silences it on one device. It needs Sill for Mac from this release.

Aa now starts at Off, which leaves your Mac’s window as it is, and sliding it back to Off puts a window Sill resized back to its own size right away. That needs Sill for Mac from this release: with an earlier one, Off only stops the resizing. On Sill’s virtual display a window always fits, so Aa has no Off there. Aa is dimmed while the Desktop shows: it sizes a window.

While your Mac is locked, Sill shows its lock screen and nothing else, and while it is switched to another user, your iPhone or iPad says so. The Apps list, your Mac’s menus, its sound and the clipboard wait until it is unlocked.

After this update, the tour of Sill’s controls shows once more, with what’s new marked New. Take the Tour, at the bottom of Settings, shows it again any time.
```

The pinch's paragraph (PR #196) sat in 0.5.1's block above, which App Store Connect showed for 0.5.1;
the pinch ships with 0.6.0, so it is in 0.6.0's (the tour's last paragraph came with it,
2026-10-31). For that version's TestFlight build, What to Test can say: "The tour shows once more after
this update; please tell us if a New: row is wrong."

The locked Mac's paragraph (branch locked-mac, docs/locked-mac-plan.md, 229 characters) is a security
fix found on 2026-10-31: say what it does, not what it fixed. Its device test (the plan's Untested) is
Noah's: a real lock, another user at the login screen. Typing the Mac's password from the device
unlocked a Mac in his test of 2026-11-01 (the plan's step 2); his D3 of 2026-11-02 left that sentence
out of 0.6.0's words, here and on the support page.

The sound's paragraph (PR #94) is "a beta feature", never a beta of the app (guideline 2.2); Noah's D2
of 2026-11-02 kept it, and the description's bullet, in 0.6.0.

Esc and scrolling with a trackpad or a mouse showed on the iPad through Universal Control on 2026-10-15
(docs/hardware-keyboard-plan.md, "Words that wait for a device"), so their words are in: this draft, the
description's keyboard bullet, README's How it works and the support page.

Other languages and dictation (#147, issue #138, 247 characters) rest on its author's device test: Zhuyin on a
Magic Keyboard and on the on-screen keyboard, and Chinese dictation, on an iPad Air against Sill for Mac 0.5.1
(2026-10-17), and on Pinyin, Japanese and Korean in the iPad simulator, each committed once (2026-10-26,
docs/DEVELOPMENT.md). Its words are in this draft, README's How it works and the support page; the reporter's
test of the TestFlight build (Pinyin, Japanese, Korean, English dictation, Control-Space with one keyboard) is
still to come.

The tiles (PR #117, 232 characters) are the connect screen's default since 2026-10-27 (Noah: "make tiles
not list the default behavior of the app"), in this draft as the default; the list is one tap away and
a choice is kept. #117 passed Noah's iPad test that day (a tile's picture as each session ended, list and
tiles back and forth, every tile of one Mac its one picture); a fresh install showing tiles is his to see.

0.6.1's, for App Store Connect (1,544 characters): what changed since 0.6.0 (1276) that a person
notices on the device, a paragraph a change, as the release notes say it. The waking click, macOS's own
windows out of the bar and the other account's view come from Sill for Mac 0.6.1, which the last two
paragraphs say. Not in it: the connections a firewall holds (#342), which change only Sill for Mac's
waiting places and its log. The Duo's paragraph claims nothing about the emoji keyboard's search, which
still closes as it opens in the laptop pose once the keyboard has been put away since Sill opened
(docs/iphone-duo-plan.md, "The keyboard toggle"), and the waking click's sentence names the Desktop's
black picture alone: a window on Sill's virtual display with the panels asleep was never tried (#228's
step 2), so neither this text nor the support page says what a tap does there.

```text
iPhone Duo, half open: the on-screen keyboard no longer covers Sill’s keys. While it’s up, the row of keys, with a Keyboard key that puts it away, sits between the fold and the keyboard. A taller keyboard, such as emoji, leaves no room for the row, so a Keyboard button at the picture’s bottom left corner puts it away instead. Opened flat, the row moves up above a keyboard that would cover it.

Fixed: lifting Apple Pencil no longer draws a line from the end of a stroke back to near its start in drawing apps on your Mac, such as Notes.

While Sill shows your Mac, your iPhone or iPad no longer locks by itself until 10 minutes after you last used it. Then its own Auto-Lock setting applies.

Away from home, when a connection fails because a VPN looks off, Sill now says it may be off on either end, on your iPhone or iPad or on your Mac, where it blamed your iPhone or iPad alone.

While your Mac’s display sleeps, a tap on the Desktop’s black picture now only wakes it: the pointer moves there and nothing is clicked. And windows that belong to macOS itself, such as Stage Manager’s, no longer show as thumbnails in Sill’s bar. Both need Sill for Mac from this release.

If another user has your Mac’s screen, your iPhone or iPad can show your own account’s desktop and windows instead, with a note that it isn’t the Mac’s screen. Turn on Show this account while another user is on the screen in Sill’s Settings › Devices on your Mac. Taps and keys reach your account once it’s back on the screen. It needs Sill for Mac from this release.
```

0.6.2's, for App Store Connect (980 characters): what changed since 0.6.1 that a person notices on
the device, a paragraph a change, as the release notes say it. Full Screen and Picture in Picture were held
for this version (their paragraphs waited here under "Held for the next version" until 0.6.2); the Desktop
button's screens need Sill for Mac 0.6.2, which its paragraph says. Not in it: Sill for Mac updating itself
(Update Now, Automatically update Sill, Use nightly builds), which is the Mac's alone, and the Mac's fixes.
What Noah tried on a device, for these words: Picture in Picture on the iPad mini (2026-11-12, "PiP works
really really well!"; the iPhone and the plan's P list item by item are untried), and Full Screen's first
build, which failed and was built again as it is now (the final build's device test is not on record:
docs/steps/2026-11-12-full-screen.md). The Full Screen paragraph promises nothing about the Desktop's shape
upright, which keeps its own until the Virtual Desktop can match the device.

```text
Full Screen, in Settings, hides Sill’s controls so only your Mac’s picture shows. Swipe in from the left edge, or shake your iPhone or iPad, to bring them back.

Picture in Picture, in Settings › This iPad (This iPhone): leave Sill while your Mac’s picture shows, and it keeps playing in a small window over your other apps, with its sound when Send Audio is on. Tap the window to come back to Sill. Nothing you do in other apps reaches your Mac.

On a Mac with more than one screen, the Desktop button now steps through them, the main screen first, and says which one is up. It needs Sill for Mac from this release.

Sill’s version is now at the bottom of the connect screen and at the end of Settings. Touch and hold it to copy it.

A Mac you reach over a VPN stays reachable after the VPN was off on the Mac for a while: Sill keeps the Mac’s VPN addresses for 90 days.

In Settings, Quality shows the quality’s name alone, so the row stays on one line on an iPhone on its side.
```

0.7.0's, for App Store Connect (1,677 characters): what changed since 0.6.2 that a person notices on
the device, a paragraph a change, in the words of the screens, each saying which items need Sill for Mac
0.7.0. Noah's decisions of 2026-12-08: no "Known in 0.7" paragraph; the Pencil's pressure and tilt stays as
written; nothing says or pictures files going from the Mac to a device (0.7 sends them from the device to
the Mac only). The recording's paragraph first said "saves your Mac’s picture, with its sound, as a …",
which holds only while Send Audio and Record Sound are both on (each is on unless turned off: HostConfig.app,
RecordingPolicy's rule 1), so it now says when; App Store Connect had the first wording on 2026-12-08:
replace that paragraph there with this one. Not in it: the Mac's own changes (the darkening and the lock
are named in one paragraph as Sill for Mac's), the fixes, and Update Now.

```text
The Virtual Desktop gives your iPhone or iPad a desktop of its own after your Mac’s screens, at your device’s size, following it as it turns. Tap Desktop to reach it, and apps you open from Apps there open on it. Turn it on in Settings, or in Sill for Mac’s Settings › Displays. It needs Sill for Mac 0.7.0.

Settings now fills the screen, in one column, and closes with Done.

Touch Mode, in Settings: choose Trackpad and the whole picture works as your Mac’s trackpad.

Hold, then drag: touch and hold the picture a moment, then move your finger, and the window, slider or selection under it moves with you. Lift without moving to right-click.

Record what you stream: Start Recording, in Settings, saves your Mac’s picture as a video in the Files app, with its sound while Send Audio and Record Sound are on.

Send Files and Send Photos, in Settings, send them straight to your Mac, where they land in Downloads › Sill. It needs Sill for Mac 0.7.0.

App Icon, in Settings: choose from eleven icons, the original now in Liquid Glass.

Hold to Lock Modifiers keeps cmd, opt, ctrl or shift on after you hold it a second. Follow the Pointer moves a zoomed picture along with the trackpad’s pointer. On iPhone, Arrow Keys adds the arrows to the key row, which now stays above any keyboard.

With Sill for Mac 0.7.0: Pinch can zoom the app under your fingers on your Mac, Apple Pencil can send its pressure and tilt, and images can go both ways on the clipboard. Each is in Settings.

On your Mac, Sill for Mac 0.7.0 can keep its screens dark while you use it from your iPhone or iPad, and lock it when you leave.

The tour is shorter, and What’s New shows once after this update.
```

The next version's (2,388 characters): what changed since 0.7.0 (2298) that a person notices on the
device. The camera and microphone, controllers, unlocking, windows coming to the Desktop, files from the
Mac, the Sill Folder and Keyboard for Text Fields need the Mac app of the same version, which the last
line says. Not in it: the Mac's own changes (the lid that locks, names, pairing from the terminal). HDR came into
main the day after the first draft (#652, 2026-12-25), so its paragraph is in now. If Fill the Picture ships off,
its sentence goes ("And when an app can’t…").

```text
Your iPhone or iPad can now be your Mac’s camera and microphone, a beta feature. Turn on Share Camera or Share Microphone in Settings, then choose Sill Camera or Sill Microphone in an app on your Mac. They run only while an app there uses them.

Unlock your Mac with Face ID or Touch ID. When your Mac is locked, tap Unlock on its picture. Your Mac’s password stays on your iPhone or iPad, behind Face ID or Touch ID. Off unless you turn it on, in both apps.

A window or app you pick now comes to the Desktop you’re showing, in front and filling it. To have it show by itself as before, turn off Bring Windows to the Desktop in Settings › Picture and Display. And when an app can’t make its window as small as the picture, Sill fills the picture with it instead of showing bars.

Settings is shorter. Quality, Resolution, Frame Rate and Full Screen come first, and everything else is in menus below.

Files go both ways. Get files from your Mac, or turn on the Sill Folder in both apps and it stays the same on both while they’re connected.

Play games on your Mac with a controller connected to your iPhone or iPad, or with the Touch Controller on its screen, a beta feature.

On displays that support it, motion is steadier at 120 frames per second, and Even Motion spaces frames evenly.

Color, in Settings › Picture and Display, can be HDR: brighter highlights in HDR videos, photos and games, on the Virtual Desktop and on any screen of your Mac that’s HDR. It needs an iPhone or iPad with an HDR screen, and starts as SDR, the standard picture.

On iPhone Duo, your Mac fills the closed cover, with a pattern or your Mac’s battery around the camera.

The row of keys can have F1 to F12, and keys that turn the microphone and camera on and off. Keyboard for Text Fields brings the keyboard up when you tap a text field on your Mac.

In Apps, touch and hold an app to add it to Favorites, and sort the rest by name, last used or last updated.

Also new in Settings: Trackpad Speed, Picture Smoothing, Stats for Nerds, a Connection Test that says what slows your stream, Start in Full Screen, and a name for your device. Sill now stays connected for about 30 seconds while you use another app.

Fixed: the first letters after you switch keyboards go to the right one, and ⌘F from a hardware keyboard reaches your Mac.

Most of this needs Sill for Mac {VERSION}, free from getsill.app.
```

### What changes in these blocks when more lands

Read on 2026-12-26 against the open drafts meant for the same version. The blocks above say what main does; a build that
has one of these needs its words too, and the first two make sentences above **untrue**, so their words are not a matter of
taste. The rest only say more. With every paragraph below, What's New is 3,713 of 4,000 characters.

**Live Activities (#725) makes four sentences untrue**: that the microphone runs "only while Sill is in front", that
"camera and microphone stop in the background", that background audio is "for Picture in Picture only", and in section 4
that the microphone needs Sill in front (the camera still does). In the notes, in place of the paragraph that starts "Both:"
and the one that starts "BACKGROUND AUDIO" (with these two the notes are 4,089 bytes, so take the third's room as well: 3,938 with
the shorter lines under "For room"):

```text
Both: iOS asks first, and the switch is off at every launch. They run only while an app on the Mac uses them, go only to that paired Mac, and Sill never saves them. The camera needs Sill in front. The microphone goes on after the user leaves Sill, always under a Live Activity that names the Mac and has Stop Microphone; swiping it away stops it. iOS shows its dot, and Sill's menu on the Mac names the device.
```

```text
BACKGROUND AUDIO: Picture in Picture (Device > Picture and Display, off by default), with the Mac's sound, and Share Microphone as above. The camera stops in the background. Files on their way finish in a continued processing task (iOS 26). Stay Connected in the Background uses only iOS's finite time (about 30 seconds).
```

What's New gains:

```text
Leave Sill, and what goes on goes with you: files finish on their way, your microphone stays on while an app on your Mac listens, and a card on your Lock Screen shows it. Turn Live Activities off, or choose which you want, in Settings › Connection and Security.
```

These replace the words that #725's own branch adds for 0.6.2's Picture in Picture line, which this version's notes no longer have.

**The first-time setup (#724, #726, #727) makes two of the reviewer's steps untrue**: Sill opens on the setup, not on the
list of Macs, and what appears first is the Virtual Desktop the setup offers first, not the Mac's own desktop. In the notes, steps 2
and 3 (3,908 bytes with the shorter step 4 under "For room"), and the demo video starts with the setup:

```text
2. Open Sill on the device. A short setup asks how to touch the Mac and which desktop to show: Continue through it, then allow Local Network.
3. Tap the Mac. Scan the code it shows, or tap Enter Code Instead. A Virtual Desktop appears; tap Desktop for the Mac's screen.
```

```text
New to Sill? A short setup asks how you want to use it. If you already use Sill, find it in Settings › About and Help.
```

**For room, with both** (3,944 bytes with every line here, so `{MAC-DOWNLOAD}` may be 70 characters long): step 4, the purpose
without its last sentence, "No account…" without two of its clauses, and the last list shorter. The whole block with everything in is
sill-handoff's `next/review-draft/blocks/notes-with-live-activities-and-setup.txt`.

```text
4. Try Apps, Desktop, Keyboard, Menus and Settings (gear). Tap to click, drag to scroll, touch and hold to right-click.
Sill is a general-purpose remote desktop for the user's own Mac. It shows the whole desktop or any window and sends touch, trackpad, keyboard and Apple Pencil input back. Every app runs on the Mac; the Apps list shows only apps already installed there.
No account, no purchases, no ads, no analytics. No external services: the app talks only to the user's own Mac over TLS 1.3, and Sill has no servers.
ALSO NEW: menus in Settings. A window the user picks comes to the Desktop (on by default). Color (HDR), Function Keys, Connection Test, Stats for Nerds, Even Motion.
```

**Widgets and the Control Center button (#697, #710), and the icon's menu (#707).** What's New gains these two. In section 4, "kept on the
device only" gains: for the widgets, in a folder that only Sill's two programs share, each paired Mac's ID, name and kind and
the names and pictures of a few of its apps; in Sill's own folder, unreadable while the device is locked, the titles of the
windows watched last. The names of up to four Macs go to iOS, for the menu of Sill's icon. None of it leaves the device, so the
answer stays the same.

```text
Widgets for your Home Screen and Lock Screen, and a button for Control Center: one tap opens Sill on your Mac, its Virtual Desktop, your last window or an app.
```

```text
Touch and hold Sill’s icon on the Home Screen to go straight to a Mac you paired.
```

**Around the camera on iPhones (#719)**, in place of What's New's sentence on iPhone Duo:

```text
On iPhone Duo, your Mac fills the closed cover. Around its camera, and around the Dynamic Island on iPhone with iOS 27.1 or later, Sill shows your Mac’s battery or a pattern.
```

**Native Touch (#720 gives it its switch; main has it hidden).** What's New gains:

```text
Touch Mode has a third choice, an experimental one: in Native Touch, apps on a Mac with macOS 27.3 or later feel your fingers as touches, so a pinch works inside them.
```

**Settings' search and Favorites (#676 to #681)**, in place of What's New's sentence on Settings:

```text
Settings is shorter. Quality, Resolution, Frame Rate and Full Screen come first, everything else is in menus below, and a search finds any setting. Favorites keeps the ones you use at the top.
```

**The languages (#701, #709, #711).** The product page lists the languages by itself, from the build; the page's own words stay
English until somebody translates them. What's New gains:

```text
Sill speaks Chinese, French, German, Japanese, Korean, Portuguese and Spanish. Much of it is a first draft: tell us what reads wrong, at support@getsill.app.
```

**What changes no block, only the reasons in this file:**
- How Sill last closed (#674): section 4 says "No … crash reporting". Sill then keeps, on the device, how it last closed by itself,
  with iOS's own crash report (MetricKit) cut to one line. The person can copy it, and one line goes into a paired Mac's own log.
  Nothing reaches the developer unless the person sends it, so "Data Not Collected" stays right.
- Post-quantum identities (#666): section 6's list gains ML-DSA signatures (CryptoKit). Still encryption within Apple's
  operating system, so the key stays NO.
- Pairing over the USB cable gets a switch, off by default (Noah, 2026-12-25; tabled, not built): then the description's "or over a
  USB cable" and the notes' last line need "if you turn that on".

## 6. Export compliance (encryption)

**The key is in the app.** `iOSClient/Info.plist` sets
`ITSAppUsesNonExemptEncryption` to NO (`<false/>`). That is correct with
Remote Access and without it. With the key, uploads skip the encryption
questions, TestFlight builds included. Don't also add the build setting
`INFOPLIST_KEY_ITSAppUsesNonExemptEncryption` to the project: use one, not
both.

- Every connection to the Mac is TLS 1.3 through Network.framework
  (`sec_protocol_options`, Sources/StreamProtocol/RemoteTLS.swift, which the
  device's `DeviceTLS` in iOSClient/StreamClient+Home.swift builds on), each
  end pinned to the other's key: away from home since Remote Access (PR #13,
  ba91136), and at home since pairing at home (PR #37). A Release build never
  opens a plain connection; only a Debug build still dials an older Sill for
  Mac's plain TCP door (`NWParameters(tls: nil, tcp: tcp)`,
  `DeviceTLS.plain`). The iOS app makes no HTTPS requests. Before Remote
  Access, the iOS app and StreamProtocol imported no CryptoKit, CommonCrypto
  or Security at all.
- Besides TLS: P-256 keys and ECDSA signatures (Security, CryptoKit), and
  HMAC-SHA256 and PBKDF2 for the pairing code (CryptoKit, CommonCrypto). All
  of it is encryption within Apple's operating system. Apple's reference,
  "Export compliance documentation for encryption", lists "Your app uses
  encryption limited to that within the Apple operating system" as needing no
  documentation in App Store Connect. So the key stays NO.
- Without the key, App Store Connect asks "What type of encryption algorithms
  does your app implement?" The answer is "None of the algorithms mentioned
  above". The other choices are for proprietary algorithms, or standard ones
  the app implements itself instead of Apple's.
- Look again only if Sill ever ships its own cipher code or a third-party
  crypto library.
- Apple adds that an app with exempt encryption "might" need a year-end
  self-classification report to the U.S. government. BIS's rule of March 29,
  2021 dropped that report for mass-market end items such as application
  software (mass-market components still file it). Since pairing at home that
  is about every build, not only one with Remote Access. Not legal advice.

## 7. App Review Information

| Field | Value |
|---|---|
| Sign-in required | Unchecked. There is no account. |
| Contact | Noah Saffer, a phone number starting with + and the country code, and an email you read (`support@getsill.app` or your own; App Review only) |
| Notes | The block below |
| Attachment | The screen recording (section 8) |

### Notes (4,000 bytes at most)

Plain ASCII on purpose, so every character is one byte.

```text
PURPOSE AND AUDIENCE
Sill is a general-purpose remote desktop for the user's own Mac. It shows the whole desktop or any window and sends touch, trackpad, keyboard and Apple Pencil input back. Every app runs on the Mac; the Apps list shows only apps already installed there. For people who own a Mac and an iPhone or iPad.

No account, no purchases, no ads, no analytics, no demo account needed. Same in every region. No external services: the app talks only to the user's own Mac over TLS 1.3, and Sill has no servers.

NO VPN FUNCTIONALITY: no Network Extension. "VPN" appears only because a user may reach their Mac through a VPN they already run.

WHAT YOU NEED
A Mac (macOS 14 or later) on the same Wi-Fi, with the free Sill for Mac {VERSION}: {MAC-DOWNLOAD} (Developer ID, notarized)

SET UP
1. Move Sill to Applications and open it. In its Settings > Permissions, allow Screen Recording (then Quit & Reopen) and Accessibility.
2. Open Sill on the device and allow Local Network. It finds the Mac with Bonjour (_sill._tcp).
3. Tap the Mac. Scan the code it shows, or tap Enter Code Instead. The desktop appears.
4. Try Apps (pick a window or open an app), Desktop, Keyboard, Menus and Settings (gear). Tap to click, drag to scroll, touch and hold to right-click. Hold the device upright for a trackpad and keys.

NEW IN {VERSION}. Everything in capitals below is off, or does nothing, until the user turns it on. "Device" is Sill's Settings on the device, while connected; "Mac" is Sill's Settings on the Mac.

CAMERA: scans the pairing code. New, Share Camera (beta): apps on the user's Mac can use this camera, as "Sill Camera".
Try: Mac > Streaming > Use iPhone and iPad cameras, and approve Sill Camera in System Settings. Device > Sound, Camera and Microphone > Share Camera. Choose Sill Camera in FaceTime on the Mac.

MICROPHONE: Share Microphone (beta), the same way.
Try: Mac > Streaming > Use iPhone and iPad microphones > Install. Device > Share Microphone. Choose Sill Microphone in FaceTime.

Both: iOS asks first. The switch is off at every launch. They run only while Sill is in front and an app on the Mac uses them, go only to that paired Mac, and Sill never saves them. While they run, iOS shows its green or orange dot, and Sill's menu on the Mac names the device.

FACE ID: unlocks the user's own locked Mac. The user may save that Mac's password in this device's Keychain: this device only, not synced, readable only with Face ID or Touch ID, no passcode fallback. After a tap and Face ID it goes over TLS to that paired Mac, which types it on its lock screen and does not keep it.
Try: Mac > Devices > Let devices unlock this Mac. Device > Connection and Security > Unlock. Lock the Mac, tap Unlock.

GAME CONTROLLERS (beta): a controller, or the on-screen Touch Controller, plays games on the Mac.
Try: Mac > Streaming > Use iPhone and iPad controllers. Device > Game Controllers.

FILES AND PHOTOS: Device > Files and Photos sends picked items to the Mac, gets files from it, or syncs one folder (Files > Sill). System pickers; the photo library is never read. Add-only Photos access saves photos the Mac sends.

RECORDING: Device > Recording saves the Mac's picture as a video in Files, after a countdown, with a red light and time. It does not record the device's screen or microphone.

BACKGROUND AUDIO is for Picture in Picture only (Device > Picture and Display, off by default), with the Mac's sound. Camera and microphone stop in the background. Stay Connected in the Background uses only iOS's finite time (about 30 seconds) and no background mode.

ALSO CHANGED: Settings has menus. A window the user picks comes to the Desktop shown and fills it (on by default). New in Settings: Color (HDR, off by default), Function Keys, Connection Test, Stats for Nerds, Even Motion.

MAC NOT LISTED? Use a USB-C cable.
VIDEO: the attached recording is from a physical device.
```

The next version's notes are 3,902 bytes, all ASCII, with the two placeholders in them. Written anew from
0.7.0's: a paragraph for each permission and each thing a reviewer may question, with how to try it, in
place of the longer PURPOSE, REGIONS, REGULATED and REMOTE ACCESS paragraphs, whose answers stay in short.
`{MAC-DOWNLOAD}` may be up to 112 characters long before the notes pass 4,000.

**Guideline 2.5.14** ("provide a clear visual and/or audible indication when recording … any use of the
device camera, microphone"). Sill's own microphone and camera signs were taken out on 2026-12-23 (Noah:
docs/steps/2026-12-23-row-toggles.md), so while the camera or the microphone runs, what shows is iOS's own
green or orange dot, seen with the status bar hidden in every pose of an iPhone Duo and not looked at on
another iPhone or an iPad. The guideline asks for an indication and does not say whose; no word of Apple's
was found that the system's dot is enough, nor a rejection because it was not. Consent is well covered: iOS
asks, both ends have a switch, and the device's is off at every launch. If App Review objects, the smallest
answer is a sign of Sill's own while either runs, wherever the row of keys is not on the screen.

The notes for 0.7.0 are 3,994 bytes with the block's last newline (3,993 without), all ASCII: 0.6.2's with
NEW IN 0.6.2 replaced by NEW IN 0.7 (with Sill for Mac 0.7.0): Start Recording (no microphone, no capture
of the device's screen), Send Files and Send Photos with the share sheet's document type (photos through the
system picker, no library access, and what the add-only Photos string is for: files from a Mac, which 0.7
cannot start), and App Icon; and WHAT YOU NEED asks for Sill for Mac 0.7.0, so the Mac release is
published on GitHub before the submission. Picture in Picture's line is gone for room (0.6.2 was approved
with it, and the audio background mode is unchanged). App Store Connect copies 0.6.2's notes into 0.7.0:
replace them with this block.

The notes for 0.6.2 were 3,988 bytes with the block's last newline (3,987 without), all ASCII: 0.6.1's with
NEW IN 0.6.1 replaced by NEW IN 0.6.2 (guideline 2.3.1(a)): Full Screen, Picture in Picture with what the
audio background mode is for (below: the line held since 0.6.1, shortened by nothing), and the Desktop
button's screens, which need Sill for Mac 0.6.2; the version label is left out for room. Nothing else
changed, and Sill for Mac 0.6.0 or later is still enough for WHAT YOU NEED. App Store Connect copies
0.6.1's notes into 0.6.2: replace them with this block.

The notes for 0.6.1 were 3,998 bytes with the block's last newline (3,997 without), all ASCII: 0.6.0's with
NEW IN 0.6.0 replaced by NEW IN 0.6.1 (guideline 2.3.1(a): what is new in this version, specifically),
the Duo's keyboard, the Pencil, the device staying awake, the VPN message, the waking click on the
Desktop's picture and the Mac's opt-in for another user's screen; nothing else changed, Sill for Mac
0.6.0 or later still enough for WHAT YOU NEED (the last two items named 0.6.1).

The notes for 0.6.0 were 3,993 bytes (local-only 3,819), all ASCII, as this file's measure counts them
(the block's last newline included). App Store Connect copies 0.5.1's notes into a new version: replace
them with this block. Against 0.5.1's they ask for Sill for Mac 0.6.0 (the clipboard, the sound and the
locked Mac are its), say Apple silicon or Intel (the Mac download is universal from 0.6.0), and add NEW
IN 0.6.0, with the sound's line (a beta feature, PR #94: "Beta" stays on the feature, never on the app,
guideline 2.2) and Mute. To make room: PURPOSE AND AUDIENCE loses "It lets people use their Mac from
their iPhone or iPad." and the repeat of "any Mac window, or the whole desktop"; REGIONS, NO VPN
FUNCTIONALITY, REMOTE ACCESS and VIDEO are shorter; REMOTE ACCESS loses 0.5.1's "It starts at a lower
quality for slower links."; WHAT TO TRY loses the three-finger line and "Apple Pencil works as a mouse."
(PURPOSE AND AUDIENCE names the Pencil). The answers to App Review's questions about 0.5 (purpose and
audience, accounts, external services, regions, no VPN functionality) stay.

In 0.6.2's notes (held for it since 0.6.1): Picture in Picture (issue #291) puts the audio background mode in the
binary (`UIBackgroundModes` `audio`, Xcode's "Audio, AirPlay, and Picture in Picture"), which App Review
sees; guideline 2.5.4 allows background services only for their intended purposes, and Apple's own
pages make Picture in Picture one of this mode's (Configuring background execution modes; the
AVPictureInPictureController reference requires it). One developer reported a 2.5.4 rejection for an app
that declared the mode for AirPlay and Picture in Picture (Apple Developer Forums 671406, unanswered), so
0.6.2's notes say what the mode is for, in their NEW IN list (330 bytes, ASCII):

```text
- Picture in Picture (Settings > This iPad, off by default): leaving the app floats the Mac's live picture in iOS's Picture in Picture window, with the Mac's sound if Send Audio is on. The audio background mode is declared for this alone; nothing plays in the background otherwise. To try: turn it on, stream a window, swipe home.
```

The first version with Sill's Live Activities (docs/live-activities-plan.md) changes the last two sentences of that line: the
microphone uses the audio mode too. Its notes say instead, in place of "The audio background mode is declared for this
alone; nothing plays in the background otherwise.":

```text
The audio background mode is declared for this and for Share Microphone (Settings > Sound, Camera and Microphone, off at every launch): while the user shares the microphone and an app on their Mac uses it, it keeps recording after they leave the app, always under a Live Activity that names the Mac and has a Stop Microphone button. Swiping that away stops it. Live Activities can be turned off in Settings > Connection and Security.
- Files the user sends or gets finish in the background with a continued processing task (BGContinuedProcessingTask, iOS 26), started by their tap.
```

Since 0.7.1 Stay Connected in the Background (Settings > Connection and Security) is on by default (Noah,
2026-12-22). The next version's notes say it in one sentence, and the line above stays true: it asks iOS once for time as the
app leaves with a session (`beginBackgroundTask`, about 30 seconds at most, no background mode), the Mac's sound stops
as the app leaves, and the session is closed when the time ends. If App Review asks:

```text
- Stay Connected in the Background (Settings > Connection and Security, on by default): when the user leaves the app with a session open, the app asks iOS for the usual finite background time (beginBackgroundTask) so a short trip to another app returns to the same window. The session closes when that time ends. No background mode is used and no audio plays.
```

Nothing else about it changes App Store Connect: no new privacy manifest entry (it uses no
required-reason API beyond UserDefaults and `systemUptime`, declared already), nothing new collected
(App Privacy, section 4), no new data sent (site/privacy.html lists what goes between the devices and
the Mac; Picture in Picture sends nothing new, it keeps the same connection running), no entitlement
(the playback variant needs none; the video-call one, not used, is for calls).

## 8. Demo video

For the next version the attachment has to be filmed again: Settings looks different, and the notes speak
of things the earlier recording does not show. On a physical device: launch, pairing with the camera, a
window, Settings and its menus; then Share Camera with Sill Camera chosen in FaceTime on the Mac and iOS's
green dot in view; Share Microphone and the orange dot; a locked Mac unlocked with Face ID; a controller or
the Touch Controller in a game; a file from the Mac.

For 0.5, App Review asked for a screen recording captured on a physical
device running the latest OS, starting at the app's launch: that is the
attachment (pairing, streaming a window, input, menus, Settings). If App Review
asks to see the Mac as well, film the Mac and the device together with a
camera:

- A phone on a tripod, landscape, 1080p. The Mac's screen and the device
  together in frame and readable. Close enough to read the Mac's menu bar.
- One continuous take per shot, trimmed only. No music, no effects. Short
  captions are fine.
- About 3 to 4 minutes. Export H.264 MP4 and attach it under App Review
  Information. Not the sizzle reel: it is simulator footage with title cards.
- Do Not Disturb on the Mac and the device. Nothing from the privacy list in
  section 9 on either screen, or on the desk.

| # | Shot | What must be visible |
|---|---|---|
| 1 | The Mac and an iPad side by side | Both screens on, Sill not yet installed |
| 2 | Download Sill for Mac from the download page, move it to Applications, open it | The page, the file, Sill opening its Settings on Permissions |
| 3 | Screen Recording: Allow…, the switch in System Settings, Quit & Reopen | The System Settings switch turning on |
| 4 | Accessibility: Allow…, the switch; the pane says "You're all set." | Both permissions allowed |
| 5 | Open Sill on the iPad, Allow Local Network, the Mac appears ("Not paired"), tap it: the Mac's pairing window comes up, the iPad's camera reads its code | The Mac found without typing anything; the code scanned once; the Mac's desktop on the iPad |
| 6 | Apps, pick Notes (a note written for the shoot); then Menus, Format, and a style for a line | The same window on both screens; the style chosen on the iPad applied on the Mac |
| 7 | Touch: tap to click, drag to scroll, touch and hold for a right-click menu; Apple Pencil moving the pointer, with hover if the iPad supports it | Each action landing on the Mac at the same moment |
| 8 | Keyboard: type a sentence into the note | The letters appearing on the Mac too |
| 9 | Turn the iPad upright: the laptop layout; move the pointer with the trackpad, click, two-finger scroll; three fingers up for Mission Control and down again; switch windows from a thumbnail; touch and hold one for its window buttons | The trackpad driving the Mac's pointer; Mission Control opening and closing on the Mac |
| 10 | Settings (the gear): change Quality, show the same value in the Sill menu on the Mac, then Disconnect | The panel and the Mac's menu agreeing; the iPad back on "Connect to a Mac" |
| 11 | Only for a build with Remote Access: the iPad, paired in shot 5, connected at home; Remote Access… in the Sill menu, turned on while it is connected (its Settings panel then says how it reaches the Mac away from home); then the iPad on cellular or a hotspot with the VPN on, connecting and streaming | The stream with the iPad off the Mac's network, with no second pairing |
| 12 | The same Mac on an iPhone: pair it (tap the Mac, scan the code), pick a window, type a word | The app on iPhone too |

Optional, if time allows: an iPad on a USB-C cable (the row says "Wired"; an
iPad not yet paired pairs by itself there, and the Mac shows a notice with
Remove), and Direct Wireless Connection with Search Nearby when the iPad has no
shared network.

## 9. Screenshots

### Required sets

Read from Apple's page on 2026-12-24 ("Screenshot specifications", in Sources). Up to ten per size, at least
one, JPEG or PNG, **no alpha channel**.

| Set | Accepted sizes | Asked for |
|---|---|---|
| iPhone with Dynamic Island, large (6.9") | 1320 × 2868, 1290 × 2796 or 1260 × 2736, and each on its side | The set Sill gives. "You only need to provide screenshots for the highest required resolution"; Apple scales them down |
| iPhone with Dynamic Island, medium | 1206 × 2622 or 1179 × 2556, and each on its side | Named as the required iPhone size ("At least one screenshot"), though the same page takes a larger set scaled down. 0.7.0 was accepted without one of its own as far as this file knows: have one ready |
| iPad 13" | 2064 × 2752 or 2048 × 2732, and each on its side | Required for an app that runs on iPad |
| iPhone Duo, outer display | 1398 × 2034, 2034 × 1398 | Optional now, required from April 2027 for apps built with the iOS 27.1 SDK or later. With them the product page shows an iPhone Duo badge |
| iPhone Duo, inner display | 2007 × 2853, 2853 × 2007 | As the outer display |

Screenshots can only change with a new version once one is approved.

### Which screens

Six per set in the listing with 0.5.1, the app in use first (2.3.3), each
with its caption drawn in:

| # | iPhone | iPad |
|---|---|---|
| 1 | Your Mac, in your hand. | Your Mac, on your iPad. |
| 2 | Launch any Mac app. | Laptop mode. |
| 3 | Every window, one tap away. | Sharp and smooth. |
| 4 | Laptop mode. | Pair once. Private always. |
| 5 | Sharp and smooth. | Launch any Mac app. |
| 6 | Pair once. Private always. | Every window, one tap away. |

The first plan, five per set, before the captions:

| # | iPhone 6.9" | iPad 13" |
|---|---|---|
| 1 | Laptop layout, portrait: a Notes window on top, the key row and trackpad below | A window streaming, landscape: Notes with sample text, the bar with thumbnails |
| 2 | A window streaming, landscape: Weather for a city that isn't home | The Apps drawer open, landscape: "Open now", "All apps", the search field |
| 3 | The Apps drawer open | The Settings panel open, landscape: Quality, Resolution, Frame Rate |
| 4 | The Settings panel open | Laptop layout, portrait: the trackpad and the key row |
| 5 | The connect screen, portrait, with the Mac listed | The connect screen with the Mac listed |

For 0.7.0 (Noah, 2026-12-08): "Sharp and smooth" is deleted from both sets, since it shows the settings
panel that Settings' whole-screen page replaced (#393), and nothing is retaken, so each set has five:
iPhone 1, 2, 3, 4 and 6, iPad 1, 2, 4, 5 and 6 of the table above, in that order. "Pair once. Private
always." still shows the connect list, which is one tap away from the tiles. README's table drops the same
picture (`design/screenshots/ipad-3.jpg` stays, for its raw URL).

For the next version (Noah, 2026-12-24: "I agree, we should do new duo screenshot showing all the
different orientations", mockups first): every set is taken again. The pictures in the listing were
composed on 2026-10-09 for 0.5.1; since then the row of keys, the Apps list, the connect screen and the
Duo's cover changed. They also show the Mac's real name and other companies' apps, which "What may appear
in the picture" below rules out.

### How to capture them

Use the real app in the simulator, connected to Sill.app on this Mac. The
simulator's Bonjour browsing runs in the Mac's own mDNSResponder, so the app in
the simulator finds Sill.app exactly as a device on the network would. The
layout harness (`-SillLayout` and the other `-Sill…` launch arguments) draws a
fake screen with a black picture: it is for checking layouts, not for App Store
screenshots.

1. Stage the Mac with the privacy list below, and disconnect every other
   device. The Mac streams one picture to every connected device, so a pick in
   the simulator also changes what the iPad shows.
2. Build the version you submit, Release, for the simulator:

   ```sh
   cd ~/Downloads/winstream   # the checkout you submit from
   xcodebuild -project iOSClient/Sill.xcodeproj -scheme Sill -configuration Release \
     -destination 'generic/platform=iOS Simulator' -derivedDataPath ~/Desktop/sill-shots/build \
     ARCHS=arm64 CODE_SIGNING_ALLOWED=NO build
   APP=~/Desktop/sill-shots/build/Build/Products/Release-iphonesimulator/Sill.app
   ```

3. Boot the simulator, give it a clean status bar, install and launch:

   ```sh
   SIM="iPhone 18 Pro Max"      # later: SIM="iPad Pro 13-inch (M5)"
   xcrun simctl boot "$SIM"; open -a Simulator
   xcrun simctl status_bar "$SIM" override --time 9:41 --dataNetwork wifi --wifiMode active \
     --wifiBars 3 --cellularMode notSupported --batteryState discharging --batteryLevel 100
   xcrun simctl install "$SIM" "$APP"
   xcrun simctl launch "$SIM" me.saffer.sill
   ```

4. Pair the simulator once. It runs on this Mac, and Sill for Mac never opens
   its pairing window for a device on the Mac itself, so choose Pair iPhone or
   iPad… in the Sill menu first, then click the Mac's row in Simulator, click
   Enter Code Instead in the card that opens (the simulator has no camera) and
   type the 12 digits the Mac's window shows; the Mac's desktop then appears.
   Set up each screen with the mouse.
   Device › Rotate Left (⌘←) turns it to landscape. I/O › Keyboard › Toggle
   Software Keyboard (⌘K) shows the on-screen keyboard. On a fresh install the
   first-run tour dims the screen about a second after the Mac's picture shows,
   unless something is touched: click the picture at once to go without it, or
   take the tour once, before the screenshots.
5. Capture each one and turn it into a JPEG without alpha:

   ```sh
   cd ~/Desktop/sill-shots
   xcrun simctl io "$SIM" screenshot --mask=ignored raw.png
   sips -s format jpeg -s formatOptions best raw.png --out iphone-1-laptop.jpg
   sips -g pixelWidth -g pixelHeight -g hasAlpha iphone-1-laptop.jpg
   ```

   The simulator's PNG has an alpha channel (it did with and without
   `--mask=ignored`), which App Store Connect refuses; the JPEG has none. A
   landscape shot must read 2868 × 1320 (iPhone) or 2752 × 2064 (iPad). If one
   comes out upright with the picture on its side, turn it with `sips -r 90` or
   `sips -r 270`, whichever puts it right.
6. Afterwards: `xcrun simctl status_bar "$SIM" clear`, quit Sill in the
   simulator so it stops streaming, and remove the simulator in Sill's
   Settings › Devices on the Mac.

Good to know:

- The connect row's link word and the Settings panel's readout show what the
  simulator sees, not what a device would. The row said "Wired" on 2026-09-25
  because the Mac's cable link to the iPad was up. Both are real UI.
- Never `simctl io … recordVideo` while Sill.app streams. The simulator's
  recorder takes the Mac's video encoder at a higher priority and starves
  Sill's stream. Screenshots are fine.
- The simulator has no Apple Pencil hover. Leave Pencil to the demo video.

### What may appear in the picture

Everything in the stream is Noah's Mac. Stage it like a set.

Never in frame:

- The Mac's name if it holds yours. The connect screen and the Settings panel
  show it ("Noah's MacBook Pro" today). For the shoot, rename the Mac (Sill's
  Settings › General › Change It in Sharing Settings…), for example to
  "MacBook Pro", quit and reopen Sill.app so Bonjour carries the new name, and
  change it back after.
- Mail, Messages, Photos, Contacts, and Calendar or Reminders with real items.
- A browser with your tabs, bookmarks, history or accounts.
- Password managers, Terminal (your user name is in the prompt), code editors
  with private code, and Finder windows with your files or your home folder.
- Tailscale and other VPN menus or admin pages (they show tailnet names and
  addresses), Sill's log (device names and addresses), and System Settings
  panes that show your Apple Account.
- Notifications: turn on Do Not Disturb on the Mac and on the device.
- Wi-Fi network names, your location (Weather's "My Location", Maps), desktop
  files, and a wallpaper with people or your home.
- Other companies' apps and logos (VS Code, Blender, Chrome and the like).
  You need the rights to what a screenshot shows (2.3.9).

Safe:

- Weather for a well-known city that isn't home.
- Clock: world clocks for a few big cities, a timer.
- Notes with sample text written for the shoot, such as a packing list or a
  recipe, with fictional names only.
- Calculator, and TextEdit with sample text.

## 10. Checked for this file

- Limits, measured on the blocks in this file by a script: name 4 characters;
  fallback 23; subtitle 27 of 30; promotional text 164 of 170;
  description 2,060 (local-only 2,005) of 4,000 characters; keywords
  95 bytes (local-only 97) of 100, each
  keyword at least three characters, no spaces, no repeats; review notes
  3,553 bytes (local-only 2,845) of 4,000, all ASCII;
  What's New 260 and 226 characters.
- Again on 2026-09-27, after the tour (PR #35), the menus (PR #36) and the
  Mac's pointer (PR #31) joined the description and the review notes, with
  another script (it reads the blocks as 0.3.1 had them 3 to 6 lower than
  the counts above: description 2,056, review notes 3,550; keywords and
  What's New the same): description 2,332 (local-only 2,176) of 4,000
  characters; review notes 3,926 bytes (local-only 3,219) of 4,000, all
  ASCII; the rest unchanged.
- With pairing at home (PR #37) and the gestures (PR #38), for the release of
  Sill for Mac 0.4.0 with build 0.5 (2), the same script: description 2,437
  (local-only 2,382) of 4,000 characters; review notes 3,948
  bytes (local-only 3,592) of 4,000, all ASCII, after they lost the
  Mac menu's agreeing values, a clause on encryption in WHAT SILL IS and
  REMOTE ACCESS, the pairing that REMOTE ACCESS no longer needs and a sentence
  of IF THE MAC DOES NOT APPEAR, and gained the three-finger gestures and the
  rule that Remote Access is turned on while the paired device is connected
  (a device learns the Mac's addresses only from a session with Remote Access
  on); the rest unchanged.
- For 0.5.1 (4) with Sill for Mac 0.5.1, PR #39's away from home, PR #46 and
  the iPhone Duo text, the same script: description 2,792 (local-only 2,571)
  of 4,000 characters; review notes 3,995 bytes (local-only 3,592) of 4,000,
  all ASCII; What's New 753 and 358 characters; the rest unchanged.
- After the launch review (2026-10-11), with the open-source bullet in the
  description and App Store Connect's notes in section 7, the same way:
  description 2,872 (local-only 2,651) of 4,000 characters; review notes
  3,952 bytes (local-only 3,709) of 4,000, all ASCII; the rest unchanged.
- With a hardware keyboard and trackpad (#67, #68; the bullet that starts
  "Type with the on-screen keyboard" and the next version's What's New), the
  same way: description 2,899 (local-only 2,678) of 4,000 characters; the next
  What's New 138 characters; the rest unchanged. With the words that wait for
  a device (Esc, and scrolling with a trackpad or a mouse): 2,963 (local-only
  2,742) and 247.
- With those words in (2026-10-15, after Noah's Universal Control test), the
  description block as it stands here, Larger Picture's sentence included:
  3,044 characters; its keyboard paragraph of the next What's New 247.
- With the sound (PR #94, a beta feature, 2026-10-20), the blocks as the next version would have
  them: the description with its sound bullet and without "Sill doesn’t play sound from your Mac."
  3,174 characters (3,044 now, and 3,003 without that line while the bullet waits, each without
  the block's last newline); the next What's New's sound paragraph 303 characters (the draft
  1,101); the review notes with their WHAT TO TRY line and without "It lets people use their Mac
  from their iPhone or iPad." 3,995 bytes with the block's last newline, 3,994 without (local-only
  3,752), of 4,000, all ASCII. "Beta" is on the feature, never on the app (guideline 2.2).
- With Reverse Scrolling (PR #159, 2026-10-20), a paragraph of 219 characters
  in the next What's New: the draft 1,017 characters; the rest unchanged. With
  the sound's paragraph too (#159 merged into PR #94's branch, 2026-10-26),
  the draft 1,322 characters.
- With other languages and dictation (PR #147, merged with main after #159,
  2026-10-26), its paragraph of 247 characters in the next What's New: the
  draft 1,266 characters; the rest unchanged. With the sound's paragraph too
  (main at 74d099c, #94, merged into PR #147's branch, 2026-10-27), the
  draft 1,571 characters, the languages' paragraph before the sound's.
- With tiles the connect screen's default (2026-10-27, after PR #117): the
  description's Get started bullet says "Your Mac shows up." (no longer "in
  the list"), 3,032 characters (3,044 before); the next What's New gains the
  tiles' paragraph, 232 characters, before the sound's: the draft 1,805
  characters; the rest unchanged.
- With the sound's two switches in the device's Settings panel (Noah, 2026-10-27: Send Audio set
  from a device for every device, Mute for each device, no Sound button), the sound's bullet 207
  characters ("on unless you turn off", since #236) and the description with it 3,211 (without the line "Sill doesn’t play sound from
  your Mac."); the next What's New's sound paragraph 363, the draft 1,631; the review notes
  unchanged (their WHAT TO TRY line names the Sill menu, which still turns it on).
- With Send Audio on by default on the Mac (2026-10-27, PR #236) the What's New's sound paragraph
  says it turns it off and on; the counts above were each taken on its own branch and are read again
  at the next release (docs/release-checklist.md).
- With Aa's Off and Aa dimmed over the Desktop (PR #181, issue #179; Noah, 2026-10-29), a paragraph
  of 371 characters at the end of the next What's New (its review, 2026-10-29: the instant return
  needs Sill for Mac from this release, an earlier one only stops the resizing): the draft 2,258
  characters, without the block's last newline, with main at 150479b5 merged in; the rest unchanged.
- With the thumbnail hold (PR #248, issue #113; Noah, 2026-10-29: 0.5 s unless changed, 0.2 to 2 s in
  Settings), a paragraph of 225 characters in the next What's New, after Reverse Scrolling's: the
  draft 2,112 characters (1,885 before); the rest unchanged.
- With paste right away (2026-10-29, PR #242: Paste in Sill also presses ⌘V on the Mac, unless Paste
  on ‹Mac› Right Away is off), the description's clipboard bullet for the next version says the text
  goes where the Mac's cursor is, 231 characters (222 before); the next What's New gains the
  clipboard's paragraph, 289 characters, before the sound's (the clipboard had none, though it ships
  with that version): the draft 2,176 characters (1,885 on main at 35a9c47); the rest unchanged.
- With the tour once more (branch `tour-0-6`, tour version 2; Noah, 2026-10-31), measured by a script
  on the blocks, each without its last newline: the pinch's paragraph (226 characters) moved from
  0.5.1's What's New, which App Store Connect showed for 0.5.1 without it (981 characters on main at
  e4d30349, 753 now, as it was measured for 0.5.1), into the next version's draft, after Reverse
  Scrolling's; the tour's paragraph (158) at the draft's end; the draft 3,164 characters of 4,000
  (2,776 on main at e4d30349). The description's clipboard bullet for the next version lost "Copies a
  password manager marks as concealed stay on your Mac." (untrue since 2026-10-29, when they began
  to go like any other copy): 168 characters (231). The description block itself, 3,032, and the
  review notes unchanged. Its "The first time, a short tour shows you the controls." stays true.
- For 0.6.0 (1276), as entered in App Store Connect on 2026-11-02 and as this file now holds the
  blocks, measured by a script on each block without its last newline: description 3,350 (local-only
  3,129) of 4,000 characters (the 0.5.1-era block before it, 3,032, was 3,014 once D1 took "Apple
  silicon and " out of its Mac sentence, 18 characters; then the clipboard's and the sound's bullets
  in and the "no sound" line out); What's New 3,395 of 4,000 characters; review notes 3,993 bytes
  with the block's last newline (local-only 3,819), 3,992 without, of 4,000, all ASCII (D6's block
  with NEW IN 0.6.0, after D1's "Apple silicon or Intel"); promotional text, keywords and subtitle
  unchanged (164, 95, 27).
- For 0.6.1, measured by a script on each block without its last newline: What's New 1,544 of 4,000
  characters; review notes 3,997 bytes (3,998 with the block's last newline) of 4,000, all ASCII;
  the description, promotional text, keywords and subtitle unchanged from 0.6.0 (3,350, 164, 95, 27).
- The encryption key, now in `iOSClient/Info.plist`: Release builds of this
  branch for the simulator and for a device each have
  `"ITSAppUsesNonExemptEncryption" => false` in the built Sill.app's
  Info.plist, with the privacy manifest beside it. The device binary linked
  neither Security nor CryptoKit, and its one TLS-named symbol was
  `NWParameters(tls:tcp:)`, called with `tls: nil`. Only the known
  StreamClient capture warning. With main's Remote Access merged in (ba91136),
  the Release simulator and Debug device builds still have the key and the
  manifest; the binary now links Security and CryptoKit, Apple's, and no
  library of Sill's own (`otool -L`: only /System/Library and /usr/lib).
- The capture path: that Release build on the iPhone 18 Pro Max simulator
  listed the real Sill.app on this Mac within 10 seconds, with no connection
  made. `simctl io … screenshot` gave 1320 × 2868; the PNG had an alpha channel
  with and without `--mask=ignored`, and `sips -s format jpeg -s formatOptions
  best` removed it. The `status_bar override` above gave 9:41, Wi-Fi and a full
  white battery. The simulator was shut down and the app removed afterwards.
  Not tried: rotated captures, the iPad simulator (in use by other work; its
  2064 × 2752 size is from its device profile) and a connected stream (it
  would have streamed from Noah's Sill.app while he used it).
- Main (76366e8): no TLS, no crypto import and no web address in the iOS app
  or StreamProtocol. The remote-access branch (cb0ec55, merged into main as
  ba91136): TLS 1.3, Security, CryptoKit and CommonCrypto, all Apple's, and no
  `URLSession` or web address.
- The UI names in the review notes and the shot list match the code: the
  connect screen, the bars (Apps, Keyboard, Desktop, Settings), the panel, the
  Mac's Permissions pane and menu, and on remote-access "Add a Mac…",
  "Remote Access…", "Pair iPhone or iPad…" and "Enter Code Instead".
- No em-dashes in this file; its only email address is support@getsill.app.
- Pairing at home (PR #37, 2026-09-27): the description, the review notes,
  the export compliance, the privacy answers, the demo video and the
  screenshot steps describe it, since every connection at home is TLS with
  pairing from then on and a Release build never connects to an older Sill for
  Mac. The names in them match the code: "Not paired" (the row), "Enter Code
  Instead" (the home card, as Add a Mac…'s), "Pair iPhone or iPad…" and
  Settings › Devices (the Mac), and an ask from the Mac itself (the simulator)
  gets no window by itself (`DoorPolicy.ask`).

- For the next version (2026-12-24), measured by a script on each block without its last newline, with the
  placeholders as they stand: description 3,944 of 4,000 characters; What's New 2,388; review notes
  3,902 bytes of 4,000, all ASCII; keywords 97 bytes of 100; promotional text 164, unchanged. Each claim
  read against the code at c325b0cff, and on 2026-12-26 at 8ac07f8d3 (HDR's words are of that day). Not tried by Noah on a device as of that day, though in the texts:
  controllers since their repair, a wrong password at the unlock, Fill the Picture, Keyboard for Text
  Fields, Function Keys, and any of it on an iPad or another iPhone than the Duo.

## Sources

Read on 2026-12-24: [Screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/)
and [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) 2.3.1(a), 2.5.4, 2.5.14, 4.2.7 and 5.1.1.

Apple pages as fetched on 2026-09-25 for the App Store audit (kept in the
session scratchpad under `appstore/rules/`):

- App Review Guidelines (last updated June 8, 2026): 1.5, 2.1(a), 2.3.1(a),
  2.3.3, 2.3.4, 2.3.7, 2.3.9, 4.2.7, 5.1.1(i), 5.2.1.
- App Store Connect Help: App information; Platform version information;
  Screenshot specifications; Upload app previews and screenshots; Age ratings
  values and definitions; Set an app age rating; Manage app privacy; Overview
  of export compliance; Export compliance documentation for encryption;
  Manage European Union Digital Services Act trader requirements.
- App privacy details on the App Store (the definition of "collect").
- Documentation: ITSAppUsesNonExemptEncryption; Complying with encryption
  export regulations.
- [Apple Developer Forums thread 810791](https://developer.apple.com/forums/thread/810791),
  "Tips from App Review" (the video).

Looked up for this file on 2026-09-25:

- [Export compliance documentation for encryption](https://developer.apple.com/help/app-store-connect/reference/app-information/export-compliance-documentation-for-encryption)
  (Apple): the three kinds of encryption and the documents each needs.
- The questionnaire's wording as developers quote it:
  [FlutterFlow community](https://community.flutterflow.io/integrations/post/what-type-of-encryption-algorithms-does-your-app-implement-qKlOtGBHI00ivbq),
  [Garmin developer forum](https://forums.garmin.com/developer/connect-iq/f/discussion/326979/how-to-answer-encryption-question-on-apple-app-store-submission).
- The BIS rule of March 29, 2021, as summarized by
  [Venable](https://www.venable.com/insights/publications/2021/03/export-administration-rules-are-revised-to-elim)
  and [Wilson Sonsini](https://www.wsgr.com/en/insights/us-department-of-commerces-bureau-of-industry-and-security-relaxes-several-classification-and-reporting-requirements-for-encryption-items.html).
