# Game controllers: a controller on the iPhone or iPad, a controller on the Mac

Noah, 2026-12-15, for 0.8.0: "NEW: Game controller support for remote gaming (real controller iOS passthrough for now,
maybe touchscreen controls in the future)". Scoped first on 2026-11-18 (the handoff folder's
`next/game-controller/plan.md`); this file is what branch `gamepad` built from it, and where it departs. No
on-screen controls, no keys-and-mouse layouts, no rumble in this generation.

## 1. What macOS allows (read from the macOS 27 SDK on this Mac, 2026-12-15)

- **A virtual HID device is the only public way** to make a controller other apps see.
  `IOHIDUserDeviceCreateWithProperties` (IOKit, macOS 10.15) "creates a virtual IOHIDDevice in the kernel", and "the
  entitlement com.apple.developer.hid.virtual.device is required to validate the source of the device"
  (`IOKit/hidsystem/IOHIDUserDevice.h`). CoreHID's `HIDVirtualDevice` (macOS 15) is the same device behind an actor.
- **The Game Controller framework cannot make one on the Mac.** `GCVirtualController.h` is not in the macOS SDK (it is
  iOS's on-screen controls); a snapshot `GCController` exists only inside the app that made it.
- **A DriverKit driver** needs its own entitlements, a system extension the person approves, and Sill in
  /Applications: more than the user-space device, for the same result.
- **The entitlement is Apple's to grant** (a capability request for the App ID `me.saffer.sill.mac`, Developer ID).
  The "Sill Developer ID" profile on this Mac does not carry it (read 2026-12-15). Until it does, every build says it
  can't, devices hear `notReady`, and nothing is made. No kernel extension, no driver, nothing installed.
- **Not known until a build carries it:** whether macOS also asks the person for anything (a privacy grant) when the
  device is made, and which apps read the identity (§4). Both are steps for Noah.

## 2. The design as built

```
iPhone or iPad: Game Controller on (off by default), a session, Sill in front, nothing over the stream
  GameController: each controller's extended gamepad read on `sill.pad` (never main)
  GamepadPolicy.Coalescer: the newest state per controller; taps kept; ≥ 4 ms apart; one in flight at most;
  again every 250 ms while anything is held; every controller neutral once when sending stops
  │ kind 55 type 1 (binary, 25 bytes for one controller), type 2 (the controllers, at each change)
  │ SessionLink.sendPad: straight to the connection, never behind a fence or another state
Mac: StreamServer's network queue → PadHub on `sill.pad` (user-interactive; never `onMessage`)
  GamepadHostPolicy: the switch, this build able, paired now, unlocked; players 1–4 by (paired key, slot);
  taps as a down and an up; 1 s watchdog; 10 s grace across a move or a reconnect; rates
  VirtualPads: one IOHIDUserDevice per player (PadReports' descriptor and 17-byte reports)
  ← kind 55 type 4: on, off, notReady, unpaired, full, locked, offConsole, and each controller's player
```

## 3. Departures from the 2026-11-18 scoping

- **Kind 55, not 51** (51 to 54 belong to open pull requests now; KINDS-IN-FLIGHT.md's lowest free).
- **The Mac's answer is kind 55 type 4**, sent only to a device whose hello says `gamepads`, not a field of kind 16:
  one message of the feature's own, per connection, with no change to the settings' broadcast.
- **Generation 1 is the controller alone:** no Keys and Mouse layouts, no rumble (type 3 is kept for it), no pointer
  lock. Noah's sentence scopes passthrough.
- **The identity was a plain HID game pad under pid.codes' test IDs** (1209:0001; since 2026-12-23 an Xbox one: §3b), written from the
  HID Usage Tables. No other company's IDs until E2 (§4) shows what the most apps read and Noah decides.
- **Taken only from paired sessions**, whatever Require pairing says; never while locked; removed off console.

## 3a. Its first evening on a Mac (2026-12-23): who reads it, and why buttons came out wrong

Apple assigned the entitlement on 2026-12-23. macOS asked the person for nothing as the device was made (V3 below). What
macOS and the apps he used wrote in their logs, read afterwards:

- **macOS's Game Controller framework does not take it.** `gamecontrollerd` matched the device and let it go in the same
  tenth of a second. Its list (com_apple_MobileAsset_GameController_DB1: 209 entries) goes by vendor and product in every
  entry, with none for a plain game pad. So a game that reads controllers through that framework does not see Sill's.
- **A game launcher lists it as an unknown joystick**, with no map from its buttons to a game pad's.
- **The game he tried** ("CONTROLLER DETECTED: Sill Controller") is built on an engine that reads a joystick without a map
  by place: its button 5 as View, 10 as LB, 7 as Menu, 8 and 9 as the sticks' clicks; its axes 3 and 4 as the right stick, 5 and 6 as the
  triggers. Sill's order until then was its own: LB fifth and View tenth (each the other), L3 seventh (Menu), R3 eighth
  (L3), Menu ninth (R3), and the left trigger on the third axis, at rest at that axis's far end.

That reading is the engine's and its joystick library's own, in their public sources (looked up 2026-12-23): buttons and axes
sorted by usage, no map for an unknown controller on macOS, each place handed on as the game pad button or axis of that
number. The running game itself was not traced.

So `PadReports` now has every button and axis in the place those readers take it from (`buttonOrder`, `axisOrder`), the
triggers rest in the middle of their axes, and the hat's 0–315 degrees no longer stand over the sticks. That makes it right
for engines that go by place. It cannot make the framework, or a launcher or browser that goes by its own list, take it:
that needs an identity they know (decision 4: §3b), or their makers adding Sill's.

**A page in a browser** that takes an unknown controller by a browser's own order wants LB fifth and Menu tenth: there
LB and Menu are now in each other's place. One order cannot serve both; the game engines' was taken, since that is where
he met it, and a browser's page can see that the controller has no map (`mapping` is empty) where a game cannot be told.

## 3b. An Xbox controller, called Sill controller (2026-12-23)

Noah, 2026-12-23: "Yes, identify as an Xbox controller (called Sill controller)". So the Mac makes an **Xbox Wireless
Controller of the Series X|S as it is over Bluetooth**, vendor 045E, product 0B13 (`PadIdentity.xbox`), with that
controller's own version, descriptor (283 bytes, as published) and 17-byte report (`XboxReports`), and the name "Sill
controller". The one before it stays for comparison: `defaults write me.saffer.sill.mac SillControllerIdentity plain`, read as
a controller is made (turn the device's switch off and on).

**Why this one.** Read from macOS 27.3's own files on this Mac, statically (nothing run, nothing made):

- **macOS lets a virtual device be it.** Its Game Controller driver (AppleGameControllerPersonality.kext) refuses a virtual HID
  device unless the product's entry says `GCIOMatchVirtual`. The wireless Xbox products' do (02E0, 02FD, 0B20; 0B13, 0B23,
  0B4F; the Elite's 0B02, 0B05, 0B22, 0B3C); the wired ones' (028E, 02EA, 0B00, 0B12) do not. That, beside the
  unknown vendor, is what kept the plain one out.
- **macOS reads its bytes, not its descriptor.** The reader for these products (XboxOneHIDServicePlugin) takes each button from a
  fixed bit, and looks in the descriptor only for Brake or Accelerator (which of two layouts), AC Back (where View is) and
  Record (whether there is Share). So the report has to be that product's own. An older product (02E0) has the other layout, and
  02FD and 0B20 had more than one over their firmwares; 0B13 has had this one alone, and Share.
- **The transport has to be Bluetooth's**, "Bluetooth Low Energy" as macOS names it for a real one. The reader turns "USB"
  away; and the game library most games and launchers use reads this report only from a controller whose transport begins with
  "Bluetooth": anything else ("Virtual") it takes for the cable's protocol, and would find no button at all.

**Who should call it what, and what each reads** (the names from each one's own code; the four readers of the `gamepad-host` check, written out from what each does):

| Reader | Its name for it | How it reads it |
|---|---|---|
| macOS's Game Controller framework, and games on it | "Sill controller"; its kind is "Xbox One", in detail "Xbox Series X" | by the product |
| System Settings › Game Controllers | "Sill controller" (expected from the framework's name; not read from its own code) | the framework's list |
| Safari | "Sill controller Extended Gamepad" | through the framework, standard order |
| Chrome | "Sill controller (… Vendor: 045e Product: 0b13)" | its own map for the product, standard order |
| A launcher or a game on the common game library | "Xbox Series X Controller", the library's own name for the product | its driver for the product |

So **one order now serves all of them**: LB is LB and Menu is Menu to a game and to a browser's page alike, and the question
of §3a (whose order to follow) is only the plain one's.

**What it changes besides:**

- **Paddles, a touchpad and Mute** are not on that controller, so games no longer get them (the plain one had places for them).
- **Home** is that controller's Xbox button, which macOS may take for itself (System Settings › Game Controllers › Home Button).
- **macOS's own dead zone.** For an Xbox controller the framework drops the first 24 % of the left stick's way and 27 % of the
  right one's, then starts from nothing there, as with a real one. Games on the framework and Safari have it; the
  common library and Chrome get the whole way.
- **Rumble** a game sends is taken and dropped (this generation has none).

**Not known until a build runs it:** that macOS takes it as its files say, which is Noah's next try (§4).

**Every button on the Mac without a game:** `Scripts/pad-check/see.html`, opened in Safari: each button, trigger and stick
lights as it arrives, and a line says which are still to press. System Settings › Game Controllers lists the controller
and its settings; nothing in it that lights as a button is pressed was found. Beside it `SillControllerLog` (docs/BUILD-AND-RUN.md)
says what Sill handed macOS.

## 3c. Steam read nothing of it, and the way out (2026-12-24, settled 2026-12-25)

Noah, 2026-12-24, his first evening with §3b's controller: "The touch controller doesn't seem to be working at all"; "I want this
to work with regular Mac [controller support] as we set it up, as well as steam input". Then, with Steam Input turned off for the
game: "the controller works flawlessly". So macOS's half is right and stays as it is; the fault is in how Steam reads it.

**The cause, in Steam's own library** (SDL 3; `SDL-release-3.4.0-2139-gc53ff74f2` in the Steam.app of 2026-12-21, its code read without
running it, and that commit's public source):

1. macOS shows the connection of every controller an app makes as "Virtual", whatever the app asked for (its registry, 27.3.1; §3b
   thought the asking was enough).
2. `src/hidapi/mac/hid.c`, `create_device_info_with_usage`: the bus is USB for exactly "USB", Bluetooth for a name that begins with
   "Bluetooth", and for "Virtual" none. `SDL_hidapijoystick.c`, `HIDAPI_AddDevice`: `device->is_bluetooth = (info->bus_type ==
   SDL_HID_API_BUS_BLUETOOTH)`, and the name it goes by says a cable (bus 03 in Steam's log).
3. `SDL_hidapi_xboxone.c`, `HIDAPI_DriverXboxOne_UpdateDevice`: `else if (device->is_bluetooth || ctx->xbox_nano)` reads report 1, `else
   HIDAPI_GIP_ProcessData(…)` reads a cable's packets. Report 1 is no packet it knows (command 1, "acknowledge"), so it says nothing: found,
   opened, never a button. With the stick in some places it is even read as a packet of nonsense.

**What others present.** Four that make a controller on a Mac, from their public sources:

| Project | What it presents | Reaches |
|---|---|---|
| [InputConfig](https://github.com/ryleighnewman/InputConfig) (`VirtualGamepad.swift`, IOHIDUserDevice) | 045E:0B13 with the cable's states beside Bluetooth's; or 054C:0CE6, 054C:09CC, 057E:2009 as on a cable, up to 125 reports a second | macOS's framework, and "games and apps built on SDL 3" (its notes for 1.12) |
| [JoyCon2Mac](https://github.com/OZORDI/JoyCon2Mac) (DriverKit, so its connection may say "USB") | 054C:0CE6 as on a cable, 64 bytes, features 9 and 0x20 answered | said to be meant for macOS's framework, SDL and Chrome; nothing says it was tried |
| [Lumen](https://github.com/saxlamen/Lumen) (`hid_gamepad.m`, IOHIDUserDevice) | 045E:02FD, "Bluetooth" asked for | macOS's framework; by the cause above, not SDL 3 |
| [Sunshine](https://github.com/LizardByte/Sunshine) | none on a Mac | – |

None of them says it was tried in Steam itself. Apple's engineers: a made-up controller of a kind macOS knows "might technically" work, with
no promise that it goes on doing so ([thread 812774](https://developer.apple.com/forums/thread/812774)).

**The candidates.** macOS takes a made-up controller only of the products its list marks for it (`GCIOMatchVirtual`: the wireless
Xbox ones, the DualShock 4's two, the DualSense's two, the Switch Pro), so a common wired pad with a published map is out, as is
every wired Xbox product.

| Key's value | macOS's reader | Steam's reader | Steam and games show | What it costs |
|---|---|---|---|---|
| `xbox` (the default until 2026-12-25) | yes | no: the above | – | Steam Input off for each game |
| `xboxboth` (the net) | yes: report 1; 0x20 and 7 it drops | yes: 0x20 and 7; report 1 made one packet it passes over | an Xbox controller, A B X Y | the left stick up to 0.7 % off in macOS's report; two or three reports a state |
| **`xboxbluetooth`** (what Sill makes) | as `xbox` | yes where macOS takes the connection when asked again after the controller exists: it did on Noah's Mac (InputConfig says it can be refused) | as `xbox` | rests on one property of macOS's; the log says at once |
| `playstation` (the second) | yes: 64 bytes, connection not "Bluetooth"; asks a made-up one nothing | yes: a connection that is not Bluetooth is the cable, whose report this is; asks for 0x12 and 0x02, answered | a PS4 controller: ✕ ○ □ △ where Sill's pad has A B X Y | other symbols; Steam's own switch for PlayStation controllers; sticks in 255 steps; no Share |
| DualSense | yes, after asks a made-up one has to answer | yes, by its size | a PS5 controller | as `playstation` with more to answer: not built |
| Switch Pro | yes | only after a talk of commands and replies | a Switch controller | the most to imitate, A and B by Nintendo's places: not built |
| `plain` | no (§3a) | by place, no map | an unknown joystick | macOS's half lost: not a way out |

`xboxboth` rests on neither reader's view of the connection being changed: were it one day called Bluetooth, Steam would read report 1 and
drop the rest.

**What Noah found** (2026-12-25, his Mac, macOS 27.3.1, a test build of this branch, Steam Input on, Slay the Spire 2):

- `xboxboth`: "the controller responded to all of them." The log: "connection Virtual".
- `xboxbluetooth`: "Your Xbox Bluetooth profile Totally worked inside Slay the Spire. I assume that's the solution we're going to go with
  then?", after the game was started again; in Steam's Big Picture too. The log: "player 1's is Sill controller (xboxbluetooth, 045e:0b13,
  connection Bluetooth Low Energy)". So macOS does take the connection when it is asked again.

**The default since: `xboxbluetooth`, with `xboxboth` as a net under it** (`PadChoice.sills`; with no key, and for a word the key does not
know). It is that controller as it really is, one report a state and the left stick exact, and nothing in it is made for one library's
way of reading. What it rests on, that macOS takes the connection, one Mac and one version of macOS have shown. So Sill reads the connection back right after
asking (the same reading as the log's), and `PadChoice.instead` decides: a name that begins with "Bluetooth", which is what Steam's library goes by, and the
controller stays; anything else, or nothing, and it is made as `xboxboth`, which Steam reads whatever the connection is called. The log then
says so: "Controllers: macOS calls player 1's connection Virtual, not Bluetooth, though asked again; made as xboxboth instead, so that Steam reads it too."

The two have different descriptors, and macOS takes a descriptor only as a controller is made. So the net is not the same controller
sending something else: the first is let go before it has sent a report, and the other made. On such a Mac a controller may be seen to
come and go once, for a moment, each time one is made. No controller changes its reports while a game holds it.

A word set by hand is obeyed as it is, with no net: `xboxbluetooth` by hand stays that even where macOS says "Virtual".

**The controller stays** (Noah: "First it says in Xbox one controller is connected, and then it says it's disconnected"). Each of the
removals in his log came as the device's list no longer had its controller, never at a cover or a turn (those keep it, §10): Touch
Controller turned off in Settings, which is the only way to touch the picture, and on again. The rule now: **a player stays while its
device is connected**; one without a controller is let go, and is the same controller to the game when one comes back in its place, a
real one after the touch one too. Such a player is its device's, not a connection's: a device whose two switches are off sends no list on
the connection it moved or came back to, so the Mac keeps the player by the device's key alone (`GamepadHostPolicy.update(peers:)`); one
with its controller still waits for its device's list there, as before. It goes 10 s after the device really does, when Use iPhone and iPad controllers goes off on the Mac, when
the pairing goes, when another user is on the Mac's screen, and when a fifth controller wants its place. The cost: a game is not told that a
controller was switched off or ran out of battery while its device is there.

**Holds.** The one "heard nothing for 1 s" of that night (04:37:14) was not the device's silence (its beats go 4 times a second, and
Home was held for 6.3 s without it) nor the link's: Sill on the Mac stood still for 1.2 s as the game started (its sound's clock, a
picture 1.2 s old and its own once-a-second line, 1.5 s after the last, say the same). The watchdog woke first and took the time for silence.
Now only silence the Mac listened to counts.

## 4. What only Noah can do

1. **Ask Apple** for HID Virtual Device for `me.saffer.sill.mac` (Certificates, Identifiers & Profiles › Identifiers
   › the App ID › Capability Requests). Then the profile made again, `Packaging/embedded.provisionprofile` and the
   secret `SILL_PROVISION_PROFILE` replaced, and the entitlement added to the release entitlements.
2. **E2, with the Xbox identity (§3b):** System Settings › Game Controllers lists "Sill controller"; `see.html` in Safari shows
   every button; then a game launcher's controller tester and a game. (The plain one: §3a.)
3. **Steam (§3c):** with Steam Input on, done on 2026-12-25. Left: a game with Steam Input off, and that a game sees one controller, not two.
4. **Latency:** film a button and the screen at 240 fps (the scoping's E4).

## 5. Open (V list of the scoping, still open)

Whether making the device asks the person for a grant (V3); that the kernel removes it if Sill crashes (V4); iOS 27's
handling of Home, Share and Create (V5); Game Mode's effect on Sill while a full-screen game runs (V6).

## 9. Bluetooth and wired alike (2026-12-20, Noah: "both connected Bluetooth controllers, wired controllers")

Read from the iOS 27.1 SDK's GameController headers. iOS hands every controller over as one `GCController`, with the
same `GCControllerDidConnect` and `GCControllerDidDisconnect`, whatever carries it: Bluetooth, a cable in the USB-C
port, or a grip the phone sits in (`isAttachedToDevice` is the only public difference, and #548 never filtered on
anything but `extendedGamepad`). So nothing left the wired ones out but the words: the footnote said "Connect one in
Settings › Bluetooth", and now says "by Bluetooth or a cable" and "Pair one in Settings › Bluetooth, or plug one in".

- **Unplugged or switched off mid-game:** the disconnect detaches it; its neutral state goes at once and the list drops
  it, so the Mac lets its player go (the 10 s grace is for the session, not a controller).
- **Two at once:** slots 0–3, the first free, each its own player on the Mac; one message carries every changed one.
- **A grip's extra buttons:** read by name from the controller's live input, not only an Xbox Elite's paddles: the back
  buttons iOS names by side and position (`backRightButton(position:)`, `backLeftButton(position:)`, iOS 17.4: a
  DualSense Edge's, a grip's), and the side buttons of iOS 26.4 (`rightSideButton`, `leftSideButton`) in a paddle's
  place still free (`GamepadPolicy.paddles`). Share is read on every controller that has one, not only an Xbox. The
  list says `attached` for a grip.
- **Home and Share:** while states go, both are the Mac's (`preferredSystemGestureState = .disabled`; iOS 27 honours it
  where the person's Game Controller settings let an app have Home), and iOS's again when they stop.
- **The Duo's poses:** a controller does not care how the phone is held; folding moves Sill's one scene between the
  displays, and if iOS deactivates it on the way, the controllers go neutral once and come back with the scene
  (GamepadPolicy.sends' `active`). Not seen yet on a device.

## 10. The touch controller (2026-12-20, Noah: "a virtual touch controller please!")

**Apple's `GCVirtualController` was not good enough.** What it can do (iOS 15, 17): draw Apple's own sticks, D-pad,
face buttons, shoulders and triggers, Menu and Options over the app as a real `GCController`; hide elements, give a
button a custom shape, make a stick a touchpad; or (hidden, iOS 17) take an app's `setValue`/`setPosition` and turn
them into controller events. What it cannot: choose where any control goes or how large it is (so no layout for the
Duo's laptop pose, the cover or the book pose's fold), keep clear of Sill's own controls, analog triggers, or say how
long its events take. Its hidden mode would only add a trip through GameController between Sill's own drawing and
Sill's own link. So Sill draws its own (`TouchPadLayout`, pure and checked; `TouchPadView`, UIKit) and hands each change
straight to `GamepadLink`, as a controller's report is: one slot of the four, named "Touch Controller" (kind `touch`).

- **Switch:** Settings › This iPhone (This iPad) › **Touch Controller**, under Game Controller, **off**. Its states go
  to the Mac by the same rule as a controller's (either switch on). No Layout row: one arrangement (below).
- **It replaces touch (Noah, 2026-12-20:** "I don't want the trackpad to be underneath, this should completely replace
  it", the typical touch controls off "until they went to settings and toggled the regular touchscreen back"). While it
  shows (its switch, a session, Sill in front, nothing over the stream) a picture under it takes **no** touch: no tap,
  drag, pinch, scroll, long press, Pencil or the Touch Mode's own gestures (`PictureTouchSink` over the picture's input
  view and its Trackpad mode's view). Only the controller's controls answer, and since 2026-12-25 the small trackpad in
  its middle (below). The bar and its buttons keep working (Settings is where it is turned off), and in Full
  Screen so do the ways back to the bar (the swipe in from the left edge, on the window, and the shake); a finger that
  lands on a control is the control's, never the swipe's (`EdgeBandControl`), and the edge beside the controls is the
  swipe's. A hardware keyboard still types (the input view keeps first responder). Off gives
  every touch back at once, no reconnect.
- **Clear of it, the picture keeps its touches** (2026-12-25; Noah: "when the Device is in portrait and the controls don't
  overlap at all with the screen, I think the picture could be touchable same as when the controller is not active […] This
  would obviously not be enabled if the user was using the Sill full screen functionality and then the controller"). Until
  then it took none upright either.
  - *The rule* (`TouchPadRoom.pictureTakesTouches`): the picture takes touches exactly as with the controller off (the same
    views and settings) wherever the controller's place lies nowhere over the picture's. Both are the layout's own rectangles
    (`Standing.rect`, `Standing.picture`), so no device is named: upright on an iPhone, the Duo's cover, the Duo open flat and in
    its laptop pose, and an iPad, 90 points or more apart. On its side the controller lies over the picture: none. In Full
    Screen the picture's place counts as the whole window, wherever in it the picture lies: none, in every pose.
  - *No switch* (Noah: "Don't add a switch. I don't think it's necessary. The picture is very far away from the controller").
    A real controller changes nothing about touches, as before.
  - *A finger that slides:* a touch is whose it began as until it lifts. One that began on the picture and slides onto a control
    presses nothing; one that began on a control or on the small trackpad never reaches the picture. A thumb on a stick and a
    finger on the picture work at once, each counted by its own view.
  - *Pinch to zoom:* the zoomed picture grows inside its pane and is cut off at its edges, so it never comes under the controls.
- **Where:** sideways, over the picture's pane (open flat, the cover, the book pose: everything off the fold, View and
  Menu either side of it). Upright, **in the trackpad's place**: no trackpad drawn or reachable (`Placement.trackpadShown`).
  The halves (an iPad, the Duo open flat or in the laptop pose, below the fold) keep their key row, which holds their
  Keyboard key; a phone (an iPhone, the Duo's cover) gives the controller the key row's place too while the keyboard is
  down (`Placement.phoneArea`): row 1 keeps the Keyboard button, and with the keyboard up the rows lift above it as
  ever (the controller then lies under the keyboard). Never under the camera on the cover: the controls keep
  clear of the window's safe area wherever it reaches into their area.
- **Full Screen moves nothing** (2026-12-22; Noah: "I wouldn't move the buttons up when you fullscreen, otherwise muscle
  memory is lost when everything shifts. Use the same locations as when not in full screen"): one view over the layouts
  (`TouchPadLayer` in StreamScreen), at the place the layout with the controls shown gives it (`TouchPadRoom.standing`),
  whether they are shown or not, on every screen and in every pose. Until then Full Screen gave it the whole screen, or
  the lower half upright, and every control jumped.
- **Low on its side** (2026-12-22; Noah: "Ideally, the landscape mode could get more compact towards the bottom of the
  screen, portrait on inner screen looks good!"): on its side the parts stand as near one another as upright and at the
  foot: the D-pad and the face buttons just over the sticks, trigger and shoulder side by side right over those, View and
  Menu at that row's inner ends (`TouchPadLayout.Side.row`). Two more were drawn beside it for him and stay behind the
  DEBUG argument `-SillTouchPadSide` until he has chosen: `stacked` (the trigger above the shoulder as before, all of it
  moved down, View and Menu between the sticks) and `lowest` (the D-pad and the face buttons down beside the sticks).
  Upright: unchanged.
- **From edge to edge on the Duo's cover** (2026-12-22, `TouchPadRoom`; Noah, his Duo upright: "Doesn't use whole width").
  There the safe area is the camera's whole column, 84 points from top to bottom, though only its camera end holds
  anything. Where the camera is not in the controller's place, the column is room like the rest, as for the rows and the
  picture: 14 points from both edges (the rows' own inset), the two sides mirrored about the screen's middle, over the
  home indicator. Upright its place already stands in from everything round it, so it takes no further margin: the sticks
  go from 37 to 45 points, sideways to full size. A place with the camera in it, and a device that says nothing of the
  camera, keep the whole column clear, as before.
- **In an iPad's small window** (2026-12-24, branch `sim-fix-controller`; the photos of an iPad mini and an iPad Pro): the
  halves kept half of the window for the picture, so the controller had 156 points of height in the mini's narrowest window
  and its last resort drew the controls on one another. While Touch Controller is on the picture now gives the controller what
  it needs (`TouchPadRoom.halves`, `leastRoom`: 224 points of height, 290 in the narrowest place), as an iPhone's picture,
  never half its screen, does; both key rows stay, for the Keyboard key. It goes by the switch, so nothing moves as Settings
  or Apps opens over the stream. Larger windows, an iPhone and the Duo are as they were. Where even that is too short (a
  window under about 600 points tall) the picture keeps 100 points and the controller is drawn smaller as a whole
  (`TouchPadLayout.shrunk`), never one control on another.
- **It says why no game has it** (2026-12-22; Noah: "Can it even be used on a game?"): while the Mac's word is that it
  makes no controller of it (`GamepadPolicy.waiting`: this version can't, the Mac's switch is off, not paired, locked, four
  players already, an older Sill), one line stands in its middle (`TouchPadRoom.note`; none where there is no room, an
  iPhone SE upright) and under Touch Controller's row in Settings. It goes as soon as games have it. A Mac that cannot make
  one says so whatever its switch, so nobody is sent to turn on a switch that would do nothing.
- **It stays plugged in on the Mac** (2026-12-21): from its first showing until its switch goes off (since 2026-12-24 after that too, §3c), as a real controller
  does from its connecting. Settings, the Apps list, Control Center or a turn of the device takes its view away: everything
  on it is let go, and the list still has it, so the game keeps its player. Until then each of them unplugged it, and the
  game said its controller was disconnected.
- **Touch:** UIKit, every finger on its own, no recognizer, no animation: `touchesMoved` hands the new state to the link
  at once. A finger may slide between the face buttons; a quick tap on a stick clicks it (L3, R3); a light tap of the
  system's haptics on each press and each direction of the D-pad.
- **The D-pad (2026-12-23; Noah: "The DPAD is awful, make it shaped like an Xbox DPAD with 8 directions"):** a round dish
  with a cross raised in it, its four arms reaching for the rim, the four corners between them the diagonals; the arm held
  lights, and for a diagonal both arms and their corner. A quarter larger (66 points in radius at full size, 40 at the
  least; 52 and 32 before), in room the face buttons' side needs anyway, so nothing else is smaller for it. Eight ways of
  45° each; a direction is kept until the thumb is 5° past the line to the next, and over the middle to 15 % of the way
  out (it is taken from 25 %), so a thumb slides round it without lifting and a resting one holds.
- **L3 and R3 (2026-12-23; Noah: "Also add L3 and R3 buttons"):** a small round button beside each stick, at its foot
  toward the outer edge, under the D-pad and the face buttons, where the thumbs rest anyway (`clickAngles`: over the stick
  toward the middle where that has no room; every real area has). Held as long as the finger is, wherever it goes; slid onto the
  stick, the finger steers with the stick clicked in (to run), as a thumb does on a controller. A quick tap on a stick's cap still
  clicks it. The other way drawn: no buttons, the names on the sticks' caps (`-SillTouchPadClicks cap`); it cannot be held,
  and nothing but the name says that a tap does it.
- **The sticks' feel (2026-12-23; Noah: "the joysticks dont have sensitivity it seems"):** a thumb that lands on the cap moves
  the stick from where it landed, so a small push is a small push wherever the thumb rests; by the rim it is a push there at
  once, as before. From nothing to full in even steps.
- **Arrangement A (Noah, 2026-12-20: "arrangement A"; B, everything on one low row, not built):** the D-pad at the outer
  left edge and the face buttons at the outer right edge at mid height; the two sticks below them and **inset** (nearer
  the middle, left and right mirrored, about a quarter of the area in where there is room); the triggers and shoulders
  in the top corners upright (the trigger above the shoulder, or at the edge beside it where the area is short); View and Menu
  at the top either side of the middle or the fold. `TouchPadLayout.controls` takes the largest scale at which nothing
  overlaps, from full size (sticks of 62 points, a sideways phone's pane and larger) down to the least that keeps every
  control 44 points to the touch (sticks of 34, face buttons 42 across with a 52-point circle each), the margin 16 then
  8 points. In the narrowest areas (an iPhone SE upright's key row and trackpad) View
  and Menu had no room at the top and stood between the D-pad and the face buttons; since the trackpad they stand between LB and RB. Checked over every real area (the Duo's poses, iPhones from
  the SE to the Pro Max, iPads) and every size from 375 by 220 points (350 by 260, 290 by 280) up: inside the area and its safe
  area, nothing within 8 points of anything else, every point of a control taking it.
- **A trackpad in its middle** (2026-12-25; Noah: "can you add a touchpad in the center of the controller? that can be disabled
  in settings with a toggle", "kind of like a PlayStation 4 or 5 controller shaped trapezoidal-ish thing", "I want the trackpad to
  act the same way that the regular sill trackpad works. The trackpad is on by default with a switch in settings to turn it off").
  - *Switch:* **Trackpad**, under Touch Controller while that is on (`Sill.touchControllerTrackpad`), **on**. Off: the controller
    as it was before it, View and Menu too (below).
  - *Shape:* `TouchPadTrackpad.shape`, one plain trapezoid flat at the top and the foot, a little narrower at the foot, its corners
    round: the largest that fits in the middle of View and Menu, wholly above the sticks, 16 points from every button and 20 from a
    stick, at most 400 by 170 points, left out under 100 by 52 (an iPad's Slide Over). An iPhone SE's stands beside that middle, whose
    X button reaches further in than the D-pad. In the book pose it lies across the fold ("Let it go across the fold. That's fine").
    Found once for each arrangement, in about 2 ms at the most.
  - *Hidden until touched, where it is over the picture* (`TouchPadTrackpad.Pane` says when, `TouchPadPane` draws; Noah, 2026-12-25:
    "generally hidden most of the time […] like a piece of glass getting hit by sunlight and appearing", "I think the glint should
    come from where the finger touches it", "it should stay until the person lifts their finger. I would say, under half a second
    is pretty good"). On its side and in Full Screen nothing of it is drawn until a finger is on it, and it takes touches all the
    same. Under a finger it comes in 0.16 s, light spreads through it once from where that landed, a patch of light follows the
    finger, and it is gone 0.4 s after the last one lifts. **Clear of the picture**, upright, it is there all the time ("You don't
    need to hide the trackpad in portrait because it's not on top of the picture"): a still pane, lit by a finger the same way.
    `TouchPadRoom.overPicture`, the same two rectangles that say whether the picture takes touches.
  - *One glint as the controller appears* over the picture (turned on, back from Settings or another app), from the pad's middle,
    0.6 s after, so people learn it is there; none when it is turned or laid out again. A default for Noah to confirm.
  - *The glass is the system's* on iOS 26 and later: SwiftUI's `glassEffect(_:in:)` with the pad's path as its shape, in a view of
    its own (UIKit's `UIGlassEffect` takes rounded rectangles alone); the clear variant over the picture, the regular one on Sill's dark ground.
    Its `interactive()` answers only touches that begin on the glass, which are the trackpad's here, and scales what is touched,
    so the light is Sill's: two gradients, there while it shows. Before iOS 26 the pane is drawn as the mockup has it, cool and pale.
  - *Reduce Motion*: it comes and goes without the light spreading. *Reduce Transparency*: the system frosts its glass; the drawn
    pane is dark. *Increase Contrast*: the system gives its glass a border, and over the picture a thin still line stays at rest.
  - *Its cost:* none at rest over the picture (nothing to composite, no clock). While it shows, the system samples and blurs the
    picture under it at every frame of the picture. Upright it lies on still ground, sampled again only when something under it changes.
  - *Two controls make room, on two screens alone* (`TouchPadLayout.cleared`): on an iPhone SE upright View and Menu go from between
    the D-pad and the face buttons up between LB and RB; in the Duo's laptop pose they go beside LB and RB, as on its side, and the
    trackpad is about twice as tall. The same rule reaches the Duo's cover upright on an iOS that says nothing of its camera. Every other
    control stands where it did: the check holds one number over the frames of 2,413 areas, taken from main's layout.
  - *It is Sill's own trackpad:* `TouchPadView` lays a `TrackpadSurface` in the outline, handed everything the usual one gets
    (`TrackpadView.hand`), so its clicks, scrolls, holds and drags, three-finger gestures, Pinch, Trackpad Speed, Reverse Scrolling,
    Follow the Pointer and the key row's latched keys are the usual one's code. A finger's travel is measured as on the usual
    trackpad of that place (`TouchPadRoom.Standing.travel`), not by the small one's width, which would throw the pointer
    across the screen: on its side, by the whole picture, as in Trackpad mode. The Mac's pointer shows wherever it is, on its side
    and in Full Screen too (`TouchMode.showsPointer`).
  - *Whose a touch is* (`TouchPadLayout.taker`): what lands in the outline is the trackpad's until it lifts, everything else a
    control's or nobody's. A thumb that slides off a stick over it still steers, a finger that slides off it presses nothing, and both
    work at once.
  - *The line that says why no game has the controller* stands in it, on a dark plate of its own while the pane hides, where it holds it (110 by 60
    points inside); elsewhere Settings alone says it.
  - *Nothing new goes to the Mac:* the same pointer, click and scroll messages as the usual trackpad's, so any Mac takes them.
  `Scripts/trackpad-mockup/build.sh OUT.html` draws it on every iPhone, the Duo's poses and iPads, with its sizes.

## 11. Latency (2026-12-20, Noah: "Lowest latency highest performance possible!")

The path: the controller's report → iOS (Bluetooth or USB) → GameController's buffered input on `sill.pad` → the
coalescer → TCP (no Nagle) on the session's connection → the Mac's network queue → `sill.pad` → the report a game reads.

- **Cut on the device:** each report is read whole from GameController's buffered input (`GCController.input`,
  `inputStateQueueDepth` 16), not element by element: one state per report, none dropped, no tap lost however fast.
  The coalescer's spacing went from 4 ms to 1 ms, so it never holds back a controller (Bluetooth reports every 4–8 ms,
  a cable every 1–4 ms); the Mac takes up to 1,000 states a second (500 before). Still one in flight at most (the
  newest wins, a tap rides along), straight to the connection, never behind a file or a fence.
- **Measured:** the device's part by the `gamepad` check (the coalescer on a virtual clock, reports at 125–1,000 a
  second), the Mac's part by the loopback gate's `rates` (250 and 800 states a second) on the build before and this one;
  the numbers are in the step file.
- **Not cut, and why:** the Mac reads a header and a payload in two receives (shared by every kind; microseconds);
  PadHub hops from the network queue to `sill.pad` (one dispatch, tens of microseconds, keeps every rule on one queue).
- **What only hardware decides:** the controller's own report rate and Bluetooth's interval (4–8 ms; iOS's Game Mode
  shortens a wireless controller's: §12's last paragraph), Wi-Fi's uplink (a few ms at home, more over peer-to-peer
  Wi-Fi, and the power-save sawtooth Sill's ticks already keep away), the game's own polling, and the picture's way back.

## 12. Without Apple's entitlement (2026-12-20)

Read from the macOS 27 SDK and Apple's documentation; nothing tried on this Mac.

- `IOHIDUserDeviceCreateWithProperties` and CoreHID's `HIDVirtualDevice`: "the entitlement
  com.apple.developer.hid.virtual.device is required to validate the source of the device" (IOHIDUserDevice.h).
- A DriverKit virtual HID driver: `com.apple.developer.driverkit.family.hid.virtual.device`, which Apple's page says to
  request through the system-extension request form; also Apple's to grant, then a system extension the person
  approves, and Sill in /Applications. Not sooner, and heavier.
- GameController on the Mac makes "synthetic HID devices" only for itself (GCSyntheticDeviceKeys.h); it has no way for
  an app to make one, and `GCVirtualController` is iOS's alone.
- The phone as a Bluetooth controller to the Mac directly: iOS gives apps no way to be a HID device over Bluetooth.
- So **no sound way** exists without the entitlement. The one thing a Developer ID app may do today is post keys and
  pointer moves (CGEvent, under the Accessibility grant Sill already has): the fallback below, which Noah declined.

**No fallback (Noah, 2026-12-20: "No fallback").** A keys-and-mouse stand-in until Apple grants the entitlement was
described to him and declined; nothing of it is built or offered.

**Game Mode on the device (Noah, 2026-12-20: "Turn on game mode for the app when the virtual controller is active or
a Bluetooth controller is connected. Otherwise, keep it off").** What exists, read 2026-12-20 from the iOS 27.1 SDK on
this Mac and Apple's pages:
- **No run-time control.** No public symbol in the iOS 27.1 SDK's headers or Swift interfaces turns Game Mode on or off,
  asks for it, or reports it (searched every framework for "game mode"; GameController, UIKit, SwiftUI, GameKit,
  ActivityKit, BackgroundTasks have none). The only symbols are private (CoreFoundation's
  `__kCFURLApplicationPrefersGameModeDisabledKey`, CoreSpotlight's internal `registerForGameModeChange`): never used.
- **Only the bundle:** `LSSupportsGameMode` (iOS 26 and later) or the older `GCSupportsGameMode` (iOS 18) in Info.plist
  makes an app eligible; "the OS decides if it is ok to enable Game Mode at runtime" (Apple's answer, developer forums
  thread 782343); an Apple engineer: "OS decides w.r.t. LSApplicationCategoryType", and the key set to false keeps it
  off (thread 764575). Apple's support page: "When your game enters full screen, Game Mode automatically turns on",
  and the person turns it off per app in Control Center (Game Overlay › Controls › Game Mode), where it "remains off for
  that game until you turn it on again". It "doubles the Bluetooth sampling rate" for wireless controllers.
- **What starts it:** Apple's pages name a game entering full screen and nothing else; a controller connecting is not
  named as a trigger, and no page says a controller can keep it on or off.
- **So his words cannot be built as said.** Eligibility is all or nothing, for the app's every session, and iOS, not
  Sill, turns it on, and only for an app it takes for a game (a developer reports Game Mode came on for a development
  build and not for the same app installed from the App Store, thread 808612). Two choices for Noah: (a) `LSSupportsGameMode` true (and
  `GCSupportsGameMode` true for iOS 18 to 25): eligible always, whatever controller is connected, with the person's own
  Control Center switch; it may not come on at all from the App Store while Sill's category is not Games, and whether
  App Review accepts the key in an app that is not a game is not known; (b) leave it out, as now: Game Mode stays off. Not added until he picks.

## 13. Combine Controllers and Connected Controllers (2026-12-25)

Noah, 2026-12-24: "With the double sending, won't some games detect 2 controllers or no?" … "What if virtual controller is enabled
and a Bluetooth controller is also connected? Do they overlap or do you get 2 users?" … "Make it a toggle in controller settings off
by default and show connected controllers in the controllers settings page."

**The answer, as it is with the switch off:** two players. Each controller connected to the device, and the touch controller, is a slot
of the device's four and a game controller of its own on the Mac, player 1 to 4 in the order they came. A game for one player usually
listens to player 1 alone. (Steam's reports, §3c, are two forms of one controller's state, not two controllers.)

**Combine Controllers** (Settings › Game Controllers, `Sill.combineControllers`, off): all of them are one player.
- A button is held while any of them holds it. A trigger is pulled as far as the one pulled furthest.
- **Two sticks pushed at once:** the one further from its centre counts, whole, never a sum or a mixture; the left and the right
  stick each for itself. Pushed exactly alike, the controller that came first.
- One of them unplugged, or the touch controller turned off, lets go of its own buttons alone; the player stays.
- Turned on or off in a game, what is held goes on under the new players. On: the first player the device has is the one player, and what
  becomes of its others turns on whether anything was pressed or moved on any of them since they were made (`Player.used`):
  - it was, so a game may be running: they are let go and kept at rest while the device is connected, as the player of an unplugged
    controller is (§3c). No game sees a controller disconnect (until 2026-12-28 it did: they went at once). Turned off again, they
    are the same players as before. A game started later while that device is still connected finds the resting one too.
  - it was not: they go at once, so a game started afterwards finds one controller.

**Where it is made: on the device** (`GamepadPolicy.Combiner`), before anything is sent. So it works with every Mac that takes
controllers, and there is no Mac for which the switch has to be unavailable. The wire gets two optional fields in the list
(type 2): `combined`, by which this Mac makes the first player the one and lets the others go, and `parts`, the names for the Mac's Settings and log. A Mac
before them skips both: it has one controller of the device's, by the name "Combined Controllers", and lets the other go because it left the list.

**Connected Controllers**, on the same page, nothing when there is none: each controller iOS reports, whether Game Controller is on or
not, with "Player 1" to "Player 4", "Player 1, combined" where others are the same one, or "Not in use" (its switch is off, or the Mac
has none of it, the reason standing under the switch), and what it reads now, live. The touch controller while its switch is on; just
turned on it "Joins when Settings closes.", since it has no slot before it shows. One Sill cannot read says so. The Mac's Settings ›
Streaming names the same players: "Player 1: iPad (Touch Controller + Xbox Wireless Controller)."

**The D-pad's light** (Noah, 2026-12-24: "when you click one of the diagonals on the D pad, the rectangles overlap, so make them
smaller when selected, if that makes sense"): each arm lit from its end to the middle of the cross, so the two of a diagonal lay on one
another there and that part was brighter. What is lit is now one shape, and no part of it is lit twice (`TouchPadLayout.dpadLight`).
Nothing else of the layout moved.
