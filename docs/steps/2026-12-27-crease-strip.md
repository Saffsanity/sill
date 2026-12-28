**The controls as a strip of icons in the iPhone Duo's crease over Laptop Keyboard (2026-12-27, branch `crease-strip`, #754, stacked on `laptop-keyboard`, #597, at a45379562).**
Noah, 2026-12-27, about Laptop Keyboard: a switch, on by default, that "takes all of the important controls. So that's the app switcher, the apps button, the
camera controls, the microphone controls, and the other key controls like menu and settings, and puts it as small icons in the crease. So sort of like how
a touch bar works." Of the mockups' four places: "I'd try the crease one first." **Controls in the Crease** (Settings › Keyboard and Dictation › Keys, under
Laptop Keyboard and only while that is on; on; `Sill.creaseStrip`).

**What it is.** One strip, 58 pt tall, from 451 to 509 (the bend is at 475.5; 30 pt, from 479, until "B for the space", below): Apps; the open windows as their apps' icons, the one on the picture ringed,
sliding where more than three are open; Menus while the Mac sent some; Aa where the bar has it; Desktop; a red Stop while recording; Mic and Camera while the Mac takes
them, lit while on; Settings. The keys begin 11 pt lower (514) and the trackpad is 181 pt, not 192. Off, all is as #597 has it.
- Hold a window: a card over the bend with its picture and name and the three lights; slide on, and it is the next one's. Hold Camera: Front, Back, Mirror Camera,
  on or off, so the right one is chosen before anybody sees it. Hold Aa and slide: its ruler along the strip. Holding Settings does nothing (Noah).
- The Apps list opens over the bend from here: iOS's keyboard, once its search box is tapped, then covers none of it. It never comes by itself (AppsKeyboard's
  rule, as #597 has it).

**"B for the space" (2026-12-27, his first try on the Duo).** "Works great! You do have a little vertical space between the bar and the desktop though. Could you make the bar
taller or what do you think? Maybe virtual desktop should fill that space?" Of the two, drawn on his own screenshot, he chose B: the strip taller, with bigger icons.
- *Why the space was there.* iOS reports the fold as a band of 40 pt, 455.5 to 495.5. Above it the picture's pane ends 8 pt inside (`DuoPosture.portraitSplit`, `paneInset`): 447.
  The strip hung from the band's middle: 479. The 32 pt between were black. They were the same 32 for the Virtual Desktop and for any window, for the pane ends there whatever is in it
  (the Virtual Desktop is made to the pane's shape; a window of another shape has its bars inside the pane), and with any icons on the strip. Swipe to Type's row was under the strip, not over it.
- *Now.* 451 to 509, 4 under the pane. The foot, the keys (514), the trackpad (181) and the room that hears a finger (447 to 511.5) are what they were. 58 is a number and not "what is free":
  the pane's foot is the only free end, it stands still in this pose, and a strip that followed the picture inside the pane would jump at every window. Where a pane comes lower the strip is
  shorter (`toPicture`), so it never takes from the picture.
- *The icons* are 1.33 to 1.35 times what they were (symbols 22 pt from 16.5, windows 32 from 24, Aa 21, the dots 4 from 3), the lit ground 36 tall from 27, the space between two groups 12 from 9.
  Their middle is at 480, the middle of the room for a finger (it was 494, 17 pt from the keys' room; it is 31).
- *Across it is the width that is short*: at 1.35 in both ways (59.4 an icon) two windows would fit beside all the others. An icon has 56 pt at most, and with more on the strip only
  so much that three windows and half of a fourth have room (`Layout.slot`): 56 with Menus, Desktop, Mic, Sound, Camera; 51 with Aa too; 50, or 46 with Sound, while recording. Never under 44.
  What is on the strip decides it, not how many windows are open, so nothing moves as one opens. Six windows showed before. The one that streams slides to the middle, clear of the fade.
- *With Controls in the Crease off* the space from 447 to the keys (502.5) is black and hears nothing. Left as it is.

**A miss does nothing.** In November a row of caps in the crease was hard to hit on a real Duo, and a miss clicked the Mac (#215). All the room from the picture's pane to
half way to the keys, 64.5 pt from side to side, is the strip's (`Place.touch`): 44 to 56 pt of it an icon's, the 12 pt between two groups nobody's. The check goes over
every half point of it, at every place and height of the trial.

**The trial.** `-Sill.creaseStripTrial down4,low8` moves its foot (up 8 to down 12), keeps it less tall (`tall`, 40 to 70) and puts its icons lower on it (`low`, to 10), read once at launch and
kept for the next launches; `drawn` takes it back. A Debug build prints where the strip is and every finger that fell between the icons (`crease:`).

**Its place is one line.** Noah may want it for the Duo lying open flat: `CreaseStrip.Place` is told the line it lies across and the pane's foot, and knows no fold.

**The words**, the closer to Noah's built: "Puts your apps, open windows, menus, mic, camera, and settings right in the crease, so you don’t have to put the keyboard
away to get to them." Or, with the name Crease Strip: "A small strip of controls in the crease, kind of like a Touch Bar. Touch and hold an icon for more."

**With the Sound key (`sound-key`).** The strip shows whatever toggles the key row has (`ShareKeys.shown`, but Flip), so Sound comes with a tap that works. Its hold (the
menu with Mute and Send Audio) and the switch Sound Key want a case of their own in `CreaseStripView.item`, by whichever is merged second.

**Found.** With no Mic or Camera on the strip, Aa stands near its end, and a ruler under the finger had 21 pt a step: it now begins left of the finger there (and, on the taller strip, a little right of it at 1.5×, for the same reason on the other side). Hide Aa When
It Can’t Be Used is off by default, so on the Desktop Aa dims on the strip as it does in the bar.

Check: `crease-strip` (400,986 cases) with its mutants (58). Its 19 photos on the agents' Duo (iOS 27.1, at 4d7780651) were looked at: the pane ends in one place under a full, a wide and a tall picture;
iOS hangs Menus from the strip down over the keys, its top edge over the lowest 13 pt of the strip. `WindowLights` and `WindowSpoken` came out of the thumbnails' code, which both now use. Photos: `Scripts/harness-photos/crease-strip-duo.cases`.
