**The controls as a strip of icons in the iPhone Duo's crease over Laptop Keyboard (2026-12-27, branch `crease-strip`, #754, stacked on `laptop-keyboard`, #597, at a45379562).**
Noah, 2026-12-27, about Laptop Keyboard: a switch, on by default, that "takes all of the important controls. So that's the app switcher, the apps button, the
camera controls, the microphone controls, and the other key controls like menu and settings, and puts it as small icons in the crease. So sort of like how
a touch bar works." Of the mockups' four places: "I'd try the crease one first." **Controls in the Crease** (Settings › Keyboard and Dictation › Keys, under
Laptop Keyboard and only while that is on; on; `Sill.creaseStrip`).

**What it is.** One strip, 30 pt tall, from 479 to 509 (the bend is at 475.5): Apps; the open windows as their apps' icons, the one on the picture ringed,
sliding where more than six are open; Menus while the Mac sent some; Aa where the bar has it; Desktop; a red Stop while recording; Mic and Camera while the Mac takes
them, lit while on; Settings. The keys begin 11 pt lower (514) and the trackpad is 181 pt, not 192. Off, all is as #597 has it.
- Hold a window: a card over the bend with its picture and name and the three lights; slide on, and it is the next one's. Hold Camera: Front, Back, Mirror Camera,
  on or off, so the right one is chosen before anybody sees it. Hold Aa and slide: its ruler along the strip. Holding Settings does nothing (Noah).
- The Apps list opens over the bend from here: iOS's keyboard, once its search box is tapped, then covers none of it. It never comes by itself (AppsKeyboard's
  rule, as #597 has it).

**A miss does nothing.** In November a row of caps in the crease was hard to hit on a real Duo, and a miss clicked the Mac (#215). All the room from the picture's pane to
half way to the keys, 64.5 pt from side to side, is the strip's (`Place.touch`): 44 pt of it an icon's, the 9 pt between two groups nobody's. The check goes over
every half point of it, at every place and height of the trial.

**The trial.** Nobody has touched it on a real Duo. `-Sill.creaseStripTrial down6,tall36` moves it (up 8 to down 12) and makes it taller (26 to 44), read once at launch and
kept for the next launches; `drawn` takes it back. A Debug build prints where the strip is and every finger that fell between the icons (`crease:`).

**Its place is one line.** Noah may want it for the Duo lying open flat: `CreaseStrip.Place` is told the line it hangs under and the pane's foot, and knows no fold.

**The words**, the closer to Noah's built: "Puts your apps, open windows, menus, mic, camera, and settings right in the crease, so you don’t have to put the keyboard
away to get to them." Or, with the name Crease Strip: "A small strip of controls in the crease, kind of like a Touch Bar. Touch and hold an icon for more."

**With the Sound key (`sound-key`).** The strip shows whatever toggles the key row has (`ShareKeys.shown`, but Flip), so Sound comes with a tap that works. Its hold (the
menu with Mute and Send Audio) and the switch Sound Key want a case of their own in `CreaseStripView.item`, by whichever is merged second.

**Found.** With no Mic or Camera on the strip, Aa stands near its end, and a ruler under the finger had 21 pt a step: it now begins left of the finger there. Hide Aa When
It Can’t Be Used is off by default, so on the Desktop Aa dims on the strip as it does in the bar.

Check: `crease-strip` with its mutants. `WindowLights` and `WindowSpoken` came out of the thumbnails' code, which both now use. Photos: `Scripts/harness-photos/crease-strip-duo.cases`.
