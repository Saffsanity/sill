# Compatibility floor

What every later host and device keeps: CLAUDE.md's "Compatibility floor" until 2026-11-18,
moved here word for word. CLAUDE.md keeps its headline rules, in short.

The first public builds (Sill for iPhone and iPad from the App Store, Sill.app from GitHub) set it
for good. Sill.app changes only when its user downloads a new version (its update check only points
at one), and a device can stay on an old version (automatic updates off, an iOS the next version
dropped). So every later host keeps serving devices from the first public build on, and every later
device keeps working with Macs from the first public build on, or each says why
(docs/update-notice-plan.md):
- Kept as they are: the home door as Sill.app 1.0 ships it, TLS with pairing at home
  (docs/home-pairing-plan.md, branch `home-pairing`; it ships before 1.0, Noah 2026-09-25), not
  the plain-TCP `_sill._tcp` door, which only development builds and the CLI without `--pairing`
  keep; the ALPNs `sill/1` and `sill-pair/1`, which every host offers for good at both doors
  (`RemoteTLS.serverALPNs`: a later generation's `sill/2` only ever goes beside them); the 14-byte
  header; kinds 0–28, 32, 44 and 47 and their payloads (HEVC with ParameterSets; the JSON of
  Switcher, Input, Viewport, HostSettings, Remote, Compatibility, Pointer, MacMenu, Gesture and
  Clipboard; 44, a device's keyframe request after its picture was interrupted, empty, which a host
  from before skips; 47, the Desktop's next stop, empty, below; 45, an Apple Pencil's, and 50, the cursor's kind, with Pen.swift's JSON, once a
  public build carries them, below; 55, game controllers (Gamepad.swift: types 1 and 2 device → host only to a
  host whose list says `gamepads` 1, type 4 host → device only to a device whose hello says `gamepads` 1, type 3 kept
  for rumble; type 1's binary layout and its 88-byte cap, the button bits, PadList's and PadStatus's fields and the
  states' words; PadList's `kind` `touch` and `has` `attached`, 2026-12-20, read as `other` and ignored by a host
  before them; PadList's `combined` and a pad's `parts`, 2026-12-25, left out unless the device combines its controllers and
  skipped by a host before them, to which the device then has one controller), once a public build carries it; 57, native
  touch (NativeTouch.swift: JSON TouchFrame, device → host, `on` only to a host whose list says `nativeTouch` at all, a
  stroke of `touches` begun only while it says 2; the words `up` and `cancel`, numbers 1 to 10, the 0.1 s repeat a host's
  0.7 s of patience rests on), once a public build with it turned on carries it; 29 to 31, 33 and 35 to 42 stay
  free, pull request #66's; 46, 48, 60 and 61 are held for work being built, as the
  list of held numbers in StreamMessage.swift says, where every new kind's number is claimed
  first; and 43 is the Mac's sound's, below), inside `sill/1` at both doors (19 and 20 on their own
  `sill-pair/1` connection, the
  next bullet); the ping echo; a viewport (kind 9) within `ViewportBounds`, each side 1 to
  16384 points and a text scale 0.25 to 4 or none: every device build's is, a host from
  2026-10-29 on refuses any other whole (security scan, finding 4), so a later device keeps
  within them; a
  kind 16 within 2 s of the first window list, one per connection since Sill for Mac 0.5.1 (away
  from home, docs/remote-bundle-plan.md §4): its `settings` the pair that connection's controls
  set (the away quality for a device away), and its optional `away` (AwayQuality, from a host with
  an identity: Sill.app, SillHost --remote or --pairing) and `link` (LinkReport, only while a link
  does not keep up; its `state` a string,
  which a device reads as keeping up when it does not know it); kind 22's `reason`, `message` and
  `reconnect`; the
  Mac's menus as MacMenu.swift has them (docs/menu-bar-plan.md §3):
  a kind 27 without an id is the device's subscription, and only a subscriber is served (another
  connection's fetches and choices are answered "The menus changed…", nothing read or pressed); an
  id is a path of child indexes that names one item for every device within one version, and a
  request of another version is answered with that note and never acted on; a fetch and a choice
  carry the title the device showed, and the host reads or presses only while the item there still
  has it; a device's tokens come back in `answering`; the fields as they are (MacMenu's `version`,
  `app`, `bundleID`, `menus`, `answering`, `menu`, `items`, `more`, `pressed`, `stale`, `note`;
  MacMenuItem's `id`, `title`, `separator`, `enabled`, `mark`, `key`, `submenu`; FetchMenu's and
  PressMenuItem's `version`, `id`, `title`, `token`); a trackpad gesture (kind 28, Gesture.swift)
  goes only to a host whose window list says `gestures` 1 or more, as one of its six names with
  `fingers`, and a later generation of gestures says 2 and goes only to a host that says so; the
  clipboard (kind 32, Clipboard.swift, docs/clipboard-plan.md) goes from a device only to a host
  whose window list says `clipboard` 1 or more (an Int: 1 is text, a later generation with images
  says 2), and from a host only to a connection that sent a kind 32 and no `stop` since: any kind
  32 subscribes, `{"stop":true}` ends it, `text` (at most 256 KB, the JSON at most 1 MiB) becomes
  the receiver's clipboard, `image` is reserved for that later generation; a subscription says what
  the device takes, `{}` being text alone, so a host sends `image` only to a connection whose
  subscription carries a later field saying it takes images (`"accepts":2`, say), never to one that
  sent `{}`; a hardware keyboard's characters (letters, digits, Space, Delete…) go to a host as keys
  only when its window list says `keyRepeat` 1 or more (it repeats a key held between its down and its
  up, #162), to any other through iPadOS's text system as they always did; the ISO keyboards' two extra
  keys (Non-US \ and #, `ISOKeys`) with ⌥ and neither ⌘ nor ⌃ go to a host as keys only when it says
  `keyRepeat` 2 or more (it has them: KeyStrokes.virtualKeys, 2026-11-29), to any other, which drops
  them, through iPadOS's text system, and a device from before reads 2 as 1; a JIS keyboard's Kana and
  Eisu (USB HID 0x90 and 0x91, `LanguageKeys`, #480) go to a host as keys only when it says `keyRepeat` 3
  or more (it has them, 2026-12-15) and the Mac types the characters, to any other, which drops them,
  through iPadOS's text system, and a device from before reads 3 as 2; a locked Mac's window list
  (docs/locked-mac-plan.md): `locked` true with no windows and no `clipboard` while the Mac is locked or
  another user, the login window or nobody is on its console, and `offConsole` true in that second case,
  both left out otherwise, so an unlocked list is what it was; a device that knows them says why the list
  is empty, and while locked a host sends no picture of the Mac (a placeholder frame at most), which also
  replaces the last picture of a device from before them, but off console with its user's switch on (Show this
  account while another user is on the screen, docs/off-console-plan.md), when it streams this session's own desktop
  and windows to every device and sends a device whose hello says `offConsoleView` 1 the list with its windows and
  `offConsoleView` true (every other device the locked list: a later host keeps both keys' meanings); with
  `locked` and not `offConsole`, `lockOnSills` true while the lock screen streams from Sill's own display with no
  real screen working (LidLock.typesBlind, 2026-12-15), left out otherwise and by every host before: a device
  that knows it says the password can be typed though its field may not show (LockedMac.blindLine), one from
  before skips it and shows the lock screen as it did; the
  Desktop's stops (DesktopDisplays.swift, issue #91; public since both apps' 0.6.2): the window list's
  `desktopDisplays` (how many stops the Desktop has, 2 or more), `desktopDisplay` (the one it shows, or
  comes back to while a window streams, counting from 1 in the order a step goes through them) and
  `desktopDisplayNames` (each stop's name in that order, empty when it has none), all three left out
  with one stop, while the Mac is locked or another user is on its console, and by every host before
  them; kind 47, empty, goes from a device only to a host whose list says `desktopDisplays` 2 or more, or `desktopReturns`
  and asks for the next stop, and since a host from 0.6.2 reads no payload, a later device sends one
  (pull request #296's `{"number": n}`, a stop chosen by name) only to a host that says it takes it;
  the Mac's sound (kind 43, Audio.swift), once a public build ships it, a beta or not:
  its two types (a JSON AudioFormat, then packets whose layout never changes: a new layout is a new
  type), AudioFormat's fields, the hello's `audio`, `sendAudio` and `audioNote`, kind 43 only to a
  device whose hello lists a codec the host makes, and the reader's caps, which a later host keeps
  within (a device drops a message past them whole): a format at most 4 KB, a packets message at
  most 16 KB (`AudioMessage.parse`), so a host that batches packets never puts more than 16 KB in
  one message; an
  Apple Pencil as a pen (kind 45, Pen.swift; PR #175), once a public build carries it: it goes only
  to a host whose window list says `pencil` 1 or more, as the phases `hover`, `down`, `move`, `up`,
  `cancel` and `leave` with at most 32 samples (`PenInput.checked()` is what a host acts on), each
  sample's `t` the milliseconds since its stroke's down (none on the down or a hover; the host's
  stroke clock times the stroke by it, never after now), and a later generation says 2; kind 26's
  `seen` counts every input message the host read on that connection, kinds 8 and 45 (SessionLink's
  `inputsOnSession` counts the same on the device); kind 50 (Viewport.swift's CursorKind,
  `standard`; 46 when it was written, now the camera's) goes just before the kind 14 it describes,
  and a device that gets none takes the cursor as standard; the window list's `macBattery` (MacBattery.swift,
  2026-12-20; once a public build carries it): `percent` 0 to 100 and `charging` true or left out, `{}` for a Mac
  without a battery, the field left out by a host that says nothing, in every list (a locked Mac's too) and the list
  sent again to every device when it changes, which a device from before it takes as the same list; and its `lowPower`
  (2026-12-22), true while the Mac is in Low Power Mode or left out, which an older device skips and an older Mac never
  says (the device then shows the level's colour alone).
- The Bonjour TXT key `v` (VersionTXT, #496, Sill for Mac 0.7.1): the Mac's version of Sill, "0.7.1", or
  with a nightly's build "0.7.1 (1712)"; a device before 0.7.1 reads only `r` and `p` and skips it, a
  Mac before says none and its rows show nothing extra. A device shows only a value in that form and
  acts on none: the record is anyone's to forge.
- The Bonjour TXT key `e` (EthernetTXT, Sill for Mac 0.7.1): where the Mac's Ethernet answers, only while it has
  one beside its Wi-Fi on the same network: base64url of a ChaCha20-Poly1305 box whose key is HMAC-SHA256 of the
  recognition key over "sill-ethernet-v1" and whose nonce is the 12 bytes of the record's own `r`, around the home
  door's port (2 bytes, high first), the address (4 or 16) and, when it has one, the last 8 bytes of its fe80::/64
  address. The label, the layout and the four lengths (22, 30, 34 and 42 bytes) never change: another layout takes a
  key of its own beside this one. A device before 0.7.1 reads `r`, `p` and `v` and skips it; one that cannot open it
  (not paired with that Mac, a newer key) and one whose dial of it is not answered within a second dials the row as it
  is listed; a Mac before says none, and its row is dialled as ever.
- Kind 16's `cameInOn` (HostSettingsState.CameIn, Sill for Mac 0.7.1): which of the Mac's own links that connection
  came in on, `cable`, `ethernet`, `wifi` or `direct`; left out by every host before, on loopback and away from home. A
  device before skips it; one that gets none, or a word it does not know, goes by what it dialled. The words never
  change, and a later host may add one.
- Kind 16's `directWireless` is the setting, never whether the Mac offers the direct path this moment: a Mac on
  0.7.1 or later that rests it (DirectRest) still says `true`, so a device of any version goes on remembering it as a
  Mac to look for nearby. Nothing on the wire says that it rests.
- Unlock with Face ID or Touch ID (kind 51 `unlockTyping`, UnlockTyping.swift, docs/unlock-biometric-plan.md; #506
  by mrandika, built on in branch unlock-biometric-080; no public build has it yet, so this sets its floor): the
  window list's `unlockTyping` (1) only from a host whose own switch, Let devices unlock this Mac, is on, left out
  otherwise and by every host before; kind 51 device → host (JSON `UnlockRequest`: `password`, `token`) only to a
  host whose list says 1 or more, on a session the Mac says is paired, over TLS pinned to the saved Mac's key; host →
  that device alone (JSON `UnlockAnswer`: the same `token`, `result` a raw value of UnlockTyping.Result: `typed`,
  `unlocked`, `offConsole`, `notPaired`, `invalid`, `tooSoon`, `off`, `untypable`, `capsLock`). A device reads a
  `result` it does not know as a refusal, so a later host may add one; the raw values never change. A host whose
  list says 2 (polish-071) also follows each typing with a second `UnlockAnswer` of the same `token`, `result`
  `typed` again and `follow` (`unlocking` or `stillLocked`, what its own witnesses then say); a device of 1 reads it
  as the same answer, which changes nothing, and keeps its own 5 s clock; a device of 2 says "still locked" only on
  the host's word. An older
  device never sends 51; an older host never says `unlockTyping`, so no device sends it 51, and one that came anyway
  is skipped as `.unknown`. A host refuses 51 whatever it says once its switch is off. A locked list also leaves
  `unlockTyping` out while no witness of the host's says the screen is locked (`LockPolicy.lockSeen`), and says it again
  in a new list once one does: every device reads a missing one as no Unlock to offer, so nothing new is on the wire.
- Kind 56 (DictatedBreaks.swift's `DictatedBreak`, Dictated Line Breaks across a chat box's lines), once
  a public build carries it: a device sends it only to a host whose window list says `dictatedBreaks` 1 or
  more, and a host sends it only in answer to one. `{"ask":n}` follows the kind 8 ⇧Return of a dictated
  line break; `{"answer":n}` or `{"answer":n,"field":f}` answers it (a field number only where ⇧Return is a
  new line there); `{"field":f,"backspaces":b,"text":t}` is a correction the host types only while field
  `f` has the keyboard and still takes ⇧Return as a new line (at most 4,000 of each), else
  `{"dropped":f}`, after which the device forgets what it typed. Nothing of the field's text, app or kind
  goes to the device. Every field optional; a later generation says 2 and goes only to a host that says so.
  Generation 2 (branch ios-suggestions, 2026-12-27): `{"after":a,"backspaces":b,"text":t,"otherwise":o}`, device → host, only to
  a host whose list says `dictatedBreaks` 2 or more: a correction by the device's own keyboard, typed only while the text before
  the cursor ends with `a`, which the device typed there (at most 200 characters, `b` never more than they are); else `o` alone is
  typed (what the person pressed) and `{"dropped":0}` answers. The host reads those characters to compare them, and keeps, logs and
  sends nothing of them; it holds other input 0.3 s at most meanwhile. A host of generation 1 is never sent one.
  Generation 3 (branch tap-suggestions-mac, 2026-12-28): the same message for a word picked on the device (Word Suggestions), with
  `"blind":true`, only to a host whose list says `dictatedBreaks` 3 or more: where the field cannot be read at all the host types it
  unchecked, as it typed every device's before; never where it read something else, nor where the app gave no answer in time. Such a
  host also takes away a field's own completion, selected behind the cursor, before any checked edit, and a second one waits its turn.
  To a host that says less a picked word goes as kind 8's text, backspaces first. A device of generation 2 reads 3 as 2.
- Stats for Nerds (kind 58, MacStats.swift, docs/stats-plan.md; branch stats-nerds), once a public build carries it: the
  hello's `stats` and the window list's `stats` (1: the device shows the Mac's figures; the host sends them); a device's
  kind 58 goes only to a host whose list says `stats` 1 or more, `{}` to subscribe its connection and `{"stop":true}` to
  end it (any other payload, or one past 4 KB, changes nothing; a later field in an ask still reads as one); the host's
  kind 58 is a JSON `MacStats` (`macOS`, `model`, `encoder` a string, `captured`, `encoded`, `skipped`, `encodeMs`,
  `encodeMaxMs`, `asked` (the rate the devices ask), `heldBy` (what holds the stream under it: "limit", "display" or
  "software", a later word shown as nothing), `displayHz`, `ageMs`, `ageMaxMs` (a frame's time from its capture until it
  left the encoder), and of the one connection it goes to `sent`, `dropped`, `link` ("cable", "ethernet", "wifi" or
  "direct", a later word shown as nothing; none away from home) and `linkMbps`; `askedMbps` is kept for a target held
  under what the Quality asks, and no Mac sends it yet; each optional, a field not known left out), at most once a second and 4 KB, only to a connection whose
  hello said `stats` 1 or more and that subscribed with no stop since. A later generation says 2 in both places.
- Connection Test (kind 62, ConnectionTestWire.swift, docs/connection-test-plan.md; branch connection-test), once a public build
  carries it: the hello's `connectionTest` and the window list's `connectionTest` (1 in both). Kind 62 goes only to a peer that
  said it, its type in the first byte. 1, device → host: a JSON `Ask` (`test`, the device's number for it, `step`, one of "start",
  "down", "up", "upEnd", "picture", "result", "end", `away`, and with "result" the `report`). 2, host → device: a JSON `Answer`
  (`test`, `to` the step it answers, or "end" when the host ends the test; `mac`, `picture`, `speedSkip`, `pictureSkip`, `away`,
  `mbps`, `resent`, `seconds`). 3, both ways: padding whose bytes mean nothing, host → device only after "down" and until its
  answer, device → host only between "up"'s answer and "upEnd". "picture" is answered twice, as it begins (`seconds`) and at its
  end (`picture`; since 2026-12-24 with `encoded`, `firstMs`, `standard` and `prioritized`, and in a `report` `arrived`, `slowest` and
  `first`: a side that says none of them earns no advice about its encoder). Every field optional, words as strings: a skip's reason or a link a reader does not know is read as "other" or
  not known. A JSON past 16 KB is dropped whole. A host takes each step once and in order, one device's test at a time, and ends
  the test at padding it did not ask for or past its limit (100 MB, 5 MB for a device away from home); it never closes the
  connection for it. A later step an older host does not know is ignored, so a later device must not wait for its answer for good.
- When the Mac's apps were last used and updated (kind 63, AppDates.swift; branch apps-favorites), once a public build carries it:
  the window list's `appDates` (1), left out by every host before and while the Mac is locked; a device's kind 63, JSON
  `{"of":"used"}` or `{"of":"updated"}`, only to a host whose list says 1 or more, and only while its Apps list is open and
  sorted by that date; the host's, only in answer and to that device alone, `{"of":…,"dates":{bundle identifier: seconds since
  1970},"system":[…]}`, an app without a date left out, `system` (the apps that are part of macOS) with "updated" alone. A word a
  host does not know is answered nothing; a later generation says 2. An older device never asks; it skips `appDates`. The
  favorites themselves, the sort and Show Favorites are the device's own and never sent.
- Settings' Favorites (2026-12-25, `SettingsFavorites`): which settings a device has in its list is that device's own, one list for
  every Mac, kept there and never sent, so nothing of it depends on the Mac's version. Its names are for good on the device
  (`SettingsMenus.Setting`): a later Sill never renames one, and keeps one it does not know.
- The device's screen's own fastest rate (2026-12-23), once a public build carries it: kind 9's `screen.hz`, an optional whole
  number of 24 to 1000 (any other read as none, the rest of the screen taken, never a refusal), beside `fps`, which stays the
  rate asked for now. A host makes the Virtual Desktop, and a screenless Mac's display, at the fastest of its devices', 120 at
  most; a device that leaves it out (every one before it, or one that does not know) counts as 120, as every device did. An older
  host skips the key and makes its display as it did. No kind and no hello field: a screen changes during a session (an iPad's
  window dragged to an external display), and the viewport is what follows it.
- The picture between arriving and the device's screen (docs/frame-pace-plan.md), once a public build carries it: kind 12's
  `shown`, `screenHz`, `overtaken`, `showMs` and `showMaxMs`, each an optional whole number a device leaves out where it does
  not know it (and in a second without a frame). For the Mac's log alone; an older host skips the keys, an older device sends
  none, and no host may act on them. Beside them, on the same terms, how evenly the frames came (docs/frame-pacing-plan.md):
  `repeats`, `macSkips`, `longestMs` and `held`.
- Text focus (kind 64, TextFocus.swift; pull request #500's number, hello field and message, issues #310 and #470; branch
  text-focus), once a public build carries it. Host → device: JSON `editable` and `secure`,
  both written, missing `secure` read as false, and secure true only with editable true. Only to a
  connection whose first hello says `textFocus` 1 or more; nil from every older device. Changes settle
  for 120 ms; a joining opted-in connection receives the current state, including false. Nothing is
  sent while pointer state is withheld, including the off-console view; the watcher resets to false
  while withheld or nothing streams, and publishes a fresh baseline when it resumes. `tap` true, left out otherwise: this
  device's own click (kind 8 or 45) was in the field that has the cursor; to that device alone, at every such click, the
  state unchanged or not; a device that does not know it reads the state again. A device brings its keyboard up on `tap`
  alone. Never a field's text, name, place or app. The window list's `textFocus` (1, in a locked Mac's list too): the host
  says taps and reads a device's kind 64; left out by every host before, to which a device sends none. Device → host:
  `{"stop":true}` (its switch off, and neither Swipe to Type nor Word Suggestions wanting word of it) and `{}` (either on again), which a connection
  starts as; anything else, or past 4 KB, changes nothing. `secure` covers a terminal's text too while the terminal keeps what is
  typed from other apps (since branch swipe-typing; before, false there). A later generation says 2 in both places.
  The window list's `textFocus` 2 (branch ios-suggestions, 2026-12-27): a
  device may ask `{"places":true}`, which a host of 1 reads as `{}`; each ask says all of it anew. Only to a connection that asked,
  kind 64 then says `place`, "text", "search", "code" or "closed" (a word a device does not know is a place it corrects nothing in),
  never beside `secure`, and `empty` true while nothing is written in a "text" place. The hello's `textFocus` stays 1: the ask is
  what opts in. Still never a field's text, name or app.
- Start on the Virtual Desktop (DesktopDisplays.swift; branch start-on-virtual), once a public build carries it: the hello's
  `desktopStart` (1: the device's own switch is on as it connects, or a quick launch goes to the Virtual Desktop,
  QuickOpenPolicy; left out otherwise, and on a connection a running session moves to) and the window list's `desktopStart` (1: this host starts such a device on the Virtual Desktop when
  nothing streams yet), in every list, a locked Mac's too. No kind of its own: the device asks for the Desktop as always
  (kind 6). A host before it skips the hello's key and starts the device on the main display; a device before it never
  sends it. A device whose Mac does not say it shows the switch dimmed. The device's button may count its stops from the
  Virtual Desktop: `desktopDisplay` and `desktopVirtual` keep their meaning and their order (the main display first, the
  Virtual Desktop last), and so does kind 47, whose cycle is one circle wherever a device starts to count. While nothing
  streams, `desktopDisplay` is the stop the Desktop comes back to or starts on, before its display is made too.
- The Virtual Desktop by name (DesktopDisplays.swift; branch virtual-by-name), once a public build carries it: kind 47 with
  `{"stop":"virtual"}` shows the Virtual Desktop from any stop and any window, waits for a change of the picture under way,
  and does nothing where it shows; only to a host whose window list says `desktopByName` 1, in every list, a locked Mac's
  too (the ask is refused while locked, as every kind 47). A host from before reads no payload and would step to the next
  stop, so a device sends it the empty kind 47 alone, and repeats a step it was not shown. Empty, kind 47 is the next stop,
  as ever; any other payload does nothing on a host that reads it. The hello's `desktopStart` 2: a quick launch that asks
  for the Virtual Desktop starts there whatever stop still stands; a host before it reads it as 1.
- Pairing as 1.0 does it (docs/home-pairing-plan.md §3): the Bonjour TXT keys `r` (the recognition
  tag) and `p` ("1" pairing required, "0" open, no `p` a plain door, any other value read as "1");
  a `sill-pair/1` connection is exactly one kind 19, with no hello (the device gate judges sessions
  only), and one kind 20, then the Mac closes it; kind 19's methods `qr`, `code` and, at the home
  door, `ask` and `cancel` (the remote door answers both `closed`), at `v` 1: a host answers any other `v`
  `closed` without counting a try, so a later method or proof format comes with a later `v`, never
  as a new method at 1, which a 1.0 host counts as a wrong code; kind 20's reasons `code`,
  `closed`, `expired`, `stopped`, `busy` and, after an ask, `shown`, `openOnMac` and `locked`, with
  their meanings (`PairResult.knownReasons`: a later reason comes with its `message`, which 1.0
  devices show as it is); an ok without a proof only as `method` "cable", to an ask that claimed
  the cable; and pairing is never refused for the device's age.
- Pairing over the USB cable with a question on the Mac (CableAsk, CableAskPolicy, 2026-12-27): no new kind and no new
  `v`. The Bonjour TXT key `c` is "1" while the Mac asks its person before it pairs a device on the cable, and left out
  otherwise; a device from before skips it, and with a Mac that says none a device does as it always did: a tap asks, and
  that Mac pairs it by itself. Kind 19 gains `waits` (the device keeps the connection open for the answer) and `plugged`
  (nobody tapped; sent only to a Mac that said `c`), both only on an `ask` with `cable`, and skipped by a Mac from before.
  To a device that said `waits`, and to no other, the Mac sends a kind 20 with `waiting` true before the last one, its
  `reason` `asking` or `locked`, again whenever that changes. The two new reasons, `asking` and `declined`, always carry
  their `message` for a device that did not say `waits`: a device from before shows "Click Allow on Mac mini, then tap
  Mac mini again." and is paired at that tap, or "Mac mini didn't allow this iPad. …"; locked, it gets `locked` as before.
  An ok is still `method` "cable" with no proof, to an ask that claimed the cable.
- Files (kinds 34 and 49, docs/files-plan.md, 0.7.0): kind 49's `reason` is a String, and a reason a
  build does not know is shown by its `message` (FilesCopy.reasonLine's unknown case, on both ends), so
  a later reason always comes with its words in `message`: `dark` (0.8, a device's Get Files nobody
  could see on a dark Mac) is the first, `tookTooLong` (0.7.1, nobody used its panel for 3 minutes) the second. Those words go in English whatever language the Mac is set to
  (`FilesCopy.wireLine`), as every sentence a Mac sends for a device to show: the two may differ in language and in version
  (Tests/checks/localization). The op
  `picking` (0.7.1) answers a device's own `pick`: its Open panel is up, `inPicture` or on the Mac's screen; a device before
  it ignores the op and goes on saying to choose on the Mac.
- The Sill Folder (docs/files-sync-plan.md, the files-sync draft): no new kind. Kind 49 gains the ops
  `syncList`, `syncPlan` and `syncAsk` (an op a build does not know is ignored, so an older peer skips
  them) and optional fields (`sync`, `folder`, `entries`, `steps`, `skipped`; a file's `sha256` and
  `base`); the hello's `sync` and the window list's `sync` (1, or 0 for the Mac's switch off). A device
  sends `syncList` only to a host whose list says `sync` 1; a host sends `syncPlan`, `syncAsk` and an
  offer with `sync` only to a device whose hello said `sync` 1 and that listed on that connection. A
  refused listing is a `syncPlan` with `reason` alone, which passes a locked Mac's gate as a refusal does.
  `syncList`'s optional `held` names the device's items that are there but left out of the round (a file over 2 GB, a
  file or a folder unreadable now, a folder with all it holds), which the Mac neither removes nor replaces; `syncPlan`'s optional `unreadable` counts the Mac's
  own (polish-071), and its optional `did` lists the Mac's own steps for the device's notices (files-followups; left out
  when the plan would not fit with it). A Mac without `held` read a held file as gone: the field came before any public build.
  Folders inside it (docs/files-sync-plan.md §11, the sync-folders draft): generation 2 of the same `sync` values, an
  Int that every reader compares with `>= 1`, so a peer of generation 1 reads 2 as "syncs". The window list says 2
  (`SyncPolicy.current`) where it said 1; the hello says 2. A device lists folders and paths (`SyncEntry.folder` and
  `leftOut`, both optional; `syncList`'s optional `depth`) only to a host whose list says 2, and a host plans with
  paths (the steps `make` and `prune`, a step's optional `folder`, paths in steps and sync offers) only for a device
  whose hello said 2 and whose listing says `depth` above 1. Every other round is the top level alone, as before:
  a generation-1 device lists its top level and is never sent a path, and a generation-1 Mac is never sent a folder
  or a path by this device (it lists the top level for it). Both generations came before any public build.
- Additive only (HostSettings.swift's rules): new fields optional, never renamed or retyped; kind
  numbers never reused; no new case in an enum an older peer decodes. `StreamSource` keeps its
  three cases (a new source goes in an optional field, with `active` still one of the three). A new
  `InputEvent` case, scroll phase or window command goes only to a host that said it takes it (a
  kind or a field only newer hosts send), and a gesture ends with a scroll phase the first build
  knows. So a two-finger pinch and turn (`InputEvent.magnify` and `.rotate` with their `PinchPhase`,
  PR #261) go only to a host whose window list says `pinch` 1 or more, and a device whose Mac does not
  say it zooms its picture instead; they join the list above once a public build carries them. And a switch
  of the device's hardware keyboard (`InputEvent.inputSource`, `InputSource`, #482, 2026-12-21) goes only to
  a host whose window list says `inputSource` 1 or more, with the language of the keyboard now selected
  (letters, digits and hyphens, 35 at most: a host answers nothing else), or with none, the device's Caps Lock
  pressed as the Mac's own (`capsLockSwitches` true says that the Mac's switches its input source); a locked
  Mac's list says neither. Any other host
  hears of no switch, as before, and a device from before skips both fields. A press of an Apple keyboard's
  function row as its icon says (`InputEvent.specialKey`, `SpecialKey`, #297, 2026-12-21) goes only to a host
  whose window list says `specialKeys` 1 or more, by a name of `SpecialKey`'s: the twelve are never renamed, a
  later one needs a later generation, and a host presses nothing for a name it does not know. To any other
  host, and to a locked Mac, whose list leaves the field out, the same key of the device sends the plain F1 to
  F12, keys every host has had since the first public build. A Mac whose keyboard layout is not a US one says
  what each key types in its window list (`keyLegends`, `KeyLegends`, #403, 2026-12-21), for the caps of the
  keyboard a device draws itself: a device from before skips the field, and without it a device draws a US
  keyboard. The order of its two arrays is `KeyLegends.order`, never changed; more keys would join at the end.
  A scroll gesture's and its coast's beginning (`InputEvent.scrollGesture`, #334, 2026-12-21) may carry
  `reversed`, true when the device's Reverse Scrolling turned its deltas against the fingers; it goes to every
  host, since one from before skips a field it does not know (`Tests/checks/scroll-mark` decodes it as such a
  host does), and without it, as from every device before, the deltas follow the fingers.
- A combination by its key's character (`InputEvent.combination`, `KeyCombination`; branch key-row-join, 2026-12-27), once a public
  build carries it: `{"combination":{"character":"z","modifiers":1048576}}` in kind 8, one press down and up, goes only to a host whose
  window list says `combinations` 1 or more. `character` is one character, a letter small, `modifiers` those that are part of the
  combination (`key`'s bits); the Mac presses the key that has it on its own keyboard layout and adds the Shift or Option the layout
  needs for it. A host from before says nothing and could not decode the case: a device sends it the key a US keyboard has the
  character on, as `key` events around its modifiers' own, exactly as every device did before. An older device sends those to any host,
  and each presses the place they name, as ever. Left out of the list while the Mac is locked, where a device sends keys. A key with no
  character (an arrow, Escape, F5), Space, Return, Tab and a hardware keyboard's keys stay `key`, by their place.
- A device is refused, never served wrong. A host that can no longer serve older devices raises
  `DeviceGate.minimumDeviceVersion` ("0" today) by the plan's §4.6, and they get kind 22 "update"
  before anything else. A device from 2026-09-25 on that receives it shows the host's message word
  for word, with its App Store link, and does not reconnect; older development builds cannot. At
  the TLS home door only devices from home pairing on receive it (Decided, below). Kind 22 reaches
  a 1.0 device only inside a `sill/1` session, so such a host still completes that device's
  `sill/1` handshake and reads its hello through the gate before refusing it: a host that stopped
  offering `sill/1` would leave it a failed handshake (-9838), "disconnected" and a redial every
  few seconds, for ever.
- A window in the Mac's own full screen (issues #422, #457), once a public build carries it: `WindowInfo.fullScreen` in the
  window list, `true` or left out. A device then shows that window's green light as Exit Full Screen and dims Aa while it
  streams; an older device skips the key and picks, streams and commands the window as any other. A host may list a
  window no screen shows (one in full screen while another Space shows, the windows of the desktop it covers): a device
  can tell nothing of that and needs nothing for it, for a pick, a touch or a button brings it back on the Mac.
- A window minimized to the Mac's Dock (2026-12-23), once a public build carries it: `WindowInfo.minimized` in the window
  list, `true` or left out. The host lists such windows to every device: an older one skips the key and shows the window as
  any other, with the last picture it has, and its tap brings it out of the Dock and streams it all the same. A host never
  leaves a device on a window that was minimized while it streamed: it shows the Desktop itself, because a device asks for
  the Desktop only once such a window has left the list.
- The Desktop button back from an app in the Mac's full screen (2026-12-23), once a public build carries it:
  `desktopReturns` in the window list, `true` or left out (and left out while locked). A device sends kind 47 for its
  Desktop button then, also with one stop and while a window streams, and the host goes back to the desktop the app was
  picked from and shows the Desktop. A pick of the Desktop (kind 6's `desktop`) never does: every device sends one by itself
  before a swipe made over a window. An older device skips the key, so its button picks the Desktop and leaves the Mac on the
  app, as before; with two stops or more its next press, a kind 47, goes back.
- What kind of Mac it is (2026-12-25), once a public build carries it: `kind` in kind 18's `MacInfo`, one of MacKind's words
  ("macmini", "macbookair", "macbookpro", "macbookneo", "macbook", "imac", "macstudio", "macpro", and for the shapes before Apple changed them "macbookairgen1", "macbookprogen1", "macminigen2"), left out by a Mac that
  cannot tell. The words are never renamed; a kind of later years is a later word. An older device skips the key; an older
  Mac says none, and a device then draws no particular Mac. A device keeps the word with a paired Mac under kind 18's own
  rule (signed by the key of this very connection), only as 1 to 24 small letters and digits, known to it or not.
- Fill the Picture (issue #518), once a public build carries it: `fillPicture` in kind 16's settings and in kind 17, a
  Bool, optional both ways: a host without it leaves it out, and a device then shows no row and never sends it; a host
  with it takes it from any device, home or away, for every device.
- HDR (StreamProtocol's HDR.swift; SDR or HDR to a person), once a public build carries it: the
  hello's `hdr` (1) from a device whose screen shows HDR (HDRDevices: not an LCD one); kind 16's `settings.hdr`, "off" (SDR, as Settings names it) or "pq" (HDR), only from a Mac that
  can stream it, and its `hdr` (`HDRState`: `running`, `without`, `keepsUpAt`, and `choices`, the words it offers, "off" and "pq"; all optional);
  kind 17's `hdr`, one of the same
  two words, taken from a paired device alone, home or away. A Mac sends a 10-bit picture (HEVC Main 10, BT.2020, its curve
  in the parameter sets) only while every connected device's hello says `hdr` 1 or more, and never one to a device that did
  not; an older device is so sent today's 8-bit picture, and an older Mac says none of it, so a device shows no row and
  sends it none. Which of a Mac's streams are 10-bit is the Mac's alone to say and may change with any of them (the display it
  shows, 2026-12-23), so a device goes by each stream's parameter sets, never by the setting. A word a device or a Mac does not know reads as off.
  "hlg" was a third word in test builds of 2026-12-23, in no public one, and is never used for anything else. No side sends it now. A Mac that finds
  it saved, or is sent it by such a device, takes it as "off", so HDR is never on without somebody having chosen it; a device beside such a Mac that
  runs it shows its row as HDR, which its picture is, offers SDR and HDR alone, and sends "off" or "pq", which that Mac knows. Such a device beside a Mac of now
  shows the choices it is told, "off" and "pq", under its own names (one from before `choices` shows three, and its HLG comes back as SDR).
- Larger icons for a device's widgets (2026-12-25), once a public build carries them: `sharpIcons` in a second's stats, the
  bundle IDs of at most 16 apps whose icons came smaller than 160 pixels (SharpIcons), each in three reports at most. A Mac
  sends those again as kind 4, 160 pixels square, once a connection, to a paired device alone and never while it is locked. An
  older Mac skips the key, and the device keeps the small ones; an older device never asks, and gets what it got.
- A device's app icon (issue #495), once a public build says it: `appIcon` in its hello and in each second's stats
  (kinds 23 and 12), the raw value of its choice in Settings (AppIconChoice: `original`, `community`, …), a string of
  1 to 40 ASCII letters and digits (`AppIconName`). Those names never change; a later icon is a later name, which a Mac
  with no drawing of it shows as the original's; a Mac takes it only from a paired key and acts on it nowhere but in its
  menu bar; a device from before says none, which changes nothing there, and a Mac from before skips the key.
- Every device says hello first (kind 23: its version, build, protocol and name), and every host's
  window list gives its version and protocol (`hostVersion`, nil from SillHost and from Macs
  before 2026-09-25). A later device facing an older Mac tells what it lacks from these and from
  which kinds and fields arrive, and says "Update Sill on ‹Mac›", as the Settings panel already
  does for a Mac without kind 16.
- Frame Rate's 30 fps (#489, Sill for Mac 0.7.1): `SettingsChoices.maxFPS` is 30, 60 and 120, and a
  host says so in kind 16's optional `frameRates`. A device offers 30 only to a Mac whose kind 16
  lists it (`SettingsChoices.frameRates(offered:)`; none said: 60 and 120), because a Mac before
  0.7.1 refuses it ("frame rate limit 30") and answers with its old value. An older device skips
  the key and shows a 30 the Mac holds with no segment selected, as any value it does not offer.
- Very Low (2026-12-28), a quality under Low: the bitrate 1500000 per 60 fps, which a Mac streams at
  Standard and at most 30 fps (0.75 Mbps) whatever Resolution and Frame Rate say; the state keeps
  what was chosen there. A Mac says which qualities it takes in kind 16's optional `qualities`, by
  their bitrates. A device offers those it knows (`SettingsChoices.qualities(offered:)`; none said:
  the seven before Very Low), as with `frameRates`, because an older Mac refuses it ("bitrate
  1500000"). An older device skips the key, offers no Very Low, and names one that was chosen
  elsewhere by its bitrate ("1.5 Mbps"), as any it does not know. At Low, what the link's report
  suggests goes in a field of its own, `LinkReport.belowLow`, never in `suggestedBitrate`: an older
  device skips it and says what it always said there. `RunningStream.kbps`, optional, is the target
  where it is under 1 Mbps; `mbps` is then 1, which an older device shows. The Mac's figures (kind
  58's `heldBy`) say "limit" of Very Low's 30 fps, a word every device with them knows.
- What a new person picked before any Mac (the first-time setup's Desktop page, 2026-12-26; SetupCarry.swift), once a public build
  carries it: no new kind. Kind 16's `unchosen`, optional: the settings nobody has chosen at this Mac, by their names in kind 16
  ("virtualDesktop", the only one so far; a name a device does not know says nothing to it), an empty list once all were chosen; from
  Sill for Mac alone, never from a host that saves nothing. Kind 17's `firstSetup`, optional: true marks that answer. A Mac takes
  of such a change only what it named in `unchosen` and only the Virtual Desktop, then as every change (a paired session, on only where
  it can be made), whatever else the change holds. A device sends one only to a Mac that said `unchosen` on this connection, once a
  connection, and keeps the answer for a Mac that does not: **an older Mac is never sent it, so its setting is never overwritten**, and
  nothing is said there. An older device skips the key and sends no mark.
- Frame Rate's 40 and 80 fps (2026-12-27): the same way in the same key, no new field: `SettingsChoices.maxFPS` is 30, 40, 60, 80 and
  120. A Mac without them says 30, 60 and 120, or nothing, so no device asks it for 40 or 80; a device without them offers the three it
  knows of the five a Mac says and shows a 40 or an 80 the Mac holds with no segment selected. The stream's rate itself is a number both
  ends have always taken (a 75 Hz monitor's 75), so an older device plays a stream of 40 or 80. **90** was this choice in test builds
  from 2026-12-24 to 27 and in no release: it is no choice of Sill's now. A Mac refuses it from a device as any rate it does not
  list ("frame rate limit 90", its old value kept), a list that names it is read without it, and a 90 a test build kept is 80
  (`SettingsChoices.today`). As a number in a viewport or a stream it is a rate like any other, a monitor's 90 among them.
- Each device's own Frame Rate (2026-12-27): no new field. A device asks for it in its viewport's `fps`, which every Mac has
  always taken, and changes the Mac's Frame Rate (kind 17) only to raise it to a rate it would hold. A Mac before sends every device the highest rate
  asked; an older device's pick still sets the Mac's Frame Rate. While the devices' rates differ the encoder may put half its frames in
  a second temporal layer (HEVC's own, in its parameter sets), which every device's decoder takes; frames of that layer are left out for the
  slower one, and kind 16's `stream.fps` says each device the rate it is sent.
- Whose size the Virtual Desktop has (2026-12-22, Sill for Mac 0.7.1): kind 16's `virtualDesktopState` says
  `matchesDevice`, optional: true while it follows the device ("This device"), false with a size the person chose on the
  Mac or the main display's. A Mac before says nothing, and a device takes that as true; an older device skips the key.
- Silence that is not sent (docs/audio-plan.md, "Silence is not sent"), once a public build carries it: the hello's `soundRests`,
  1 from a device that plays a sound's start whole after one. A Mac stops kind 43 after 10 s of pure silence, and starts it with
  the next sound as a new segment of the same epoch (its seqs go on), only while every device it sends sound to says so; with
  one that does not, or an older one, listening, all of them get the silence as packets, as before. An older Mac skips the key.
- What a device takes of the stream (kind 65, DeviceTakes.swift), once a public build carries it: device → host only to a host
  whose window list says `deviceTakes` 1 or more, whole each time: `{}` everything, as each connection starts, `sound` false no
  kind 43, `picture` false no kind 1, each until a message leaves it out. A later field that stops something else goes only to a
  host that says 2. An older device never sends it and gets everything; to an older Mac nothing is said and it sends everything.
- The post-quantum identity (kind 66 `identityProof`, QuantumIdentity.swift, docs/post-quantum-plan.md, step 3), once a public build
  carries it: the hello's and the window list's `pqIdentity`, 1 from a side that proves an ML-DSA-65 key on each connection and reads
  the other's proof, 0 from one whose system has no ML-DSA (before macOS 26 and iOS 26), left out by every build before. Kind 66, both
  ways, once a connection, at most 16 KB, JSON `v` 1, `alg` "ML-DSA-65", `key` (the 1952-byte public key) and `sig` (3309 bytes), both
  base64url: only to a side that said 1 or more, only on a session of a paired key. What is signed never changes under `v` 1: the bytes
  "sill-pq-identity-v1", "mac" or "device" (the signer's side), 32 bytes of this TLS connection's exporter under the label
  "EXPORTER-sill-pq-identity-v1" (no context), the signer's P-256 fingerprint, the reader's. Another algorithm or form comes with another
  `alg` or `v`, which a reader that does not know it takes as no proof, never as a wrong one. The first good proof is pinned beside the
  P-256 key (`quantumPin`, the SHA-256 of the key, in each side's own record, optional; an older build drops it and enrolls again later);
  a new pairing clears it, and only after one does a side show another key than before (QuantumKeyPolicy). With a pin, a wrong proof or another key ends the session: the Mac says goodbye "removed" with its words in `message`, the device marks the
  Mac as one with a new key. A missing proof is never refused, only shown: an older Sill put back on either side stays usable. Kinds 19
  and 20 are untouched. Nothing about the key exchange itself (KeyExchange, step 2) is on the wire: each side reads its own hellos.
- The keys of a device's key row that the Mac does itself (kind 67, MacKeys.swift; branch key-row-mac-keys), once a public build
  carries it: the window list's `macKeys`, the names of those this host does now (`shortcut`, `soundOutput`, `muteMic`, `switchApp`,
  `leftHalf`, `rightHalf`, `fill`, `nextDisplay`, `open`, `stayAwake`, `ejectDisks`, `pickColor`, `sleep`, `stageManager`, `quickNote`, `notificationCenter`,
  `controlCenter`, `forceQuit`, `gameOverlay` on macOS 26 and later, `askSiri` on 27 and later, `darkMode` on a macOS that has the call for it), left out
  by every host before, by one no device can pair with and while the Mac is locked. A device's kind 67, JSON `MacKeyAsk` (`key`, `n`
  its own number for the ask, `look` true to ask how a key stands or what it can be given and do nothing, `with` what it is done with,
  `on` for a toggle), only for a key the last list names, 8 KB at most; the host's, JSON `MacKeyAnswer` to that device alone, one for
  each ask with its `n` (`done`, `on`, `why`, `say`, `items` of `id` and `name`, `more`), 256 KB at most, and one without `n` when a
  toggle that connection asked about was changed by something else. A key's name is never renamed or used again; a later key is one
  more name and needs no generation, for a device asks only for what the list names and a host answers a name it does not know with
  `why` "unknown". `why` "waiting": the Mac has not done it yet and still may, and nothing more comes for that `n`. `why` is a string: a reason a device does not know is shown by its `say`. Honoured from a paired session on an
  unlocked Mac alone, ten a second. An older device never asks and skips the key in the list; an older host names none and is asked
  nothing. An app to open stays kind 7, and a key that is only a combination stays kind 8, by its
  character to a host that takes that (`combinations`), else as keys, which every host takes.
- Names (docs/names-plan.md), once a public build carries them: the hello's and the stats' `name` are
  optional strings, a device's own name, sent only on a session pinned to a saved Mac's key ("" there
  for none; left out on every other session), which a host shows only for a key on its trust list,
  cleaned (NameRules), and acts on nothing; a host before them skips the key, and an older device never
  sends it. `device` stays the model description ("iPad (iPad15,7)"), never a person's name, so a host's
  device word (`DeviceGate.deviceWord`) and card symbol keep working. The Mac's own name is one value
  everywhere (kind 2's `macName`, kind 18's `name`, kind 20's `name`, the link's `n` and the Bonjour
  name), at most 63 bytes of UTF-8 (NameRules.macName); a later host keeps within it. Neither side's
  name for the other (a Mac's rename of a device, a device's nickname for a Mac) is ever sent.
- The stats' `note` (kind 12, `ClientStats.note`, 2026-12-21), once a public build carries it: an
  optional string, one line of the device's for the Mac's log, in one report and then left out, sent
  only on a session pinned to a saved Mac's key. A host prints it from a paired key alone, cleaned and
  cut at 200 characters (DeviceNote), and never acts on it; a host before it skips the key, an older
  device never sends it, and its words may change with any version.
- `SillProtocol.current` (1) rises only with a change an older peer cannot skip, and the floor
  rises with it.
- The registry (`Tests/checks/wire-registry/registry.tsv`, 2026-12-26): every kind number, every field of every message, every
  case of an enum a peer decodes, every generation number and every key the apps keep in UserDefaults has ONE line there, with
  its owner, the release it first shipped in and what an older peer does with it (`floor`, `skipped`, `gated:` and the field a
  peer says first, or `answer`). A number or a name is claimed there first, in the pull request that adds it (`claimed`, then
  `main`), and its check fails the source that has one without its line, a second line for one number or name, a held number
  made a case, a field retyped or renamed, a required field added to a message that shipped, a case added without its gate,
  and anything that was on main and is gone: such a line says `never`, and its number or name is not used again. The numbers
  held for work being built are lines there too (29 to 31, 33 and 35 to 42, 52 and 53, 60 and 61); 59 is claimed, for
  Trackpad Only (#558). The list in StreamMessage.swift stays for the reader of that file and is not what is checked. And what the first public build does
  with all of it is compiled, not only argued: `Tests/checks/wire-floor` keeps Sill 0.3.0's own readers (`floor.swift`, the
  tag's types, never edited) and gives them each of that build's messages as this build writes it with every registered
  field set at once: it must read each exactly as it reads one of its own time, and this build must read 0.3.0's.
- Decided (Noah, 2026-09-25; the plan's open question 14): home pairing ships before 1.0, so the
  floor is the TLS home door with pairing, and no 1.0 device speaks plain TCP to Sill.app.
  Settled at the merge of main into `home-pairing` (2026-09-27, d11aa60; home pairing landed
  second): the hello goes first inside TLS at both doors, and the device gate runs in `Door`, once
  the key is admitted, one place for both TLS doors (`StreamServer.gate`; the CLI's plain door
  without `--pairing` runs it at `.ready`); what changed while it held a session (the key removed,
  Require pairing on, Remote Access or internet access off, the session limit, Direct Wireless
  off) is judged again by `DoorPolicy.afterGate`, with the goodbye and the line that change's own
  close gives. 1.0's TLS home door is `SillProtocol` 1 with ALPN `sill/1`, as the remote door is:
  pairing on the home door is part of protocol 1, no longer an example of what raises it
  (Compatibility.swift, docs/update-notice-plan.md §3.2 and §4.6), and a later generation raises
  both: `sill/2` is offered beside `sill/1` and `sill-pair/1`, never instead of them (the first
  bullet). Builds from before home
  pairing dial plain TCP and say hello in plaintext: at the TLS door they get a failed handshake
  and EOF, never kind 22 "update", and redial. Only development and TestFlight builds are that
  old, so no plaintext path or sniffer answers them.

## What a device does for a Mac it has not verified (2026-12-21)

A Mac is this device's own only by the **key its connection showed in the TLS handshake**, matched to the key pinned when the two
paired (`SavedMac`, not one the Mac has since removed; `MacTrust.proven`). What a Mac says of itself counts for nothing: neither
kind 16's `sessionPaired`, nor its name, nor another Mac's signed kind 18 shown on a connection of its own. One rule,
`iOSClient/MacTrust.swift`, stands at the two doors everything passes, `SessionLink` on the way out and `StreamClient.handle` on
the way in, and every message kind has its place in it (a switch with no default, so a new kind does not compile until somebody
has said which): **a kind that carries something of this device's own, or that a Mac's word would act on here, is `proven`**.
Pairing during a session opens both doors at once, and Forget or a removal by the Mac shuts them. `Tests/checks/mac-trust` holds
the table, and a Mac on loopback that lies.

Kept back from any other Mac: kind 66 (the proof of this device's post-quantum identity, which names it). Kept back from, and not heard from, any other Mac: kinds 34 and 49 (files, and the Sill Folder with them: no listing, no step, no
file either way), 46 (the camera, and a Mac's wish for it), 48 (the microphone), 51 (the unlock's password, and its answer); and
heard from no other, 32 (a Mac's copies, which would replace this device's clipboard). Its kind 16 is read as an unpaired
session's: `sessionPaired` false, `camera` and `microphone` `unpaired`. So a person's Settings show the words written for a Mac
that is not paired.

What a Mac that is not verified can still make a device do, which is what the person tapped its row for, and why each is harmless:

| Kind | What it can do here | Why it is harmless |
|---|---|---|
| 0, 1, 43 | show a picture and play a sound | shown and played while connected; kept only by the person's own Start Recording; Mute is the device's |
| 2, 3, 4, 5 | fill the switcher: names, thumbnails, icons, an apps list | shown, cleaned to one line, never kept; a saved Mac's tile takes a picture only from that Mac |
| 14, 26, 50 | say where a pointer is and what it looks like | drawn over the picture alone; a shape of no size, or past 2,048 points, is dropped |
| 24 | list menus | shown when the person opens them; a press goes back to that same Mac |
| 16 | say its settings and what it offers | read as an unpaired session's; Bring Windows' first value is kept only from a verified Mac. Kept from any: that a Mac of this Bonjour name has Direct Wireless on (sixteen names at most), which says only where to look for Macs |
| 18 | say who it is | saved only when its signature is by the key of this very connection and that key is a paired Mac's |
| 22 | end the session, with a reason, and up to 300 characters of its own words as the connect screen's status line | plain text on one line, cleaned, nothing to tap; a reconnect goes to that same key alone; only a paired Mac's `removed` touches a saved Mac |
| 55, 56, 58 | answer about controllers and dictated line breaks, and send the figures asked for | states and figures, shown; one too large to count with reads "–" |
| 62 | answer a Connection Test's steps, send padding while one runs | figures held to what can be counted with (`cleaned`), shown; the padding is counted and dropped; nothing without a test the person started; the last result is kept on this device |
| 66 | send a proof of a post-quantum identity | checked, then judged by which Mac this is: from any but a paired one nothing is pinned, shown or ended |
| 11, 13 | answer pings, keep the radio awake | nothing is stored |

And what goes to it: what the person picks, presses, types, draws or pastes there with their own hand (also with a game
controller), and what a session needs: the hello (version, build, model, never the device's name), the size and rate of the
picture, whether it takes picture and sound now, pings and the second's figures.

Every later kind is placed in MacTrust as it is added. Sill for iPhone and iPad 0.7.0, the first with files, still takes a Mac's
word for them (it asks before it keeps any, unless that was turned off), and its clipboard's copies from any Mac; the Sill
Folder, the camera, the microphone and the unlock come with 0.7.1, never without this rule.

**The camera and the microphone are on for one Mac**: the one that Share Camera or Share Microphone was turned on with, by its key
(`SharedWith`). They go off when a session starts with another Mac; the same Mac again, by a reconnect or a move, keeps them; and
with two of Sill's windows on two Macs each is on in the window whose Mac it was turned on for.
