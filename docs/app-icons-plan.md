# The app icon in Liquid Glass, and a choice of icons

2026-11-18, branch `app-icons`, made from `settings-pane` (the whole-screen Settings, itself on main at 8dbbb50,
0.6.3) because the App Icon group sits in that pane's part for this device, beside the version. #393 merged on
2026-11-24 and the pull request's base is main; main came in again on 2026-11-29 (dbd9ec65), and with it the second
round: more icons, in categories.

Noah, 2026-11-18: "instead of merging https://github.com/Saffsanity/sill/pull/386/changes, I want you to take the
original Sill icon and convert it to an Icon Composer document so the system draws it in Liquid Glass. Also, add a
an app icon switcher in the version settings that is a full pane (being worked on right now) that allows the user
to either 1) use the updated icon 2) use the one provided in this commit under community 3) generate a Genmoji or
use an emoji and 4) upload their own .svg or icon composer document." On more icons that day (he pointed to another
app's choice of icons as the spirit, not named here): "Love the other icons", the retro pair redrawn because "the Mac
looks bad" (its player kept), and "After finishing, let's just avoid the closest to apple's line for this release.
Also, when we eventually have a UI for selecting icons, let's have categories that you scroll through ideally". 2026-11-29: "386 can join the icon merges." and "Work towards finishing everything you mentioned regarding
the icons/390 and allow me to test."

## What is built, and what is not

- **1, the original in Liquid Glass**: `Packaging/AppIcon.icon`, the primary icon of both apps (A below).
- **2, the community's**: three alternates of Sill for iPhone and iPad, each credited by its author's login: both of
  grub-basket's designs from #386, byte for byte, and joannou's Windowsill from #430, whose commit is this branch's
  (B below).
- **More icons, Sill's own**: seven alternates from the designs Noah saw on 2026-11-18, all but the one closest to
  Apple's own designs (C below).
- **The picker in categories**: Settings › App Icon, five categories (Sill, Community, Devices, Retro, Playful), each
  a row of its icons that scrolls sideways when they do not fit, each icon as the system draws it in Light or Dark
  Mode (D below).
- **3 and 4 are not built.** iOS changes an app's Home Screen icon only to one compiled into the app:
  `UIApplication.setAlternateIconName` takes the name of an icon the bundle declares (`CFBundleAlternateIcons`,
  which the asset compiler writes from the build's icons), and there is no way to hand iOS a picture at run time,
  so an emoji, a Genmoji, an uploaded SVG or an uploaded `.icon` cannot become Sill's icon. (A Shortcuts "Add to
  Home Screen" bookmark can wear any picture, but it is a shortcut that opens Shortcuts first, not Sill's icon;
  the App Library, Settings, Spotlight and notifications keep the real one.) Noah was told, and more icons bundled
  in the app are what he took instead.
- **Sill for Mac keeps one icon**, the original in Liquid Glass, whichever icon a device shows. macOS has no
  alternate icons for an app like it: changing a signed app's own icon means writing a custom icon into its bundle
  (as Finder's Get Info does), which leaves the bundle no longer as it was signed, and Update Now replaces the
  bundle anyway; the one icon an app may change while it runs is its Dock tile's, and Sill, a menu bar app, has
  none. Its icon in the menu bar is Sill's own drawing, and since 2026-12-21 it matches the choice (issue #495,
  docs/steps/2026-12-21-menu-icon-follows.md): a drawing for each icon, StatusGlyph and MenuBarIcon.

## A. The original in Liquid Glass

`design/AppIcon.svg` rebuilt at its own coordinates as an Icon Composer document: the dark gradient (#1a1a1c to
black, top to bottom) as the document's fill; two layer groups, front to back:

| Group | Layers, front to back | Glass | Shadow | Translucency |
|---|---|---|---|---|
| iPad | `window` (the streamed window: white card, the blue title bar, its three lights, three lines), `ipad-screen` (the screen and the camera), `ipad` (the slate body) | the body only | neutral, 1.0 | off |
| iMac | `imac-screen` (the screen), `imac` (the space grey body, neck and foot, one silhouette) | the body only | neutral, 0.5 | off |

- Each layer is a 1024 × 1024 SVG cut from `AppIcon.svg` with the same transforms (the iMac group's 56-unit shift,
  the iPad's −5° about (520, 392)). The original's gloss (a white gradient down the iMac's body at half opacity and
  down the iPad at 0.8) is drawn into the layers' own fills, clipped to them, so every colour matches the flat icon:
  sampled from ictool's render against Quick Look's of the SVG, the iMac's bezel #96989f against #96989d, its chin
  #61626b against #61626a, the screen's top #403f42 against #424345, the iPad's bezel #878b90 against #888a91, the
  title bar #b4c8ff against #b3c8ff.
- What the system draws now is left out of the layers: the white rims (the glass's specular edges take their
  place), the drop shadows and the blurred shadow under the iPad (the groups' shadows; the iPad's at full strength,
  so it still lifts off the iMac's chin).
- Translucency is off in both groups: on, the black background showed through the bodies and darkened the iMac's
  grey by a fifth (its chin #4b4b53 against #5f5f69), and the iPad's white screen to #e6e7e8; the original's
  bodies are opaque.
- Clear and Tinted (the "tinted" appearance): the iMac's body gets a lighter fill there alone, a grey gradient
  (#e0e0e6 to #9e9ea8), so the iMac reads; with its own mid grey it nearly vanished in Tinted Dark. Default and
  Dark keep the original's colours; the original is a dark icon, so Dark is the same picture.
- `design/AppIcon.svg` and `site/icon.svg` stay the flat original.
- Renders of every look, iOS and macOS (Default, Dark, Clear Light, Clear Dark, Tinted Light, Tinted Dark), are made
  by `Scripts/app-icon-previews.sh --looks DIR`; this run's are in Noah's handoff folder (`next/app-icons/renders`).

## B. The community's icons

- **Lifted** (`Packaging/AppIconCommunity.icon`, `community`): grub-basket's first document from #386 (commit
  be5113f1), its seven files byte for byte, in a commit authored by them (6a710381): a window lifted out of a Mac's
  screen, its place left dashed, held in an iPhone on its side; blue, with a coral title bar. Called "Community"
  until the categories: that is its category's word now.
- **Mac in Hand** (`Packaging/AppIconCommunity2.icon`, `community2`): grub-basket's second document, pushed to #386
  on 2026-11-26 (commit 1d78e8b4, where it replaced the first at `Packaging/AppIcon.icon`), its seven files byte for
  byte, in a commit authored by them (569f865d): an iPhone held open sideways with its home indicator, and on its
  screen a Mac with its keyboard and the coral window; blue. Six layers in two groups, the phone's at translucency
  0.2, a watchOS circle entry (harmless: no watch app).
- **Windowsill** (`Packaging/AppIconWindowsill.icon`, `windowsill`): joannou's, from #430, a pull request stacked on
  this branch whose one commit (5c8e33bb) this branch took as it is (a fast-forward), so #430 shows merged when this
  lands: a Mac's window lit green at night (#76FB4B on a near-black green gradient, #1F2E1D to #060906), its three
  lights and the title bar's edge cut out of it, and a cat sitting on the sill with its back to us, looking in, cut
  out of the window too; the sill a slim bar under it. Two groups, both glass, neutral shadows at 0.5, translucency
  off: the window, then the sill. The fill has a dark specialization (a shade darker), so Default and Dark are the
  same night; Clear and Tinted are the system's own, and the cat holds in each. Its preview is re-rendered here as
  the others are (8 bits a channel; its Dark one added).

Nothing else of #386 comes in: its menu bar glyph, site, disk image and design changes stay with that pull request,
which is closed by hand (the words are below).

## C. Sill's own seven

Drawn on 2026-11-18 by a generator in Noah's handoff folder (`next/app-icons/more/source/build.py` with
`iconkit.py`; `python3 build.py OUTDIR` rebuilds every document there byte for byte, checked again on 2026-11-29),
each an Icon Composer document of SVG layers (no text, no bitmaps, no filters), copied into `Packaging/` byte for
byte under its name here. Every one but iPad Desktop carries the original's window (white, a periwinkle title bar,
three dots, grey lines); iPad Desktop keeps the family through its device and screen.

| Category | Title | Document | The design (its letter there) |
|---|---|---|---|
| Devices | iPad Desktop | `AppIconIPadDesktop.icon` | A: an iPad whose screen is a Mac's two signs, a menu bar and a Dock of four plain tiles (Noah's idea) |
| Devices | Laptop Fold | `AppIconLaptopFold.icon` | D: the iPhone Duo half open, the Mac's window above the fold, on-screen keys and a trackpad below |
| Devices | Glass Phone | `AppIconGlassPhone.icon` | F: a phone of clear glass with the window floating inside |
| Retro | Sill Blue | `AppIconRetroBlue.icon` | B2: a late-1990s all-in-one in Sill's periwinkle, its shell translucent over a deep blue inside, a pocket player in front |
| Retro | Sunshine | `AppIconRetroSunshine.icon` | B3: a chunky yellow computer of no maker's design, a coral base, the same pocket player |
| Playful | Houseplant | `AppIconHouseplant.icon` | C ("Window Sill" there): the window on a cream sill beside a potted plant |
| Playful | Point and Touch | `AppIconPointAndTouch.icon` | E: a glass pointer landing on the window, a touch ripple at its tip |

- **Left out**: B1, Retro Homage, the one the designs marked closest to the line (a translucent blue-green bubble
  with a white face meant to recall one famous computer), by Noah's word; and the first retro pair, whose computer
  he asked to redraw, superseded by B1 to B3.
- **The retro pair**: B2 and B3 both answer "the Mac looks bad" (the computer redrawn, the player kept), so both are
  here, and which to keep is Noah's (Defaults, 4).
- **Houseplant** is the design's "Window Sill" renamed: joannou's Windowsill is the same word, and a Mac's disk
  ignores case, so the two documents could not even have both names.

## D. The switcher (Sill for iPhone and iPad)

- **The build**: all eleven documents are resources of the iOS target (`folder.iconcomposer.icon`, as #386 wired its
  one; A1C0/F1C0 the original, A1C1/F1C1 and A1C4/F1C4 to A1CC/F1CC the alternates);
  `ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon` and `ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES` the ten
  alternates in Settings' order, in both configurations, which Xcode 27 passes to actool as `--alternate-app-icon`;
  the asset catalog's flat `AppIcon.appiconset` is gone, so the name AppIcon is the document's alone. Each compiled
  icon is its layered stack (iOS 26 and later draw the glass from it) and its 1024-pixel Any, Dark and Tintable
  pictures for iOS 17 and 18, for iPhone and iPad.
- **The cost**, measured on 2026-11-29 (Noah's handoff folder, `next/app-icons/round2/sizes`). An App Store export with
  its App Thinning size report needs signing for distribution, which an agent does not do, so: actool compiled the
  app's asset catalog with all eleven documents exactly as Xcode does for a device (iphoneos, iPhone and iPad, iOS
  17.0, `--compress-pngs`, the ten `--alternate-app-icon`s), then `assetutil` thinned it as the App Store thins a
  download, for one iPhone (`--idiom phone --scale 3 --display-gamut p3`) and one iPad (`--idiom pad --scale 2`),
  and `zip -9` showed what an .ipa's compression would take off (2.5 %: the catalog is compressed already).

  | | Assets.car, iPhone and iPad | Thinned, one iPhone or one iPad | Zipped |
  |---|---|---|---|
  | main (the flat icon) | 0.58 MB | 0.30 MB | 0.25 MB |
  | the original in glass alone | 5.16 MB | 2.60 MB | 2.52 MB |
  | all eleven, with Settings' 11 pictures | 55.53 MB | 27.95 MB | 27.24 MB |

  So a person's download grows by about **28 MB** with all eleven (27.7 MB; the iPhone's and the iPad's alike):
  2.3 MB the original in glass, 24.8 MB the ten alternates, 0.55 MB the pictures. The App Store lists 0.6.2 at 4.5 MB, so the
  download would be about 32 MB. Each alternate, measured alone beside the original and thinned: Lifted 2.42 MB,
  Mac in Hand 1.86, Windowsill 2.38, iPad Desktop 2.80, Laptop Fold 2.59, Glass Phone 2.69, Sill Blue 2.89,
  Sunshine 2.77, Houseplant 2.24, Point and Touch 2.17. Why: actool gives every Icon Composer icon, for each idiom,
  three flattened 1024-pixel pictures for iOS 17 and 18 (its Default and Dark looks, about 1.0 MB each, and its
  Tinted, 0.5 MB, 8 bits a channel, lossless), and Apple's thinning tool keeps them for every device (the store's
  own thinning is measured only by an upload: Noah's steps, 7); the glass layers iOS 26 and later draw from are a
  few kilobytes. Raising the deployment target to iOS 26 does not drop them (measured in the first round). That is
  large for an app of 4.5 MB: the shorter lists are in Defaults, 1.
- **The rule** (`AppIconChoice`, pure, `Tests/checks/app-icon`, 369 cases, with 86 mutants): the original is the primary
  icon (no alternate name) and the standard, first in Settings, alone in the first category; the ten alternates
  are named `AppIcon<Name>`, in Settings' order, which is the project's; five categories in order, none empty, each
  icon in one; the community's credited by login ("by grub-basket", "by joannou"), Sill's own by no one, and no icon
  called by a category's word; the Home Screen's icon is read from iOS's alternate icon name, which iOS keeps across
  launches and updates, and a name this build does not ship reads as the original (iOS shows the primary icon when
  the bundle lacks the alternate, as developers report of updates that dropped one; not tried here); a tap asks iOS
  for that icon unless it is set already, judged against the name itself, so Original clears an unknown name; the
  group shows only where iOS can change the icon. The check also reads the repository: both configurations' icon
  names exactly the choices', each document a resource with every layer it names, every document in `Packaging/`
  a choice's, no icon set of the same name, each choice's two previews (288 pixels square, 8 bits a channel) and no
  other, and Sill for Mac's icon the original.
- **The picker** (`AppIconPicker`): Settings, this device's part, after Take the Tour and right above the version
  line: a small "App Icon" title over one group holding the five categories one under another, a hairline between
  them. Each category is its word (a header for VoiceOver's rotor) over a row of its icons: each icon's picture at
  60 pt (growing with the text size to 96 pt), its word under it, its credit under that for the community's, the one
  the Home Screen shows ringed in the accent and checked. A row that does not fit (larger text, the cover, a Slide
  Over) scrolls sideways under the group's edges, and the row holding the icon shown starts at it (iOS 18 and later:
  that row's initial offset alone, so the pane never moves; iOS 17 starts every row at its start). Under the group: "The icon Sill shows on this iPad’s Home Screen. You can switch back to Original here
  whenever you’re connected to a Mac." (Settings is a session's, so the way back needs a Mac connected.) A tap asks
  iOS, which shows its own alert ("You have changed the icon for “Sill”."); while iOS answers the pictures wait; a
  refusal shows an orange line under the categories. VoiceOver: each icon one button, "Lifted icon, by
  grub-basket", selected when it is the one; each category's word a header.
- **The pictures as the system draws them**: each document rendered by Icon Composer's own tool (ictool) at 288
  pixels in its iOS Default look (`Scripts/app-icon-previews.sh`, committed beside the documents: 11 pictures, 0.7
  MB, turned from ictool's 16 bits a channel to 8 with sips, Display P3 kept). Only the Default look: an app cannot
  read the Home Screen's look (Customize: Default, Dark, Clear or Tinted), and while Sill's screens are forced dark
  it cannot tell Light Mode from Dark Mode either. This round tried: the Dark look in Dark Mode, read first from the
  screen's traits (they stayed light in Dark Mode on iOS 27.1) and then from the window scene's (dark in Light Mode
  too, since SwiftUI's `preferredColorScheme` reaches the scene); the harness's photos showed both wrong, so the
  Dark pictures came out again (Defaults, 3).
- **The toggle rule** (Noah, 2026-11-18, "Anything that it would make sense to add a toggle to you should add a
  toggle"): the choice is a picker, and the original stays unless the person picks another; nothing changes for
  anyone who never opens it.
- **DEBUG**: `-SillAppIcon <choice>|<name>` (a choice's raw value, `original`, `community`, `community2`,
  `windowsill`, `ipadDesktop`, `laptopFold`, `glassPhone`, `retroBlue`, `retroSunshine`, `houseplant`,
  `pointAndTouch`, or another name) stands in for iOS's alternate icon name in the harness (a tap moves the stand-in
  alone), `-SillAppIconFailed 1` shows the refusal's line, `-SillAppIconSet <choice>` makes a tap's real call a
  second after the group appears (iOS's alert in a photo of the harness's own simulator, and the icon iOS kept at
  the next launch), `-SillSettingsScroll appicon` opens Settings at the group. A harness case's
  `--appearance=light|dark` (Scripts/harness-photos.sh) sets the simulator's Light or Dark Mode for its photo. The console says what happened
  ("app icon: …", with the pictures' look and the categories' counts).

## App Review

Read again on 2026-11-29 (the guidelines still "Last Updated: October 16, 2026"). The rule is **the last sentence of
guideline 2.3.8**: "Remember to ensure your metadata, including app name and icons (small, large, Apple Watch app,
alternate icons, etc.), are similar to avoid creating confusion." Guideline 4.6, which once had rules for alternate
icons, reads "Intentionally omitted." **Guideline 5.2.5** keeps apps from appearing "confusingly similar to an
existing Apple product". Apple's Human Interface Guidelines (App icons) say of alternates: "make sure each icon you
design remains closely related to your content and experience. Avoid creating one someone might mistake for another
app. Alternate app icons in iOS and iPadOS require their own dark, clear, and tinted variants. As with your default
app icon, all alternate and variant icons are subject to app review"; elsewhere on the page: "Don't use replicas of
Apple hardware products", "the system automatically generates variants you don't provide", and "A great app icon is
visible, legible, and recognizable, regardless of its appearance variant."

**Every icon against them** (each looked at in all six of ictool's iOS looks, Default, Dark, Clear Light, Clear
Dark, Tinted Light and Tinted Dark: Noah's handoff folder, `next/app-icons/round2/sheets/looks-ios.png`):

| Icon | Related to Sill (2.3.8, the HIG) | Apple's hardware (5.2.5, the HIG) | Its looks |
|---|---|---|---|
| Original | the app's own icon: a Mac's window on an iPad in front of a Mac | a stylized desktop and tablet, the drawing App Review has passed flat in every release | Clear and Tinted with a lighter Mac body (A above) |
| Lifted | the window lifted out of a Mac into an iPhone: what Sill does | outlines, no maker's detail | the system's, from the document |
| Mac in Hand | a Mac and its keyboard on an iPhone held open | outlines, no maker's detail | the system's; a watchOS circle entry too |
| Windowsill | Sill's window, lit, on a sill: the name | none | Default and Dark the same night by its dark fill; Clear and Tinted the system's |
| iPad Desktop | an iPad showing a Mac's menu bar and Dock: Sill's Desktop on an iPad; the one icon without the window | a plain tablet, no buttons or logo | Dark turns the body blue; in Clear the tiles go white |
| Laptop Fold | the window over keys on the iPhone Duo: Sill's own layout | a simplified folding phone | the keys and trackpad kept white in Dark |
| Glass Phone | the window inside a phone | a plain slab with a pill | quietest in Clear and Tinted, still a phone |
| Sill Blue | a computer with a pocket player in front, the window on its screen | **nods to Apple's own designs** (a bubble with a white face; a wheel player): the one with a real 5.2.5 risk | periwinkle shell kept in Dark |
| Sunshine | the same pair, a yellow cabinet of no maker's design | **the pocket player still recalls Apple's music player** | its yellow kept in Dark |
| Houseplant | the window on a sill: the name | none | the plant reads to 20 pt |
| Point and Touch | a pointer and a touch on the window: Sill's input | none (a pointer of its own drawing) | the arrow kept white in Dark |

- **2.3.8**: every icon but iPad Desktop carries the original's window (white, a periwinkle title bar, three dots),
  and every one is about a Mac carried to an iPhone or iPad, or the name; none could be taken for another app, but a
  reviewer could still find eleven icons of different colours less "similar" than one. If one does, an icon comes out
  with its case in `AppIconChoice` and its name in the project's setting (the check names whatever is left over).
- **Variants**: each is an Icon Composer document, so iOS makes its Dark, Clear and Tinted looks from its layers
  where the document gives none ("the system automatically generates variants you don't provide"), and the iOS 17
  and 18 pictures (Any, Dark, Tintable) are actool's. Nothing in a look vanishes or turns into a white box in
  ictool's renders; dark shapes fade in Tinted Dark and Clear Dark, as they do for every icon.
- **The retro pair** is the one real risk, and Noah's choice (Defaults, 4): Sill Blue "still nods to Apple's
  designs" (its designer's words), Sunshine's computer is no maker's but its player is. Retro Homage, the closest,
  is left out by his word.
- **Good practice kept, not a guideline now** (4.6's old terms): every icon ships in the app, and nothing is
  downloaded or generated; the icon changes only when the person taps one in Settings, and iOS confirms each change
  with its alert; nothing changes it on its own, on a schedule or from the Mac; Original is first, so the way back
  is one tap in any session (Settings is a session's: Defaults, 2).

Proposed words for the review notes (the notes were 3,988 of 4,000 bytes at 0.6.2, so a sentence must go to make
room): "Settings › App Icon (Settings is the gear in a session's bar) switches Sill's Home Screen icon between the
original and ten alternates that ship in the app, three of them designed by the app's community; only a tap changes
it, iOS confirms each change, and Original, first in the list, switches it back."

## Words for elsewhere (proposed, not published)

- What's New, Sill for iPhone and iPad: "Sill's icon is now drawn in Liquid Glass, in light, dark, clear and tinted.
  And you can choose another in Settings › App Icon: ten more, three of them made by Sill's community."
- Sill for Mac's notes: "Sill's icon is now drawn in Liquid Glass."
- A comment on #386 (for Noah to post, then close it once #390 merges): "Thank you, @grub-basket, for both icons, and
  for making them Icon Composer documents. Sill keeps its original icon as the default, now redrawn in Liquid Glass
  too, and both of yours ship beside it in Settings › App Icon on iPhone and iPad, in the Community row as Lifted
  and Mac in Hand, credited to you by name, with your authorship kept on their commits (#390). The menu bar glyph,
  site, disk image and design changes don't come with them, since the original stays Sill's face on the Mac and the
  site, so I'll close this pull request once #390 merges. Thank you again."
- A comment on #430 (for Noah to post; it shows merged by itself when #390 lands): "Thank you, @joannou, for
  Windowsill. Your commit came into #390 as it is, so this shows as merged when #390 lands, and the icon ships in
  Settings › App Icon on iPhone and iPad, in the Community row, credited to you by name."

## Defaults taken for Noah to confirm

1. The size: all eleven ship, about 28 MB more in every download (4.5 MB today, about 32 MB then; D, the cost).
   The shorter list I propose keeps every category and the community's three, and drops Laptop Fold, Glass Phone,
   Sill Blue and Point and Touch: about 17 MB more (about 22 MB in all). Shorter still, the original and the
   community's three alone: about 9 MB more (about 14 MB in all). Each icon taken out is one case in
   `AppIconChoice`, its name in the project's setting, its document and its two pictures, and the check names what
   is left over; with one icon to a row, Devices, Retro and Playful could become one row.
2. The categories and their order: Sill (Original alone, so the way back is the first icon), Community, Devices,
   Retro, Playful; Community second, before Sill's own.
3. The pictures are each icon's Default look, whatever the device's Light or Dark Mode and the Home Screen's look:
   with Sill's screens forced dark, an app cannot read either (D, the pictures). Showing the Dark looks too would
   take a control of its own (a Light/Dark switch over the categories, say): yours to ask for.
4. The retro pair: both Sill Blue (B2) and Sunshine (B3) ship. Sill Blue still nods to Apple's own computer, and
   Sunshine's player to Apple's music player; keep both, one, or neither.
5. The names: Original; Lifted and Mac in Hand (grub-basket's two; the first was "Community", now its category's
   word), Windowsill (joannou's own word); iPad Desktop, Laptop Fold, Glass Phone; Sill Blue, Sunshine (the
   category says Retro); Houseplant (the design's "Window Sill", renamed beside Windowsill), Point and Touch. Credits
   by login, no @: "by grub-basket", "by joannou".
6. The place: this device's part of Settings, after Take the Tour, right above the version line, with its own
   "App Icon" title and a footnote. Settings opens only in a session, so the icon can be changed, and changed back,
   only while connected to a Mac: someone who picked another and can no longer reach a Mac (sold, off, or away
   without Remote Access) gets Original back only by deleting and reinstalling Sill. The footnote says the way back
   is "here whenever you’re connected to a Mac". Not built, yours to ask for: the group on the connect screen too.
7. Sill for Mac: the original in Liquid Glass, no choice (macOS has no alternate icons for an app like it).
8. grub-basket's documents kept byte for byte, the second's watchOS circle entry included (harmless: no watch app);
   joannou's commit taken as it is, its preview re-rendered like the others.
9. The App Store's icon: the primary, the original in glass (App Store Connect takes it from the build).
10. The original's glass: the gloss kept in the fills, rims and shadows the system's, translucency off, a lighter
    iMac in Clear and Tinted.
11. The toggle rule: the choice is a picker, and the original stays unless the person picks another, so nothing
    changes for anyone who never opens it.

## Verified

The second round (2026-11-29, main dbd9ec65 merged in; #430's commit; grub-basket's second design; Sill's seven;
the categories):

- The documents: grub-basket's second (all seven files) the same objects as #386's 1d78e8b4; Sill's seven the same
  bytes as `next/app-icons/more` (diff -r), which `build.py` rebuilds byte for byte (all nine documents there).
- ictool renders of all eleven in all six iOS looks, looked at icon by icon for App Review (above; Noah's handoff
  folder, `next/app-icons/round2/sheets/looks-ios.png`, and every look of each at 1024 pixels in `round2/looks`),
  and Settings' pictures (`round2/sheets/previews.png`, its second row the Dark ones taken out since).
- actool (Xcode 27.1) compiles the catalog with all eleven, as the app's build does, with no warning; its partial
  Info.plist names the ten alternates; the sizes in D, measured with assetutil (`round2/sizes`: each catalog's
  rendition list, and the thinned ones').
- `Tests/checks/app-icon`: 369 cases pass at f818f166; its 86 mutants are all caught (54 of the source, 32 of the
  wiring in a copy of the files it reads), locally through heavy.sh (hold 4, 2026-11-29 19:02 to 19:07; with the
  Dark pictures, 391 cases and 88 of 88 in hold 1).
- GitHub's CI on 1f5c9230: `swift build -c release`, `Tests/checks/run-all.sh` (84 checks, all passed; app-icon 391
  cases), the iOS app for the simulator as CI builds it (Debug, arm64, unsigned: BUILD SUCCEEDED), and SillHost's
  `--internet` refusal (exit 2). Of the runs before it, one stopped at the job's 30-minute limit (run-all at half
  its usual pace that afternoon; app-icon passed in 7 s there) and one was cancelled by the next push.
- PHOTOS

The first round (2026-11-18), kept for the record:

- ictool renders of both documents in every look, iOS and macOS, looked at beside the original's Quick Look
  render, the colours sampled; actool compiles both for iphoneos (17.0) and macosx (14.0) without a warning; the
  Mac's AppIcon.icns from make-app.sh's own actool call shows the original in glass on the macOS grid.
- CI's build, locally through heavy.sh: `swift build -c release`, `Tests/checks/run-all.sh`, the iOS app for the
  generic simulator (Debug, arm64, unsigned), SillHost's `--internet` refusal; the built app's Info.plist and
  Assets.car as above.
- `Tests/checks/app-icon` (78 cases) and its 52 mutants (34 of the source, 18 of the wiring in a copy of the files
  it reads).
- The review of #390 (three findings, each confirmed): the App Review section rests on 2.3.8 and the HIG, read from
  Apple's pages on 2026-11-18 (4.6 is omitted there); the footnote and every "always offered" say the way back is
  in a session, since `HostSettingsPanel` is made only by `StreamScreen`, which `ContentView` shows only while
  `client.connected`; and the merge order (#393 first, then this base moved to main by hand, done since), since the repository does not delete merged branches
  (`delete_branch_on_merge` false), so GitHub will not move this pull request's base to main by itself. CI's
  build again, locally through heavy.sh at 967e0526 (with `settings-pane`'s 988b3a08 merged): `swift build -c
  release`, `Tests/checks/run-all.sh` (76 checks, all passed), the iOS app for the generic simulator (its
  Info.plist's alternate icon for iPhone and iPad as before), `SillHost --internet` exiting 2. Harness photos of
  967e0526 on the agents' Duo (iOS 27.1): the new footnote under the pictures on the inner display, an iPhone
  upright and the cover, and with `-SillSettingsEnd 1` an upright iPhone's pane reaching the version and
  Disconnect (`settings-pane`'s review fixed the end that stopped short before).
- Harness photos of the group on the agents' Duo (iOS 27.1) and iPad, against `settings-pane`: every arrangement
  of the pane, each mark, the refusal, large type, right to left; the stream screens pixel for pixel the
  baseline's. With `-SillAppIconSet community`, iOS's own alert on the simulator ("You have changed the icon for
  “Sill”.", the community icon in it), and at the next launch the icon iOS kept, read as Community; then the
  original set back the same way. So the alternate declared by an Icon Composer document is one iOS 27.1 sets.
- GitHub's CI passed on the pull request at each head before the review round (19b5be75, a649177c, daa4c6a9,
  26047fd3, 9d2829f0); the review round's run is in the pull request's description.

## What only Noah can try

Alternate icons show only on a real device's Home Screen; the orchestrator installs a device build of this branch on
your word. Each step says what to look at and what a failure looks like.

1. **One change and back (under two minutes).** Open Sill, connect to your Mac, tap the gear, scroll to the end:
   App Icon. Tap Windowsill (the Community row): iOS says "You have changed the icon for “Sill”." Press Home: Sill's
   icon is the green window with the cat. Back in Settings › App Icon, tap Original: the original again. A failure:
   no App Icon group, no alert, an orange "Sill’s icon didn’t change" line, or a white, blank or old icon on the
   Home Screen.
2. **Each look on the Home Screen (about five minutes).** Set Sunshine, then Laptop Fold, then iPad Desktop. For
   each: touch and hold the Home Screen › Edit › Customize, and step through Default, Dark, Clear and Tinted (Clear
   and Tinted in light and dark). Look for: Default as Settings' picture shows it; Dark on a dark tile with the
   drawing kept (iPad Desktop's body turns blue); Clear frosted, the drawing in white and grey (iPad Desktop's Dock
   tiles white); Tinted in one colour, the drawing still readable (the pocket player, the Duo's keys); and the
   small icon in Spotlight and a notification. A failure: a look that is a plain tile, a part that vanishes, or a
   drawing you would not know as Sill's.
3. **Larger text.** With a larger text size (Settings › Display & Brightness › Text Size), a row that no longer fits
   scrolls sideways, and on iOS 18 and later the row holding the icon shown starts at it. A failure: a cut-off
   picture that will not scroll into view, or Settings opening scrolled away from its top.
4. **The iPad.** Step 1 on the iPad (each device keeps its own icon): every row fits without scrolling.
5. **iOS 17 or 18**, if a device is at hand: an alternate shows its flattened picture.
6. **Sill for Mac** built with make-app.sh (`--install --open`, your own command): Finder, Login Items and Privacy &
   Security show the original in glass, under macOS 27's icon styles too; the disk image's volume icon. It never
   shows another icon: macOS has none for it.
7. **A TestFlight upload** (`Scripts/release-ios.sh --upload`): App Store Connect accepts the build with its ten
   alternate icons, the store's icon is the original in glass, and the build's App File Sizes in App Store Connect
   give the real download size per device, to set beside the measured numbers (D above).
8. **Your decisions**: the defaults above, above all the size (1) and the retro pair (4); the review notes'
   sentence; the comments on #386 and #430, and closing #386 once #390 merges.
