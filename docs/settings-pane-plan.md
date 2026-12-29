# Settings as a whole-screen pane on iPhone and iPad

2026-11-18, branch `settings-pane` from main at 8dbbb50 (#387, 0.6.3). Device only: no wire change,
nothing on the Mac, nothing new stored.

Noah, 2026-11-18: "Anything that it would make sense to add a toggle to you should add a toggle, also author
a change to make the settings menu a full pane instead of a floating window". Asked which shape, he chose:
"Whole screen everywhere: Settings covers the stream completely on every device, with Done to go back, like
a settings page." The same day he asked for six features (a Virtual Desktop, microphone and camera
passthrough, recording, files and photos, privacy mode), each with switches of its own: the pane is built
for many more rows, and none of theirs is added here.

## What it is

Settings is a page over the whole stream screen, on every device and in every layout: an iPad either way
round and in its narrow windows, an iPhone upright and on its side, the iPhone Duo's cover and its inner
display in every pose. It opens from the same gear button and closes with Done. Its rows are the Settings
panel's rows, the same views in one place (`HostSettingsPanel`), unchanged in meaning and in order.

- **In the view hierarchy, not a presentation.** As the panel, the tour and the pairing overlay are: a
  sheet or a full-screen cover would escape the harness's fake screen, adapts by size classes the Duo does
  not settle, and knows nothing of the fold. The pane is a sibling over the stream screen's layouts, under
  the tour and the pairing overlay (which close it before they open). Its background, the bars' colour,
  runs under the status bar and into the side insets; its content stays in the safe area and above the
  home indicator.
- **Its two parts** are the places for rows (`SettingsPane.Layout`, pure, `Tests/checks/settings-pane`):
  - the Mac's: the header (the Mac's name, a page's title now, with the readout and its route, "On the
    virtual display", the remote route and round trip, the away line, a locked Mac's line, and Done), the
    callouts (the encoder, a refused change, the link's callout and its button, the slow link), Quality,
    Resolution and Frame Rate, Full Screen and Shake to Show Controls (after Frame Rate, Noah 2026-11-12),
    Prioritize Encoding Speed, Virtual Display, Send Audio with Mute, Direct Wireless Connection, the
    SillHost note, Away from home; then Disconnect;
  - this device's: This iPad (This iPhone) and its switches, Take the Tour, the version.
- **Arranged by the screen and the fold** (the rule is `SettingsPane.Layout`'s):
  - *Two pages side by side* on a large screen on its side, since 2026-12-25: "Two pages" at the end of this plan.
    What follows about an iPad on its side, the Duo open flat on its side and the book pose is what they had until then.
  - *One column* on every screen without a fold to keep to (Noah, 2026-11-23: "Settings should not be 2
    columns, please make it 1 column"): an iPhone upright and on its side, an iPad either way round and in
    its narrow windows, the Duo's cover either way, its inner display open flat either way, and since 2026-12-25 its laptop pose. The header
    pinned at the top, both parts in one scroll view (the Mac's, then this device's), Disconnect under them,
    as the panel had them. The column is at most 600 pt wide, centred, 16 pt from the safe area; the scroll
    view spans the whole screen with the column inside it, out to the screen's edges (on an iPhone on its
    side through the strips beside its sensor housing, on the Duo's cover through its camera's), so a drag
    anywhere on the pane scrolls the rows (Noah, the same day, of the first build with one column: "on iPad
    in landscape, you have to touch the middle 3rd of the display to scroll instead of anywhere on the
    screen"; that build's scroll view was the column's 600 pt, of an iPad mini's 1,133). The header and
    Disconnect keep to the column. Until that day a screen with room for two columns (sideways from 652 pt,
    upright from 732: every iPhone on its side, an iPad either way round, the Duo open flat sideways) had the
    two parts side by side, the Mac's in the leading column; Noah tried that on his iPad mini and his iPhone
    15 Pro and asked for one column.
  - *The book pose* (the Duo's inner display sideways, half-folded): a column on each page, centred there,
    16 pt from the page's edges, the Mac's part on the leading page and this device's on the trailing one,
    each page's scroll view across the page from the screen's edge to the fold's band; the band between them
    holds nothing (the header's words stay on the leading page, Done is on the trailing one). One centred
    column would lie across the fold, so each page keeps its column: the alternative this plan gave ("one
    centred column everywhere but the book pose"). Whether the book pose should change too is open (decision
    7). A fold whose pages could not hold a column of 300 pt (no device has one: the Duo's hold 423.5) is not
    kept to.
  - *The laptop pose* (upright, half-folded): one column, as open flat upright, to the point: one list over the
    whole screen, the rows running across the fold as they scroll, Disconnect at the screen's foot (Noah,
    2026-12-25: "in laptop mode for some reason you have two lists, one on each half that is independently
    scrollable instead of just one list that scrolls the entire screen"). Bending the display with Settings open
    moves no row. Until that day it was two pages, by this plan's own rule that nothing lies on the fold: the
    Mac's part above it with Disconnect at that page's foot, this device's below, each scrolling on its own.
  - Right to left (Arabic, Hebrew): the Mac's part is on the leading side, the right, Done on the left; a
    fold's pages are the right page and the left one.
- **Disconnect** ends the Mac's part, as the panel had it: in one column after both parts, right under the
  rows while they all fit without scrolling and pinned under their scroll view where they do not; on the
  book pose's leading page the same way under the Mac's rows. In reach
  either way.
- **Scrolling**: the rows scroll (in one column both parts together; around the fold each part on its own)
  and bounce only when they do not fit. Each scroll view spans its page, the whole screen in one column, out
  to the screen's edges through the safe area beside it (the pane is laid out in the safe area and each
  scroll view reaches past it, `ignoresSafeArea`, as far as the pane's own reader says the safe area goes),
  and the rows keep to their column inside it (`SettingsPane.Layout`'s `macScroll` and `deviceScroll`; the
  column is the scroll view's content margins, so the rows are laid out at its width as before), so a drag
  beside them scrolls them as a drag on them does; a tap there does nothing. Their edges fade over 12 pt
  where rows go out of sight under the header or Disconnect (the panel cut them sharply); the fade runs the scroll view's width, which holds nothing
  beside the column, so it reads as before, and it is their only edge: iOS 26's own scroll edge effect is
  off every edge of them (`SettingsPane.Layout.systemEdgeEffectHidden`; left on, it blurred all but the last
  rows of the 13-inch iPad's sideways harness photos, 2026-11-24). Full Screen's footnote breaks "them back."
  onto a second line in a 600 pt column (every iPad, the Duo, an iPhone on its side): its words need a little
  more than the 572 pt the column leaves them. The scroll indicator is the scroll view's, so it sits at the
  scroll view's trailing edge: the screen's in one column (on an iPad on its side 388 pt beyond the rows of a
  13-inch), the page's around the fold (beside the band on the book pose's leading page), as in iOS's own
  Settings, whose lists run the screen's width while their rows keep a readable one. It flashes as the pane
  opens and shows while the rows move; by an iPhone's sensor housing its exact place is iOS's (no photo shows
  it: a still is taken after the flash).
- **For the rows to come**: a feature of the Mac (Virtual Desktop, privacy mode) adds its group to the Mac's
  part, a feature of this device (microphone and camera passthrough, recording, files and photos) to this
  device's: a group is a `Rows` with its `Footnote`, and a group that begins a topic of its own carries a
  header the way Away from home and This iPad do. The rows scroll, so neither part runs out of room.
- **Large type**: the parts' rows grow with Dynamic Type to the third accessibility size (the panel stopped
  at xxLarge for want of room; a whole screen has it, and every row stacks its control under its words when
  the words need the width); the pinned header and Disconnect stay at most at xxLarge, so on a phone on its
  side they never take the screen from the rows.
- **Light and dark**: the app is dark in both appearances (ContentView's `.preferredColorScheme(.dark)`),
  and so is the pane; its colours are the panel's (`Palette`).

## Opening and closing

- Opening (the gear in every bar, as before): the drawer, a thumbnail's lights and the Aa ruler go, the
  person's keyboard goes down (and comes back when they close it), and the pane comes up from the bottom
  edge, a full-screen page's motion (0.45 s, 0.35 s until 2026-12-24; a fade under Reduce Motion).
- Closing (`SettingsPane.Close`): Done, Esc, ⌘. and VoiceOver's escape gesture, as before: back to the stream
  screen, the keyboard back if the pane took it down, and VoiceOver reads the screen afresh. Pair This
  iPad…, an outside sill://pair link, Take the Tour and Full Screen close it on their way to what they open
  (the tour and full screen wait for its motion, 0.25 s); Disconnect ends the session. Gone with the floating
  panel: a tap outside it (there is no outside) and the gear button, which is under the pane. No swipe
  down: a whole-screen page closes with Done. No ⌘W: the app has none, and under Sill's hold ⌘W is the
  Mac's own Close Window.
- VoiceOver: the pane is one modal element, as the panel was: its focus starts on the Mac's name, then the
  header's lines, Done, the Mac's part, and this device's part, with Disconnect last in one column, where it
  ends both parts (the panel's order), and after the Mac's part on the book pose's
  pages; a scroll view wider than its rows adds no element and moves none, and VoiceOver's three-finger
  scroll takes the whole page. The stream screen under it is hidden from VoiceOver (iOS 18 and later; before,
  the modal trait alone keeps VoiceOver in the pane, as it did in the panel) and takes no touch.
- A hardware keyboard: Esc and ⌘. close the pane. The scroll view's width changes nothing for the keyboard:
  the same one scroll view (one per page around the fold) holds the same rows; whether iPadOS's own keys
  scroll it is untested on a device, as it was before.

## The stream underneath

It keeps running, and nothing about it changes while the pane is up:
- **The picture**: the layouts stay in place under the pane at the size they had, so no viewport goes to
  the Mac and nothing is resized; the picture keeps decoding out of sight, and is there as it was at Done.
  Larger Picture keeps the arrangement it had when the pane opened and applies as it closes, as before
  (its footnote, "A change applies when you close Settings", stays true).
- **Sound**: as before; Send Audio and Mute are in the pane.
- **Auto-lock** (DeviceIdlePolicy): unchanged. A window streams, so the device's own auto-lock is held off
  while the person uses Sill (the pane's controls count, as the panel's did) and is the device's again ten
  minutes after the last use.
- **Input**: none reaches the Mac, as with the panel: the keyboard is down, a hardware keyboard's hold lets
  go (`HardwareKeyboardPolicy.Taker.settings`), and the layouts take no touch.
- **Picture in Picture**: unchanged; the pane is not a cover over the picture (`PictureInPicturePolicy`'s
  `covered` is the locked Mac's), so leaving Sill with Settings open offers the window's picture as
  leaving without it does. Whether iOS starts it from a layer under an opaque view is iOS's to say:
  untested on a device (Noah's list).

## The tour and Full Screen

- The tour's settings card points at the gear, which has not moved; its words ("Disconnect is at the bottom
  of Settings", "Take the Tour is there too") stay true. Take the Tour closes the pane, waits for its motion, then runs the tour of the layout on
  screen, as before.
- Full Screen and Shake to Show Controls stay after Frame Rate; Full Screen closes the pane, waits for its
  motion, and hides the controls, as before.

## What went with the floating panel

Its placement only: the tap catcher, the transition from the gear's corner, its widths
(`BarMetrics.settingsWidth`, `DuoPosture.BookBar.panelWidth`), and the phone's rect for it
(`PhonePortraitLayout.settings` and `settingsAnchor`); the checks that held them changed with them. The rows
and their behaviour are untouched.

## Decided

1. **One column; Noah, 2026-11-23**, having tried the pane on his iPad mini and his iPhone 15 Pro: "Settings
   should not be 2 columns, please make it 1 column". One centred column on every screen without a fold to
   keep to, the iPhone Duo's folded poses as they were (a column on each page of the book pose, a page each
   side of the laptop pose's fold). Until then the default taken was two columns on wide screens, sideways
   from 652 pt and upright from 732. Half an hour later, having seen one column on both devices in a test
   build: "Everything looks good except that on iPad in landscape, you have to touch the middle 3rd of the
   display to scroll instead of anywhere on the screen". So one column stands on the iPad and the iPhone,
   both ways round, and each scroll view now spans its page (the whole screen in one column), the rows, the
   header and Disconnect keeping to their column inside it.
   **The laptop pose too; Noah, 2026-12-25**, on his iPhone Duo: "just one list that scrolls the entire screen".

## Open decisions for Noah, and the default taken for each

2. **Disconnect in the laptop pose**: settled with the one list (Noah, 2026-12-25): at the screen's foot, as in
   every other pose. Until then at the foot of the Mac's page, above the fold.
3. **Large type to the third accessibility size** (taken) or kept at xxLarge as the panel was.
4. **The motion**: up from the bottom edge (taken), as a full-screen page comes; or a fade.
5. **The Mac's name as the page's title** (taken: 20 pt semibold, the panel's was 17) or as it was.
6. **No swipe down to close** (taken): a whole-screen page closes with Done; a swipe down from the header
   could be added for one-handed use.
7. **The book pose** after decision 1 (taken: as it was, a column on each page, the Mac's part on the leading
   page and this device's on the trailing one, each scrolling on its own across its page), or one column there
   too: both parts in one scroll view on the leading page, the trailing page empty. A column centred on the
   screen would lie across the fold. On 2026-12-25 Noah asked for one list in the laptop pose; this one was left
   as it is and is asked again: there the fold runs down through every row, always, where across the laptop pose
   a row on it scrolls off it. The photos `book` and `book-end` show what is taken.
8. **A short iPhone held on its side** (taken: the header and Disconnect stay pinned, as the panel had them, so
   Done and Disconnect are always in reach). The header takes 63 pt and Disconnect with the room under it 70
   to 77, so the rows get what is left: three rows at a time on the smallest, an SE with Display Zoom (320 pt
   tall), three and a fourth under the fade on a 13 mini (375 pt with the home indicator's 21), four on an SE,
   a 15 Pro and a Pro Max (440 pt; with a footnote more). Two ways out, on a short screen only: the header
   scrolls away with the rows (Done with it), about a row and a half more; or Disconnect ends the list instead
   of being pinned under it, as much again.

## Menus (2026-12-21, branch `settings-menus`)

Noah, 2026-12-21: "there are way too many settings in the app. Is there anyway we could add a menu inside of settings
except for the key settings that need to be toggled constantly like frame rate, link speed, resolution, and full screen
mode?" Of a first sketch: "Your rendition of settings totally loses the way the current settings looks… I also feel
like the detail is being lost in what it does that our current version has." Of the second
(handoff duo/mock/settings-menus-mock-v2.png): "full screen should not be a drop-down box but a button", the controls the
app's own, then "settings looks good go for it".

- **The first screen**, in the pane's look: the header (the Mac's name, the readout and its lines, Done); the callouts;
  one card with Quality (the "link speed"), Resolution and Frame Rate, their footnotes under it (what Quality counts,
  the away note, and "Applies to every device streaming from ‹Mac›. The stream restarts for a moment.", which the
  mockup shows there and which stays at the end of Picture and Display's Mac rows too); the Full Screen button and its
  footnote; "More Settings" and one card of menus, each its name, a one-line summary in the footnotes' colour and a
  chevron; the version; Disconnect. While the Mac's settings load, or for a Mac that sends none, its line in the card's
  place.
- **The menus** (eleven; twelve since 2026-12-27, with Bar and Keys), in order, each a page with today's rows unchanged (their cards, controls, footnotes, dimming and
  conditions): which row is on which page is `SettingsMenus.rows`, and `Tests/checks/settings-menus` holds every group of
  rows to exactly one page.

  | Menu | Its rows, in order |
  |---|---|
  | Picture and Display | Virtual Display; the Virtual Desktop and Open Apps on it; Prioritize Encoding Speed; "Applies to every device…"; Start on the Virtual Desktop; Bring Windows to the Desktop and Fill the Desktop; This iPad: Picture Smoothing, Even Motion (since 2026-12-22, on a screen faster than 60 Hz), Larger Picture, Start in Full Screen, Shake to Show Controls, Picture in Picture, Stats for Nerds |
  | Sound, Camera and Microphone | Send Audio with Mute; This iPad: Share Camera with Front or Back and Mirror Camera, Share Microphone |
  | Touch and Trackpad | Touch Mode, Trackpad Speed, Hold, Then Drag, Reverse Scrolling, Follow the Pointer, Three-Finger Gestures and its rows, Pinch and Rotate on ‹Mac› |
  | Bar and Keys (2026-12-27) | Key Row, which opens its editor; Keys (Arrow Keys, Function Keys, Sound Key, Hold to Lock Modifiers); Hide Aa When It Can’t Be Used; Hold to Show Window Controls; Hide Thumbnails While Typing (Start in Full Screen and Shake to Show Controls stay on Picture and Display: Noah, 2026-12-27) |
  | Keyboard and Dictation | Keyboard for Text Fields, the clipboard's rows, Keys on an iPhone Duo (Laptop Keyboard and, while it is on, Use When Open Flat, Controls in the Crease and Swipe to Type), Keyboard When Apps Opens, Dictated Line Breaks and its record, Send ⌘ Shortcuts to ‹Mac›, a hardware keyboard's keys |
  | Game Controllers | Game Controller, Touch Controller and, while it is on, its Trackpad, Combine Controllers, Connected Controllers |
  | Apple Pencil | Pencil Pressure and Tilt and the three under it (an iPad's) |
  | Files and Photos | Send Files and Send Photos, Get Files with Ask Before Receiving and saving photos, the Sill Folder |
  | Recording | Start Recording and Record Sound |
  | Connection and Security | Direct Wireless Connection, "SillHost keeps these until it quits.", Away from home and pairing; This iPad: Start on the Last Window (2026-12-29), Name, Stay Connected in the Background, Unlock |
  | Look | App Icon; Around the Camera on the Duo and on an iPhone with a Dynamic Island (2026-12-26); the Duo's Hinge Down When Sideways (2026-12-22); Language (2026-12-25) |
  | About and Help | Take the Tour and What's New, Sponsors and Contributors |

- **Set Up Sill Again** (2026-12-26, docs/first-run-setup-plan.md) is the third button of the tour's group on About and Help.
- **Bar and Keys** (Noah, 2026-12-27: "Since this is a large change, I think this and any other specifically menu related items should now
  reside in a new menu."): everything that is only about Sill's bar and its row of keys. What merely shows in the bar stays with its subject:
  Share Microphone, Share Camera, Send Audio and Mute (Sound, Camera and Microphone), Around the Camera (Look), Larger Picture (the
  picture's size), Keyboard When Apps Opens (iOS's keyboard), the Full Screen button (the first screen's, his pick).
- **Order on a page** (as told to Noah): the page's main switch or mode first; a row that depends on another right under
  it, as today; otherwise today's order; where a page has the Mac's rows (they apply to every device) and this
  device's, the Mac's first, "This iPad" ("This iPhone") over this device's. Stats for Nerds is last on Picture and
  Display, right after Picture in Picture (placed when the test build brought it in, 2026-12-21).
- **Which menus show**: a menu with no row here does not (Apple Pencil off an iPad; Files and Photos with
  none of its rows; Look where iOS can change the icon, and on the Duo); a menu with the Mac's rows shows while they load,
  its page saying why. A summary names only what its page holds here (`SettingsMenus.summary`).
- **Moving about** (since 2026-12-22, "After his try on the cover" below): a page opens inside the pane (no sheet, no
  presentation), sliding over the first screen from the trailing edge as iOS's own navigation does (a fade under Reduce
  Motion), with "‹ Settings" back to the first screen and Done, which closes Settings from anywhere, as Esc and ⌘. do, on
  one line, and the page's name under them. Back also by ⌘[, VoiceOver's escape gesture on a page, and a swipe in from the
  leading edge, which the page follows (`SettingsBackSwipe`; `SettingsBackDrag` decides: full screen's `EdgeSwipe` the start,
  within 24 pt of the edge or the safe area there where wider, `EdgeReveal` the finish, a third of the width, 80 pt at most, or
  a flick; under Reduce Motion the page does not follow and goes back at the lift). On the first screen it does nothing. It
  meets no other swipe: full screen's listens only while the controls are hidden, and they come back whenever Settings is
  open; the bars' are under the pane; every row's controls begin 30 pt in, past the band. Judged from the finger's own
  landing since 2026-12-25, when Noah asked for the swipe main already had: it had never been tried with a real finger. Settings opens on its first screen each time, where it was left while this device stays connected. VoiceOver goes
  to the new page's title, and back to the menu it came from. Disconnect ends the first screen alone; a page ends with its
  rows. `-SillSettingsScroll <key>` opens its row's page and scrolls there; `-SillSettingsPage <page>` opens a page.
- **Around the fold**: the first screen's two parts are the Mac's (the card and Full Screen) and the menus with the
  version, so in the book pose the card is on the leading page and the menus on the trailing one (in the laptop
  pose too, above the fold and below, until 2026-12-25: one list there now). A page's parts are its Mac rows and its device
  rows; a page of this device's rows alone is read as a book is, its first half (the odd one more) on the leading
  page and the rest on the other, so neither page stands empty (photographed 2026-12-21: with all on the
  leading page, the trailing one stood empty beside a long Touch and Trackpad).
- **The crash fix kept**: each group of rows is its own getter, drawn behind its own `AnyView` by `rowView`, so the
  type of no view grows with the rows (iOS 27.3 overflowed the main thread's stack in the type decoder under the old
  one-builder `thisDevice`); the 16 MB main-thread stack stays (the check reads the project).
- **Sill for Mac's Settings window** is not touched; its Sponsors and Contributors sheet shows Noah first, as the
  device's page does ("Creator and maintainer of Sill").

Defaults taken for Noah: the first screen each time Settings opens; Disconnect on the first screen alone; the card's
footnotes both today's and the mockup's line; VoiceOver's escape on a page goes back (Done, Esc and ⌘. still close);
the page header's back button and ⌘[; a device-only page split in two around the fold (its first half leading); the summaries' words.

### After his try on the cover (2026-12-22, branch `settings-look`)

Noah, trying the menus on his iPhone Duo's cover: "Fail. Look is cluttered and looks worse than the old UI. When entering
menus, text size shifts and it looks unnatural. Another issue is in sub menus the titles are close to the return to main
settings button. Please fix! Also going backwards to main settings page doesnt remember your location from before when it
should." Then, of the inner screen: "Settings is much closer than expected on the inner screen in landscape. Settings back
button is still too close to the titles though." And: "Settings should change a little, I want Sound, Camera and Microphone
grouped please, leaving the other section as Files and Photos".

- **The groups.** "Sound and Microphone" and "Files, Photos and Camera" are now "Sound, Camera and Microphone" and "Files and
  Photos": Share Camera, with its Front or Back, moved to the first. Its rows go in the order its name says them: Send Audio
  with Mute (the Mac's, for every device), then This iPhone's Share Camera and Share Microphone, which need nothing of each
  other. The menus' order stays; Recording's footnote names the new menu, and the check holds it to the menu's name.
- **The place.** A menu opening threw the first screen away and going back made a new one, at its top. Now it stays under
  the page (`SettingsPager`), so back, by the button, the swipe, ⌘[ or VoiceOver, finds it exactly as it was. Laid out
  again (a turn, a fold), it goes back to the row it was left at, not to a distance (`SettingsPlace`): the menu it was
  left by, where that stood, or the first row in view; so does an open page. Settings closed and opened again while this
  device stays connected opens on its first screen where it was left; a new connection begins at its top (a default taken
  for Noah).
- **The name.** 2 pt under "‹ Settings", inside that button's own 44 pt tap area, on every screen; now the pane's margin,
  16 pt (`SettingsPane.titleGap`, growing with the text), on a line of its own the column's whole width: "Sound, Camera and
  Microphone", the longest, is 294 of the cover's 342 pt. Done moved up to the way back's line, where the first screen has
  it.
- **The text's size.** The type was the same on both screens; what changed were the lines' widths and the controls, while
  the page slid. Each scroll view found its width by reaching into the safe area beside the pane, which is there only at
  rest: on the cover, whose camera keeps 84 pt, a moving page's column was 84 pt narrower, so every line wrapped again as
  it came to rest; and the controls are UIKit's, which SwiftUI grew into place with the slide's own animation (the Apps
  list's fault of 2026-12-20). Now the pane takes the whole width once, outside what moves, every width inside is said, and
  nothing inside a moving screen is animated. The same reach had put Touch and Trackpad's cards 13 pt beside every other
  page's on the cover.
- **The look** of the first screen is Noah's to pick (`SettingsLook`, one line): the test build's until then, and three others
  behind DEBUG `-SillSettingsLook a|b|c`. `a`: the old page's one-line rows with the card's old footnote, nothing else. `b`:
  those rows in four small cards, the four everyday controls in one card with one footnote that says only what matters for
  what is chosen. `c`: the inner screen's look on every screen, each thing with as many lines of words as it has there: one
  line under a menu's name, as many of its words as fit whole, one footnote under the card, one line under Full Screen. A
  page looks the same in all of them. Their photos beside the old page's: handoff settings-look/mockups.
- **One picture as it moves** (Noah, 2026-12-23, on the fixes test build: "The background loads in too slowly when accessing
  Settings"). "Nothing inside a moving screen is animated" had a second effect: SwiftUI hands a laid-out move (`.move`,
  padding) down to each view that draws, and those went to their end at the first frame. So, on every opening of Settings, the
  words and cards stood over the stream at once and only the ground came up behind them in 0.35 s; closing, they went at once
  and the ground after them; a menu's page did the same from the side. Now the pane, a page and the first screen under it move
  as they are drawn (`MovedWhole`, a geometry effect the layout does not see): everything in them is laid out where it comes
  to rest, the ground under the status bar and beside the camera too, and nothing is laid out again on the way.
- **At the screen's rate** (Noah, 2026-12-23, with that on his iPhone Duo: "The settings menu looks low frame rate when it
  appears and is in use to me on duo outer screen and inner screen. It should run at 120Hz for 120Hz displays"). An iPhone gives
  an app that asks for nothing 60 refreshes a second, and SwiftUI asks for nothing: in the iOS 27.1 simulator's SwiftUICore an
  animation has a frame interval only where its transaction carries one, which no public call sets
  (`Transaction.animationFrameInterval` is Apple's own); without one the display link that runs it is given
  `CAFrameRateRangeDefault`. The stream's clock asks only while the picture moves. So the pane, a page and going back moved at
  60, and before `MovedWhole`, when the rows did not move at all, there was less to see it by. `MovedWhole` keeps nothing
  flattened: a geometry effect is a transform, with no drawing group, snapshot or rasterized layer in it, during the move or
  after. Now the screen is asked for its fastest rate while Settings moves or is used, and SwiftUI draws at each refresh of a
  move; since the same day by the mechanism every animation of Sill's has (docs/full-rate-plan.md).
- **Nothing drawn anew under it.** Each thing StreamClient publishes draws the whole stream screen and Settings again: the
  second's figures, once a second, and every window's picture as it comes; each can be a late frame in what Settings is
  moving. While Settings covers the screen (`StreamClient.underSettings`) the pictures wait and are shown once it has gone; a window list
  publishes only what changed. The figures have an object of their own (`linkSecond`), which only what shows or counts them
  follows: Settings' header, the reports to the Mac, Stats for Nerds.

## Two pages (2026-12-25, branch `settings-two-pages`)

Noah, 2026-12-25: "I think settings folded could be improved. What I would do is have the important settings on the left and the
settings menu on the right, the same way you'd have it now, but when you open a menu, that menu on the right side moves to the
left and the new window opens on the right, and then when you go in reverse, it's vice versa." Then: "Disconnect should only live
in the important settings menu. If you need to disconnect, you need to back out until the important settings menu slides in to the
left side. Yes, iPads on their side and Duo open flat on its side should work the same way." Of the mockup he tapped through:
"It's very close to perfect — the only problem is that there is a gray bar in the center of the screen, so when things transition
you can see it … you should just remove it so that things just flow naturally through the screen". And: "2 pages only when the
screen is wider than tall and at least 800 by 560 points."

- **Where** (`SettingsPane.sideBySide`): Sill's whole area, its safe areas counted, wider than tall and at least 800 by 560 pt. The
  Duo half open like a book and open flat on its side, every iPad on its side, an iPad's window that large. One list as before:
  every device upright, an iPhone on its side, the Duo's cover, a smaller window. The laptop pose is taller than wide and not
  touched here.
- **The pages**: around the book pose's fold each keeps to its side of the band, 40 pt apart; elsewhere each is half the screen. A
  column is its page less 16 pt each side, 600 at most and then centred: 423.5 pt in the book pose, 443.5 on the Duo open flat,
  534.5 on an iPad mini, 600 from 1,264 pt across. A fold off the middle is not kept to (no device has one): a page would change
  its width as it moves, and its words would wrap again.
- **What stands where** (`SettingsMenus.leaves`): the important settings, the list of menus, the menu opened, what opened from
  there, in a row; the screen shows the last two. A menu's page has all its rows, the Mac's and then this device's, as one list
  has them. The row whose page is open beside it is marked (`OpenRow`, in the bars' colour of a button whose thing shows;
  "selected" for VoiceOver): the menu, Connection Test, All Figures. Tapping another menu in the list changes the right page at
  once. Disconnect is under the important settings alone.
- **The slide** (`SettingsBook`): the whole row moves by a page, together, in the pane's own 0.45 s and curve
  (`Animation.settingsMove`), with nothing over the middle. Each page is laid out at once where it comes to rest and drawn from
  where it was (`Turned`), so its rows never move by themselves and take touches at once. Under Reduce Motion the pages change
  and the one that comes fades in.
- **Going back** is one page the other way: the way back at the top left, named for the page that comes in; ⌘[; VoiceOver's
  escape; the swipe in from the leading edge, the pages under the finger. Done and the way back are pinned; each page's name is
  over its own page. Done closes Settings from any page.
- **Places**: a page keeps its scroll place while it is in the row, and a page opened anew begins at its top. A turn, a fold or a
  window made smaller goes to one list, or back, with the same menu open and its rows where they were left.
- **The list of menus begins at the important settings' height**, below the Mac's name and its lines, as before; moved to the left
  it keeps that room under the way back.
- **Recording's Stop** stands on the left page, whichever that is, so it is never slid away.
- **Test Again** beside All Figures goes back a page as it starts: the figures are gone while a test runs.

## Favorites (2026-12-25, branch `settings-favorites`)

Noah, 2026-12-25: "What I want actually is a favorites list that starts empty with a button that says add a favorite. You click it,
and then a search menu pops up. You search for the thing you want to favorite, you click it, and it gets added to the favorites
list. While this menu is open, you can add as many favorites as you want. And next to the word favorites, there's a button that
allows you to rearrange them and delete them. … Also, I want this list to be as long as the user wants." Of the mockup of it: "I'm
very happy with this design. Favorites are this device's own. Yes, since the menu is used to search." (the keyboard comes up as
the menu opens). Before: "a section under full screen that holds favorites"; no stars, nothing to touch and hold.

- **What can be one** (`SettingsMenus.Setting`): every single row of a menu's, with a control or a value, that does something or
  opens a page; so Mute without Send Audio, Include Images without Share Clipboard. Not the first screen's own four, which are in
  view beside them, nor notes, nor Disconnect. App Icon and Around the Camera, whose pictures are too tall for a list, are rows that
  say the one chosen and open their menu there, the setting lit for a moment.
- **Its name for good**: the list is kept by a name of the setting's own, never its title, its place or its menu. A name is never
  changed and never given again; one that goes is written down as gone (`Tests/checks/settings-favorites` has them all). A name this
  Sill does not know, from a newer one, is kept and not shown.
- **A new switch** is a `SettingsMenus.Setting` with a getter of its own (`…Control`) and its case in `control`, `title`, `state`,
  `notes` and `choices`; its group draws it with `one(_:)`. Written straight into its group, as rows were until 2026-12-25, it would
  show in its menu and be unknown to the search and to Favorites: `Tests/checks/settings-favorites/rules.py` fails on that.
- **The list**: this device's own, one for every Mac, in the person's order, no limit, never sent. A favorite whose row is not there
  now (the Mac does not have it, a switch it hangs under is off) is not shown and keeps its place.
- **Where**: the first screen, under Full Screen, above Disconnect on two pages and above More Settings in one list. Empty, it is
  the heading and Add a Favorite.
- **A favorite is its menu's own row** (`HostSettingsPanel.control`), without the notes. Only where iOS refused what a switch asked
  (the microphone, the camera, Photos) does the reason stand under it, since the switch went back off.
- **Add Favorites**: over the right page of two, floating, the left page live and Edit waiting; up from the foot of the screen where
  Settings is one list. Every setting under its menu's name with what it is set to; typing narrows it (`SettingsSearch`), and each
  line then says its menu. A tap puts it in with a checkmark, a second takes it out. Done, Esc, ⌘., or a pull down by its title
  closes it. Not a system sheet, for the reasons the pane is none.
- **The search**: every word typed must begin a word of the setting: of its name; else of its choices and everyday words (mouse,
  webcam, volume); else of its menu's name; else, from three letters on, of a note under it, whose sentence is then shown. Names
  first. The Mac's own name counts for nothing: in the words the search is given it stands between two marks (`SettingsSearch.naming`),
  so a Mac called "Desktop" hides nothing of Virtual Desktop.
- **The keyboard** lies over the pane, which is laid out as though there were none. While favorites are added the first page's rows
  end where it begins, and follow the newest. Only a keyboard that stands at the screen's foot ends them: an iPad's floating one
  lies over a corner and the rows go on under it (`SettingsFavorites.keyboardTop`).
- **Edit**: a minus, which asks with Delete before it deletes, and a handle. "Favorites" and Done stay at the page's top for as long
  as any of the list is in view. The handle is UIKit's long press, begun as the finger lands, and not a `List`'s own reordering: a
  List scrolls itself, so inside the pane's page it could neither scroll the page at its ends nor leave the heading in sight.
  VoiceOver has Delete, Move Up and Move Down on each row. The row stays under the finger to the point, among the rows as they scroll.
  The page goes along near its ends only for a finger that has gone on toward that end since it took the row, and only as far as the
  row has places left: a row taken near an end does not set the page running (Noah, 2026-12-25: "it doesn't follow your finger").

## The search (2026-12-25, branch `settings-search`)

Noah, 2026-12-25: "can we also add a search bar that actually surfaces the toggle instead of just a link to the toggle?" Its place is
the mockup's, and his to confirm.

- **Where**: on two pages over the list of menus, on the right at the start; with a menu open it is on the left page with the list,
  so another search is a tap away. Where Settings is one list, pinned under the header. Not on a menu's page.
- **What it finds** stands where the list stood, in one list where the whole first screen did, Disconnect with it: the settings' own
  rows (`HostSettingsPanel.control`), changed right there, under their menu's name; the first screen's own four under the Mac's.
  App Icon and Around the Camera with their pictures, in one row that scrolls sideways. What was typed is marked in the names, and
  where only a note matched, its sentence is under the row. The rule is Favorites' (`SettingsSearch`): one rule, two users. A menu
  whose own name was typed is first, then the one with the best match.
- **A menu's name** over them opens that menu at the first setting found in it, lit for a moment; what was found is still there when
  one goes back. On two pages the name of the menu that is open is in the accent colour, as its row in the list is marked.
- **A row stays while its switch is turned**, though its note, by which it was found, may read otherwise then: what is found changes
  only with what is typed and with which settings there are.
- **Nothing found**: "No settings match “…”." Cleared, by its button or by Esc, the list is back. Scrolling puts the keyboard away,
  and so does opening a menu. A turn or a fold does not (`SettingsSearch.Keyboard`); from two pages to one list it goes to the first
  page, so that a menu open beside the search does not lie over it.

## The offer of the Settings Tour (2026-12-28, branch `tour-080`)

Noah: "Everyone should get the settings tour offer, and it should be at the top next to the search bar, not on the bottom near
disconnect." It is the first thing in the first screen's list, under the search field (on two pages at the top of the left one,
level with the field on the right), in room of its own, once. Settings decides as it opens, never while it is open, and begins at
its top then. As the offer goes the rows glide up to its place. On a screen under 520 pt tall it is one line. The tour itself:
docs/first-run-walkthrough-plan.md, "The tour of Settings, for 0.8".
