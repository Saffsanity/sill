# Layout

Where everything is, file by file: CLAUDE.md's "Layout" until 2026-11-18, moved here word for word.
Below, "this file" means CLAUDE.md, and "Build and run below" means docs/BUILD-AND-RUN.md.

- `Package.swift` — SwiftPM. Products: `StreamProtocol` (shared wire format,
  iOS + macOS), `SillAudio` (the sound's shared code, iOS + macOS), `SillHost` (the CLI, target `SillHostCLI`) and `SillMenuBar`
  (Sill.app's executable). `SillHostCore` (the host, folder `Sources/SillHost`)
  is a library target with no product, so the iOS project never sees it.
- `Sources/SillMicrophone/` — Sill Microphone, the Audio Server Plug-in (C, from the SDK's AudioServerPlugIn.h;
  docs/microphone-plan.md §3.2): `SillMicrophone.c` (two devices on one clock, "Sill Microphone", input, and the
  hidden "Sill Microphone Feed", output, only Sill.app's bundle ID may run it; a one-second ring stamped by sample
  time carries the feed to the microphone; real-time IO without locks), `Info.plist` (the CFPlugIn factory and
  type, bundle ID `me.saffer.sill.microphone`; its CFBundleVersion is its own, raised only when the plug-in changes:
  `Tests/checks/mic-setup/versions.txt`). Not a SwiftPM target:
  `Scripts/make-app.sh` builds it with clang for arm64 and x86_64 into `Sill.app/Contents/Library/Audio/Sill
  Microphone.driver` and signs it before the app; release.sh's `check_signature` checks it;
  `Tests/checks/mic-plugin` runs it against a stand-in Host. Installed only by a person, from Sill's Settings.
- `Sources/SillAudio/` — the sound's code both apps link (AudioToolbox and Foundation only, public, nothing of
  the wire; #394): `AudioEncoder` (AAC-ELD, 48 kHz stereo in, a packet a block; mono at 64 kbps for a device's
  microphone, `channels` and `bitrate` at init; `Tests/checks/audio-codec`),
  `AudioDecoder` (AAC-ELD to a buffer per channel, one packet at a time, a mono one's buffer as both; the
  `audio-codec` check and the sound harness's device compile it too), `AudioPacketizer` (`PCMChunk` in,
  `AudioBlock`s out: blocks, stamps and segments; `Tests/checks/audio-packetizer`) and `AudioPlayout` (the
  device's timing of the Mac's sound, and in its `.microphone` mode the Mac's timing of a device's microphone:
  no picture's guard, a 110 ms first cover, a message's ten packets counted whole; pure,
  `Tests/checks/audio-playout`); SillHostCore depends on it and the iOS project links its product (pbxproj
  AA05, DA01).
- `Sources/StreamProtocol/StreamMessage.swift` — 14-byte header + payload framing,
  message kinds in both directions, HEVC parameter set encoding. Shared by both
  sides. Change it in one place. `Switcher.swift` — the catalog types
  (`WindowList`, with the host's per-launch `launchID` and, while the Mac is
  locked, `locked` and `offConsole`; `WindowInfo`, `AppInfo`, `StreamSource`),
  `LockedMac` (the device's words for a locked Mac: why, the drawer's and the
  panel's line, the cover over the stream and its "Unlocking…", checked with the
  host's LockPolicy) and image blob framing (`WindowsByID.swift`: windows as another program listed them, by ID, one listed
  twice taken once; `Tests/checks/windows-by-id`); its `macBattery`, `MacBattery.swift` (2026-12-20: the Mac's battery,
  its percent, whether it charges and whether the Mac is in Low Power Mode, `{}` without one, in every list from a host that reads it and the list sent
  again on a change; `reading`, the test hook's words; checked in `Tests/checks/camera-corner`). `Viewport.swift` —
  `Viewport` (kind 9: the device's panel, the space its picture has, which the stage fits a window to and sizes
  the Virtual Desktop, Aa's scale and its rate, and from phase 2b its
  `room`, `ViewportRoom`: the picture's room with Sill's controls hidden, which tells the
  Mac a turn from a tap on Full Screen, and since 2026-11-25 its `screen`, `ViewportScreen`: the screen the picture
  is on, its pixels held upright, its pixels a point and whether it is an iPhone's, from which a Mac makes an
  iPhone's Virtual Desktop pixel for pixel),
  `ClientStats` (with `lateSince`, a host's count of a device's late sound
  packets, which never traps, `recording`, true while the device records the
  stream, display only, #284, and `appIcon`, the device's app icon, as its hello
  says it, #495), `CursorShapeBlob`, and `ViewportBounds` (what a
  host takes of a viewport: each side 1 to 16384 points, a scale 0.25 to 4 or
  none, a room's sides as the panel's, any other refused; a screen within 1 to 32768 pixels a side and 1 to 4
  pixels a point, else none, never a refusal (`screen`); what a device sends, `held`; and `whole`, a number
  for a log line as Int() printed it, without its trap; pure,
  `Tests/checks/viewport-bounds`).
  (`WindowList`, with the host's per-launch `launchID` and what it takes and does:
  `gestures`, `clipboard`, `keyRepeat`, `recordings` (1: its menu and log say that
  a device records the stream, #284); `WindowInfo`, `AppInfo`, `StreamSource`) and
  image blob framing.
  `HostSettings.swift` — the host settings a device sees and changes (kinds 16
  and 17): `StreamSettings`, `RunningStream`, `HostSettingsState`,
  `HostSettingsChange`, `VirtualDesktopState` (phase 2b: the Virtual Desktop as one
  connection sees it, `HostSettingsState.virtualDesktopState`, beside the settings'
  `virtualDesktop` switch; its size's words "1218x800@2"), `SettingsChoices` (the Mac menu's values) and
  `QualityPreset` (Low, Efficient, Balanced, High, Pro, Ultra, Extreme). `StreamRate.swift` — the rate a Mac
  streams at from every device's request and its own Frame Rate (`stream`), and the bits a rate costs (`bitrate`),
  which the coordinator runs by and a device words its warning from; pure, `Tests/checks/away-rate`. Remote access:
  `SharpIcons.swift` (larger icons of the few apps a paired device's widgets show: what it asks in its stats, what the Mac
  sends; pure, `Tests/checks/quick-widget`), `MacKind.swift` (what kind of Mac a Mac is, as it says in kind 18: the words, how a Mac knows its own, what a device
  keeps; pure, `Tests/checks/mac-kind`), `Remote.swift` (kinds 18–22's payloads: `MacAddress`, `MacInfo`,
  `SignedMacInfo`, `PairRequest` (with pairing at home's methods `ask` and
  `cancel`, `cable`, `waits`, `plugged` and `v`), `PairResult` (its `method`, the ask's reasons
  `shown`, `openOnMac` and `locked`, the cable's `asking` and `declined`, `message` and `waiting`), `Goodbye` (with
  `pairingRequired`)), `RemoteTLS.swift` (the one TLS 1.3 builder for both
  doors' ends and the tests; `serverALPNs`, the two a host offers for good),
  `RemoteIdentity.swift` (SPKI fingerprints, the Mac ID, the hand-built
  certificate, keys), `TLSHello.swift` (docs/post-quantum-plan.md, step 1: the
  two TLS 1.3 hellos read in plain, which key-exchange groups the client offered
  and sent shares for, the one the server chose, a HelloRetryRequest, their sizes;
  `Flight`, `Observation` and the log line; pure, checked by `tls-hello`),
  `TLSGroupObserver.swift` (a framer right below TLS that copies each direction
  until its hello has passed, then steps aside; one report per connection, which
  Door logs on the Mac, "Home door: key exchange X25519MLKEM768 (0x11EC, …)", and
  DeviceTLS on the device, "home: key exchange …"; the last ones kept with the parameters, so a side can ask
  what its own ready connection agreed on, `keyExchange(of:dialed:)`), `KeyExchange.swift` (step 2: whether a
  connection is quantum-safe, only from its two hellos, and the line either side shows for it, "Quantum-safe
  connection" or what it needs; pure, `tls-hello`), `ConnectionDetails.swift` (that line's symbol and the card a tap on
  it opens, in words: `ConnectionFacts` in, the two sides, the sentences and the rows out, the identity's among them; pure, `tls-hello`, `quantum-identity`), `QuantumIdentity.swift` (step 3: kind 66
  `IdentityProof`, what is signed, what a proof changes with and without a pin, where a session stands; pure) and
  `QuantumKeys.swift` (the ML-DSA-65 key, in the Secure Enclave or software, used only once the store gives it back; `QuantumKeyPolicy`: a
  connection makes one only where there never was one, and one that cannot be used is replaced only as a person pairs), both checked by `quantum-identity`, `Pairing.swift` (`PairingCode`, `PairingProof`,
  `RecognitionTag`, `PairLink`, and `HomeDoorTXT`, the home door's TXT key
  `p`, and `CableTXT`, `c`: this Mac asks before it pairs over the cable), `VersionTXT.swift` (the Mac's version of Sill in its TXT record, `v`,
  #496: what a Mac says, what a device shows beside its row's word, "Wi‑Fi ·
  0.7.1"; pure, `Tests/checks/version-txt`), `EthernetTXT.swift` (where the Mac's Ethernet answers, in its TXT
  record, `e`, sealed for the devices paired with it; pure, `Tests/checks/mac-ethernet`), `AddressParser.swift`, `SafeText.swift` (one clean line of
  what a peer says; an emoji of joined parts kept whole, `EmojiJoins`), `DeviceSymbol.swift` (Apple's own
  symbol for each iPhone's and iPad's front, by its model: a Home button, a notch, an island, the Duo; the Mac's menu, Connection Test, the
  tour; pure, `Tests/checks/names`), `NameRules.swift` (every
  name's cleaning, NFC, the Mac's own name at most 63 bytes, a device's own name; docs/names-plan.md,
  Tests/checks/names).
  `Compatibility.swift` — `SillProtocol.current` (1), `SillVersion` (tags,
  bundles and the wire's versions, compared part by part) and `Hello` (kind 23,
  the device's first message), with `AppIconName` (the form of the name a device
  gives its app icon, `appIcon`: ASCII letters and digits, 40 at most; issue #495);
  `TextFocus.swift` (kind 64, pull request #500's: `TextFocus`, whether the cursor on the Mac
  stands in a text field, a password's or not, and `tap`, that this device's own click was in it; `TextFocusAsk`, the
  device's switch off and on; `TextPlace`, the four words for the kind of place, to a device that asks with `places`;
  `Hello.textFocus`, `WindowList.textFocus`); `Goodbye` (Remote.swift) carries `message`,
  `minimumVersion` and `reconnect` too, and `WindowList` the host's
  `hostVersion` and `protocol`. `MacMenu.swift` — the Mac's menus (kinds 24,
  25 and 27): `MacMenu` (a top level, or the answer to one fetch or press),
  `MacMenuItem`, `FetchMenu` (with the title the device showed for the menu)
  and `PressMenuItem`. `Pointer.swift` —
  `MacPointer` (kind 26, host → device: where the Mac's pointer is in the
  streamed frame while this device is not moving it, and `seen`, the input
  messages the host had read on the connection). `Gesture.swift` —
  `TrackpadGesture` (kind 28, device → host: a three- or four-finger gesture
  by name, and its fingers), sent only to a host whose `WindowList.gestures`
  is 1 or more. `DesktopDisplays.swift` — the Desktop's stops (kind 47 and
  `WindowList.desktopDisplays`, `desktopDisplay`, `desktopDisplayNames`; issue
  #91, PR #173, docs/virtual-desktop-plan.md §1): which displays are stops and
  their order (the main display first, then to its right, wrapping), the stop
  shown (the main display while locked; the choice by UUID for the session and
  30 s after), the next, the rate held to a stop's refresh rate, where input
  lands, the pointer's target, and the device's button (its label, dots or
  "3/7", VoiceOver's words); from phase 2b the Virtual Desktop's stop, the last
  (`candidates`' `virtualDesktop`, `virtualStop`, its choice by a fixed key,
  `virtualNumber` for `WindowList.desktopVirtual`), the stop streamed while its display is not made yet
  (`streamed`: the main display meanwhile) and its button (`rectangle.dashed`,
  "Virtual"); Start on the Virtual Desktop (Noah, 2026-12-22): the device's switch and its key, when a host starts a
  device there (`startsOnVirtual`), the stop the list names while nothing streams (`listed`) and the button's order
  counted from it (`virtualFirst`, `place`); pure, `Tests/checks/desktop-displays`. `VirtualDesktopWords.swift` — every sentence that names the
  Virtual Desktop to a person, for both apps (phase 2b; a rename is one edit there; Open Apps on the Virtual Desktop's
  since 2026-11-29), and `note`, why a Mac cannot make it now (kind 16's `virtualDesktopState.note`, Sill for Mac's
  Settings); pure, `Tests/checks/virtual-desktop` (Open Apps on it, `vd-apps`). `SetupCarry.swift` — what a new person picked in the
  first-time setup and is a setting of the Mac's (the Virtual Desktop alone), on its way there: when a device sends it, waits, or
  says that the Mac kept its own; what a Mac takes of it; pure, `Tests/checks/setup-carry`. `DesktopPick.swift` — Bring Windows to
  the Desktop (Noah, 2026-12-15): the device's own switch and Fill the Desktop (both on by default, their keys), when a
  pick sends kind 54 (`brings`, `offered`: the window list's `desktopPick`), when 0.7's Open Apps on the Virtual Desktop
  still applies on the device (`legacyOpensThere`), the switch's first value from the Mac's old setting (`seed`), the
  words of both apps, and `BringToDesktop` (kind 54's JSON, `checked`); pure, `Tests/checks/desktop-pick`.
  `AppLanguage.swift` — the Language row of both apps' Settings (Noah, 2026-12-25): shown while Sill has more than one language
  (`shown`, `ofThisApp`), the language it is in by its own name, Language & Region's link on the Mac; the rows are
  HostSettingsPanel's `languageRow` (last on Look) and SettingsPanes' `LanguageSection` (General); pure, `Tests/checks/app-language`.
  `ConnectionTest.swift` — the Connection Test (docs/connection-test-plan.md): what one test measured (`Report`), what it means (the
  verdicts' limits, the weak spot, the quality that fits), how much it may send and take (`Limits`), the picture's steady seconds (`pace`), what limits it (`limit`), a burst's speed; with
  `ConnectionTestWords.swift` (every word both apps show of it, the figures and the copied text), `ConnectionTestWire.swift` (kind 62's
  three messages and `ConnectionTestTurn`, the Mac's rule of one test at a time) and `RouterPing.swift` (the router's address and the
  pings to it); `Tests/checks/connection-test`. `LatencyCode.swift`: the time as black and white squares in a picture, drawn and read
  back (docs/latency-plan.md, `Tests/checks/latency`), for the Connection Test's picture, the latency test and the Mac's tools.
  `MacStats.swift` — Stats for Nerds' kind 58
  (docs/stats-plan.md): `StatsWire` (the hello's and the window list's `stats` generation, the 4 KB cap, the device's
  ask `{}` and `{"stop":true}` and how a host reads one), `StatsAsk` and `MacStats` (the Mac's last second: macOS, model,
  encoder, frames captured, encoded and skipped, encode time and its longest, the rate the devices ask, what holds the
  stream under it and the display's refresh rate, a frame's time from its capture until it left the encoder, the frames
  sent to and kept back from the one device it goes to, that device's link and its speed);
  `Tests/checks/compatibility` and `protocol`. `Clipboard.swift` — `Clipboard` (kind 32, both ways: `text`,
  `image` (generation 2: PNG or JPEG, 8 MiB), a device's `stop` and `accepts`) and its caps;
  `ClipboardPolicy.swift` — the clipboard's rules for both ends (what a
  device's message asks of the host and the rate, which a stop never meets;
  which change of the Mac's pasteboard the host sends and to whom, and only
  while macOS allows every read (`MacAccess`); the generation a host says
  (`hostGeneration`), what each subscriber takes (`subscriberTakesImages`), the
  caps at home and away (`imageCap`), the image path's start and backstops; the
  device's subscription, which text and image from the Mac it writes, a Paste's
  receipt and its wait, the chip and its time, every word; pure,
  `Tests/checks/clipboard`). `ClipboardImage.swift` — an image as the clipboard
  sends it (`fitted`: as it is within the cap, else upright, photographs as JPEG,
  others as PNG while that fits, on white, scaled down; ImageIO; both ends; pure,
  `Tests/checks/clipboard`). `Files.swift` — files and photos
  (docs/files-plan.md; kind 34 `FileChunk`, #66's layout, and kind 49
  `FileTransfer`); `FilePolicy.swift` — their rules both ends (FilePolicy,
  FileNames, FileFlow, the ledgers FileReceiver and FileSender, FilesCopy, and FilesMenu: Sill's menu's Send Files
  to ‹device›…, which devices it lists and its words, and the Open panel's; each transfer as the menu's card says it
  (`Transfer`, its percentage and end, Stop Transfer's title), what the Mac sends (`sends`: a package as a .zip, an
  app or a folder never), a drop on the icon (`drop`), pure,
  `Tests/checks/files`). `SyncPlanner.swift` — the Sill Folder (docs/files-sync-plan.md; kind 49's ops
  `syncList`, `syncPlan`, `syncAsk`): its wire's entries and steps, which names and paths it takes (SyncNames,
  SyncPaths: folders inside it, §11), what to do with each file and folder from the index and both listings
  (SyncPlanner), the index (SyncIndex), who syncs when (SyncPolicy), the words (SyncCopy); pure. `SyncDisk.swift` — the
  folder on disk, both ends: its listing, folders inside it too (with a hash cache on the Mac; none on the device, which
  uses no file dates for the privacy manifest), its token, a folder made, a rename, a removal, a prune and a move into
  place each only on an item still as a plan saw it (a folder by its digest), every step through real folders only
  (`openat` with `O_NOFOLLOW`), links, aliases and packages never followed, made or placed, an item that cannot be
  read now held back by name, never read as emptied or deleted; both
  `Tests/checks/folder-sync`. `SyncNotices.swift` — what a device says over the picture when that folder syncs
  (docs/files-sync-plan.md §12): a round as events, a burst's words, and `Board`, which notice shows when; pure,
  `Tests/checks/sync-notices`. `ISOKeys.swift` — the ISO keyboards'
  two extra keys (asked for by mail, 2026-11-29: Non-US \ and #, HID 0x64 and 0x32;
  0x64 is Apple's ISO keyboards' key left of 1, º on a Spanish one, whose ⌥ is the
  backslash): their usages, the window list's `keyRepeat` from which a Mac has them
  (`generation` 2, `macHasThem`), and why a device's 0x64 is the Mac's key 10 and
  0x32 its 42 (IOHIDFamily's table, Linux's iso_layout, macOS's layouts); pure,
  checked by `Tests/checks/key-strokes` and `key-repeat`. `LanguageKeys.swift` — a JIS
  keyboard's Kana and Eisu (#480: LANG1 and LANG2, HID 0x90 and 0x91, a Korean
  keyboard's Hangul and Hanja): their usages, the window list's `keyRepeat` from which a
  Mac has them (`generation` 3, `macHasThem`), and why they are the Mac's keys 104 and
  102 (kVK_JIS_Kana and kVK_JIS_Eisu, as macOS makes them); pure, checked by
  `Tests/checks/key-strokes` and `key-repeat`. `SpecialKey.swift` — an Apple keyboard's
  function row as its icons say (#297, `InputEvent.specialKey`): the twelve names of the wire,
  brightness to volume, and the window list's `specialKeys` from which a Mac takes them
  (`generation` 1, `macTakes`); pure, checked by `Tests/checks/special-keys` and `protocol`.
  `KeyLegends.swift` — what a Mac's keyboard layout types with each key, for the caps of a keyboard a device
  draws itself (#403, the window list's `keyLegends`, from a Mac whose layout is not a US one: read by
  LayoutReader); pure, checked by `Tests/checks/laptop-keyboard` and `protocol`.
  `InputSource.swift` — the Mac's input source
  following a device's keyboard (#482, `InputEvent.inputSource`): the window list's
  `inputSource` from which a Mac takes it (`generation` 1, `macTakes`) and what a language
  tag may be on the wire (`tag`); pure, checked by `Tests/checks/protocol`. `DeviceTakes.swift` — what a device takes of the stream now (kind 65: no
  sound, no picture, or everything); pure, `Tests/checks/compatibility`. `Audio.swift` — the Mac's sound
  (kind 43, host → device; 29 to 31 and 33 to 42 are PR #66's):
  `AudioMessage`, type 1 a JSON `AudioFormat` (codec, rate, channels, packet
  size, priming, bitrate, epoch, cookie, what it is of), type 2 binary
  `AudioPackets` (epoch, seq, the segment flag, 1–255 packets); `AudioCodec`
  ("aac-eld", and `choose`: the first of a device's `Hello.audio` the host
  makes); only to a device whose hello lists one. `Microphone.swift` — the
  device's microphone as Sill Microphone on the Mac (kind 48, device → host
  only; docs/microphone-plan.md §4, #191's feature redone): `MicrophoneMessage`,
  type 1 a JSON `MicrophoneFormat` (kind 43's `AudioFormat` keys with `claim`
  and `pause` beside: the offer, and with a codec an epoch's format), type 2
  kind 43's `AudioPackets` (the header's stamp the capture time), type 3 the
  end; `MicrophoneCodec` (generation 1: AAC-ELD 48 kHz mono, 480 frames, 64
  kbps, ten packets a message; `choose`); only to a host whose
  `WindowList.microphone` is 1 or more, packets only while kind 16's
  `MicrophoneState` (HostSettings.swift) says `inUse`. `MicrophonePolicy.swift`
  — both ends' rules and every word: the device's (`Device`: when it offers,
  pauses and records; `DeviceLink`: the offers, claims and ends each step
  sends; `chosen`: the window it records from; `row`: the Settings row's
  words) and the Mac's (`Host`, a reducer: who holds Sill Microphone, claims,
  takeovers, the grace, refusals, limits, kind 16 per session, the playout's
  source, the lines); pure, `Tests/checks/microphone`. `ScrollDirection.swift` —
  which way a scroll on the device moves the Mac's content: the device's
  Reverse Scrolling (issue #143, `Sill.reverseScroll`, never sent) turns a
  finger's drag over the picture and two fingers on the on-screen trackpad
  around, their coast too, never a connected trackpad's or mouse's scroll
  events (iPadOS's own Natural Scrolling set those); `reversedMark`, what a gesture it turned
  around says of itself (#334); pure,
  `Tests/checks/protocol` and `scroll-mark`. Kind 44, `keyframeRequest` (device → host, no
  payload: this device's picture was interrupted and waits for a keyframe;
  issue #101), has no type of its own.
  `SillItself.swift` — Sill for Mac's own bundle ID: no device offers it as an app, and no Mac opens it for one
  (`OwnApp`; `Tests/checks/own-app`, `apps-list`);
  `MacKeys.swift` — `MacKey`, `MacKeyAsk`, `MacKeyAnswer` and `MacPlace` (kind 67, both ways: the keys of a
  device's key row that the Mac does itself, by name, and where Open may go;
  `Tests/checks/mac-keys`, `Tests/checks/compatibility`). `KeyCombination` in `Input.swift`: a
  combination named by its key's character (`InputEvent.combination`), and where a US
  keyboard has each one, for an older Mac (`Tests/checks/combination-keys`).
  `AppDates.swift` — `AppDatesAsk` and `AppDates` (kind 63, both ways: when the Mac's apps
  were last used or last updated, asked for by an open Apps list sorted by it;
  `Tests/checks/apps-list`, `Tests/checks/compatibility`).
  `DictatedBreaks.swift` — `DictatedBreak` (kind 56, both ways: a device's ask
  after a dictated line break's ⇧Return, the Mac's answer with its number for that
  field when ⇧Return is a new line there, and a correction across such a break,
  `events` typing its backspaces then its text with line breaks as ⇧Return, which
  the Mac types only while that field has the keyboard, else `dropped`), sent
  only to a host whose `WindowList.dictatedBreaks` is 1 or more, and, to one of 2, a checked correction of
  the device's own keyboard (`after`, `otherwise`, `checkedEvents`), and to one of 3 a word picked on the device (`blind`); checked in
  `Tests/checks/line-break-field` and `Tests/checks/soft-newlines`.
  `Pen.swift` — `PenInput` and
  `PenSample` (kind 45, device → host: an Apple Pencil on the stream as a pen,
  one phase of a stroke with its samples' position, pressure, tilt and `t`, the
  milliseconds since the stroke's down, which the Mac times the stroke by;
  `checked()`, what a host acts on), sent only to a host whose
  `WindowList.pencil` is 1 or more (docs/pencil-pressure-plan.md). Viewport.swift's
  `CursorKind` is kind 50 (host → device, just before each kind 14: whether the
  cursor is one of macOS's standard ones; 50, not 46, which the camera holds).
  `Camera.swift` — the device's camera
  on the Mac (kind 46, both ways; docs/camera-plan.md §5, #193's kind):
  `CameraMessage`, type 1 a JSON `CameraFormat` (the device's offer, `claim`,
  `pause`, `stop`, or an epoch's HEVC format with its parameter sets), type 2
  a binary `CameraFrame` (type · epoch · seq · one access unit; its capture
  time and keyframe flag in the header), type 3 a JSON `CameraDemand` (Mac →
  device: size, rate, keyframe, bitrate ceiling, token); `CameraCodec`
  (generation 1's bounds); caps refused, never cut; kind 16's `CameraState`
  sits in HostSettings.swift; pure, `Tests/checks/camera-wire`.
  `Gamepad.swift` — kind 55, game controllers (docs/game-controller-plan.md §8): `PadButtons` (bits by
  position), `PadState`, `PadStates` (type 1, binary, device → host, 88 bytes at most), `PadList` (type 2, JSON,
  the controllers attached; `parts` and `combined` while Combine Controllers makes them one), `PadStatus` (type 4, JSON, host → device: why taken or refused, and the players);
  type 3 is kept for rumble. `Gamepad.read` never traps. `Hello.gamepads` and `WindowList.gamepads` say who takes
  it (`Tests/checks/gamepad-wire`).
- `Sources/StreamProtocol/UnlockTyping.swift` — kind 51, Unlock with Face ID or Touch ID (docs/unlock-biometric-plan.md;
  #506 by mrandika): `UnlockRequest`, `UnlockAnswer`, `UnlockTyping.decide` (the Mac types only with its switch on, a
  paired session, its fresh witnesses, the settled reading and "not unlocking" all saying locked, 2 s apart per
  device, every character a key and Caps Lock off), `Result`, and the Mac's words (`Words`: Let devices unlock this
  Mac); pure, `Tests/checks/unlock-typing`.
- `Sources/SillHost/UnlockKeys.swift` — the keys the Mac types a device's password with: each character's key of the
  layout with Shift and Option pressed around it as keys, ⌘A with the layout's own "a", Delete, Return; nil for a
  character no key types (#257); pure, `Tests/checks/unlock-typing`. Its table is typed text's (`LayoutKeys`, every
  entry), read by the injector's one `LayoutReader` (`InputInjector.layoutTable`); `UnlockLayout.swift` reads Caps
  Lock; `InputInjector.typeUnlock` posts the keys in one go, its dry run's test log saying one line, never the keys.
- `iOSClient/UnlockPolicy.swift` — the device's side of kind 51: when the Unlock button shows (`offer`), `verified`
  (TLS to the saved Mac itself), `mayType`, the answer's phases, `biometryChanged`, the Keychain's service and the
  old one's, and every word; pure, `Tests/checks/unlock-policy`. `iOSClient/UnlockChip.swift`: the Keychain item
  (`UnlockPasswordStore`: `.biometryCurrentSet`, `WhenPasscodeSetThisDeviceOnly`, not synchronizable, the biometry's
  state beside it; whether Face ID is there asked of the system once and kept, `UnlockPolicy.Kept`), `UnlockModel`, the Unlock button over the stream, the one-time dialog and the switch in
  Settings › This iPhone.
- `Sources/SillHost/` — the `SillHostCore` library. `StreamCoordinator` (main
  actor; owns the pipeline, switches sources on client request, raises the
  picked window in regular mode (never on the virtual display), applies
  viewports, falls back to the software encoder on a hang and re-checks the
  hardware until it can go back (`recheckLoop`), stops capture when the last
  client leaves, takes live settings between pipelines (`setTarget`, from the
  app and from devices' kind 17, at most four a second per connection,
  answered and published as kind 16; a pick made during a restart runs after
  it), follows the streamed window's native tab switch to the tab that shows
  (`followTabSwap`, #366: the stage's placement and a fit's record go with it,
  a device's pick of a listed window drops one held for it), keeps each
  connection's route (home or the remote door's: kind 21 only
  from near the Mac, Direct Wireless never from away), sends kind 18 with the
  catalog, says goodbye (kind 22) at quit, sends the streamed app's menus to
  the devices that ask (`MenuMirror`; a window source's app made active and
  its window key first, as a click does: `focusForMenus`), answers a device's
  keyframe request (kind 44) with `HEVCEncoder.requestKeyframe`, at most one a
  second per connection, never a restart (a synthetic host ignores the first n
  with the TEST ONLY SILL_TEST_KEYFRAME_IGNORE=<n>, as a Mac from before kind 44
  ignores every one), shows a device recording the stream (#284: its
  `ClientStats.recording` into its `HostStatus` device, the log's lines by
  `RecordingNotice`, `recordings` in every window list), and writes `HostStatus`),
  `HostConfig` (the knobs: maxFPS, captureScale, bitrate per 60 fps, the
  away pair awayBitrate and awayCaptureScale, prioritizeSpeed, virtualDisplay,
  directWireless, remoteAccess, remotePort, internetAccess, requirePairing,
  sendAudio, shareClipboard, shareClipboardImages; `standard` is the CLI's values, `app` Sill.app's
  defaults, the same with the virtual display and Send Audio on (2026-10-27) and Native Touch (2026-12-26); `effective(away:)`), `HostClipboard` (the clipboard's host side: who
  subscribed, the look at the pasteboard's change count four times a second
  while one has and macOS allows every read, a device's text or image written
  `.currentHostOnly` with this launch's marker and passed to the others, one
  line a subscription and none per copy; images read only for a subscriber that
  takes them and fitted on a queue of their own, then sent on the server's image
  path (`StreamServer.sendClipboardImage`); a synthetic host's own pasteboard,
  the TEST ONLY SILL_TEST_PASTEBOARD, SILL_TEST_CLIPBOARD_LOG and
  SILL_TEST_CLIPBOARD_ACCESS; `MacClipboard`, macOS's paste privacy for the
  look and for Settings › General's `ClipboardSection`), `FileHub` (files
  between devices and the Mac on `sill.files`, both ways: a device's offers
  answered and kept; the Mac's offers to a device whose hello takes files and
  the answer to a device's pick, read in parts within its acknowledgement
  window and handed to StreamServer's `sendFilePart` one at a time; stops at
  a lock, a cut-off, a leave and a quit; the TEST ONLY SILL_TEST_FILES_DIR,
  _LOG, _FREE, _PICK (with _PICK_WAIT and _PICK_VIEW) and _OFFER; where that pick's Open panel shows (`PickPanel`,
  PickPanel.swift: which display, its frame there, when the Mac goes back to the app before it, the log's lines; pure,
  `Tests/checks/pick-panel`; the picture is the coordinator's `showFilesPick`); its Sill Folder (`FolderSync`, FolderSync.swift, folders inside it with a device
  whose hello says `sync` 2 (TEST ONLY SILL_TEST_SYNC_FLAT: the top level alone),
  docs/files-sync-plan.md: a device's listing answered with a plan, the Mac's own steps,
  the index in Application Support/Sill/Sync, removed files to the Trash, the folder
  looked at every 5 s, the sync offers both ways through the hub, `FileStore.finishSync`;
  the TEST ONLY SILL_TEST_SYNC_DIR); `onTransfer`, each transfer for Sill's menu; a
  document saved as a package zipped first (`FileItems`, which Sill.app's panel and
  drop read too); the coordinator's `sendFiles`, `stopFiles`, `onFilesPick` (with
  `FilesPickView`: what streams, its display, the dark screen), `refuseFilesPick`,
  `onFilesPickClosed`, `answerFilesPick` and the snapshot's `fileTargets` and
  `fileActivity` for Sill.app) and
  `FileStore` (Downloads › Sill and its hidden staging folder, quarantine,
  `renamex_np(RENAME_EXCL)`; `Tests/checks/file-store`),
  `AwayPolicy` (who counts as away, when the away quality is the target, its
  two lines; pure, `Tests/checks/away-quality`), `LinkJudge` (each device's
  link judged once a second from the sweep: fine, behind, stalled, the carried
  rate, the suggestion, the host's lines, and which restarts judge afresh
  (`judgedAfresh`); pure, `Tests/checks/link-judge`),
  `HostStatus` (the snapshot the app shows, pushed on events; `onChange`
  publishes the devices' settings state; `firewall`, the macOS firewall's
  verdict), `FirewallRule` (what the macOS firewall's read-only answers mean
  for this host: a rule that blocks the running executable or its bundle, or
  Block all incoming connections, keeps devices out; Settings › General's
  line with the Terminal command that unblocks it, the menu's subtitle, the
  log's lines; the TEST ONLY SILL_TEST_FIREWALL's canned answers; pure,
  `Tests/checks/firewall`) and `FirewallCheck` (asks `socketfilterfw` five
  read-only questions, a process each, no privileges: at launch, when the
  listener comes up, when Sill.app's status menu or General opens, when a
  device gets in while the verdict says none can), `DeviceSettings` (what a device may
  set, `HostConfig` ↔ wire), `HostLog` (the print shadow, the app's ring and
  log file, opened for appending so that two Sills at once, as at an update's hand-over, each keep their
  lines, and written at its path again once another Sill moved it aside or it was deleted;
  `Tests/checks/host-log`),
  `CaptureAsks` (the log's lines of each start and stop asked of macOS's capture service: a number, what is asked by its
  kind and display, its answer or failure, and one after 1, 5 and 30 s with none; `SCStream.askStart` and `askStop` in
  `WindowCapture.swift` are the one way to ask), `LineBudget` (at most so many lines of a kind a minute, and how many were
  left out), both pure, `Tests/checks/log-lines`,
  `WindowCatalog` (polls windows and thumbnails only while a client is
  connected; icons; installed apps in the background, in two looks on a queue
  of their own, this Mac's own disk at once and its other volumes too once a
  device connects (`lookAtVolumesIfDue`; never on a test host), again when they
  changed (at a device's arrival, and in Sill.app 2 s after a mount while one
  is connected), each app's path kept for a launch Launch Services cannot
  place, #370; when its last look
  landed, `lookAge`; the Desktop's stops from that look, `desktopCandidates`,
  the one shown, `display` and `desktopDisplayID`, the choice a device stepped
  to and its span, `mainOnly` while locked, `mainDisplay` for the sound;
  DesktopDisplays; the native tab switches still to follow, `tabSwaps`, none
  from before a spell with no device), `DesktopDisplaysHook` (TEST ONLY: SILL_TEST_DISPLAYS, a
  synthetic host's stops in place of this Mac's), `CatalogLook` (whether a capture may be built from that
  look or the catalog looks again first: its display no longer active, none, no
  look, or older than two polls; the Desktop's lines and its one more try's;
  pure, `Tests/checks/catalog-look`; the black screen of 2026-10-28),
  `CatalogWindows` (which of ScreenCaptureKit's on-screen windows it lists: an
  app's own, by owner, layer, size and process, and no helper's:
  LayerProbeParent, macOS's own interface (Stage Manager's WindowManager, the
  Dock, Control Center, SystemUIServer, Notification Center, the screenshot
  tools), a tool's untitled window; one log line per owner it leaves out, #114;
  and macOS's native tab switches, #366: a window gone and a new one of its
  app at its frame, ±2 pt, `tabSwaps`, the new tab in its tile's slot,
  `orderedIDs`, and the switches still to follow, `mergedSwaps`;
  pure, `Tests/checks/catalog-windows`; and since 2026-12-22 the Mac's own full
  screen, `look`: the untitled window an app's toolbar has there left out
  (`isStrip`, #456's white thumbnail by Sill's own log), the windows in full
  screen marked with their part of their display (`filling`; `covering` where the
  Spaces cannot be read), and what is listed though no screen shows it: a window
  in full screen (#422), the desktop such an app covers, the window a device
  watches while it is open (#346); since 2026-12-25 a full-screen Space that
  slides away is judged by the windows the screen still has of it (`sliding`:
  the look a swipe sets off listed the toolbar's window, #456 again); and since 2026-12-23 the windows minimized to
  the Dock, `minimized`, listed and marked; `Tests/checks/full-screen-windows`),
  `MacSpaces` (the Mac's Spaces as the window server answers, read, and which
  desktop an app in full screen covers; pure, the same check), `SpaceReader`
  (SkyLight's three readings of them by `dlsym`, 0.15 ms and 0.07 ms a Space, no
  permission, the minimized windows by the window server's own mark; and
  `bringForward`, a window of a Space no screen shows brought
  forward as a click would), `FullScreenPick` (`Handover`, 2026-12-25: the stream goes
  to another app in full screen that the streamed one brings forward just after a
  device's own input; Noah's option A of 2026-12-21, on
  trial, in ONE place, `way`: a picked window in the Mac's full screen streams as
  it is, where it is; its picture, when that is made again, how a window's Space
  is brought back, `Coming`; pure, the same check), `FullScreenWhere` (Noah,
  2026-12-24: Full Screen from a device goes to the display the Desktop shows; the
  way, `way`; moved there and made full screen, or back where it was, `bring`; the
  lines; TEST ONLY `TestApps.pressFullScreen`; the coordinator's
  `fullScreenOnShown`, off the main thread through `AppReach.fullScreen`; pure,
  `Tests/checks/full-screen-where`), `DesktopReturn` (the Desktop
  button back from an app in the Mac's full screen, Noah 2026-12-23: which
  displays a press goes back on, to the desktop each showed last, by a window
  there or the Mac's shortcut for the Space beside it, `Going`; pure,
  `Tests/checks/desktop-return`), `ShownApp` (the app a window is listed under, its
  name and icon: a helper's inside another app's bundle, with no place in the
  Dock, is that app's, as Steam's windows are, its menus named so, and that app
  is the one in use while the helper is in front; which processes are asked for an
  app's windows, and which copy of it is opened again; pure,
  `Tests/checks/shown-app`), `FullScreenExit` (the watched
  window leaving the Mac's full screen, 2026-12-24: macOS's own window in its place
  is not its next tab unless it stays, `sift`, or is surely the app's own there,
  `tabs`; it stays listed until a screen shows it again or its app is hidden, `follow`; its picture is made again once it rests, `Rest`; a start macOS
  refuses is tried again, `Again`; pure, `Tests/checks/full-screen-exit`),
  `WindowsReport`
  (`--print-windows`), `AppDatesReader` (kind 63: when each app of the Apps list was
  last used, the newer of macOS's own date and `AppUseRecord`'s, which Sill.app notes
  as an app comes to the front, and last updated, its Info.plist's change time;
  `AppDatesHub` reads them only when a device asks; `Tests/checks/app-dates`,
  `Scripts/app-dates-check`), the keys the Mac does itself (kind 67): `MacKeyPolicy`
  (whose press counts, where a window goes, the next speaker, what mutes a
  microphone, which disks, which of macOS's own shortcuts is Stage Manager's, Quick
  Note's, Notification Center's, Control Center's, Game Overlay's and Ask Siri's, `HotKeys`, the words and the log's line; pure), `MacKeyHub`
  (each ask judged, done in turn and answered, or said to be waited for),
  `MacKeyAway` (what can wait on macOS, a disk or a person, off the main thread
  and with an end to the wait; Open's steps; pure), `MacFolders` (Documents,
  Desktop and Downloads, about which macOS asks: what Sill saw the last time each
  was opened, kept, and the words of their row in Settings › Permissions; pure), `MacKeyDoer` (`SystemMacKeys`
  with Apple's frameworks; `MacKeyWindows`, the window keys' talk with an app; `RecordedMacKeys`, every test host's, which does
  nothing), `MacPanel` (whether Force Quit's window, Notification Center, Control Center, Game Overlay or Siri's
  selection came, by the windows on screen, what the device hears of it and the log's line; the looks around a press,
  `MacPanelWatch`; pure) and `MacPanelCalls` (the window list, and Force Quit chosen in the Apple menu), `MacAppearance` (Dark Mode's
  steps around a private call, docs/PRIVATE-CALLS.md, `Tests/checks/private-calls`; pure), `MacSound` (Core Audio on its own queue, with an end to every wait),
  `CommandRun` (Apple's `shortcuts` command run to its end or stopped);
  `Tests/checks/mac-keys`, `Scripts/mac-keys-check`), `InstalledApps`
  (where those are found: each applications folder and the folders inside it,
  at any depth (#135's), never inside a bundle, another package or a
  framework, and never walking into a link or a Finder alias inside a scanned
  folder (one given that is itself a link is followed), #76; a link or an alias
  that points at an app lists that app, where it points read from it before
  anything is resolved and an alias resolved without UI or mounting; the Mac's
  other volumes, #370: the Applications folder at the top of each volume of
  one's own, mounted directly in /Volumes, no dot name, local, writable, shown
  in Finder, no APFS role, no macOS of its own and the folder no link, from the
  kernel's mount table and the I/O Registry; `Reach`, which volumes a look
  reads, and the first look none of the home folder but its Applications
  folder (Downloads, iCloud Drive: macOS may ask); `secondLookDue`, when the look with the volumes runs: while a device
  is connected, so macOS's question about a removable volume never comes at
  launch, and only when they changed; pure, `Tests/checks/installed-apps`),
  `WindowCapture` (ScreenCaptureKit; its line names the scale it captures at;
  a start and a stop waited for at most 5 and 3 s, a stop during a start failing
  that start, no frame of a stream given up on used), `CaptureStart` (whose stream it is and whether its start
  holds: a stop at any moment of a start is that start's failure or, once the coordinator has committed it in the turn
  it takes the stream for running, a running stream's; #645, notlikki's #646; pure, `Tests/checks/capture-restart`), `StreamRate` (the rate a stream runs at and what holds it under
  the rate its devices ask: the Frame Rate setting, the refresh rate of the display it shows, a window's in regular
  mode too, or the software encoder; and how often ScreenCaptureKit is asked for a frame so that the stream gets that
  rate, and of how many refreshes of one of Sill's own displays a slower stream takes one, `every`, 2026-12-22; a faster
  display of the Mac's own is asked for the stream's rate alone, 2026-12-23; pure, `Tests/checks/stream-rate`),
  `EvenCap` (which of the Virtual Desktop's frames that is: every Nth refresh from the last one taken, the first change
  after a still stretch at once, the newest one left out sent at its slot when nothing newer comes, the slots moved to an app that draws beside them, 2026-12-23; pure,
  `Tests/checks/even-cap`), `CappedFrames` (runs it for the real capture and a test host's alike, on the capture's
  queue, with the held frame's timer and the stats line's `cap.complete`, `cap.leftOut`, `cap.held` and `cap.gap`),
  `DevicePace` (which frames of the one stream a device that asks for fewer is sent: 90 of 120, 60 of 90; only those no later frame needs, which
  `HEVCEncoder.setLayers` has the encoder make while the devices' rates differ, 2026-12-27; pure, `Tests/checks/device-pace`),
  `CaptureRestart` (when
  macOS stops the capture by itself, the host starts again what streamed: which
  stops, by ScreenCaptureKit's code, the tries 0.25, 1, 2, 4, 8 and 15 s apart,
  a new count after a stream that ran 10 s, giving up after six with words by
  reason (quit and reopen Sill for a capture service that stops answering),
  never while locked, with no device or for a person's stop, the menu's words,
  and the TEST ONLY SILL_TEST_CAPTURE_STOP script; pure, `Tests/checks/capture-restart`;
  a report by mail and #318's comment of 2026-11-29; the coordinator's `captureStopped`
  and `makeCaptureTry` carry it out), `AnswerWithin` (a call that answers through a
  callback, waited for at most so long, a late answer said once; pure, the same
  check; WindowCatalog's look at the windows is waited for 5 s, and none but a
  try's asked for 30 s while one is unanswered),
  `CaptureScale` (the pixel scale a capture runs at: the Resolution knob held to
  the display's own, ScreenCaptureKit's `pointPixelScale` for the filter, so a
  window on a 1x display fills its picture and nothing is upscaled; and
  `InputLanding`, where a device's position lands on the Mac: at most the
  source's last pixel row and column at its display's scale; and
  `VirtualDisplaySize`, the size of Sill's virtual display, no side under 800
  points, which macOS kept at 2x (an iPhone's 754×784 came up at 1x), and of
  the window on it, 1 to 65536 points a side, the most a host takes, so a
  full-screen window's crop keeps the panel's shape (`windowSize`), and the smallest size of the panel's shape that
  holds the size an app insists on (`aspectSize`, conradwhitmore's, #385); and `EncoderLimit` (#295, addhumal's, merged
  2026-11-25: a stream past 4096 pixels on its longer side held to 4096, its shape kept, when this Mac's hardware
  encoder makes no session of its size, `HEVCEncoder.hardwareTakes`; `side` given for a test host's
  SILL_TEST_ENCODER); pure, `Tests/checks/capture-scale`), `SyntheticCapture` (test pattern for
  `--synthetic`; SILL_TEST_PATTERN=noise adds a square of noise,
  SILL_TEST_PATTERN=picture:<path> shows a still picture instead, under
  SILL_TEST_DISPLAYS the shown stop's number and name drawn on it,
  SILL_TEST_STILL_AFTER=<s> sends no frame from s seconds on, as a window that
  stopped changing, SILL_TEST_PATTERN_HZ=<hz> draws it at that rate through `CappedFrames`, `display` at
  the shown display's, given as the capture is asked for it, SILL_TEST_SYNTHETIC_DISPLAY=<display ID> streams that
  display's capture in the pattern's place), `HEVCEncoder` (VideoToolbox with one frame inside, two
  for a hardware stream at 90 fps and up, a
  one-slot mailbox behind them and a hang watchdog; hardware or software; says
  whether a stalled frame came back; gives a stream whose session settled in
  the slow state a new one), `HEVCLevel` (the 60,000 frames a second a hardware session is told to expect, since
  the engine goes slow after three seconds' worth of frames at the rate it is told, and the tier and level put back
  into the VPS and SPS, which that rate changes; docs/steps/2026-12-22-encoder-second-place.md; pure,
  `Tests/checks/hevc-level`), `EncoderSlowState` (when a session is slow: 25 ms a frame, or longer than the capture's
  own interval while at most nine tenths of the captured frames come back; and whether the
  new session ran faster; pure, `Tests/checks/encoder-slowstate`),
  `EncoderSecondPlace` (which sessions may hold a second frame inside, and why; pure, compiled into
  `Tests/checks/encoder-mailbox`), `EncoderMailbox` (the encoder's bookkeeping: the frames inside with their watchdog
  clocks, the mailbox, the watchdog's test, timestamps and keyframe requests;
  pure, `Tests/checks/encoder-mailbox`), `EncoderProbe` (one small frame
  through a hardware session at launch; for the re-check a short quiet run at
  the stream's size, one frame at a time like a stream, the rate it keeps and
  the rate a return needs), `EncoderSelfTest`
  (`--encoder-selftest`), `CursorShapeWatcher` (reads NSCursor.currentSystem on its own
  queue, one read at a time, for `.cursorShape`, tested by `Tests/checks/cursor-shape`; `showsTextCursor`, whether the
  Mac shows its text cursor now, never asked on the main queue), `TextFocusWatcher` (kind 64: when the
  Mac's focus is looked at, while something streams, pointer state is allowed and a device wants it: at each focus
  notification, a 500 ms fallback poll, and a few times after a device's click; main-actor lifecycle),
  `TextFocusReader` (the questions to Accessibility, on a queue of their own: what has the keyboard, its role, whether it
  takes text, its frame, what lies under a click and whether the Mac shows its text cursor there; never a field's text), `TextFocusPolicy.swift` (pure: which elements
  take text, Terminal and its like, whether a click was in the field that has the cursor, `TextFocusClicks`,
  `TextFocusTracker`, what is said to whom, and `TextFocusDebouncer`, 120 ms; `Tests/checks/text-focus`),
  `TextFocusWhy` (why a device is told "none", "editable" or a tap, in the log's words: a role and macOS's answer, never a
  field's text; pure, `Tests/checks/log-lines`),
  `TextPlacePolicy.swift` (pure: the kind of place, `TextFocus.place`, by the app and the element, a person's own two lists, and
  `CaretCheck`, whether a device's correction or a word picked there still has its letters before the cursor, and whether what is
  selected behind it is the field's own completion; the same check),
  `TextFocusTestHook` (TEST ONLY: a synthetic host's made-up text fields, `SILL_TEST_TEXT_FOCUS`), `StreamServer`
  (Network.framework + Bonjour `_sill._tcp`, both
  directions, keepalive, ping echo, client-stats print; in Sill.app a failed home listener built again
  after ListenerRetry's wait and at a wake, issue #318, `scheduleRetry`, `retryFailedListenerNow`, by the
  replacement Direct Wireless uses; `ListenerRetry` the waits, the end of a run of failures and the words,
  pure, `Tests/checks/listener-retry`, which also reads the wiring as text; with Direct Wireless on, the same
  replacement lets it rest while a device is connected another way and offers it again once none is connected
  (`directDevicesChanged`; `DirectRest` when and after which wait, `DirectUse` the once-only hint that it isn't
  used, `DirectWirelessWords`, all pure, `Tests/checks/direct-rest`, which also reads the wiring as text;
  `Scripts/direct-check`); in Sill.app the home listener's
  Bonjour registration set again when it was removed and no new one came, and after a wake or a network
  change (`refreshRegistration`, `registrationRemoved`, `watchNetwork`: the service set, then the listener
  replaced, five tries at most), and the registered name the status shows at ready (`registeredServiceName`);
  `ServiceRefresh` the tries' waits and steps, what starts and ends a series, the network's changes and the
  log's "Bonjour: …" lines, pure, `Tests/checks/service-refresh`, which also reads the wiring as text; the same
  replacement once when devices' connections stall at the home door (`replaceStalledListener`, StallRun); app icons
  and window thumbnails for a device away behind its first picture (`holds`, `lookAtCatalogs`, issues #427 and #484):
  `CatalogHold` what waits, in which order it goes and when, the strip's icons at once behind the picture and the rest a few at a time while the link is idle, pure,
  `Tests/checks/catalog-hold`, which also models slow and relayed paths and reads the wiring as text; a client too far
  behind or no longer reading dropped once, with one line, before a frame and
  at the sweep, nothing more queued for it (`evicts`, Backlog); a home client's
  frames paced by HomePacing, a remote client's by the bytes its connection
  has not taken (`paceRemote`, docs/remote-bundle-plan.md §3); one sweep a second closing
  every client's second into its LinkJudge (`onClientLinkChanged`), the judges
  reset only at another quality (`resetLinks`, apart from `resetForNewStream`);
  `send(each:)`, kind 16 per connection; a session `closeSessions` cuts off
  marked revoked as it is told goodbye, its receive loop then handing on only a
  key's or a button's up (`onClientRevoked`, RevokedInput); a locked Mac's
  gate (`lockGate`, LockPolicy.withheld) read on its queue for every message,
  frames tagged with what they show (`broadcast(_:picture:)`), each message
  handed on with the reading at its arrival, an icon or app list it withheld
  reported (`onCatalogWithheld`); the test-only SILL_TEST_REMOTE_ORIGIN;
  the listener built with or without peer-to-peer and replaced live when Direct
  Wireless changes, and turned off, the devices on peer-to-peer Wi-Fi
  disconnected; the test-only SILL_TEST_SERVICE_TYPE, SILL_TEST_SWAP_FAIL,
  SILL_TEST_PEER_TO_PEER_INTERFACE and SILL_TEST_LOOPBACK), `HomePacing`
  (a home client's frame pacing, in-flight keyframe hold and deferred recovery
  keyframe requests, since 2026-11-29 spaced 2 s for a device that keeps losing
  frames and 4 s beside one that keeps up, a 1 s time cap on what waits and the
  encoder's own keyframe not dropped for a thumbnail pass; pure,
  `Tests/checks/home-pacing`, with a model of a connection in virtual time;
  docs/steps/2026-11-29-home-pacing.md), `Backlog` (what each connection has
  not taken, on every route: when each frame was handed over, `FrameTimes`,
  and who is too far behind and dropped once with one line, 64 MiB queued or
  the oldest frame waiting 10 s at home and 30 s away, beside the drain
  backstop; pure, `Tests/checks/home-pacing`), `ClientLink`
  (which route a client came by, from its endpoint's scope or the interface that owns the address it
  came in at, and the menu card's
  word for it: Wired (the USB cable), Ethernet, Wi-Fi, Direct or none; pure, checked on its own with
  `swiftc -package-name sill`, which its `package` access needs), `EthernetOffer` (which of this Mac's
  addresses its devices are told to come in on first: its Ethernet's, while it is beside its Wi-Fi on one
  network; pure, `Tests/checks/mac-ethernet`) and `EthernetWatch` (reads this Mac's services for it from
  SCDynamicStore, at the start and at each change),
  `InputInjector` (CGEvents: pointer and scroll where InputLanding lands them, scroll with phases, text as
  TypedKeys gives it, with exactly its flags (Shift or none: a ⌘Space before typing otherwise tainted the text
  events and Spotlight ignored them), HID keys as KeyStrokes gives them, each
  device's keys let go when it leaves (and a cut-off device's buttons) and every
  key and button at the host's end, the check after each key's up, a button's
  up with nowhere to land where the pointer is; a device's two-finger pinch and
  turn as the Mac's gesture events, PinchGestures's posts and its watchdog; the
  TEST ONLY input log),
  `TypedText` (a device's text as InputInjector types it, one step a character,
  #436: a line break, `"\n"`, `"\r"` (a third-party keyboard's Return) or `"\r\n"`
  (one character to Swift), one Return, as `TextInputRules.endOfReturnOrTab`
  ends one on the device; `"\t"` a Tab, `"\u{8}"` Delete, and any other
  character whole as Unicode, an emoji with its skin tone, a letter with its
  combining mark; pure, `Tests/checks/typed-text`),
  `TypedKeys` (the keyboard events a device's text becomes, in order, #257 and #258 by mrandika: a character the
  Mac's layout types plain or with Shift as that key with its string on it, Shift its own key down before the first
  character that needs it and up before Return, Tab, Delete, a key-0 character and the end, so a run of capitals is
  one Shift; every other character key 0 with its string, as before, and everything so while an input method is the
  Mac's input source; pure, `Tests/checks/typed-keys`), `LayoutKeys` (a keyboard layout's table, which key types a
  character with the fewest of Shift and Option, from the layout's translations, the keypad, dead keys and control
  characters left out; typed text takes its plain and Shift keys only; keys or the string by the Mac's input
  source, keys at the lock screen; pure, `Tests/checks/typed-keys`), `LayoutReader` (the table of the Mac's layout
  now and whether an input method is selected, with Text Input Sources on the main actor, the table made again when
  the layout's ID changes), `CombinationKeys` (the key a combination named by its character is on in that layout, with ⌘ down, the
  Shift or Option it needs there, macOS's own next window and Look Up; pure, `Tests/checks/combination-keys`),
  `KeyStrokes` (a device's key as the
  device's keys let go when it leaves and every key and button at the host's
  end, the check after each key's up, a button's up with nowhere to land where
  the pointer is; a held key's repeats, as KeyRepeat steps them (a Task on the
  main actor), each a key down with the autorepeat flag; the TEST ONLY input
  log), `KeyRepeat` (a device's key held down repeated as the Mac's own keyboard
  repeats a key, #162: after NSEvent's keyRepeatDelay, at its keyRepeatInterval,
  every key but the modifiers, Caps Lock, fn and the media keys, the last key
  pressed alone, the flags in force at each repeat, stopped at its up, another
  key, text, a gesture's shortcut, the device leaving, the host's end and input
  with nowhere to land, waiting while input is held for an activation and while
  the device is quiet half a second (StreamServer.lastHeard), its first repeat
  only once the device is heard no earlier than `firstWord` (0.3 s) before it
  (a key only tapped whose up a stall holds back never repeats); `generation`, said
  in every window list as `keyRepeat`, so a device sends a hardware keyboard's
  characters as keys (1), ⌥ with the ISO keyboards' two extra keys too (2,
  `ISOKeys`), and Kana and Eisu (3, `LanguageKeys`); pure, `Tests/checks/key-repeat`), `PinchGestures` (a device's
  two-finger pinch and turn, `InputEvent.magnify` and `.rotate`, as the Mac's own
  trackpad's magnify and rotate gestures, PR #261: the pointer where a gesture
  begins, every event of it there, a began over an open one ending it, the values
  bounded, the watchdog's second and the host's end ending what is open; `pinch`
  in every window list (`Pinch.generation`); pure, `Tests/checks/pinch-gestures`),
  `KeyStrokes` (a device's key as the
  Mac's: its virtual key (`virtualKeys`, the ISO keyboards' two extra keys among
  them since 2026-11-29, `ISOKeys`, Kana and Eisu since 2026-12-15, `LanguageKeys`), and the flags each event carries from the modifier
  keys the devices hold down, so a key's up leaves only what is held;
  `KeyUpCheck`, whether an up took its modifiers out of the HID state table;
  `DroppedInput`, what of input with nowhere to land still goes;
  `RevokedInput`, what still goes of a device the Mac no longer serves, or of
  one that left while its input was held: the up of what it holds down, and
  the buttons a cut-off device holds as it leaves (`buttonsLetGo`); pure,
  `Tests/checks/key-strokes`),
  `DeviceKeys` (a device's key never acts on Sill itself: which key events Sill.app turns away, by the tag
  InputInjector's carry, what is held back while a menu of Sill's own is open, and the lines; pure,
  `Tests/checks/device-keys`),
  `KeyEventFlags` (what a keyboard's own key event carries beside its modifiers, which
  InputInjector puts on a device's: fn on the function and navigation keys, fn and the
  numeric pad on the arrows, which the Mac's own ⌃← and F11 look for, on a key's down and
  repeats and never its up, and which key of a pair is down; pure, `Tests/checks/key-flags`,
  against the events CoreGraphics makes),
  `SpecialKeys` (a device's press of the function row as its icon says, #297: which key of its
  own with fn, or which button of `ev_keymap.h`'s in a system event, an Apple keyboard's posts
  on the Mac, with the modifiers held on its down alone; pure, `Tests/checks/special-keys`,
  against CoreGraphics' events and the header's numbers),
  `PointerDelta` (the travel a pointer move and a drag carry, as a mouse's do, #481;
  `PointerTravel`, where it is counted from: the last event while a device drives, else the
  Mac's pointer; pure, `Tests/checks/pointer-delta`),
  `ScrollMark` (which way the fingers went, on every event of a device's scroll gesture and its coast,
  #334: CGEvent's unnamed field 137, `NSEvent.isDirectionInvertedFromDevice`, which a swipe in Mail or
  Safari goes by; `Tests/checks/scroll-mark` builds events and reads them back, and posts none),
  `InputSourceSwitch` (which of the Mac's input sources a device's keyboard switch chooses,
  #482: the Latin one for a Latin keyboard, whose keys the device sends; under text the device
  types itself, the Mac's layout for it or one that leaves it alone, never an input method, which
  could compose it again; or as the Mac's own Caps Lock; and how: the Mac's shortcut Select the
  previous input source where it goes there, pressed as a keyboard presses it, else a
  selection; its log line and the TEST ONLY `SILL_TEST_INPUT_SOURCES`; pure,
  `Tests/checks/input-source-switch`) and `MacInputSources` (Text Input Sources read at each
  switch, on the main actor, and what was selected before; whether the Mac's own Caps Lock
  switches, by HIToolbox's two private getters; a selection; a test host's own table),
  `WindowSizer` (Accessibility resize for the Aa scale, returning what it did,
  `Fit`; `placement/move/restore` for the virtual display; `AXWindows`,
  WindowRestore's reads and writes through Accessibility; `perform`, a window's
  lights (kind 15), each element with a timeout, Close's button 1 s, and what
  came of it, `CommandOutcome`: done, refused or no answer in time, its words
  per action), `WindowRestore` (a
  window Sill sized for a device goes back when it stops streaming: each fit's
  record and `movedSince`, the decision at the stop, the sequences that fit a
  window and put it back over `WindowRestore.Access` (`fit`, `stop`,
  `stageHome`), `keepsStreaming` and `coversDisplay` for a window off the list
  on its way into or out of full screen, the ledger (`transfer`: a native tab
  switch's record to the tab that shows, #366), the lines; pure,
  `Tests/checks/window-restore`), `VirtualDisplay` (private-API wrapper; its
  `TypeEncoding` says which type encodings the runtime may report for each method
  it calls, a `BOOL` return spelled "B" or "c" (#87, #62); pure,
  `Tests/checks/virtual-display-api`, which also runs `Runtime.method`'s decision
  and the `applySettings:` call, through `methodProblem` and `applySettings(_:to:)`,
  on classes it makes at run time; `ModeSize`, `modeList` and `maxPixels`: the modes a display is made
  with and its backing, `switchMode` and `applyModes` for phase 2b's probe P2, checked there too),
  `VirtualStage` (`--virtual-display`: owns the moved window and what its display is for,
  geometry, prepare/release, emergency restore; the capture's filter, by the window's app or, with
  another copy of it running, the whole display but Sill's and macOS's own), `StageCaptureWindows`
  (what a staged window is captured with, issue #331, mvanhorn's PR #350: its app's filter while it
  is the only copy running, else Sill's whole display but Sill's own windows and macOS's own
  interface, `leavesOut`; pure, `Tests/checks/stage-capture-windows`), and in `VirtualStage` a native tab switch's new tab
  taken as the staged window with the group's way home, `adoptTab`, #366, and
  the app's own windows on the display no strangers while the staged tab is
  hidden), `StagePlacementWait` (PR #497: a move onto the stage seen in the window list before
  any size is written, one more try, `cross`; the wait for the window server to show a placement
  or a refit after a turn, `wait`; `StageSelectionHold`, a window whose move was refused streams
  in place until it is picked again; pure, `Tests/checks/stage-placement`, with mutants), `StageFill` (Fill the
  Picture, issue #518, on #385: what a window whose app will not make it as small as the device's picture is asked for
  next, so it fills the picture in its shape instead of coming with black bars; `Hold`, an app that does not keep the
  size left alone after two losses; `room`, what Sill's display leaves for it; used by `VirtualStage.prepare` and, for a
  window on the Mac's own screen, by `StreamCoordinator.fitToViewport`; pure, `Tests/checks/stage-fill`; its switch's
  words are StreamProtocol's `FillPictureWords`), `HDRPolicy` (HDR, 2026-12-23: which Macs can,
  which of its screens are HDR now, when it runs, when a display of Sill's is made anew for it (the one for a Mac with no screen by the same rule as it is made, 2026-12-25), the capture's and the encoder's settings, where white is, when
  the encoder can't hold the rate, and a captured frame that names another curve than it would be called; the choice, the notice, every sentence and HDR's colours are StreamProtocol's `HDR.swift`,
  and which devices show HDR, the list of the LCD ones and the net for a newer model, its `HDRDevices.swift`; pure,
  `Tests/checks/hdr`, with mutants), `SillDisplays` (phase 2b: every display Sill makes, in
  one place: made with its role's identity, the guard's marker around it, online, listed by
  ScreenCaptureKit, its lost callback, removed, the stage's IDs given to the catalog, macOS's one
  reconfiguration callback, the teardown at Quit, a test host's display only said to be made; what each change did
  to the Mac's own screens, for the log; the
  stage's display and the Desktop's, one display in two roles: a Mac with no screen's and the Virtual
  Desktop; main actor) and
  `SillDisplayRole` (the stage's and the Desktop's identities; pure, `Tests/checks/sill-displays`, which
  also reads the wiring as text), `DisplayNumbers` (#357, 2026-12-21: the number macOS gives each display, how it gives
  them out, and what Sill does when a display of its own has another one's: one more beside it, three at most, made again
  when a monitor comes with it later, `SillDisplays.waitUntilUp`; the lines; pure, `Tests/checks/display-numbers`, over a
  model of macOS's side), `StageWait` (#333, 2026-12-21: the stage's display waits ten seconds, empty, for the next pick,
  and what speaks against it; pure, `Tests/checks/stage-release`),
  `DisplayFacts` (#333 and #380, 2026-12-21: a line for each of the Mac's screens that went, came, fell asleep or has
  another mode after a change of Sill's display; pure, `Tests/checks/display-facts`), `HeadlessDesktopPolicy` (VirtualDisplay.swift,
  PR #200 finished: Sill's own display for a Mac with no working screen, `Watch`; TEST ONLY
  SILL_TEST_HEADLESS; `HeadlessDisplayKind`, a display's kind by role; `VirtualDesktopSize`, its
  size, the device's, and its rate, the fastest connected device's screen's own whatever a device asks and the Frame Rate limit says (`fastest`, `rate`, `evenRate`, 2026-12-23; `ViewportScreen.hz`), or where the highest rate the devices ask, under the limit, does not divide it (80) that one, whichever device it is shown for (Noah, 2026-12-27), made at the most the limit lets them ask (`makeRate`; `headlessRate`, a Mac with no screen's) (rule A, 2026-11-24: the space its picture has, its panel; an iPhone's pixel for
  pixel since 2026-11-25, `phone`, `device(space:screen:refused:)`: the space counted in its pixels, made as a 2x
  desktop of that many, grown evenly to the least macOS keeps at 2x where a layout is smaller, 540 points a side and
  800 on the longer, `phoneShort`, `phoneLong`, as Noah's probes P3 and P4 measured it on 2026-11-26; the size that
  works when macOS does not keep one, `afterMake`, `refusedLine`), and (phase 2b)
  following the device, `Follow` (a tap at once, a turn after 1 s steady: `Cause`), `followStep`, `followWay`
  (in place, by Noah's probes P2b and P2c of 2026-11-23), the `backing` it is made with (4096 px square for
  This device: every iPhone's and iPad's space both ways), `InPlace` (a
  follow's steps: applySettings: with the size alone, the switch for a turn, each read back with a
  bounded wait, a fall back to the size it had at 2x, else its removal), following the rate (Noah, 2026-12-20:
  `rateWanted`, the rate it should have; `ScreensLeft`, a faster device's screen counts as long as the display waits after it left; `rateStep`, a rate up to the one it was made at in place, a higher one by making it again, since apps on it
  keep drawing at the old one, shown or not, later while locked or busy; `RateInPlace`, applySettings: with its size alone at the new rate, read
  back, and what the apps open on it are told asked of a display link of Sill's own (`appsRate`, `evenOn`; AppsRateListener.swift, 2026-12-27), else removed
  and made again at it; `rateLine`) and, TEST ONLY, `TestDisplay`
  (the display as the probes P2b, P2c, P3 and P4 measured one: kept at 2x from 540 by 800 points, `keeps`, `madeAt`,
  `oneXFirst`; its rate, `applyRate`, `readHz`) and SILL_TEST_VD_STEPS' knobs (`short-1x`: the line at 744 points, a
  Mac where macOS draws it elsewhere; `rate-refused`: a rate's change answered NO; `apps-keep`: its apps stay at the rate it was made at; `made-30`: a Mac with no screen's comes up at 30 Hz; `main`, `main-kept`,
  `main-follow`: it is the main display, MainDisplay); `DisplayMakeGuard`, #380's
  guard, TEST ONLY SILL_TEST_MAKE_GUARD;
  `Tests/checks/virtual-display-api` and `virtual-desktop`; `Scripts/headless-check/live.py`),
  `VirtualDesktopBudget` (part B, 2026-11-25: a size the person types, up to a device's budget, twice its screen each
  way at 120 Hz, Noah's; `current`, every current iPhone's and iPad's screen from Xcode's simulator profiles; the
  ceiling, the largest budget known; the entry's refusals and their sentences; a device named as the status menu names
  it, "your iPad", `shownName`; what a device gets, as it is or scaled, `view`, `fitted`; what this Mac's encoder
  carries, `encoderNote`; TEST ONLY SILL_TEST_ENCODER; pure,
  `Tests/checks/virtual-desktop`),
  `VirtualDesktopLife` (phase 2b: when the Virtual Desktop exists, made, kept, spaced and removed,
  it stays while a device that has shown it is connected, `stays`, `Holders` (Noah, 2026-12-24), or, with Remove it when no
  device shows it (HostConfig.virtualDesktopOnlyWhileShown), only while one does; a new size taken as one shows it anew,
  `Refit`; the roles changing hands with the headless display; a real screen the main display beside it: while a device shows it
  it is never removed for that, the main place is given back, `handBack`, `handsBackAtMake`, `staysInstead`, #576, #535;
  its grace Settings' wait, HostConfig.virtualDesktopWait (5 or 30 s; Sill.app's 30, the CLI's 5), set again when it changes;
  Color changed, 2026-12-25: in place, `inPlace` (`VirtualDesktopColor`); where that cannot be, while a device shows it, another display in its place, `swap`, `swapEnd`, made beside it by
  `SillDisplays.makeInPlace`, the main display never shown;
  pure; its make's line, a test host's grace and the TEST ONLY hook SILL_TEST_VIRTUAL_DESKTOP),
  `VirtualDesktopColor` (2026-12-25: SDR or HDR changed on the live display, step by step: the plain change, another size and back only when Sill's
  own process was not told of it, as the apps that are open are not, and when to give up for another display; which sizes land at once; the lines; TEST ONLY
  `TestTold`, what macOS tells those apps; the coordinator drives it, `driveColor`; pure, `Tests/checks/virtual-desktop`),
  `MainDisplay` (#576, #535, 2026-12-21: why macOS makes Sill's display the main one, from WindowServer's log; `plan`,
  the Mac's screens back where they were before the make and Sill's display beside them, kept by macOS only when that is
  what the person had; the lines; TEST ONLY `TestMac`, macOS's side for SILL_TEST_VD_STEPS' `main`, `main-kept`, `main-follow`; the
  coordinator asks macOS, `giveMainBack`; pure, `Tests/checks/virtual-desktop`) and
  `DesktopWindowLedger` (phase 2b: the windows on it moved to the main display as it goes
  and back as it returns, one that was in full screen there into it again, last; over WindowRestore's `Access`; on the Mac `WindowSizer.DesktopWindows`; pure; both
  `Tests/checks/virtual-desktop`), `VirtualDesktopApps` (Open Apps on the Virtual Desktop, 2026-11-29: where a launch
  from a device's Apps list goes, `route`; which of the app's windows comes, `choose`; where, `placed`; its way over,
  `bring`, and back where it was as the Virtual Desktop goes, `Homes`, `goHome`, `moveAllOut`; the wait for a first window,
  `Waits`; the lines; TEST ONLY `TestApps` and `Said`, SILL_TEST_VD_APPS; pure, `Tests/checks/vd-apps`) and
  `DesktopBring` (Bring Windows to the Desktop on the Mac, kind 54, 2026-12-15: when a launch is a plain pick,
  `launchRoute`; which Desktop, `target`; which window, `choose`; where and how it fills, `filled`, `centred`, `spot`,
  and which windows do not, `takesFill`; forward before its place or after, `forwardFirst`; another tap while an app opens,
  `underWay`; its way there, `bring`, the Virtual Desktop's home kept as #452's; the lines; TEST ONLY `TestApps.bringToDesktop`; pure,
  `Tests/checks/desktop-pick`) and
  `AppWindows.swift` (an app's windows on screen front to back, each with what Accessibility says of it, for `choose`;
  `AppReach`, where Bring Windows to the Desktop asks an app for its windows and brings one, on queues of its own and
  never on the main thread, every device's input's; an app that was not running is opened hidden until its window is
  where it goes, DesktopBring's `Hidden`, and one hidden on the Mac shows only there too;
  `unminimize`, a window back from the Dock; an extension of WindowSizer) and
  `OwnApp` (Sill never works on itself for a device, 2026-12-27: an ask for its own app refused at the door, `refuses`, with
  the Desktop instead where `showsDesktop`; its own process never asked through Accessibility, `element`, `asksFocus`,
  `asksWhatLies`; pure, `Tests/checks/own-app`, whose rules.py holds every host file to it) with
  `AppElement` (the one maker of an app's Accessibility element in the host); the coordinator drives them (StreamCoordinator.swift's "The Virtual
  Desktop": its stop, its make and removal through SillDisplays, its windows, following its device in
  place (`followVirtualDesktopInPlace`, `driveInPlace`; the device it is for kept as devices come and go,
  `adoptVirtualDesktopDevice`), the roles changing hands, kind 16's `virtualDesktopState`, Quit),
  `HostShutdown` (signal
  sources + atexit, installed only with the flag in the CLI, always in the app;
  `releaseForQuit` for the app's Quit; `installKeyRelease` for the CLI's
  default path: a device's keys let go and a sized window goes back, then the
  signal's own end),
  `MainWatch` (the watch on Sill's main queue, since 2026-12-21: a queue of its
  own asks it to answer every 20 s, and when its last answer is 60 s old the log
  says so once, with what Sill noted it was doing there, `MainWork`, and in
  Sill.app the main thread's calls, read by `MainStack` from this process's own
  thread, no debugger; and again when it answers; `closely`, every second and after 5 s around a
  change of Sill's own displays, #380. The rules, the
  walk up the frames and the lines are `MainWatchPolicy`'s; pure,
  `Tests/checks/main-watch`, which also runs both for real). Since 2026-12-22 a Sill.app
  stuck for 60 s then opens itself again: when, how often (3 in an hour), when not (a question
  on the screen, whose time never counts, an update still watched) and its lines are `ReopenPolicy`'s (pure, the same
  check); `Reopener` does it for this watch and for `PrivacyWatchdog`'s, on their queues, with
  the count in ~/Library/Application Support/Sill/reopenings; `LeftBehind` (Reopener.swift) keeps
  what only the main actor knows and an end must put right (a device's held keys and buttons, the
  windows Sill sized, the lock owed when the last device leaves). Since 2026-12-27 Sill.app opens itself again after a
  crash too, once, and with a stuck Sill's counted in, 3 times in an hour at most (`ReopenCount`, that file, for both): `CrashReopenPolicy` (which signals are a crash, the full minute before a crash of a Sill opened this way
  is a new one, what holds it, the arguments, the record and the lines; pure, `Tests/checks/crash-reopen`, which also runs
  the next two for real), `CrashCatch` (the handler of those signals: it starts one short run of Sill's own program,
  made ready while Sill was well, and lets the crash go on; held from every orderly end on, `LastRun.Store.quitting`) and
  `CrashReopen` (that run: it waits until the crashed Sill is gone, decides, writes ~/Library/Application Support/Sill/opened-after-crash
  and opens the next one, or says in the log why not); `Reopener` has their places (`armForCrash`, `afterCrash`),
  `LastRun` (#380, 2026-12-21: how the last run of Sill.app ended, said at the next launch when it did not quit: the mark
  a run keeps, macOS's own crash report cut down to one line, the last line of the log; pure, `Tests/checks/last-run`) and
  `LastRunStore` (the mark in Application Support/Sill/running and the reports in ~/Library/Logs/DiagnosticReports, read;
  Sill.app's alone), `DeviceNote` (#472, 2026-12-21: a paired device's own line in this log, `ClientStats.note`; pure,
  `Tests/checks/device-note`), `CommandLineArguments` (the reading of a program's arguments from one table, SillHost's
  `HostArgument` and Sill.app's `AppArgument`: what is refused, in which order, and `--help`'s text; pure,
  `Tests/checks/cli-arguments`), `VirtualDisplaySelfTest`
  (`--virtual-display-selftest`), `Stats` (1 s lines while active, 30 s
  heartbeat when idle), `SourceChange` (the log's line each time the streamed
  source changes, what it was, what it became and why, #532 for #346; written
  from `active`'s didSet with `select`'s `why:`; pure, `Tests/checks/source-change`), `LostInput` (2026-12-26: every way a device's input
  goes nowhere, its counter and its one line a session; docs/BUILD-AND-RUN.md, "Where input goes nowhere") and `LostInputs` (counts
  and prints, any thread), used wherever the input's way ends early: `Tests/checks/lost-input` fails on an end that says nothing,
  `Scripts/lost-check/live.py` is the loopback gate; the device's own, `UnsentInput` (iOSClient, A8B3/F8B3), is a Debug build's console
  line. Remote access: `OriginPolicy` + `InterfaceSnapshot`
  (who may use which door; pure), `RefusalSummary` (one refusal line a minute),
  `HostIdentity` (the `IdentityStore` protocol, `MemoryIdentityStore`, the TEST
  ONLY `FileIdentityStore`, `PairedDevice`, the lock-protected trust snapshot
  the door reads on the network queue), `QuantumDesk` (docs/post-quantum-plan.md, step 3: this Mac's
  proof on each paired session, its verdict on the device's, and a new key as a person pairs where this Mac's cannot be used), `KeychainIdentityStore` (Sill.app's),
  `PairingWindow` (pure), `RemoteServer` (the remote door), `Reachability`,
  `AddressList` (pure) and `RouterAddress` (read-only NAT-PMP/PCP),
  `RemoteAccess` (main actor; ties them together, signs kind 18; owns
  pairing for both doors: the ask, the cable's devices, Require pairing,
  Remove at both doors; the paired devices' names: rename, Use “‹own›”, a
  device's own name heard, written at most once a minute), `DeviceNames` (pure:
  what the Mac calls each device, `PairedDevice.renamed` and `ownName`, and
  `MacNameWords`, the General pane's Name words; docs/names-plan.md,
  `Tests/checks/names`). Pairing at home (docs/home-pairing-plan.md): `Door`
  (admission at a TLS door, one class behind both listeners: the places
  waiting for admission and their deadlines, the backoff and its line, the
  verify block, the device gate, one pairing request per `sill-pair/1`
  connection; `RemoteServer` keeps the remote door's listener), `DoorPolicy`
  (who each door admits, the ask rule's six steps, `afterGate`,
  `isTestHost`: a host that does not advertise and is not Sill.app's own
  executable; `Places`, what waiting for admission costs an address and its
  IPv6 /64, and the places kept for addresses that proved a paired key; pure,
  `Tests/checks/door-policy`), `StallRun` (devices' connections that never
  finish their TLS handshake one after another, issue #314: when the menu and the
  log say so, when the home door's listener is replaced, what ends a run, the
  words; pure, `Tests/checks/stall-run`), `FilterSigns` (which lines of macOS's own
  log say that its network filter failed inside Sill, counted, and Sill.log's one
  line about it after such a run, #314; pure, `Tests/checks/filter-signs`) and
  `FilterLog` (reads them, of this process alone, with OSLogStore), `CableLink`
  Remove at both doors; names the sessions each cut-off closes to the
  coordinator as it decides, `onCutOff`, and says whether a session that
  registers later is still served, `stillServes`). Pairing at home (docs/home-pairing-plan.md): `Door`
  (admission at a TLS door, one class behind both listeners: the pending
  caps, the backoff, the verify block, the device gate, one pairing request
  per `sill-pair/1` connection; `RemoteServer` keeps the remote door's
  listener), `DoorPolicy` (who each door admits, the ask rule's six steps,
  `afterGate`, `stillServes` (a session registered behind a change that cut
  it off), `isTestHost`: a host that does not advertise and is not
  Sill.app's own executable; pure, `Tests/checks/door-policy`), `CableLink`
  (whether a connection came over the USB cable to an iPhone or iPad, from
  InterfaceSnapshot's IOKit reading, the device's ID and the cable's speed; pure,
  `Tests/checks/cable-link`), `CableAsk` (pairing over the cable asked on this Mac: the rule in front of the ask
  rule, `CableQuestions`, the questions waiting and what was refused, the words, and the switch's stored record;
  pure, `Tests/checks/cable-ask`, with the device's `CableAskPolicy`), `CableReport` (`--print-cable`), `TestLink`
  (TEST ONLY, SILL_TEST_LINK, a synthetic host on loopback alone: a slow, late and
  lossy link each device's bytes cross inside the host, both ways: `TestLinkShape`
  what it is and who may have it, `TestLinkModel` one TCP connection over it in
  virtual time, pure, `TestLink` NWConnection's `send` and `receive` through it;
  `Tests/checks/test-link`), `SessionLock`
  (this Mac's console, docs/locked-mac-plan.md: the witnesses on its own queue
  `sill.lock`, never the main actor: the console's user in the dynamic store and
  notify(3)'s screen state, both watched (a lock and an unlock each by the name
  loginwindow posts it under, `LockPolicy.screenNames`, so neither waits for the
  main thread), the session dictionary bounded and off
  main; Sill.app's notifications, `.deliverImmediately`, whose handler sets the
  reading; `gate`, set the moment the reading changes; `onChange`, `devices`;
  `onScreen`, this account on or off the Mac's screen by the console's own witness,
  told before anything else of a look: Sill.app's camera feed goes by it;
  `onLockSeen`, a witness says a lock that was only macOS not answering, or no longer;
  the TEST ONLY SILL_TEST_LOCKED, SILL_TEST_LOCKED_FILE, SILL_TEST_LOCK_NOTIFY,
  SILL_TEST_LOCK_NOTE and SILL_TEST_LOCK_LOG), `LockPolicy` (a locked Mac: the
  three readings and the witnesses' rule, unknown counting as locked; `Reader`,
  the settle before an unlock; what each reading allows; what the server's gate
  withholds; each request at each reading; the window list; the placeholder's
  size; `reconciles`; `Restore`, the window that comes back; the lines; and
  `LockGate`, the reading every queue reads; pure, `Tests/checks/lock-policy`;
  `lockScreenUpNow`, this session's lock screen up by its witnesses read at this moment (kind 51 only; checked by
  `Tests/checks/unlock-typing`);
  the coordinator's `lockChanged`, `enforceLock`, `afterUnlock`,
  `lockedMidSwitch` and `lockDecision`), `CameraHostPolicy` (the devices'
  cameras, docs/camera-plan.md §6.3, one reducer: who may, the one holder and
  its claims, the grace of a move, kind 16's camera, the demand and its
  keyframes, the epochs and rates, what Sill Camera shows; pure,
  `Tests/checks/camera-host`), `CameraReceiver` (kind 46 from the network
  queue on its own queue `sill.camera`: the policy, VideoToolbox's decoder per
  epoch, never an encoder; `CameraOutput`, the seam Sill Camera's sink takes,
  `package` since step 8, with `CameraShow` and `CameraAppUse`, what crosses it, and
  the output's own queue adopted as `sill.camera`; the TEST ONLY `CameraTestOutput`),
  `CameraWatch` (2026-12-22, docs/camera-plan.md §24: fed once a second with the path from the device to the
  app, the log's one line on whether the app sees the picture, and if not where it stops; with `CameraSight`,
  what an output says of the app; pure, `Tests/checks/camera-host`),
  `CameraTestHook` (SILL_TEST_CAMERA,
  SILL_TEST_CAMERA_DEMAND, SILL_TEST_CAMERA_LOG, a test host's only; pure,
  `Tests/checks/camera-host`), `CameraTestApp` (TEST ONLY, SILL_TEST_CAMERA=app: the frames through Sill's
  code and Sill Camera's own, CameraFeedEngine, to a stand-in app that counts pictures and words; the only
  file here that uses `Sources/CameraFeed`), Lock this Mac when the last device leaves
  (docs/privacy-mode-plan.md, part 1): `PrivacyPolicy` (which departures count, the
  wait, Wait before locking's 5 or 30 s (HostConfig.lockWait, 30 by default; 2026-12-08)
  and a dropped connection's 30 s whatever it says, its end, the lock's confirmation,
  its two switches, rule 10's displays and, on a Mac with no screen, what a device needs
  to get in again (`WayBack`, 2026-12-21), the words; pure, `Tests/checks/privacy`, and
  `Tests/checks/screenless-lock`, which plays every such lock's way back in against the
  real display, lock and wake rules; who
  acts: Sill.app itself alone), `PrivacyLock` (main actor: the rule's state and tick,
  each departure told before its count, the status) and `ScreenLocker`
  (SACLockScreenImmediate and `pmset displaysleepnow` on `sill.privacy.lock` in Sill.app
  itself; the dry run anywhere else), the closed lid (Noah, 2026-12-15: "Closing the Mac
  lid should lock the mac even if Sill is connected"): `LidLock` (the lock once a closing
  with no real screen, after the Lock Screen setting's delay as `sysadminctl -screenLock
  status` words it; Sill's Desktop display made the main one while no real screen works,
  for this app only, and put back; the list's `lockOnSills`; `Closing` and `keepsPicture`:
  a closing with no real screen makes Sill's display at once, at the closing and at any
  wake after it, while a device is shown this Mac; pure, `Tests/checks/lid-lock`, which
  also runs a model of macOS's Clamshell Sleep against these rules and CaptureRestart and
  reads the wiring as text), `LidWatcher` (IOPMrootDomain's
  kIOPMMessageClamshellStateChange on the main queue; `LidAwake`, the Mac held awake by
  `NetworkClientActive` for at most 10 s while that display is made) and the
  coordinator's `lidChanged`, `keepPictureThroughLid`, `lookAtLid`, `arrangeMain` and
  `restoreMain`, the lock through `PrivacyLock.lockForLid`, `LineBreakField` (Dictated Line Breaks
  across a chat box's lines, kind 56: ⇧Return is a new line only in a multi-line
  field (`AXTextArea`) of an app in `chatApps`, with no secure input and no
  password field; the field's number, the answer to an ask and whether a guarded
  edit is typed; pure, `Tests/checks/line-break-field`), `FocusedField` (reads
  for it, when a device asks, the frontmost app's bundle identifier and the
  focused element's role and subrole by Accessibility, each call held to 0.1 s,
  never its text), `MacBatteryWatch` (2026-12-20: the Mac's battery for its devices'
  window lists, from IOKit's power sources, no permission, read again on macOS's power-source and Low Power Mode notices and handed on
  only when it changed; a test host's SILL_TEST_BATTERY steps instead; `Tests/checks/camera-corner`),
  `RecordingNotice` (#284,
  docs/recording-plan.md: a device recording the stream, as the Mac says it;
  `generation`, said in every window list as `recordings`, a locked Mac's too;
  each connection's log lines from its device's `ClientStats.recording`,
  "Recording: ‹device› started recording the stream." and its stop, at most one
  every 10 s with the changes in between counted in the next, and "left while
  recording" as the connection closes; a courtesy the host acts on nothing for;
  pure, `Tests/checks/recording-notice`; the menu's words are StatusText's:
  the headline's subtitle "‹iPad› is recording the stream." and the device's row
  starting "Recording · ", the bare app's preview samples `recording` and
  `recording-two`), `DeviceIconWatch` (issue #495: what one connection says of its device's app icon, in its hello and
  in each second's stats, handed to Sill.app when it is new, `StreamCoordinator.onDeviceIcon`, from a paired key
  alone; pure, `Tests/checks/menu-bar-icon`), `ThisMac` (what kind of Mac this is, for kind 18, from macOS's own table of
  Apple's devices, else the firmware's product name; `Tests/checks/mac-kind`), `ConnectionTestMac` (the Mac's own side of a Connection Test, read once while one runs,
  and `ConnectionTestPicture`, the moving page the running encoder is fed in the capture's place), `StillCapture` (SyntheticCapture.swift:
  a locked Mac's placeholder, one black frame, no ScreenCaptureKit), `TestHooks` (the door and pairing hooks a host that
  is not a test host ignores, one line each), `AskLimits` (PairingWindow.swift:
  one device-opened window at a time, three in 10 minutes, the quiet after
  the Mac's Cancel or a stop, an IPv6 asker's by its /64; `Tests/checks/ask-limits`) and
  `RequirePairingValue` (HostIdentity.swift: Require pairing's record, off
  only with the Mac's own signature). StreamServer's home door is plain (the
  CLI without --pairing), TLS (`Door(.home)`, `p` in its TXT record) or
  closed (no identity: fail closed), `HomeDoorMode`.
  `DeviceGate` (the device floor, "0" in every build so far, and a refusal's
  words and log lines; pure, checked with swiftc; the gate itself, which runs
  only above "0", is StreamServer's, with the TEST ONLY
  SILL_TEST_MIN_DEVICE_VERSION and SILL_TEST_GOODBYE).
  The Mac's menus (docs/menu-bar-plan.md): `MenuFormat` (a shortcut as the
  Mac draws it, "⇧⌘S", "fn ⌃F"; an item and a top-level menu as sent; pure),
  `MenuPolicy` (`MenuPath`, the ids; `MenuCache`, a menu's read kept 1 s,
  answering only under the title it was read under; `ShownTitle`;
  `RequestRate`; `RequestDeadline`, when a request can no longer be answered
  in time for its device; `SubmenuRecord`, the submenus a version has read at
  their places; `PressDecision`, only a leaf whose title now is the one shown;
  `TopLevel`; the refusals' words and log lines; pure; both checked by
  `Tests/checks/menus`, with `AccessibilityPlace`, where System Settings keeps
  Accessibility on each macOS), `MenuReader` (every Accessibility call for menus, on
  its own queue `sill.menus`: the top level, one menu's items under the title
  shown, walks checked against the version's record, a press; a 1 s timeout
  per element, 1.5 s a menu, and no item begun that would end past the
  request's deadline), `MenuMirror` (main actor: the target, the version, the
  subscribers (only they are served), one request at a time with its
  deadline, the cache and the kept elements; a cut-off device's waiting
  requests neither read nor made, `clientRevoked`; the TEST ONLY
  SILL_TEST_MENU_PID, honoured only by a synthetic host, makes a process's
  menus the test pattern's) and `MenuSelfTest` (`--menu-selftest[=APP]`,
  read-only).
  The Mac's pointer: `PointerControl` (who moves it, the Mac or the device
  whose input the host read last, with the settle for Sill's own motion; the
  fraction kind 26 carries; pure, `Tests/checks/pointer-control`) and
  `PointerWatch` (the host's sampling of it: PointerControl under a lock, the
  streamed source's rectangle, a regular-mode window's bounds re-read on
  `sill.pointer`, the TEST ONLY scripted pointer `TestPointerPath` and
  `PointerTestHooks`; `Tests/checks/pointer-watch`). StreamServer samples it at
  each tick, and at the stream's frame rate while it moves over the source and
  some device is sent it (`PointerWatch.samplerInterval`), and sends kind 26
  to every device not moving it; InputInjector notes each pointer and scroll
  post just before it and, on a synthetic host, posts nothing (`in.dry`).
  Trackpad gestures: `GestureChords` (kind 28's gesture as the Mac's own
  shortcut for its action, the first of its shortcuts that is on; the view
  Sill's last gesture opened, which the opposite gesture closes; the log line;
  the TEST ONLY `SILL_TEST_HOTKEYS` table; pure, `Tests/checks/gesture-chords`)
  and `SymbolicHotKeys` (the Mac's Keyboard Shortcuts read through SkyLight's
  two getters at each gesture, read-only); the coordinator takes four a second
  per connection, waits for a switch in flight, queues the chord behind held
  input, and on a host that does not advertise posts none (`in.gestureDry`);
  `InputInjector.chord` posts it (`in.gesture`), its key up with the HID
  state table's flags from before it (`KeyStrokes.chord`;
  `in.gestureModifiersLeft` if some stay).
  The Mac's sound (docs/audio-plan.md; a beta since 2026-10-20): `AudioPipeline` (the source it follows
  from `active`'s didSet, one transition at a time; a source that failed or
  ended by itself asked for again by itself, through the coordinator's
  `audioFollow` and never during a select, 10 s after its start and up to 160 s
  apart while it keeps failing (`onRetry`, issue #365), but never after a start
  that macOS did not answer (`AudioStart`, #706) until another device that plays
  sound connects or Send Audio is turned off and on, unless macOS answers within
  10 s more; on `sill.audio` the
  packetizer, the encoder, the epochs and the stamps; the status and kind 16's
  note; `prepare`, AAC-ELD's codec loaded once off `sill.audio` when Send Audio
  is on), `AudioCapture` (ScreenCaptureKit's audio-only stream of one app, on
  Sill's virtual display while its window is staged there, else on the main
  display (`appAudioDisplay`, #365), or of every app but Sill's, bounded start
  and stop, the running stream under a lock; never run by a test),
  `SyntheticAudio` (a synthetic host's test tone; the TEST ONLY
  `SILL_TEST_AUDIO_CHUNK`, `SILL_TEST_AUDIO_PAUSE`, `SILL_TEST_AUDIO_SILENT` and
  `SILL_TEST_AUDIO_END`, a start that ends by itself or fails, and
  `SILL_TEST_AUDIO_ANSWER`, one answered late or never), `AudioQuiet` (the silence that is not
  sent: after 10 s of it nothing, until the next sound; pure, `Tests/checks/audio-packetizer`), `TestTone` (440 Hz and a
  click at each whole second of the stamps' clock; pure) and `AudioSourceRule`
  (`AudioKey`, `AudioSourceRule` with the retry's wait, `AudioNoAnswer` (no sound
  asked for after a start with no answer, #706), `PCMLayout`,
  `AudioBufferTally`: the host's rules around SillAudio's `AudioPacketizer` and
  `AudioEncoder`; pure, `Tests/checks/audio-packetizer`), and `AudioIdle` (no
  capture once no connected device has heard the sound for 5 s; pure,
  `Tests/checks/audio-idle`). StreamServer sends
  kind 43 to the devices that play it on a send path of its own
  (`broadcastAudio`: never `inflight`; its bytes in every client's `pendingBytes`
  and `takenThisSecond`, so each device's LinkJudge sees them; `paceRemote`
  drops only frames).
  A device's microphone (kind 48, docs/microphone-plan.md; the first part, before Sill Microphone itself):
  `MicrophoneReceiver` (its queue `sill.mic`: kind 48 straight from StreamServer's network queue
  (`onMicrophoneMessage`, after the revoked check, never `onMessage` or the main actor), judged by LockPolicy's
  `.microphone` at its arrival and now, then StreamProtocol's `MicrophonePolicy.Host`; the holder's packets
  through SillAudio's decoder (mono) and `AudioPlayout` in its microphone mode to the output; kind 16's
  microphone per connection and the list's `microphone` to the coordinator only when they change; a 256 KiB
  backlog past which packets are dropped, and every other message bounded too (`MediaBacklog`, the camera's receiver's as well,
  beside `EarlyMessages`, what a device says before its session is there;
  pure, `Tests/checks/camera-host`); `mic.*` counts), `MicrophoneOutput` (the seam where Sill Microphone
  takes the sound: its readiness, the apps that read it, a timeline, `schedule`; with `MicrophoneClock`, the
  host clock both read) and the TEST ONLY `MicrophoneTestOutput` (a test host's Sill Microphone: its setup and
  apps from the hook's files, a stand-in timeline counting `mic.dry` and, with `file:PATH`, a WAV of exactly
  what Sill Microphone would hear; no audio device), `MicrophoneTestHook` (`SILL_TEST_MIC_SINK`, `_APP`,
  `_SETUP`, `_ENGINE`, `_LOG`, honoured only by a test host; pure, `Tests/checks/mic-host`) and
  `MicrophoneWatch` (docs/microphone-plan.md §16: the log's one line on whether the app that records gets the
  device's sound, and if not where it stops; pure, `Tests/checks/mic-feed`). Sill Microphone itself (the
  second part, 2026-12-15): `SillMicrophoneFeed` (Sill.app's MicrophoneOutput: an AVAudioEngine whose output
  unit's current device is the plug-in's hidden feed, found by UID, never the default output; a player node at
  the playout's sample times; its state, readiness and apps from `SillMicrophoneDevice`),
  `MicrophoneFeedPolicy` (§16: what the feed does when its engine says that its configuration changed, which every
  new one says once about its own move to the feed: left alone, started again in place, a rest, or read afresh;
  pure, `Tests/checks/mic-feed`), `SillMicrophoneDevice` (read-only: the plug-in's bundle in
  /Library/Audio/Plug-Ins/HAL and its version against the copy inside Sill.app, the two devices by UID, whether
  an app records from the microphone, and `Watcher`, CoreAudio's listeners on the device list and the
  microphone's running state) and `MicrophoneSetup` (pure, Foundation only, `Tests/checks/mic-setup`: the state
  from what is read, every word of the Settings section, its Permissions row and the menu, and the install,
  remove and restart scripts macOS's administrator prompt runs, with their quoting). The coordinator makes the
  receiver for a test host's hook, or with the feed for Sill.app (`microphoneFeed`, from AppModel: Sill.app's
  own bundle only, never synthetic); the CLI never says `microphone`. The status carries `microphoneSetup` and
  each device's `microphone` (the receiver's `onInUse`, `MicrophonePolicy.Host.inUseSession`).
  `HostConfig.deviceMicrophone` (Use iPhone and iPad microphones, the Mac's alone, off in `standard` and `app`;
  Sill.app's key `deviceMicrophone`) is its switch.
  A sleeping display (issue #134): `DisplayWake` (which of a device's messages
  are a person at it, so the host declares user activity on the Mac for it, as
  a key press would: a session's connect every time, kinds 7, 8, 15, 25, 28, 45
  (an Apple Pencil with a place, never its leave) and 47
  only 5 s or more after the last declaration, never a pick or any other kind,
  nor a bare pointer move within 2 s after the host's own stream restart or new
  frame size (`streamChanged`); a test host counts `disp.wakeDry` instead; what
  DisplayActivity says, `Report`: "Woke the display for …" only when the
  display read asleep before and on 0.5 s after, once for one wake, else
  "Declared activity for …" once a minute at most, and the refusal's, once; the
  TEST ONLY `SILL_TEST_USER_ACTIVE`; the waking click, `pass` (PR #228), and an
  Apple Pencil's down the same way, `pass(pen:)`: a move to its spot without
  pressure, its up held back, its tip a button of its own; pure, with
  StreamMessage.swift, Input.swift and Pen.swift, `Tests/checks/display-wake`) and `DisplayActivity`
  (IOPMAssertionDeclareUserActivity with kIOPMUserActiveLocal, or Remote under
  the TEST ONLY switch, on its own queue, the main display's sleep state read
  just before it and 0.5 s after, `disp.wake`; nothing held: the display sleeps
  again by the Mac's own setting); the coordinator's `handle` forwards every
  message to the rule (`deviceActive`), and `parameterSetsSent` its stream
  changes.
  Darken this Mac's screen (docs/privacy-mode-plan.md, part 2): `DarkenPolicy` (which sessions darken, the
  dark and its raise before the wake, the wait (Settings' 5 or 30 s) and the hold for
  the lock, and at its end the hold while Sill's own display goes (the Virtual Desktop first, 2026-11-29: until
  the displays settle, at most 5 s), a key after the last device left lighting it, the pointer hidden while
  dark (rule 15), under
  the lock screen, a key on the dark Mac, taken back, the switches, the
  watchdog's decisions, the screens, who darkens: only Sill.app itself, the
  lock's rule; what the probe G0 decided: the black windows' level and
  opacity, which events count and which are Sill's own; Settings' switches as
  the scope; the words; pure, `Tests/checks/darken`, which also runs it
  beside the lock's rule with part 1's switches and each session's route),
  `PrivacyScreen` (main actor: the rule's state and tick, the watchdog's
  beats and the pointer's look at each, the display watch and its settle, the
  coordinator's word at each tick that Sill's own display goes (`sillDisplayGoes`), the
  coordinator's step and the stage's warp for the pointer's renewal; its seams
  `Curtain` and `LocalInput`: the dry run's `DryCurtain` and a test host's
  `FileInput`, whose file also takes `displays N` and `pointer showing|hidden`,
  everywhere but in Sill.app itself), `PrivacyCurtain.swift` (Sill.app's seams: `WindowCurtain`, the
  black windows at level 1501; `CurtainView`, their black and the hint, drawn
  offscreen for the previews; `PointerHider`, the pointer hidden over the black
  with CGDisplayHideCursor once Sill's connection may set it from the background,
  and hidden again (a show and a hide in one turn) when the rule says so: after the
  displays settle, a device's step to another Desktop stop, Sill's warp home, or a
  look once a second that reads it as showing (rule 15 renewed, run 7);
  `PointerCalls`, the two private calls that allow it and CGCursorIsVisible, the
  look's read of the window server's shared state, each looked up by name;
  `MonitorInput`, NSEvent's monitors, kind and
  ownership only; `DisplayChanges`, the display watch while darkening is on:
  macOS's changes from SillDisplays' one reconfiguration callback, which the
  coordinator hands to PrivacyScreen first, and AppKit's screen parameters) and
  `PrivacyWatchdog` (a hung Sill.app
  ends itself after 10 s without a beat while dark and opens again once in 10
  minutes; elsewhere a dry run). InputInjector's event source carries
  `DarkenPolicy.eventTag`, and its one post function notes each post in
  `OwnPosts` (when Sill last posted anything and a key down, read from any
  thread). Run 9 of PR #400 (draft #459, docs/steps/2026-11-29-privacy-darken-fixes.md):
  StreamServer hands each departure's `DarkenPolicy.Departure` (who closed it,
  when it was last heard, how long its sends were stuck) and `DarkenPolicy.dropped`
  keeps a dropped connection's 30 s cover; the black windows are
  non-activating panels (`BlackPanel`) that take the Mac's own clicks while no
  device is connected (`takesClicks`); the darkening hears SessionLock's raw
  unlock (`LockGate.unlocking`, `onUnlocking`) and tells #402's lock each
  settled unlock (`unlockedHere`); PrivacyScreen's third seam, `QuietSigns`
  (`SystemSigns` in Sill.app: secure input, the window server's key count,
  VoiceOver; a test host's `FileSigns`), and the look at the pointer every
  0.1 s on a task of its own. Silence this Mac's speakers too (run 9, known
  defect 2, off by default): `DarkenPolicy.Speakers` (the rule and its words,
  the Permissions row's included, in the darken check) and
  `SpeakerTap.swift` (PrivacyScreen's fourth seam, `SpeakerSeam`: `SpeakerTap`
  in Sill.app on macOS 14.2 and later, a muted process tap of every app's
  sound read and dropped in a private aggregate device; `DrySpeakers`
  elsewhere; `AudioCaptureAccess`, System Audio Recording read from TCC's
  preflight, never prompting, and asked once).
  Devices' game controllers (docs/game-controller-plan.md §7): `PadHub` (kind 55 off the network queue onto
  `sill.pad`, user-interactive, never `onMessage`; the main actor pushes the switch, the lock and the sessions),
  `GamepadHostPolicy` (pure: taken or refused, players 1–4 by paired key and slot, taps, the 1 s watchdog, the
  10 s grace, one player for a device that combines its controllers, the lock, rates; `PadCopy`, the log's words), `PadIdentity` (pure: which controller the
  Mac makes, an Xbox Wireless Controller called "Sill controller" unless the defaults key `SillControllerIdentity` names
  another; `PadChoice`, that key's word or Sill's own choice, and what is made instead where macOS does not call the connection
  Bluetooth; `XboxReports`, that controller's own descriptor and 17-byte report; `XboxCableReports`, its states as on a
  cable beside them, which Steam reads; `DualShockReports`, a DualShock 4's on a cable), `PadReports` (pure: the plain controller of
  Sill's own, its descriptor and report, the buttons and axes in the places a reader without a map for the
  controller takes them by; all of them `Tests/checks/gamepad-host`), `PadWatch` (pure: each element in the log as it changes, while
  the defaults key `SillControllerLog` is set) and `VirtualPads` (one
  IOHIDUserDevice per player, made only by a build whose signature carries
  `com.apple.developer.hid.virtual.device`, `PadEntitlement`; a synthetic host never makes one: SILL_TEST_PADS=log
  prints each report instead). `HostConfig.deviceControllers`, off. `Scripts/pad-check/`: `live.py` (the loopback
  gate), `gc-listen.swift` and `sdl-listen.c` (what macOS's framework and what Steam's library read of the controllers,
  as they are pressed) and `see.html` (a page that lights each button, trigger and stick a browser on this Mac reads: every one seen
  without a game).
  Native touch (kind 57, `Sources/StreamProtocol/NativeTouch.swift`; docs/steps/2026-12-25-native-touch.md), `HostConfig.nativeTouch`,
  on in Sill.app, off in the CLI, which can make none; offered to devices only on macOS 27.3 or later:
  `NativeTouchPolicy` (pure: whether the Mac can have a touchscreen for the display shown, else why not and Direct Touch;
  where a finger lands; `NativeTouchState`, what becomes of the fingers when something changes under them) and
  `TouchscreenReports` (pure: its descriptor and reports, byte for byte the test app's), both `Tests/checks/native-touch`;
  `VirtualTouchscreen` (one IOHIDUserDevice, made only by Sill.app with the controllers' entitlement; a synthetic host never
  makes one: SILL_TEST_NATIVE_TOUCH=log prints each report) and `NativeTouchHub` (its queue, `sill.touch`).
  `Scripts/touch-check/live.py` is the loopback gate; `Scripts/touch-check/macos.py` reads macOS's own log for what became of
  each touch, and names a window drag that began with no finger down (docs/steps/2026-12-26-native-touch-stops.md);
  `Scripts/touch-check/why.py` lays Sill's log beside it and says where each lost touch was lost (docs/steps/2026-12-28-touch-click-log.md).
  `NativeTouchTitleBar` (pure, the same check: a finger at a window's top, the hidden trial choices, the finger as a click
  (`TitleBarStroke`), what the log says after it, the window's own buttons, which stay touches, where the menu bar is empty), `WindowLights`
  (reads where those buttons are: Accessibility) and `EmptyMenuBar` (reads that menu bar: the window list and Accessibility); docs/steps/2026-12-26-native-touch-ghost.md.
  The Apple Pencil as a pen (docs/pencil-pressure-plan.md §4): `PenTablet`
  (kind 45's messages as what the Mac posts: the pen entering range before its
  first point and leaving at a device's leave, 1 s after an up with no hover
  since, the device leaving and the host's end, never for mouse input;
  the tip as the left button, its own (InputInjector's `penButton`, apart
  from kind 8's), a down it posted getting exactly one up; a
  sample's pressure, 0.01 at least while the tip is down, and its angles as
  macOS's tilt; the pointer event a message amounts to for kind 8's rules,
  and what still goes with nowhere to land; pure, `Tests/checks/pen`), `PenClock`
  (PenTablet.swift: the stroke clock, pull request #381's idea: a stroke's down
  timed as it is posted and every later point at the down's time plus its own
  `t`, never after now, never back; seconds on the event clock, whose CGEvent
  timestamps AppKit reads as CLOCK_UPTIME_RAW's nanoseconds; the TEST ONLY
  `SILL_TEST_PEN_CLOCK=arrival`, read by every host; pure, `Tests/checks/pen`) and
  `PenEvents` (the tablet fields of a pen's point on a mouse event, the
  pressure in the tablet point alone, and the proximity event; building only).
  `InputInjector.pen` posts what PenTablet says through its pointer path
  (`in.pen`, `in.penProximity`), each point of a stroke timed by PenClock, so the
  dry run is kind 8's and the click count works as kind 8's, on the pen's own
  button; StreamServer counts kind 45 as input (the ticks, kind 26's
  `seen`, the pointer's hand-over); the coordinator puts it through the waking
  Pencil's rule (DisplayWake.pass(pen:)) and kind 8's rules as the pointer event it
  amounts to, and holds it in order with the input around it (`Held.pen`); the
  window list says `pencil` 1, locked or not (as `gestures` and `keyRepeat`: the
  lock refuses the Pencil as it refuses kind 8, and a list without it would have a
  device say "Update Sill"). `CursorClass` (`CursorPace`, how often the cursor is read; and whether the Mac's cursor is one of
  AppKit's standard ones, by its fingerprint or its 1×–10× images; pure,
  `Tests/checks/pen`), which `CursorShapeWatcher` asks of each new shape for kind 50.
- `Sources/SillHostCLI/HostArguments.swift` — every argument `SillHost` takes, its values and its line in `--help`: the one
  table main.swift's parsing, `--help` and docs/BUILD-AND-RUN.md's list come from; an unknown one ends the run before anything
  starts (2026-12-26; pure, `Tests/checks/cli-arguments`).
- `Sources/SillHostCLI/main.swift` — the CLI: flags, `dispatchMain` vs
  `NSApplication.run`, the Terminal permission hint; `--pairing` (the home
  door's TLS with pairing required, a throwaway identity, the code and link
  on its own stdout), `--print-cable`, `--print-windows`, `--no-clipboard`, `--no-clipboard-images`, `--no-headless-display`,
  `--lock-after-session[=away][,nosleep][,afterunlock]` and `--darken=away|any` with `--darken-keys=lock|pass`,
  `--darken-wait=5|30`, `--darken-pointer=hide|show`, `--darken-drops=cover|wait` and
  `--darken-voiceover=lock|pass` and `--darken-speakers=silence|play` (with `--synthetic` only: a dry run);
  `--virtual-desktop-wait=5|30` (the Virtual Desktop's wait) and `--virtual-desktop-only-while-shown` (any host).
- `Sources/CameraFeed/` — `CameraFeedPolicy` (docs/camera-plan.md §6.4), Sill Camera's
  rules as one reducer: its formats (NV12 `420v`, 1280×720 then 1920×1080, 15 to 30 fps), the
  state Sill for Mac says (`off`, `unavailable`, `waiting`, a device's name and pause; JSON, a
  name cleaned and at most 40 characters; since `v` 3 through its feed, in a small buffer of its own,
  `wordsLuma`) and the demand it reads (running, size, rate, the apps
  by CoreMediaIO's identifier and pid; since `v` 2 the feeding Sill's pid and the last refusal, a
  pid and its reason; `told`), who may feed Sill Camera (Sill for Mac alone, one at a time, known by the
  code that runs: `Seen`, `look`, `sinkVerdict`; its program's file only tells the refusals apart, and
  CoreMediaIO's identifier is never proof; `line`, the log's words), what goes out at each tick (a frame as it comes, again at the app's rate while under a
  second old, else the placeholder) and the placeholder's words (only a device state names a
  device), and since 2026-12-22 (§24) what the apps see and why the device's pictures are not shown (`shows`,
  `trouble`). Its own library target, no product (the iOS project never sees it), because Sill.app's
  sink and a test host share it; pure, `Tests/checks/camera-feed`. Beside it `CameraFeedEngine` (Sill Camera
  without CoreMediaIO: from a buffer that came through the sink to the sample that goes out; the extension and
  `CameraTestApp` run it), `CameraSamples` (a picture as a sample, described as itself; `CameraWords`, Sill's words as
  a small picture), `CameraFit` and `CameraFitPolicy` (a device's picture into the app's frame: an upright one cropped
  to fill it, or whole with black at its sides; the switch's words) and `Placeholder` (Sill Camera's still, grey,
  drawn with CoreGraphics into the luma plane of an IOSurface-backed NV12 buffer, once per words and size, never
  mirrored), all of them in `Tests/checks/camera-picture`; `CameraFeedLook` (the look
  itself, docs/camera-plan.md §23: the client's running code by its audit token, held to Sill's requirement with
  Sill's read pass taken first; Security, no CoreMediaIO; `Tests/checks/camera-look`, on programs of its own),
  `CameraFeedPass` (that pass; written again while an app has the camera's settings to itself, `passAgain`) and
  `CameraSinkPolicy` (step 8): what Sill.app's CameraSink says to Sill Camera for what the receiver says,
  the app Sill Camera's demand names (by pid, else its identifier's last part; one, two or "and N
  more", 40 characters at most), the sink's two frames, the newest winning, and the answer (`answer`:
  taken, refused with its reason, an older Sill Camera never fed, or nothing yet; `answerWait` and
  `deviceWait`; `refusalWords`); since 2026-12-21 (docs/camera-plan.md §22) `Screen`, which lets Sill feed
  only while this account is on the Mac's screen and has been back 3 s, and `Call` and `Calls`, the name and
  the 5 s bound of every CoreMediaIO call, with the lines of both; `missing`, when a Sill Camera no program lists is said
  not to have started; pure, `Tests/checks/camera-app`.
- `Sources/SillCameraExtension/` — Sill Camera, the Core Media I/O camera extension
  (docs/camera-plan.md §6.4, §7, §9): `main.swift` (`CMIOExtensionProvider.startService`, the run
  loop), `SillCameraProvider.swift` (the provider; the device "Sill Camera" with fixed IDs, its
  source stream for apps and its sink stream for Sill for Mac; the custom properties
  `4cc_SilD_glob_0000`, the demand, read-only, and `4cc_SilP_glob_0000`, Sill's read pass, written; `seen`,
  what it can see of a sink client (CameraFeedLook, by its connection's audit token or, where that is empty, its life since
  it connected, docs/camera-plan.md §23.4); every answer logged with
  what was seen; one serial queue, `sill.camera.feed`, the provider's client queue, the timer's and the sink's).
  macOS only; CameraFeedPolicy decides, and CameraFeedEngine (`Sources/CameraFeed/`) does what lies between the
  two streams.
  Embedded by make-app.sh with `SILL_CAMERA_EXTENSION=1`; never run by a test.
- `Sources/SillMenuBar/` — the app: `main.swift` (AppKit lifecycle, accessory
  policy), `AppDelegate` (launch order, Quit, the modal-loop rule), `AppModel`
  (owns the coordinator, presentation, App Nap guard, onboarding), `FilePanels` (the Open panels for files to a
  device: the menu's Send Files to ‹device›… and a device's Get Files from ‹Mac›…, `begin` only, apps dimmed,
  a pick's panel on the display the devices are shown, in front, following a step (SillHost's PickPanel), closed by
  FileHub), `AppIdentity`
  (whether this launch is Sill.app itself, by its signing identifier, signature and bundle
  wherever it runs from, or the bare binary, the one test host; pure but for its reader,
  `Tests/checks/test-host`),
  `HostSettings` (UserDefaults; the presets are StreamProtocol's
  `QualityPreset`), `StatusItemController` (+ `MenuBuilder`, and `IconDrop`, files dropped on the icon), `StatusText`
  (all status copy; the Virtual Desktop's card row and menu subtitle from VirtualDesktopWords), `StatusCard`,
  `StatusGlyph` (the status item's image, drawn in code: the original's, from design/AppIcon.svg, and one for each
  other app icon, in the four states) + `MenuBarIcon` (issue #495: those icons by the names the device's
  AppIconChoice gives them, which one shows, the last paired device's to connect or the one chosen here, what each
  device said, `DeviceIcons`, and the words; both `Tests/checks/menu-bar-icon`) + `MenuBarIconSection` (Settings ›
  General's switch and picker) + `MenuBarIconPreviews` (glyphs-1x.png, glyphs-2x.png and the section's states;
  `Scripts/menu-icon-check/live.py OUT`, TEST ONLY: from a paired test device's hello to the bare app's status item on
  loopback), `SettingsWindow` (its height capped to the screen, issue #59; the fourth tab "Displays", raw
  value `virtualDisplay`) + `SettingsPanes` (Displays' `VirtualDesktopSection`: the switch, Remove it when no
  device shows it (off by default, 2026-12-24), Keep it after your device disconnects, or with that on after no device
  shows it (30 seconds, or 5; both greyed while off), Resolution and
  Refresh Rate from VirtualDesktopSize's choices, Resolution's Custom… (part B, 2026-11-25: a width and a height in
  pixels, Retina, a rate of 24 to 120 Hz, refused with VirtualDesktopBudget's sentence over the largest budget among
  the devices this Mac knows, each known device's line, this Mac's encoder's note), its status, Try Again for the
  guard; HostSettings keeps the known devices, `knownDevices`, under `virtualDesktopDevices`),
  `SettingsWindowFit` (how tall Settings may be on its screen and where it
  goes; pure, `Tests/checks/settings-window`), `Permissions` (Screen Recording, Accessibility, the clipboard's
  answer, System Audio Recording and Removable Volumes, read on demand), `RemovableVolumesPermission` (Removable Volumes' row in Settings ›
  Permissions in each of macOS's answers, and the files section's warning while it is refused; pure,
  `Tests/checks/permission-rows`) + `RemovableVolumesAccess` (its reader: TCC.framework's preflight, which never
  prompts; `unknown` where it is not found), `ControllerPermission` (Game Controllers' row in Settings ›
  Permissions, Apple's HID Virtual Device approval in this build's signature or not, and Settings › Streaming's
  Use iPhone and iPad controllers with its line; pure, `Tests/checks/permission-rows`; `ControllersRow` and
  `ControllersSection` in SettingsPanes.swift), `NativeTouchPermission` (Native Touch's row there, from
  macOS 27.3, and Settings › Streaming's Native Touch with its line; pure, the same check; `NativeTouchRow`,
  `NativeTouchSection` and `NativeTouchName`, the name with its Experimental badge), `OpenFoldersRow` (the row of Documents, Desktop and Downloads there,
  for a device's Open key: SillHostCore's `MacFolders`, never a look at a folder; `Tests/checks/mac-keys`), `MicrophoneSettings` (Sill Microphone: `MicrophoneSection`, Settings ›
  Streaming's switch and setup after Send audio; `MicrophoneRow`, its row in Settings › Permissions;
  `MicrophoneInstaller`, which runs MicrophoneSetup's scripts through `osascript … with administrator privileges`
  off the main actor, only on a click; words in `MicrophoneSetup.Copy`, `Tests/checks/mic-setup`), `LoginItem`,
  `LogWindow`, `MainMenu` (key
  equivalents), `DeviceKeyGuard` (NSEvent's local monitor that turns a device's keys away before Sill's own
  windows and menus get them, but for the Open panel of a device's Get Files, DeviceKeys; `Tests/checks/device-keys`), `DebugHooks`, `AppLog` (its print shadow), `DevicesPane` (a device connected now says whether its connection is quantum-safe, a click opens the card in a popover), `ConnectionCard` (that line, `ConnectionLine`; the card, `ConnectionCard`; the seven points of a lattice or a lock, `LatticeMark`: one file for both apps, drawn once and still)
  (Settings › Devices: Require pairing, Pair over the USB cable without asking, Show the pairing window to screen
  sharing, Pair from the terminal, Darken this Mac's screen with its two switches, Accessibility's
  warning, Hide the pointer too and Stay dark after the last device leaves, Lock
  this Mac when the last device leaves with its two switches, the
  paired devices, their Rename…, Use “‹own›” and Remove, and the detail line's "Calls itself"), `RemoteAccessPane`
  (Settings › Remote Access), `PairDeviceWindow` (the QR code and the typed
  code; the window a device's ask opens, and the cable notice), `CableAskWindow` (the question about a device on the
  USB cable, Allow or Don't Allow; CableAsk),
  `Thanks` (issue #154: the people both apps thank, sponsors by the name they show on GitHub and their account,
  the private sponsors' count, the month, contributors with what each brought and its pull request, as
  `site/contribute.html` shows them, and the rules and words both pages use; Foundation only, compiled into the iOS
  app too; pure, `Tests/checks/thanks`, which fails while it and the page differ; refreshed at each release),
  `ThanksView` (Settings › General's Sponsors and Contributors… sheet, drawn from `Thanks`),
  `PairingWindowSharing` (whether screen sharing shows that window: hidden
  unless Settings › Devices' switch is on, whoever opened it, and the
  window's `NSWindow.SharingType` for each, `.none` or `.readOnly`; issue #108;
  pure, `Tests/checks/pairing-sharing`; the note "Hidden from screen sharing." on the menu's
  "‹device› Wants to Pair"; and the notice behind that window while it is hidden, which screen sharing shows in its place,
  #502, #515, 2026-12-21), `AppArguments` (the arguments Sill.app's own program takes from Terminal, `CommandLineArguments`' table; pure,
  `Tests/checks/cli-arguments`), `TerminalPairing` (pairing from the terminal, `Sill --pair-code`, issue #180:
  which launch is the command, the socket's messages, the wrong passwords' door, the order of Sill's checks,
  the code's end, every word and log line, the QR code as text; pure, `Tests/checks/terminal-pairing`),
  `AfterCrash` (Sill.app's two ends of opening itself again after a crash, called from main.swift: `Sill --after-crash …`,
  which only a crash starts and which ends before the app is made, and the watch on this Sill's own crash),
  `TerminalPairingLink` (its two ends: the command, run before HostLog, and `TerminalPairingServer`, the
  running Sill's Unix socket in Application Support/Sill/Terminal, the peers' user ID and code signature,
  the password by Open Directory, the window opened quietly, the QR code from Core Image), `LocalSocket`
  (what those two ends and the agents' share: the private folder, the socket, the other end's user and code
  signature, the lines; Foundation and Security only), AI agents' way in, TEST ONLY so far (issue #479,
  docs/steps/2026-12-25-mcp-server.md): `AgentTools` (the eleven tools, their schemas and the check of a call's
  arguments, from one table), `MCPFront` (the Model Context Protocol, both eras, a line in and a step out),
  `AgentPolicy` (every rule, refusal and log line; anything unknown is a no) and `AgentWire` (the lines between the
  command and Sill), all pure, `Tests/checks/agent-rules`; `AgentLink` (`Sill --mcp`, `AgentCommand`, and the running
  Sill's end, `AgentServer`, one agent at a time; `AgentHands`, the seam for what looks and acts) with `AgentStandIn`
  (hands that touch nothing), both ends run for real by `Tests/checks/agent-link` and, on a test host, by
  `Scripts/agent-check/live.py`; `AgentHost` (whether this program takes agents, and the lock and the dark it reads
  for them), `PairingWindowAddress` (the address that window gives to type:
  Tailscale's name and IPv4 first, another VPN's IP only under this network's
  address; pure, checked with swiftc),
  `AddressNameEdit` (Remote Access's Address name field: what is typed, when it
  is saved, what is wrong with it, issue #511, and the row's title and words,
  which ask for the router's internet address where the router did not say it
  and none is saved, `needed`; pure, `Tests/checks/address-name`),
  `UpdatePolicy` (the update check's rules
  and words, and whether a release is signed for Update Now; pure, checked with
  swiftc) and `UpdateChecker` (main actor; asks GitHub's releases feed and times
  the checks; compiles on its own with swiftc), and `ProcessLife` (whether a process is still
  there, by its pid and the time it started, the kernel's word: Update Now's new copy waits at launch
  for the Sill that started it to quit, and NSRunningApplication's `isTerminated` never changed there;
  Foundation only, `Tests/checks/update-install`). Sill Camera in Sill.app (docs/camera-plan.md
  step 8): `CameraExtensionState` (`CameraExtensionPolicy`: what Sill asks macOS for, macOS's
  answers, Settings › Streaming's "Camera and Microphone (beta)" section, its words, buttons and log
  lines, the TEST ONLY dry run's script, and Settings › Permissions' two rows, Sill Camera and Camera
  (`extensionRow`, `extensionExplanation`, `cameraRow`, `RowCopy`; whether an installed Sill Camera of another build is kept
  or replaced, `keeps`, by the two stamps, `stamp(of:version:among:)`, and a kept one that does not start replaced once,
  `notStarting`; the menu's line for one macOS did not start, `menuNotice`; docs/camera-plan.md §25; drawn by SettingsPanes' `CameraPermissionRow`, Camera's access read by
  PermissionsModel's `camera`, never asked); pure, `Tests/checks/camera-app`), `CameraExtensionManager`
  (main actor: carries the policy out with `SystemCameraExtension`, OSSystemExtensionRequest, only for
  Sill.app's own code in /Applications with Sill Camera inside and the install entitlement, or with the
  bare binary's `DryRunCameraExtension`; nothing asked while Use iPhone and iPad cameras is off) and
  `CameraSink` (the host receiver's CameraOutput: Sill Camera's device by its UID through CoreMediaIO's C
  API, its sink stream, the state written before any frame, the demand read back, the feed taken only once
  Sill Camera's demand names Sill, a refusal, no answer within 5 s or no device within 10 s said, an older
  Sill Camera never fed; each frame fitted into the app's size (CameraFit) and queued, two at
  most; `sight`, what the app sees by Sill Camera's own word, which Settings says too when it is not the picture
  that comes; every CoreMediaIO call on `sill.camera.cmio`, never on the receiver's `sill.camera`, through `call`,
  which names and bounds it; the feed stopped the moment this account leaves the Mac's screen,
  `accountOnScreen`, because CoreMediaIO can hang Sill's main thread over a stream that runs through a user
  switch, docs/camera-plan.md §22; nothing of
  CoreMediaIO while the switch is off, and a dry run in the bare binary). Update Now, the one-click update
  (docs/one-click-update-plan.md): `UpdateInstallPolicy` (the trust and endpoints
  Sill.app uses, `Trust.release` and `Endpoints.github`, immutable; the refusals and
  their words; the release; the order of versions and builds, `isNewer`: a release by its version, and over a
  nightly of its own version by a signed build at least that nightly's, read before any offer
  (`releaseLookDue`, AppUpdater's `lookAtRelease`), with the pending note's channel (`noteNames`) since such a
  release can have the nightly's build too; the bundle's verdict; the state machine; the words; pure),
  `UpdateManifest` (the release's manifest and its Ed25519 signature with Noah's
  update key, its signed date, and a stop (`Sill.zip.stop`); a nightly's ("Sill nightly 1",
  the nightly key's); `releaseKeys` and `nightlyKeys`, each with the key Noah made on 2026-11-15 (the
  update key, ID dbbd6d58, in his login keychain; the nightly key, ID 3e6d90f4, a secret of the GitHub
  environment `nightly`), so builds from then on show Update Now, Automatically update Sill and Use
  nightly builds, and Sill 0.6.2 is the first release that has them; the tests' key, `testKeySeed`, which anyone
  can make and no Sill trusts; and the post-quantum signature of a manifest, `Quantum` (`Sill.zip.manifest-pq`, ML-DSA-65), asked
  for only once `releaseQuantumKeys` has a key, which it has not; pure), `UpdateArchive` (Sill's own zip
  reader and inflate; pure), `UpdateAutoPolicy` (Automatically update Sill and Use
  nightly builds: when it begins; the cooling-off, 48 hours from this Sill's first sight
  of the verified manifest (never from its signed line) on this Mac's clock and on GitHub's
  (the `Date` of its HTTPS answers), from the release's latest `published_at` when that is
  later, kept by GitHub's release object too (its `id`); never a nightly, which Update
  Now alone installs (Noah's option 4: `start` and `dates` refuse one first, and AppUpdater
  gives it the release offer alone); the quiet moment, what it remembers and its bounds,
  stops by version, its words; pure;
  all four in `Tests/checks/update-install`), `UpdateInstaller` (the
  mechanism: the release, manifest and stop, GitHub's clock in each answer, the download,
  unpacking through directory descriptors, the Security checks, the atomic swap with its
  check right before and its put-back, the staging folders, where Sill runs, the notes
  between two Sills and the watcher, which never leaves Sill's path empty by its own choice and
  moves nothing back that isn't whole (its note's third line, `kept` or `lost`); no AppKit,
  driven by `Tests/update-harness`), `AutoUpdateStore` (the
  switches and the memory in Sill's keychain group) and `AppUpdater` (main actor: the
  facts, the steps of both modes, the quiet wait and the hold, the relaunch, the
  watcher and the quit, the wait at launch for a Sill that is quitting, the clean-up
  after a start).
- `Packaging/Localizable.xcstrings` — Sill for Mac's String Catalog (English keys; Japanese, both Chinese, German,
  French, Spanish, Korean, Brazilian Portuguese; docs/localization-glossary.md holds each language's words), and
  `Packaging/InfoPlist.xcstrings` its permission prompts, which `Scripts/make-app.sh` compiles into Sill.app, and
  `Packaging/CameraExtension-InfoPlist.xcstrings` Sill Camera's one, compiled into its bundle;
  `iOSClient/Localizable.xcstrings` and `iOSClient/InfoPlist.xcstrings` are the iOS app's. `Scripts/sync-strings.sh`
  brings them up to the source, `Scripts/strings.py` turns a language into a table for a translator and back
  (docs/DEVELOPMENT.md, Translations), `Tests/checks/localization` holds them to each other.
- `Packaging/` — Sill.app's `Info.plist` and the development entitlements
  (get-task-allow only), the release's (`SillRelease.entitlements`:
  `com.apple.application-identifier`, the team and the keychain group, signed
  in only with `embedded.provisionprofile`, the Developer ID profile, which is
  git-ignored; docs/keychain-plan.md), and `ExportOptions-appstore.plist`, how
  the iOS app's archive is exported for App Store Connect. `AppIcon.icon`, the
  original icon as an Icon Composer document (Liquid Glass; both apps' primary
  icon, make-app.sh's and the iOS project's, A1C0/F1C0), and the iOS app's ten
  alternates, each `AppIcon<Name>.icon`: the community's, `AppIconCommunity.icon` and
  `AppIconCommunity2.icon` (grub-basket's two from #386, A1C1/F1C1 and A1C5/F1C5) and
  `AppIconWindowsill.icon` (joannou's, #430, A1C4/F1C4); Sill's own, `AppIconIPadDesktop`,
  `AppIconLaptopFold`, `AppIconGlassPhone`, `AppIconRetroBlue`, `AppIconRetroSunshine`,
  `AppIconHouseplant` and `AppIconPointAndTouch` (A1C6/F1C6 to A1CC/F1CC, in that order);
  `Scripts/app-icon-previews.sh` renders Settings' pictures of them, each one's Default look
  (docs/app-icons-plan.md). `Scripts/release-ios.sh`
  makes the iOS app's build: the Release archive (automatic signing on team
  9B2KKVM937, or none with `--sign-at-export` and `--unsigned`), the export
  (destination export; `--upload` adds a second one whose destination is
  upload), the .ipa checked (version and build, the export compliance key,
  the Local Network, Bonjour and camera entries, the privacy manifest, an
  Apple Distribution signature, an App Store profile, no get-task-allow, the
  required-reason APIs against the manifest), `--bump`, `--api-key`,
  `--print-version`, `--privacy-report`, `--build-number N` (xcodebuild's
  `CURRENT_PROJECT_VERSION=N` for the run, never written to the project: the
  nightly's and testflight.yml's commit count) and `--whats-new FILE` (with
  `--upload` and `--api-key`, What to Test once processed, through
  `Scripts/asc.swift`); the export and the upload stopped past 10 and 15
  minutes with everything xcodebuild started and tried once more when they
  hung or Apple's service failed, an upload's second try only after asking App
  Store Connect whether it lists the build (`--asc PATH`, a compiled
  `Scripts/asc.swift`; checked by `Tests/checks/release-ios`, with the
  workflows' step limits); it refuses any Xcode before 27.1
  or after 27 (the iOS 27.1 SDK the iPhone Duo's layouts need; the app it
  checks must say DTPlatformVersion 27.1 or later),
  with `--bump` or `--upload` a working tree with changes (new files in
  iOSClient and Sources/StreamProtocol count), and an App Store address in
  `SillLinks.swift` that isn't one, and sourced it only defines its
  functions (docs/release-checklist.md, TestFlight). `Scripts/release-rehearsal.sh`
  tells what would stop a release, days before it: `Scripts/release-rehearsal/rehearse.py`
  reads a tree (versions and builds, bundle IDs, entitlements, the permission sentences
  against the code and in every language, sentences left in English, the privacy
  manifests and page against the code, the App Store texts' lengths, the screenshots'
  sizes, this Mac's certificate and profiles), the script runs the checks a release
  rests on by name and, with `--heavy`, builds both apps through `release-ios.sh
  --unsigned` and `release.sh --dry-run`; it uploads, notarizes, tags and publishes
  nothing (`Tests/checks/release-rehearsal`). `Scripts/make-app.sh`
  builds, iconizes, signs and installs the bundle (with `SILL_UNIVERSAL=1`
  arm64 and x86_64, each in its own scratch path under `.build/universal`,
  joined with lipo, #62; off by default here, on in the nightlies and, since
  0.6.0, in release.yml's publish job, so releases are universal; `release.sh`'s
  `check_signature` reads every slice; with `SILL_CAMERA_EXTENSION=1` it also builds
  Sill Camera and embeds it at `Contents/Library/SystemExtensions/me.saffer.sill.mac.camera.systemextension`
  with `Packaging/CameraExtension-Info.plist` (SYSX, Core Media I/O's Mach service name
  `9B2KKVM937.me.saffer.sill.mac.camera`, the app's version and build, and `SillCameraStamp`, the hash of what it is
  built from, by `Scripts/camera-stamp.sh` (docs/camera-plan.md §25; `Tests/checks/camera-stamp`), worked out again and
  compared once it is signed; `SillCameraRevision` there is raised to replace Sill Camera on purpose) and
  `Packaging/SillCameraExtension.entitlements` (the App Sandbox, that app group, and read-only access to
  /Applications, `CameraFeedPolicy.readableFolder`, where it checks its feeder's program), signed
  before the app; the app asks for `com.apple.developer.system-extension.install` only when its
  profile grants it, and then `com.apple.security.device.camera` too (passed by name by the
  profile check, which no profile grants), with `NSCameraUsageDescription` in every camera build
  (docs/camera-plan.md §17, V2: feeding Sill Camera may count as using a camera); off by default,
  on in release.yml, nightly.yml and ci.yml since 2026-12-24;
  `SILL_APP_OUT` builds the bundle into another folder, never with `--install`; `release.sh`'s
  `check_signature` checks Sill Camera's slices too when a build carries it, and `require_parts` stops a
  release and a nightly before Apple is asked when it is not inside, or a slice of the app lacks
  `com.apple.developer.system-extension.install`, `com.apple.security.device.camera` or
  `com.apple.developer.hid.virtual.device`; `Tests/checks/release-parts`);
  `Scripts/release.sh`
  (M6) makes the downloads from it:
  `make-app.sh --release`, `make-dmg.sh --prepare` (the image's tool and
  background, before anything goes to Apple), a zip (`ditto -c -k
  --keepParent`), Apple's notary service (`notarytool submit --wait`, the
  profile in `SILL_NOTARY_PROFILE`), the ticket stapled, the zip made again
  with the ticket inside, and a copy unpacked from it checked with `stapler
  validate` and `spctl` ("Notarized Developer ID"); then the disk image of the
  stapled app (`make-dmg.sh --sign`), notarized on its own, stapled, and
  checked (`hdiutil verify`, `stapler validate`, `spctl -t open --context
  context:primary-signature` as "Notarized Developer ID", mounted `-nobrowse`
  in `$TMPDIR` and the Sill.app inside checked as the zip's copy); it prints
  `.build/Sill-<version>.dmg` and `.zip` with their SHA-256. A dry run makes
  the image too, from the app before stapling, signed with the same identity.
  It refuses to start, before building, without a
  Developer ID Application identity (`SILL_SIGN_IDENTITY`, checked against the
  keychain) or the notary profile, without `SILL_CAMERA_EXTENSION=1` or a provisioning profile that
  grants what Sill Camera and the game controllers need, or on a HEAD without the tag v‹version› (the
  update check's), or with `SILL_RELEASE_TAG` (the release workflow sets it)
  not `v<CFBundleShortVersionString>` or naming another commit, or on a HEAD
  that isn't an ancestor of `origin/main` (a release is tagged on main's line,
  so a nightly's build number orders it; `--check-tag` checks only these), and
  `--dry-run` stops before notarytool (the profile,
  the tag and a missing part only warned about: it sets `SILL_RELEASE_DRY_RUN=1`, with which
  `make-app.sh --release` builds an untagged commit); it refuses a build
  without Assets.car and AppIcon.icns. `--publish` makes the GitHub Release in
  `SILL_RELEASE_REPO` (default Saffsanity/sill, the only repository the update
  check reads), asks `gh api repos/<repo>` whether it can reach the repository
  (`gh auth status` asks GET /user, which the Actions token can't answer), and
  refuses to start unless origin's tag v‹version› names HEAD (gh would make a
  missing tag from the default branch's tip; not asked in the release
  workflow, whose checkout is the run's own commit with every tag, stopping
  when its tag moved, and keeps no credentials); in
  Saffsanity/sill it passes gh `--verify-tag`, anywhere else it warns that no
  Sill.app will offer the release. It uploads `Sill.dmg`, `Sill.dmg.sha256`,
  `Sill.zip` and `Sill.zip.sha256` (the zip kept for older links: the download
  page names the image since 0.3.1). Sourced, it only defines its functions.
  `release.sh --nightly [--dry-run | --publish]` (docs/release-checklist.md,
  "Nightlies"): main's head built, signed, notarized and checked as a release,
  without the tag rule (make-app.sh's `SILL_RELEASE_NIGHTLY=1`) and only with
  the Developer ID profile, as `.build/Sill-nightly-<yyyymmdd>-<sha7>.dmg` and
  `.zip` (`SILL_NIGHTLY_DATE`, UTC); `--publish` puts them and their `.sha256`
  on the rolling pre-release `nightly` (made when missing, its tag moved to
  the commit, never latest, `SILL_NIGHTLY_KEEP` newest nightlies kept, its notes
  `SILL_NIGHTLY_NOTES` or nightly-notes.sh's, ending in the commit's sha in a
  comment that `nightly_last_sha` reads for the skip rule).
  `Scripts/nightly-notes.sh --markdown F --whats-new F`: a night's words for both
  apps, the pull requests merged on main's first-parent line since the newest
  tag `v<version>` (titles from `gh pr list`, else the commits), Markdown without
  @mentions for the pre-release, What to Test within 4,000 bytes.
  `Scripts/asc.swift` (Foundation and CryptoKit; compiled with swiftc or run as a
  script): App Store Connect's API for TestFlight with an ES256 token from the
  .p8 key (`groups`, `build-state`, `whats-new`, `distribute`: wait for
  processing up to 90 minutes, What to Test (`distribute` only to a build with
  none, in any language, unless `--replace-whats-new`; `whats-new` always
  replaces), every internal group, the public
  beta group only with `--public-beta` and `SILL_NIGHTLY_PUBLIC_BETA=true` in its
  environment, Beta App Review only right after that); the token goes only to
  api.appstoreconnect.apple.com (or a stand-in on 127.0.0.1 in tests:
  `Tests/checks/asc`) and is never printed.
  `Scripts/make-dmg.sh --sign IDENTITY APP DMG` (`-` for ad hoc) makes the
  image: an HFS+ volume "Sill" (not APFS: Finder names the background by an
  HFS+ alias record, and Finder-made and current third-party images are
  HFS+) with the app (`ditto`), a link to /Applications, `.background/`
  (design/DMGBackground.svg rendered by Quick Look at 1x and 2x, cropped,
  joined by tiffutil into one TIFF; cached in `.build/dmg`) and
  `.VolumeIcon.icns` (the app's AppIcon.icns, with the root's custom-icon
  flag); its window laid out by a `.DS_Store` that `Scripts/dmg-layout`
  (Swift, compiled into `.build/dmg`; DSStore.swift, FinderAlias.swift,
  DMGLayout.swift) writes without Finder and reads back (`check`): 660 x 432
  points, the picture's 400 and macOS 27's 32-point title bar
  (`DMGLayout.titleBar`; `Tests/checks/dmg-layout` checks the writer); converted
  to ULFO (LZFSE, read-only), signed (identifier `me.saffer.sill.dmg`, a
  timestamp unless ad hoc) and checked mounted (exactly five items at the
  root, the link, the layout, the app byte for byte). Mounts are `-nobrowse`
  in a new folder in `$TMPDIR`: mounted under the home folder, fseventsd
  writes `.fseventsd` onto the image as it unmounts. `--prepare` only builds
  the tool and the background. Sourced, it only defines its functions.
  `Scripts/sillclient.py` is the wire-format test client
  (timed `--set=K=V[,K=V]@T` kind 17 changes with tokens 1, 2, 3…,
  `--raw17=JSON@T`, `--raw9=JSON@T` (a literal viewport, kind 9), a viewport's `--panel=WxH`, `--room=WxH`,
  `--room-after=WxH@T` and `--view-after=PANEL[,ROOM]@T` (Full Screen on or off, a turn),
  `--pick=none|desktop|window:ID@T`, `--stats`,
  `--expect=K=V[,…]` against the last kind 16, which it prints one per line,
  and each second's frames with their kB (the encoder's output);
  `--host`, `--device`, `--big-payload`, `--flood`, `--stop-ping@T`,
  `--stop-read@T`, `--pairing-wanted@T`, `--keyframe@T` (kind 44), `--recording@T` and
  `--recording-off@T` (its stats' `recording`, #284, a report at once; each list's `recordings=`,
  `--expect=recordings=N`); the remote door with `--tls
  --identity=DIR`, `--pair-url`, `--pair-code`, `--pin=FP|none` and
  `--expect-tls-fail`, printing kinds 18, 20 and 22; pairing at home with
  `--pair-ask[=cable]`, `--then-code=FILE`, `--pair-hold=S`, `--pair-cancel`,
  `--pair-v=N` and `--expect-pair=R`; the Mac's pointer with
  `--pointer` (each kind 26), `--move=X,Y@T`, `--tap=X,Y@T`, `--key=USAGE[,HOLD]@T`
  and `--input=JSON@T` (a literal kind 8), the input flags only to a
  `--synthetic` host on this Mac (lsof and ps); trackpad gestures with
  `--gesture=NAME[,FINGERS]@T` and `--raw28=JSON@T` (kind 28), likewise only to
  a `--synthetic` host on this Mac; the Apple Pencil with
  `--pen=PHASE[,X,Y[,P[,ALT,AZ]]]@T` and `--raw45=JSON@T` (kind 45), likewise;
  the Mac's menus with
  `--menus` (the subscription; each kind 24 on one line),
  `--fetch=ID[xN][,TITLE]@T` (the title the menu was shown under, by default
  the one listed for the id), `--press=ID[,TITLE]@T`, `--raw25=JSON@T`,
  `--raw27=JSON@T` and
  `--expect-menus=TITLE[,…]`, the fetches and presses only with
  SILL_TEST_MENU_PID in its own environment (against any other host they
  would open and choose the menus of whatever app is in front); every
  argument is checked before it connects, and a bad one exits 2).
  `Scripts/menufixture.swift` (TEST ONLY) is the menu gates' app: an AppKit
  menu bar of known menus (Probe's marks, shortcuts, a disabled item, a
  retitled one, a slow action, Deep three levels, 300 and 600 items), the
  prohibited policy so it can never take the front, its windows off every
  display (the label's, and Slow Close, whose close holds its main thread 4 s
  and keeps it open, as a close asking about unsaved changes does), every
  delegate call and action logged (an action also as "PRESS
  'item' in 'menu'"), SIGUSR1 and SIGUSR2 giving Probe › Rebuilt a new NSMenu,
  SIGHUP inserting an item at the top of Probe in place and SIGALRM giving
  Probe a new NSMenu; `menufixture label PID` reads its label over
  Accessibility. `Scripts/menu-check/run.sh` runs the real MenuReader and
  MenuMirror against it with no host and no encoder (safe while Sill.app
  streams; it needs Accessibility for whatever runs it, and an unlocked screen),
  and its `close` step WindowSizer's Close (with WindowRestore.swift, which
  WindowSizer needs since #75) against Slow Close: back within 1 s, as no answer.
  `Scripts/camera/` (TEST ONLY; docs/camera-plan.md §13.2): `make-fixture.swift`
  made `fixture-640x360.bin` (three seconds of a moving pattern, each frame's
  number in blocks along its top, on VideoToolbox's software HEVC encoder,
  refusing a hardware session) and `check-fixture.swift` decodes it on the
  software decoder, each frame reading its own number; `Scripts/camera-check/live.py
  OUT [live|seen|two|lock|unpaired|hostile|nohook|corrupt|move|stdout|removed|app|dryrun|pacing|all]`
  runs the camera's loopback gates against synthetic `--pairing` test hosts with SILL_TEST_CAMERA and
  paired sillclient.py clients sending the fixture (`--camera`), each host
  under a minute: `seen` (H13) counts the pictures and words an app would show, `CAMERA_HOST` naming another
  build to count with; `removed` (H6), `app` (H12) and `dryrun` against the bare SillMenuBar binary
  (Sill.app's receiver, its Sill Camera dry runs), `pacing` (H11) through `sillrelay.py
  --up-rate-mbps 2` with sillclient.py's stand-in for the device's pacing (`--camera-pace`,
  `--camera-pad`, `--wall`); `Scripts/camera-check/encoder.sh [OUT.bin]` compiles the app's
  own CameraEncoder, CameraPattern, CameraStream and CameraPolicy for macOS with
  `encoder-main.swift` and runs the device's stream end to end on VideoToolbox's
  software encoder and decoder (never the hardware encoder; not in CI, whose
  runners may lack the software HEVC encoder), writing epoch 0 as a fixture.
  `Scripts/camera-check/package.sh [--universal] [--keep] [OUT]` is P1
  (docs/camera-plan.md §13.4): Sill.app with Sill Camera inside, built by make-app.sh into OUT
  (`.build/camera-check` by default) and signed ad hoc, checked (the extension's place, its
  Info.plist and stamp, the Mach service name inside its app group, both entitlements, both signatures, the
  app's seal over it, the slices), then removed; never in /Applications, never activated or run; ci.yml runs it with
  `--universal`. `Scripts/sound-check/` (`run.sh`, `gate.py`) is the loopback gate of a sound start that macOS
  never answers or answers late (#706), six synthetic hosts. `Scripts/audio/` is the
  encoder-free sound harness (docs/audio-plan.md H5, H6, H8): `build.sh` makes
  `.build/audio/host` (the working tree's StreamServer and the sound's host
  files with `main.swift`: fake frames, the test tone, both doors on
  127.0.0.1) and `.build/audio/audiocheck` (`Scripts/audiocheck.swift`, the
  harness's device: every kind 43 decoded with Sources/SillAudio/AudioDecoder.swift and
  each click found at its stamp), refusing a binary that links a media
  framework but AudioToolbox; `run.sh [--cases a,b]` runs the gate cases and
  `summarize.py` judges them.
  `Scripts/display-modes-probe/run.sh` (TEST ONLY; P2 of docs/virtual-desktop-plan.md as revised
  2026-11-18, phase 2b): `probe.swift` with VirtualDisplay.swift alone; without `--make` the dry run (the
  private API looked up, the modes, their backing and the steps printed; nothing made), with `--make`
  Noah's run on a Mac at rest (refused without a terminal and while a Sill runs): a display with the room
  both ways as its modes, switched in place, given new modes by `applySettings:` again, a window of its
  own on it, each change's ID, mode, callback flags and the window's place, and one verdict line for each
  way, saying what the display did (corrected 2026-11-23). The probes that followed it on 2026-11-23 and
  decided the follow in place, as Noah ran them: `p2b/` (P2b: `probe2.swift`, `run.sh`) and `p2c/` (P2c:
  `probe3.swift`, `VirtualDisplay-probe.patch`, its two PROBE ONLY changes, `run.sh`), both compiled with
  `VirtualDisplay-b7339612.swift` (Sources/SillHost/VirtualDisplay.swift as it was then); each run.sh
  checks the sources' sha256, never builds for `--dry-run` (`--build` builds: an agent's, through the heavy
  lock), refuses the real run without a terminal or while a Sill runs, links no VideoToolbox or
  ScreenCaptureKit, stops each case at its limit, and writes to `.build/display-modes-probe/p2b|p2c/`;
  P2c's refuses `--quarter-turn` (the rotation setting) for good. `p3/` (P3, 2026-11-25, for Noah: `probe-phone.swift`
  with this tree's VirtualDisplay.swift, `run.sh`): the sizes an iPhone 15 Pro's pixel-for-pixel Virtual Desktop takes,
  each made for a few seconds as the Virtual Desktop is (a 4096-pixel backing), read back (its mode, its menu bar and
  the room under it), the first followed in place to the others, removed; one verdict line each; the same refusals, the
  run itself Noah's, output in `.build/display-modes-probe/p3/`. `p4/` (P4, 2026-11-26, for Noah, after P3's result: `probe-floor.swift`,
  `run.sh`): one display at 589×1189 followed in place through two ladders of smaller sizes, one for each shape an
  iPhone's picture has with its controls showing, and a few sizes that tell the shorter side from the height and the
  pixels, back to 589×1189 after each size macOS does not keep; then four sizes made as they are, two at 60 Hz; one
  verdict line each and the smallest size kept of each shape; the same refusals, output in
  `.build/display-modes-probe/p4/`.
  `Scripts/restore-probe/run.sh` (TEST ONLY; issue #57) drives the real
  `WindowSizer.resize` and a fitted window's way back (WindowRestore's `fit`
  and `stop` through `WindowSizer.AXWindows`; `Neighbours.swift` stands in for
  the list of windows, here and for menu-check's `close`) against a window of its own
  (`owner.swift`, built into a bundle that never activates and ordered behind
  every window), frames before, during and after, fourteen steps (its app
  stopped with SIGSTOP at a fit and at a stop among them); the front app must
  not change. It needs Accessibility, Screen Recording and an unlocked screen,
  and exits 2 saying which is missing. `Scripts/privacy-probe/run.sh [REPORT]`
  (TEST ONLY, G0 of docs/privacy-mode-plan.md; Noah's to run, never an agent's:
  it darkens the screens in spells of at most 10 s, each under a hard 12 s kill)
  measures what Sill's black windows would do: covered windows still drawing,
  what shows in front of them, a killed or stopped process, Sill's own input
  told apart, black on every screen (Noah ran it on 2026-11-23; its numbers
  are in docs/privacy-mode-plan.md, G0's results); `--build-only` compiles it
  and runs nothing; S5 is Sill's own level, for a step re-run with
  `--candidate S5`. `Scripts/privacy-probe/run9.sh [REPORT]` (TEST ONLY, run 9
  of PR #400; Noah's to run from Terminal.app, refused without a terminal and
  while any Sill runs): whether the window server's key count rises while a
  password field has the keyboard (and for keys posted as Sill posts them),
  and how long a screen plugged in while black takes to get its black window;
  `--build-only` compiles it. `Scripts/privacy-probe/speakers.sh [REPORT]`
  (TEST ONLY, Noah's alone, the same refusals): a muted tap's spell of 4 s
  between two without, while a system sound plays, ScreenCaptureKit's
  loudness in each (does a device still hear what the tap silences?) and
  whether the speakers went quiet; `--build-only` compiles it. `Scripts/privacy-check/darken.py OUT [case…|all]` (TEST
  ONLY) runs darkening's dry run on synthetic test hosts on loopback, the
  watchdog's, the pointer's, Settings' two waits', a key after the last
  device left and the pointer's hide made again (`renew`: the test host's
  screens changed and a step between SILL_TEST_DISPLAYS' stops while dark)
  and, since run 9, a dropped connection's 30 s cover (`drop`), the lift at the
  raw unlock and its undoing (`rawunlock`), #402's lock sparing a visit
  unlocked at the Mac (`unlockhere`), an unlock at the Mac with no device
  connected keeping nothing for the next (`unlockcarry`), the clicks the black takes (`clicks`),
  VoiceOver's lock (`voiceover`) and the key a password field keeps from the
  observer (`hiddenkey`), and since main's #460 a drop beside the Virtual Desktop's
  5 or 30 s, the black lifting only once it has gone (`vddrop`), among its cases, every time counted from the host's first line, and in
  `switch` Sill.app's own code for the
  switches and its Quit in the bare SillMenuBar binary as one (`-SillSetAfter`,
  `-SillQuitAfter`; the five keys it saves in the bare binary's defaults are
  read and removed). `Scripts/security-check/` (TEST ONLY; docs/steps/2026-12-21-security-fixes-071.md):
  `live.py OUT [unlock|size|listings|names|all]`, a hostile device of its own over TLS against synthetic test
  hosts on loopback: megabytes for a password, a camera format that lies, listings and names without end; its other
  half, a hostile Mac, is `Tests/checks/mac-trust`. `Scripts/cable-ask-check/` (TEST ONLY; docs/home-pairing-plan.md §15):
  `live.py OUT`, pairing over the cable against synthetic hosts on lo0, the switch on and off, each answer and none.
  `Scripts/lock-check/` (TEST ONLY;
  docs/locked-mac-plan.md): `live.py OUT [poll|start|notify|paired|all]` runs
  synthetic test hosts on loopback (each under 60 s) through locks, a switch to
  another user, the unlock's settle, the flap and a start while locked, with the
  TEST ONLY lock hooks and test clients that save what they receive
  (`sillclient.py --dump`), and prints a verdict per rule; `frames.swift` (`build.sh`: with StreamProtocol, into
  `.build/lock-check/frames`) decodes the saved keyframes on VideoToolbox's
  software decoder and prints each one's size and luma, so the placeholder's
  black is measured. `Scripts/tls-check/` (TEST ONLY; docs/post-quantum-plan.md, step 1(a)):
  `gate.swift` (`build.sh`: with StreamProtocol and `Tests/checks/tls-hello`'s relay, into
  `.build/tls-check/gate`) relays to a host's home door on 127.0.0.1, reads every connection's
  hellos and times them, dials it with RemoteTLS's client as the device does and with `openssl
  s_client` (3.5 or later, when there is one) offering other groups, and times CryptoKit's
  ML-KEM-768 beside X25519; `live.py OUT [N]` runs it against one synthetic test host (under a
  minute) and checks the host's own "key exchange" lines against the wire. `Scripts/identity-check/` (TEST ONLY;
  docs/post-quantum-plan.md, step 3): `gate.swift` (`build.sh`: with StreamProtocol, into `.build/identity-check/gate`) is
  the devices of a synthetic host that prove themselves, wrongly, twice, or not at all; `live.py OUT` runs it and reads the
  host's trust list and log; `device.swift` (`old.sh COMMIT OUT`: with that commit's StreamProtocol) is a device of any version and
  `matrix.py OUT BIN` every version of the Mac against every version of the device, over time, over the roads and with a side whose
  system has no hybrid. `Scripts/desktop-check/live.py OUT` (TEST ONLY; docs/virtual-desktop-plan.md): the Desktop's
  stops on a test host (SILL_TEST_DISPLAYS: steps, taps, rates, the lock, the span), and from phase 2b the Virtual
  Desktop on five more (SILL_TEST_VIRTUAL_DESKTOP, said and never made: the stop, a step onto it at the device's space, its
  turn followed in place as the probes measured a display, its grace, locked and off console, the span; a paired
  device's switch shown at once, an unpaired one's refused, the switch flipped four times a second against the spacing;
  SILL_TEST_VD_STEPS: a refused switch falling back, another device taken over in place, a space beyond the backing,
  a way back that never lands removing it; rule A: made with the controls showing, Full Screen on and off at once, a
  turn with the controls showing, two changes close together, the iPhone upright after the iPad; an iPhone that says
  its screen, pixel for pixel upright and on its side, and on a host whose said display refuses a short side, the
  make's and a follow's fall back to the size that works; a size of the person's own, held to an encoder said to take
  no more than 4096 pixels and to an iPhone SE's budget, and the CLI's refusal over the ceiling), a verdict per rule.
  `Scripts/desktop-check/setup.py OUT` (TEST ONLY; the first-time setup's answer, SetupCarry, 2026-12-26) sends it to four test hosts, with
  SILL_TEST_UNCHOSEN and without.
  `Scripts/desktop-check/apps.py OUT` (TEST ONLY; Open Apps on the Virtual Desktop, 2026-11-29) runs it on three test
  hosts with SILL_TEST_VD_APPS' said apps (nothing opened, moved, picked or activated; under a minute each): a launch from
  the Apps list on the Virtual Desktop, opened there or moved over and made to fit, refused or in full screen picked as
  before, on it already, a window that never comes; nothing picked; another stop picks as before; back where they were
  as it goes, back on it as it returns; the CLI's `--no-virtual-desktop-apps`; the switch from a paired device and an
  unpaired one; it imports live.py's host and client. `Scripts/desktop-check/bring.py OUT` (TEST ONLY; Bring Windows to
  the Desktop, kind 54, 2026-12-15) runs it on one test host with the same said apps: a device whose hello says
  `desktopPick` brings windows to the main display, a monitor's stop and the Virtual Desktop (there already and filled,
  moved at its share, filling it, made to fit, refused or in full screen by itself, a closed app's first window; on a second
  host one picked again while it opens, one of one size, one running without a window), its
  launch there a plain pick, a 0.7.x device's launch there Open Apps on the Virtual Desktop as before, and both back
  where they were as the Virtual Desktop goes.
  `Scripts/desktop-check/fullscreen.py OUT` (TEST ONLY; Full Screen on the display shown, kind 15, 2026-12-24) runs it on
  one test host with the same said apps: in full screen and out where a window is on the display shown, moved to a
  monitor's stop or the Virtual Desktop first from another, refused and undone, back where it was as the Virtual Desktop goes.
  `Scripts/desktop-check/byname.py OUT` (TEST ONLY; the Virtual Desktop by name, 2026-12-27) runs it on two more, on start.py's
  hosts.
  `Scripts/desktop-check/start.py OUT` (TEST ONLY; Start on the Virtual Desktop, 2026-12-22) runs it on five test hosts
  (under half a minute each): the Virtual Desktop first and nothing before it, again after the spacing, the screen chosen
  within the 30 s, another device's stream joined, locked and unlocked, its switch off, one that cannot be made.
  `Scripts/desktop-check/stays.py OUT` (TEST ONLY; Noah, 2026-12-24) runs it on ten test hosts (under a minute each): the
  Virtual Desktop kept through steps away, a pick, a lock and a monitor's going while its device is connected, who holds it
  with two devices, one that drops and comes back or falls silent, a rate and a size that wait for a device to show it, an
  app whose window comes once the device looks elsewhere, and the switch back to the rule before, which the other gates here
  run with; it imports live.py's host and client.
  `Scripts/desktop-check/hdr.py OUT` (TEST ONLY; HDR, 2026-12-23) runs it on eight test hosts
  with `SILL_TEST_HDR`, their test pattern in 10 bits: the choice changed, an HDR screen beside an ordinary one, a device without HDR joining and leaving, one
  alone, a Mac that can't. `Scripts/hdr-screen.swift` is for a person at a Mac with an HDR screen: what macOS says of it and
  where a capture of it puts white.
  `Scripts/desktop-check/rate.py OUT` (TEST ONLY; the Virtual Desktop's own rate, Noah, 2026-12-20 and 2026-12-22) runs it
  on eight test hosts (under a minute each): made at 120 Hz for a device that does not say its screen and never touched by a
  device's rate or the Frame Rate limit; at 60 for one that says 60, made again as a 120 Hz one joins, 60 again once it left;
  the Desktop alone restarted; an external screen's 100 Hz, 75 in place, back to 120 by making it again;
  the Frame Rate at 80 for a 120 Hz screen, 80 in place and 60 the same way; made at 80: Low Power Mode, 60 and 80 in place; an iPhone at 120 beside an iPad
  at 80, 120 for as long as it is there and the wait after, then 80; made again where its apps would not follow (`apps-keep`); and a said
  display that refuses a rate (`rate-refused`) removed and made again at it; it imports live.py's host and client.
  `Scripts/desktop-check/even.py OUT` (TEST ONLY; EvenCap, 2026-12-23) runs it on one test host whose pattern moves on every
  refresh of a 120 Hz stop (SILL_TEST_PATTERN_HZ): the limit at 120, 60, 30 and 60, the frames taken in each second and the
  time between them, its longest within a millisecond of its average; and on two more the Mac's own displays: a 75 Hz
  monitor and the Virtual Desktop stepped between (75 and 120 fps each time, what the device is told of it), and the Frame
  Rate limit on a 120 Hz screen, whose capture is then asked for 60 and not for every refresh.
  `Scripts/desktop-check/main_display.py OUT` (TEST ONLY; #576 and #535, 2026-12-21) runs it on four test hosts with one
  monitor each (under a minute each) and macOS's side of the main display said (`main`, `main-kept`, `main-follow`): made
  once and kept while a device shows it, the main place given back once or refused, gone as it steps away, the monitor
  going and coming back under it (SILL_TEST_HEADLESS), the main display at a follow in place; it imports live.py's host
  and client.
  `Scripts/away-rate-check/live.py OUT` (TEST ONLY; High Frame Rate Away, #561) shows the rate a device asks for on a
  session that counts as away and what holds it: `main.swift` there prints the device's own rule (the app's
  `StreamFrameRate`), and one loopback host with a remote door says what it heard and what holds it (kind 58) and streams at it.
  `Scripts/desktop-check/full-rate.py OUT` (TEST ONLY; Noah, 2026-12-22) runs it on one test host whose software encoder
  may run at 120: an iPhone Duo's 120 on a 120 Hz display (at least 110 frames a second encoded and sent), a 60 Hz
  monitor, the Virtual Desktop, its picture at another size and the Frame Rate limit at 60 and back, each with what the
  Mac says holds it (kind 58); and on a second host a device on a said USB 2 cable (SILL_TEST_CABLE_MBPS), told its cable,
  its speed and its own frames; it imports live.py's host and client.
  `Scripts/privacy-check/live.py OUT [case…|all]` (TEST ONLY;
  docs/privacy-mode-plan.md, part 1) runs Lock this Mac when the last device leaves on
  synthetic test hosts on loopback (each under 60 s, the lock a dry run): the wait,
  a return, a move, locked already, another user, no display, a Mac with no screen
  (2026-12-21, SILL_TEST_HEADLESS: locked on Sill's display and a paired client back in,
  after a restart of Sill too, and each reason it stays unlocked), no lock call, a quit,
  a crash, a pairing connection, a refused device, its display left on, only after a
  device away from home, and (2026-12-08) Wait before locking at 5 s with no wait hook:
  a leave locked 5 s after, a drop's 30 s with a device back inside it, the default.
  `Scripts/keyboard-check/live.py OUT` (TEST ONLY;
  docs/steps/2026-12-21-fix-071-keys-2.md) runs seven synthetic test hosts on loopback
  (about 2 min, each under 40 s) with the dry run's input log: a hover and a drag with their travel (#481),
  ⌃←, right ⌥ as ⌘ and Hyper K as a keyboard's events (#549), and the iPad's keyboard
  switched to English and to Chinese with what is typed right behind each switch (#482), by
  the shortcut and by selection, on input sources of the host's own
  (`SILL_TEST_INPUT_SOURCES`); and a key held after Caps Lock or a switch, in each of Caps
  Lock's choices, now and before, by `Tests/checks/keyboard-switch`'s scripted iPad (#513); and a sideways
  swipe with its coast, each event saying which way the fingers went (#334).
  `Scripts/special-keys-check/live.py OUT` (TEST ONLY;
  docs/steps/2026-12-21-function-keys.md) runs one such host and one that is locked (about
  15 s): each of the function row's icons, ⇧⌥ with the volume and a plain F5 as they would be
  posted, a name nobody knows, and a locked Mac's list and presses (#297).
  `Scripts/laptop-keyboard-check/live.py OUT` (TEST ONLY; docs/steps/2026-12-21-laptop-keyboard.md) runs seven
  synthetic hosts (about a minute): what each says of a US, French, German and Russian layout, of one this Mac does
  not have and while locked, and Sill's own keyboard's keys as they would be posted (#403).
  `Scripts/recording-check/` (docs/recording-plan.md, gate G3): the recording rig,
  the device's recorder without a device. `build.sh` makes `recordcheck` (recordcheck.swift with
  StreamProtocol, SillAudio's AudioDecoder, KeyframeRecovery, the three rules and StreamRecorder as one
  module; refused if it links a VTCompressionSession symbol) and `moviecheck` (AVFoundation reading
  only: the tracks, the edits, every picture's time and sync mark, the sound decoded to find the test
  tone's clicks) into `.build/recording-check`; `run.sh [case …]` runs `run.py`'s ten cases on
  synthetic test hosts on loopback (each under a minute: plain, still, still-sound, parts, oldmac-still,
  oldmac-gaveup, oldmac-moving, kill, full, lock) and checks their gates. `Scripts/stats-check/` (docs/stats-plan.md):
  `run.sh` runs `gate.py`, one synthetic test host on loopback (under a minute) and four sillclient.py devices at once:
  one that says `stats` and asks gets kind 58 about once a second (software encoder, macOS, model, no capture counted,
  only MacStats' fields), one that stops gets none a second after, one that asks without saying it and one with no hello
  get none. `Scripts/speed-record/` (docs/steps/2026-12-28-speed-record.md): the nightly speed record on the software encoder.
  `run.py` measures with a synthetic test host for each quality and sillclient.py; `record.py`, pure, is its rules: what the
  output says, the table, when a number has changed, the page; `Tests/checks/speed-record`. `Scripts/connection-check/` (docs/connection-test-plan.md): `run.sh` runs `gate.py`, two synthetic test hosts on loopback,
  each under a minute, with a small device of its own: a whole Connection Test, then its rules (a device that never said it, padding
  nobody asked for or too much of it, a stop, another device). `Scripts/frame-check/` (docs/frame-pace-plan.md): `feed.swift`, a stand-in Mac on 127.0.0.1 that streams a
  moving picture at 60 or 120 frames a second, encoded once beforehand on the software encoder and played from memory (a
  synthetic host encodes live, 60 at most); `build.sh` builds it with the wire and the device's own CameraEncoder;
  `run.py OUT [case …]` runs the frame test and sessions with the feed in the agents' Duo simulator, inside slot A of the
  heavy lock, and sums each up. `Scripts/latency/` (docs/latency-plan.md): `codewindow.swift`, the window with the Mac's clock as a code, started
  by hand on Sill's own display; TEST ONLY `survive.swift` (the code through the software encoder and back) and `feed.swift` (a stand-in Mac on
  127.0.0.1 that draws the code live, its delays and clock known); `build.sh` builds them, `run.py OUT [case …]` holds the app's test against that
  Mac in the agents' Duo simulator, inside slot A. `Scripts/iso-keys-check/live.py OUT` (TEST ONLY;
  docs/steps/2026-11-29-iso-keys.md) runs one synthetic test host on loopback
  (about 10 s) with the dry run's input log: ⌥ with the ISO keyboards' Non-US \
  as a device of 0.6.2 sends it, ⌘ with it, ⌥ with Non-US #, and a backslash
  typed as text with ⌥ held, a verdict for each as it would be posted, and the
  window lists' `keyRepeat` 2. `Scripts/focus-check/live.py OUT` (TEST ONLY; docs/steps/2026-12-21-text-focus.md):
  Keyboard for Text Fields' Mac side on one synthetic loopback host with made-up fields, four test clients; and
  checked edits: a correction's and a picked word's (docs/steps/2026-12-28-tap-suggestions-mac.md).
  `Scripts/typed-keys-check/live.py OUT` (TEST ONLY; docs/steps/2026-12-15-typed-keys.md), and `row.py OUT` beside it (what the key row's modifiers make of typing; docs/steps/2026-12-22-typing-bugs.md)
  runs one synthetic test host on loopback (about 10 s) with the dry run's input log and sends typed text ("Hello,
  World! é 你好 😀 @#€", "WORD", a Return between capitals, "x" with ⌘ held): what each would post on this Mac's
  layout, every string whole and in order, every key up, Shift in pairs, no flag left (`posted.txt` in OUT).
  `Scripts/mic-check/` (TEST ONLY; docs/microphone-plan.md §10.2): `build.sh [OUT]` makes
  `tone` (`tone.swift`: the host's test tone, its left channel, through SillAudio's packetizer and encoder as a
  device's microphone, into the packets file `sillclient.py --mic` sends, 120 s of it as `OUT/tone.packets`)
  and `analyze` (`analyze.swift`: each click of that tone found in a test host's file sink against the second it
  was stamped at: the delay, its spread, gaps); `live.py OUT [nohook|live|two|lock|unpaired|hostile|setup|engine|all]`
  runs paired test clients against synthetic test hosts on loopback with the file sink (each under 60 s) and
  prints a verdict per rule; `engine` (M11) counts the recordings a device starts while the feed's sound engine
  changes its configuration, `MIC_HOST` naming another build to count with. `Scripts/sillrelay.py` is a
  shaping passthrough relay (`--listen 0 --to HOST:PORT [--delay-ms N]
  [--rate-mbps R] [--blackhole-after S] [--record PREFIX]`; TLS passes
  through). `Scripts/door-check/live.py OUT [case…|all]` (TEST ONLY;
  docs/steps/2026-12-21-fix-door.md) runs synthetic test hosts on loopback through
  connections that stall one after another (the menu's state aside: the log, the
  listener replaced, a device in on it) and a device away whose icons come behind
  its first picture, with nothing streaming and across a lock. `Scripts/pacing/` is the pacing harness, away and at home
  (docs/remote-bundle-plan.md §3 and §11; at home, docs/steps/2026-11-24-home-backlog.md
  and 2026-11-29-home-pacing.md): `build.sh [BASE]` makes two
  throwaway packages under `.build/pacing`, BASE's StreamServer.swift (default
  origin/main) and the working tree's, each with its neighbours (the Door's
  files too since pairing at home, HomePacing and Backlog where the side has
  them, and `PACING_SERVE_BEFORE_HOME_PAIRING` for a
  BASE from before it, whose `serve` takes no hello), each copy of
  StreamServer.swift given the harness's queue line (`instrument.py`: the
  largest queue each client reached, printed at each sweep as "HXQ …"; never in
  the repository), and fed fake
  frames by `main.swift` (no encoder: a binary that links a media framework is
  refused; on cue, new sizes, a still window or a restart; its own `hx.ask` and
  `hx.key` statistics, the keyframes asked for and made); `run.sh [--full |
  --home | --icons | --weak | --below-low] [--cases a,b] [--repeat N] [--base REF] [--max-seconds S] [--list]`
  runs each case on both, host → `bottleneck.py` (a downlink rate on a virtual
  clock, a delay, a finite queue, rate changes) or `Scripts/sillrelay.py`, or for the
  weak-link cases (`--weak`, `--below-low`; this tree alone) no relay but the server's own
  TestLink (`--link`; RELAY=none) →
  `device.py` (the device's reader, pings, stats and liveness;
  `--liveness-bytes` for MessageReader's rule), several at once for a case
  that asks (`run.py`'s DEVICES, five connections from one device) or one
  behind each of two relays (a fourth part of a case's arguments: a slow
  device beside one that keeps up), the host's own resident memory sampled
  each second (`NAME.rss.txt`, a run stopped past `RSS_STOP_MB`, 400 from
  run.sh), everything on 127.0.0.1 and
  each run only while the load average is under 20; `summarize.py` prints the
  table and each case's gate, and for the cases at home the host's memory, the
  largest queue, the keyframes asked for, the sound skipped, each device's
  frame age while the path lives, the lines that dropped a device and the
  statistics the [1s] lines named, base against new.
  table and each case's gate.
  `Scripts/capture-check/live.py OUT [case…|all]` (TEST ONLY; CaptureRestart) runs
  synthetic test hosts on loopback (each under 60 s) whose test pattern's starts follow
  SILL_TEST_CAPTURE_STOP: a stop the host starts again in place, a person's stop and a
  pick, a capture that keeps stopping and the six tries' spacing, starts that never
  answer and the quit-and-reopen words, a failed try then one that streams, a display
  read asleep, a lock between tries (they go on) and another user on the screen (they end);
  a verdict per rule. `Scripts/capture-check/macos.py` (docs/steps/2026-12-26-log-readers.md; its README.md) reads
  macOS's own log and Sill's afterwards and lists each start and stop the capture service was asked for, and what stood
  still; `Scripts/keyboard-check/macos.py` the same for the app in front, the text cursor, the keys (counted) and what Sill
  told a device, on one clock with the device's record. Both on `Scripts/maclog.py`; `Tests/checks/mac-log`.
  `Scripts/direct-check/live.py OUT` (TEST ONLY; docs/steps/2026-12-23-direct-off.md) runs three synthetic test
  hosts on loopback, with no Bonjour service, so never AWDL: Direct Wireless resting under a device, offered again
  after it, left alone under a direct one, and silent while off; `Scripts/direct-check/hop.py` measures this Mac's own
  Wi-Fi while it is offered and while it rests, and turns AWDL on to do it: never for an agent.
  `Scripts/ethernet-check/live.py OUT` (TEST ONLY; docs/steps/2026-12-22-prefer-ethernet.md) runs three synthetic test
  hosts on loopback, one after the other, each under a minute: a scripted Ethernet coming and going in the Bonjour
  record as a device's browser hears it, opened with a paired device's key and with none other, a session told where it
  came in, one said from the start, a Mac that says nothing, and the dial as the app makes it.
  `Scripts/hdr-check/run.sh` (HDR) puts the 10-bit test pattern through Sill's own encoder, its software session
  alone, and what comes out through the device's own code: the profile, the curve, no Dolby Vision data in HLG, the tile's
  white, grey and black.
  `Scripts/encoder-check/` holds the encoder's checks ("The 33 fps plateau"):
  `run.sh` builds and runs those that never touch an encoder (the probe and
  encoder checks, which run in real time with tight bounds and so stay out of
  CI, and through `Tests/checks/encoder-mailbox` and `encoder-slowstate` the
  mailbox and slow-state checks and their mutants; it refuses any binary that
  links VideoToolbox), and `verify-hardware.sh` the hardware runs against a
  base commit built from `git archive` (parity, stream, harness, probe,
  keyframe), each only while `no-device.sh` finds no device connected to
  Sill.app; outputs go to `.build/encoder-check/`.
  `sillclient.py --hello=VER[,PROTO]` (or `none`) sends a device's hello
  first (`--hello-delay=S` S seconds after the connection is up, for a change
  made while a host's device gate holds it), and kind 22's new fields are
  printed. `Scripts/sign-update.sh v<version>` signs a published release for Update
  Now on Noah's Mac (never CI): only a zip built on this Mac, or with `--run ID` the zip a
  release.yml run kept, once GitHub's record of that run names the local tag's commit; it
  checks the published Sill.zip as the checklist checks a download, refuses a nightly
  (`SillChannel`) and an app of another commit (`SillCommit`), shows the updater's changes
  since the last release signed and asks (whatever `--yes` says), signs `Sill.zip.manifest`
  with his update key (login keychain, or `--key-file`), reads it back with the key the
  tag's source carries, asks and uploads, and keeps a line in the signing record;
  `--audit [--notify]` compares every release on GitHub with that record, drafts and
  pre-releases too (each manifest, each `Sill.zip` since the first release signed, every
  release signed still listed and none marked pulled back, an empty listing, a login that
  can't see drafts), and
  notifies when something isn't right or the audit couldn't run; `--pulled vX` marks a
  release Noah pulled; `--new-key` makes the key once; `Scripts/update-manifest.swift` is its
  tool, compiled with the app's own UpdateManifest and UpdateInstaller.
  `Scripts/sign-nightly.sh` signs tonight's nightly for Use nightly builds in nightly.yml
  (the nightly key from the environment's secret; `--new-key` makes it in a new file).
  `Scripts/sillfeed.py PORT`
  is a fake GitHub releases feed for the update check's tests (`--tag`,
  `--status`, `--etag`, `--draft`, `--prerelease`, `--html-url`, `--body`,
  `--big`, `--slow`, `--reset`, `--redirect`, `--set-cookie`,
  `--all-headers`; `GET /__control?key=value` changes them while it runs).
- `site/` — the website, for GitHub Pages at the domain in `site/CNAME`:
  `index.html`, `download.html` (links the newest GitHub Release's `Sill.dmg`
  and `Sill.dmg.sha256`; never edited per release), `privacy.html` (the policy
  App Store Connect and the app link to), `support.html`, `contribute.html` (how to sponsor,
  the public sponsors and the contributors by name, the rules for a pull request; linked from
  every page's header and footer, README's Tips and Contributing, FUNDING.yml's custom link and
  the issue chooser; its names refreshed with each release, docs/release-checklist.md), `terms.html` (the terms of service: the
  Apache license, Apple's EULA for the App Store copy, no warranty, no fees;
  linked in every footer), `style.css` (system
  fonts, light and dark) `icon.svg` (a copy of design/AppIcon.svg) and `preview.jpg` (the
  1200 × 630 share image that the Open Graph and Twitter card tags in every
  page's head name). No
  scripts and nothing loaded from elsewhere: every page's
  Content-Security-Policy is `default-src 'none'`. Links are relative and
  name a file (`download.html`; Home is `index.html`, since `./` opens nothing
  from the folder), so it renders from the folder; GitHub Pages also serves
  each page without `.html`, the form the app and App Store Connect use
  (`/download`, `/privacy`, `/support`). Remote Access paragraphs sit between
  `<!-- Remote Access` and `<!-- /Remote Access -->`, to cut for a release
  without it. `docs/release-checklist.md` is the order of work: the one-time
  setup (Developer ID, notary credentials, hosting and DNS, the App Store
  Connect record) and every release's steps.
- `Sources/PenProbe/` — step 0 of docs/pencil-pressure-plan.md, not shipped: posts three test
  strokes of synthesized tablet events where the pointer is (only with `--post-to-this-mac`), to
  see whether drawing apps take pressure and tilt; `--canvas` is a window that draws and prints
  what it receives. It builds its events with the host's `PenEvents` (`Sources/SillHost/`: the
  tablet fields of a pen's point and the proximity event, building only), which `PenSelfTest`
  (`SillHost --pen-selftest`) reads back through AppKit without posting.
- `Sources/VirtualDisplayProbe/` — CLI experiment for milestone 3; run it from
  Terminal (needs Screen Recording + Accessibility): `.build/release/VirtualDisplayProbe "Activity Monitor" --seconds 20`.
- `iOSClient/` — `Sill.xcodeproj` and its sources: `StreamClient` (Bonjour: a
  network browser and, when `DiscoveryPolicy` says, a nearby peer-to-peer one,
  each made again after the background and after a failure (`cameForward`,
  `rebuildBrowser`), the network one also when it is left waiting and as Sill becomes active
  (`browserWaiting`, `lookAtWaitingBrowser`, `becameActive`); `FoundMac` rows; connection, parsing, reconnect, the move of a session over
  AWDL to the network, a live session following the best path
  (`followBestPath`: to the cable, to the Mac's Ethernet, to Wi-Fi, made again over any), what a row is
  dialled on first (`firstDial`: the cable, the Mac's Ethernet, this device's own adapter), a remote
  session's move home (`moveHomeIfListed`, `MoveKind.fromRemote`), ping,
  generic `send`, and the pointer: kind 26 judged on its queue, `renderPointer`,
  `setOwnPointer`, `sendFromKeyRow`, a hand-over's carry-over),
  `MacTrust` (which Mac this device paired with, by the key its connection showed, and what each message kind may
  do for any other, both ways: docs/COMPATIBILITY.md; `SharedWith`, the one Mac Share Camera and Share Microphone are on
  for; pure, `Tests/checks/mac-trust`, with a Mac on loopback that lies; A7E1/F7E1), `StreamClient+Trust` (its wiring:
  the session's key, `provenMacID`, `macTrustChanged`, the two switches; DEBUG `-SillTrustPlainDoor`; A7E2/F7E2),
  `SessionLink` (the session's connection and the one door out
  to the Mac; the moves' fenced hand-overs, which chain, and the hold of a move
  off a lost path: `handOver`, `hold`, `adopt`, `unhold`; the input messages
  counted for the session's connection, `inputsOnSession`, which a kind 26's
  `seen` is judged against; the uplink ledger, `UplinkLedger`: what the session's
  connection was handed and has not taken yet, by lane, and what it took in the last
  second: `send` at once; `sendCamera`, a camera frame refused, never kept, at a fence or a
  hold, whose pacing reads the ledger (`uplink`); and a file's messages only through
  `sendFile`, into what the rest leaves (a camera frame's bytes included), never while a
  fence or hold stands, never into `waiting`; Foundation and Network only, checked with
  swiftc: `Tests/checks/fence`, its `camera` mode, and `Tests/checks/device-files` for the
  ledger),
  `MessageReader` (the session's reader: each header, then the payload in
  pieces of at most 256 KB, every piece a sign of life for the liveness check;
  Network and StreamProtocol only, checked with swiftc),
  `DiscoveryPolicy` (when to look nearby, the rows and the word each ends in,
  the session's route word for the Settings panel,
  when a reconnect may take a Direct row, when a session over AWDL moves to
  the network, when a live session at home moves to the cable, to the Mac's Ethernet or to Wi-Fi or is
  made again (`pathPlan`, `upWait`), where and when the Mac's Ethernet is dialled (`ethernetDial`,
  `firstDial`, `EthernetMisses`; a remote one only home: `moveHome`, over
  TLS pinned to the saved Mac's key: `moveHomeTrust`, to a row chosen and
  refused by row: `moveHomeRow`, `HomeRows`, its kind 18 held to the floor taken
  as the move starts: `HomeMoveInfo`), the memory of Macs with
  Direct Wireless on, the Remote rows and when a lost saved Mac is dialed away
  from home; when a browser is made again and what the rows show meanwhile
  (`rebuildBrowser`, `browserFailures`, `browserResults`; a browser left waiting, and the one made at the
  return not ready when Sill becomes active: `waitingBrowserFails`, `watchAtActive`, pure,
  `Tests/checks/browser-wait`, which also reads StreamClient's glue as text), when the automatic
  reconnect dials a row that stays listed and its line (`redialRow`,
  `reconnectLine`), and when the device asks for the Desktop by itself
  (`autoDesktop`; issue #69); pairing at home's rows and words, a tap's dial, the device's
  cable check and how a session at home ends: `rowWord`, `homeDial`,
  `onCable`, `rowMac`, `reconnectEnd`, `macInfoNamesSession`,
  `removalRevokes`; the TXT record each row is read with, its result's own or else the last one that
  result carried while the same browser lists it, forgotten once it leaves and when a browser is made
  again (`rowRecords`, `RowRecordKey`: the cable pulled, 2026-10-27); pure, checked with swiftc),
  `CableAskPolicy` (a Mac that asks its person before it pairs over the cable: when this device asks by itself, once
  each time it is plugged in, what it makes of each answer, and the words; pure, `Tests/checks/cable-ask`),
  `StreamScreen`
  (landscape: top bar, thumbnails, drawer, Aa, Keyboard, Desktop; the drawer's Apps list, which on the Mac's Virtual
  Desktop sends every app as a launch and closes at once, `AppDrawer.opensThere`; its sections, its sort
  and this device's favorites are `AppsList`, `AppSort` and `FavoriteApps` (AppsList.swift, pure,
  `Tests/checks/apps-list`), its button beside the search box `AppsSortButton`; quick launch, for the widgets and the
  Control Center button, is `QuickOpen` (QuickOpen.swift: the `sill://open` link with its pass, the shelf in the
  App Group and its icons; Foundation alone, for the extension too), `QuickOpenPolicy` (pure: which Mac, what it asks there, what is
  remembered; both `Tests/checks/quick-open`) and StreamClient+QuickOpen.swift (also what tells the widgets to draw again, as
  Sill leaves the front and only when what they show changed), asleep without the App Group; the Macs iOS
  lists when Sill's Home Screen icon is held are `IconMenu` (IconMenu.swift: which, in which order, what a tap asks for;
  pure, `Tests/checks/icon-menu`; pbxproj A4D1/F4D1) and IconMenuDoor.swift (`SillSceneDelegate`, `IconMenuDoor` and the
  client's side, `publishIconMenu` and `takeIconMenu`; A4D2/F4D2), which go through quick launch and need no App Group. Compiled into the app and the
  extension: `QuickWidget` (pure: which Mac and which apps each widget shows, what each tap opens; `Tests/checks/quick-widget`),
  QuickWidgetViews.swift (how they are drawn, and `QuickWidgetGallery`, DEBUG), OpenMacIntent.swift (the button's action, run
  inside Sill, and `QuickOpenDoor`, which hands it to the window used last). The extension alone, target SillWidgets
  (`iOSClient/SillWidgets/`, me.saffer.sill.widgets, embedded in Sill.app): SillWidgets.swift (the bundle), Choices.swift (what
  the forms offer), Widgets.swift (one Mac; a Mac and its apps; places first; several Macs), OpenMacControl.swift (iOS 18), its
  Info.plist, privacy manifest and entitlements (the App Group alone, as Sill.entitlements); Sill's Live Activities
  (docs/live-activities-plan.md; pbxproj A410 to A416, F410 to F416, and in the extension 57E1 to 57E5): `LiveActivities`
  (LiveActivityPolicy.swift, pure: the switch and the ticks, `Sill.liveActivities` and `Sill.liveActivity.<kind>`, which kinds a
  device has, when a transfer is carried on and what iOS's card says, `Board`, Sill's one card over time, what keeps the
  session, every word in Settings) and `LiveFace` (what that card shows and says; in both targets), both
  `Tests/checks/live-activities`; `ContinuedTransfer` (iOS 26's task and card for files), `LiveActivityKeeper` (the board
  carried out with ActivityKit, one for the app), StreamClient+LiveActivities.swift (a window's side); in both targets
  SillActivity.swift (the attributes, and Stop Microphone's intent) and LiveActivityViews.swift (how it is drawn, and
  `LiveActivityGallery`, DEBUG); in the extension SillLiveActivity.swift (the Lock Screen and the Dynamic Island);
  the keys the Mac does itself,
  asked for and answered, `MacKeyLink` (it draws nothing; the key row and its editor watch it; `StreamClient+MacKeys` joins
  it to the session; `Tests/checks/mac-keys`); layout
  selection by size incl. Duo outer display, and `DuoLayout.phoneArrangement`,
  the idiom: which arrangement `.outerPortrait` draws; `DuoLayout.isPortrait`,
  the laptop layouts, where the trackpad's pointer shows), `PortraitStreamScreen`
  (portrait in two arrangements: the halves, the picture over the window bar,
  the key row and the trackpad, at the inner display's size and, for an iPad
  window narrower than 600 pt, the compact one with the key row in two lines;
  and a phone held upright, from `PhonePortraitLayout`; the key row's two sets,
  twelve and six; its modifier caps' hold to lock and their timers, and the
  picture's input view given the key row's modifiers only while a key row is
  on screen, ModifierLock), `PhonePortraitLayout` (a phone upright, `.outerPortrait` on
  an iPhone, as rects from the stream screen's size: the picture's fixed 16:10
  pane, row 1's five buttons in their band, the strip, six caps, the trackpad
  and its vertical span, the Aa ruler, the drawer across row 1, and the dim,
  and the Menus button ending the strip's row (`menus`,
  `stripBesideMenus`; no Sound button here since 2026-10-27: it is in the key row, SoundKey); with Larger
  Picture's keyboard (`keyboard`, from
  `keyboardHeight(for:)`, only while a window streams: `largerPicture(switchOn:
  streaming:)` and `Streaming`, and only where it is larger: `largerPictureGains`,
  `offersLargerPicture(screen:)`) no strip, the room over the keyboard, Menus in
  row 1 (`buttonsBesideMenus`), the drawer above row 1, the pane at the
  picture's shape (`pane(video:)`) and its span (`trackpadSpan(video:)`); on the
  iPhone Duo's cover upright the camera's column (`Column`: its width and how far
  down iOS keeps it, `Column.reading` from what iOS reports there; each row that
  starts below that reaches the screen's edge, the picture stays beside it;
  `narrowed`, `clearOfColumn`, `dim(around:size:column:)`); pure,
  `Tests/checks/phone-portrait`), `PhoneKeyboardLift` (a phone upright's rows
  over the person's software keyboard, from its real top, whatever its height:
  row 1, the thumbnails and the key row lifted together while the keyboard
  would come within 10 pt of the key row (`lift`, whole points, at most the
  picture's height), the picture's frame at its shape in the room left
  (`frame(video:)`; the viewport stays the layout's), the trackpad from under
  the moved key row, the drawer and the dim with row 1; Hide Thumbnails While
  Typing (`switchKey`, off: the thumbnails' row and its Menus button tucked
  away while a keyboard is up, the key row in their place, `tucked`), its
  words and the console's `keys: …` line; on the Duo's cover a lift that would
  take a row up beside what iOS keeps of the camera's column places every row as
  without the column (`layout`, `clearOfColumn`); pure,
  `Tests/checks/phone-keyboard-lift`; pbxproj A0B0/F0B0; PortraitStreamScreen
  places the phone's rows from it), `DuoPosture`
  (the iPhone Duo's posture and the rules that follow from it, docs/iphone-duo-plan.md:
  `FoldInfo`, inferred before iOS 27.1 or the fold's band; the laptop pose's
  split at the real fold and open flat's at the picture's shape, the book
  pose's bar, one page for a card (on its targets' page), the connect column
  and the room above the laptop pose's fold, the pairing overlay and the
  window lights; the stream screen's status bar (hidden on the inner display
  in every pose); the posture the stream screen's layouts take (`forLayout`: in Full Screen on the inner display
  open flat, whatever the hinge); the hinge from the fold before its first report; the
  cover's camera column the phone's rows reach into (`coverColumn`, upright on
  the cover alone); `CoverSide` (the cover sideways, its picture's panel edge to edge under the bar where it
  reaches, `edgeToEdge`; Full Screen's room under the box only where no camera is read: the camera's column at the
  edge the safe area keeps, what iOS keeps of it read from the occlusions, how
  far the area under the bar reaches into it, what it leaves out under the bar,
  full screen's room under the box); the bars' room (`barHolds`; narrower, `barRoom`: every button stays and the thumbnails give way first) and Spotlight on its side
  (`spotlightPlace`, issue #549: a bar button after Keyboard, else the Menus pull-down's first item, while the Desktop
  streams); where the fold lies, in the way or not (`foldBand`, for DuoPane); no reload of the input views inside the
  keyboard's own animation (`keyboardReloadWait`, keys-flash in the same step file); the harness's stand-ins (the fold, the cover's occlusions)
  and the displays' safe areas; pure, `Tests/checks/duo`;
  pbxproj AB01/FB01), `DuoPane` (2026-12-22, docs/steps/2026-12-22-duo-layout-state.md: the Duo open flat and upright:
  whose shape the picture's pane takes, never one it gave the Mac (`macFitsPicture`, the Virtual Desktop among them
  unless the Mac says it has a size of its own); how far a stroke goes down the flat pad under a tall pane (`padSpan`);
  the software keyboard's glass while UIKit reports the laptop pose's page after a bend (`glass`, `reportsLaptopPage`,
  `reportedTop`, `flatHeight`), what a keyboard iOS reports with no place is taken for (`unplaced`, `unplacedFrame`,
  and under a phone's rows `unplacedPhoneFrame`, `phoneHeight`, 2026-12-25) and the Keyboard toggle above a tall keyboard (`toggleFoot`); pure,
  `Tests/checks/duo-pane`; pbxproj AD2202/FD2202), `DuoPostureReader` (iOS 27.1: `onHingeChange` at the
  app's root into `\.duoEnvironment` (under the stream screen its layouts' hinge, `DuoEnvironment.laidOut`),
  `DuoPosture.read`, the `.division`
  region as a screen's own GeometryReader sees it, and the `.occlusion` regions
  read once over the whole window at the app's root (`DuoEnvironment.windowOcclusions`,
  as on the device a view gets only those inside its own frame) and moved into
  each screen's space (`DuoPosture.occlusions`, `DuoPosture.screen`: the cover's
  camera, for the rows and the picture past its column; DEBUG's `duo: cover:` line,
  `coverReport`, `duoCoverLog`); StreamScreen hands it to
  its layouts as `\.duoFold` (and where the fold lies, in the way or not, as `\.duoFoldBand`, for the keyboard's
  rule alone) and hides the status bar with `duoStatusBar`;
  AB02/FB02), `CameraCorner` (2026-12-20, docs/steps/2026-12-20-duo-corner.md: the style
  around the Duo's cover camera, closed: None, Ripples, Dots, Sun Rays, Mac Battery, the Mac Battery the start and Dots with a Mac that has none
  (a Duo that showed Dots before the start changed keeps them: `sawDots`, `CameraCornerStart`), kept under
  `SillCameraCorner`; which are offered (the Mac Battery while the Mac says a battery), what shows, a swipe's step,
  when they move; the camera iOS reports and what of its column is kept, from the lens (`Camera`, `camera`, `kept`:
  on its side the lens and 8 pt round it, upright the box and the pill iOS draws, docs/steps/2026-12-20-duo-real.md),
  where from (`placement`: upright the column from its top to the bottom of what is beside it, the picture's bottom
  edge or Full Screen's room's, never shorter than the halo round the pill, and the words inside it under the pill,
  docs/steps/2026-12-20-duo-real.md "Filled"; on its side the box to the bar's bottom edge; nothing in Full Screen),
  Full Screen on the cover by the lens alone (`FullScreenRooms`, `fullScreenRooms`: the hole, the lens and 8 pt round
  it, and the rooms under and beside it; `fullScreenPicture`: where a picture of its shape goes; `fullScreenSpace`:
  what the Mac is told, a Virtual Desktop's size; docs/steps/2026-12-20-duo-real.md "Full Screen by the lens"), iOS's black disc
  hanging from that camera while a dot shows and the picture kept clear of it (`disc`, `discInset`, `fullScreenPicture`'s `disc`;
  docs/steps/2026-12-23-row-toggles.md), the shapes round the lens
  and the halo's round the pill through all of the area (`HaloRipples`, `haloRayReach`, `dotLayers`), the battery's
  colours, the words;
  pure, `Tests/checks/camera-corner`; pbxproj AC0D01/FC0D01) and `CameraCornerView` (the stream screen's
  `CameraCornerLayer` in the closed poses: Core Animation layers the render server animates at 15 to 30 fps, made
  again only when the style, place or motion changes, upright every shape outside the pill (no mask), the Mac
  Battery's still ring or outline and percent, the swipe and its name, VoiceOver's adjustable element; AC0D02/FC0D02; Settings' Around the
  Camera group under App Icon on the Duo and on an iPhone with a Dynamic Island, `CameraCornerPicker`'s tiles and
  `CameraCornerPreview`'s still pictures),
  `CameraIsland` (2026-12-26, docs/steps/2026-12-26-camera-island.md: the same style round an iPhone's Dynamic Island, upright and
  sideways, nothing in Full Screen: the island from the regions iOS 27.1 reports, `read`, at rest whatever an app has on it, `now`,
  its measure kept under `SillIslandAtRest`; where the style goes, its swipes, a lying pill turned to stand, `CameraCorner.placement(island:…)`;
  pure, `Tests/checks/camera-corner`; pbxproj AC0D03/FC0D03; `DuoPostureReader` reads it into `\.duoEnvironment`'s `island`),
  `AaButton` (2026-12-23, docs/steps/2026-12-23-aa-hide.md: Hide Aa When It Can’t Be Used, Settings' row on Look,
  on by default since 2026-12-27: when the bar has the Aa button, `hold`, its words; pure, `Tests/checks/aa-button`; pbxproj AC1E01/FC1E01;
  StreamScreen's `AaFollows` keeps what it holds, and the bars' room without it is DuoPosture's and PhonePortraitLayout's
  `textSize`),
  `CoverTurning` (2026-12-22, docs/steps/2026-12-22-cover-landscape.md: which ways up Sill takes on the closed iPhone
  Duo, sideways only with the hinge at the bottom unless Settings' Hinge Down When Sideways is off; its words; pure,
  `Tests/checks/cover-turning`; pbxproj AC1D01/FC1D01) and `CoverTurningKeeper` (the app delegate's supported
  orientations by it for every screen, asked again when the hinge or the switch changes, upright asked for when the Duo closed with the hinge at the top,
  `keepsHingeDown` at the app's root; DEBUG's `-SillTurningNote`; AC1D02/FC1D02),
  `InputOverlay` (direct touch, Pencil, keyboard, scroll momentum; each input
  says what drew this device's pointer; hardware keys through `ForwardedKeys`,
  the characters too while `KeyTyping` says the Mac types them, let go when the
  overlay stops taking keys; Esc's key commands, and on a Mac running the iPad
  app the ⌘ shortcuts' (#129); the iPad's
  trackpad's and a wheel's scroll pans beside the finger pan, one scroll path
  (`scroll(_:at:translation:velocity:from:)`, a finger's drag in Reverse
  Scrolling's direction, `ScrollDirection`); a `UITextInput` since #138: an
  input method's composition over the picture, sent once chosen, dictation and
  its corrections, ⌃Space to iPadOS with keyboards in two languages, Scribble
  declined, what is composed sent first and what was typed forgotten when the
  Mac's caret may move (`forgetTyped`, from `StreamClient.onCaretMayMove`, before
  it goes out: a pick, a launch, a window's button and a menu item follow the
  queued input, `sendAfterInput`), and what came before a Return or a Tab it types
  made final (`TextComposition.fence`), what was typed kept; in Trackpad mode (#178)
  the Pencil's touches and a connected trackpad's clicks the pad over the picture
  hands on, taken where they point as its own (`takePointerTouch`);
  `InputOverlayProxy`, who holds
  the keyboard, carrying out `HardwareKeyboardPolicy`; DEBUG `KeyboardGhostProbe` (each show's path and time since
  the last hide; with `-SillKeyboardGhostProbe 1` the keyboard's layers over the picture, keys-flash); `HardwareKeyboardMonitor`,
  GameController's keyboard), `TextComposition` (what the input view holds for
  iPadOS's text system: the composition, what was typed since the Mac's caret
  last moved, corrections as backspaces and text, none from a range taken before
  a forget or a trim (`generation`) and none that would change what went before
  a Return or a Tab typed (`fence`, `refusal`), what the text system selects of it
  replaced by its next edit (`selection`: Korean's syllables built again);
  `TextInputRules`, which input
  moves the Mac's caret (no typed text, a Return or a Tab among it), where a
  Return or a Tab typed ends (`endOfReturnOrTab`) and whose ⌃Space it is;
  `KeyboardSwitchWait`, the moment after a press that may switch the device's keyboards (#513), in which
  iPadOS's text system types, and what ends it: iPadOS's word, a Caps Lock that made capitals, a Latin
  letter typed as it is, whose key then goes to the Mac so that a held one repeats
  (`Tests/checks/keyboard-switch` plays it all into the Mac's key repeat);
  `KeyTyping`, who types a hardware keyboard's characters: the Mac, as keys,
  when it says `keyRepeat`, for a keyboard in the Latin alphabet whose input
  method composes nothing (`composingLatin`: Vietnamese, Hawaiian) with
  nothing composed or latched, else iPadOS's text system (#162's letters); pure,
  `Tests/checks/text-composition`; pbxproj AC0138/FC0138),
  `SoftNewlines` (Dictated Line Breaks, #437, PR #440 and the pull request that
  fixed its review on top, Settings › This ‹device› › Keys, `Sill.dictatedLineBreaks`,
  off unless turned on, never sent; with it on, line breaks in dictated text go
  to the Mac as ⇧Return, final as a Return is (`TextComposition.fence`); `Gate`
  holds a Return on its own from the text system for up to 45 ms and makes it
  ⇧Return only when a voice keyboard's next words (two characters or more)
  follow inside that time, a hardware Return's press going at once; with the key
  row's shift latched only "\n" and "\t" go as ⇧Return and ⇧Tab
  (`takesLatchedShift`); dictation's own call (`insertDictationResult`) makes every
  line break in it dictated at once (`insertDictated`); to a Mac that answers kind 56
  each edit that sends ⇧Return asks, and where the Mac says chat box the fence goes
  back (`answered`) and a correction across those breaks goes as one guarded edit
  (`Action.guarded`); pure, `Tests/checks/soft-newlines`; pbxproj A428/F428),
  `TextFieldKeyboard` (Keyboard for Text Fields, #310 and #470, Settings › Keyboard and Dictation, off unless turned on,
  `Sill.textFieldKeyboard`: when the software keyboard comes up by itself for a tap in a text field on the Mac or for
  Spotlight, when it goes, and what the person's own hand settles; `TextFieldLift`, how far the picture moves up on a
  screen on its side so that the field shows over it, and that the views moved with it (the input view, Trackpad mode's pad, the
  touch controller's sink) take no touch in the rows over the bar (`takesTouch`, `Moved`; docs/steps/2026-12-25-lifted-picture-touches.md); Keyboard When Apps Opens, `AppsKeyboard`, off unless turned on, `Sill.appsKeyboard`,
  is HardwareKeyboardPolicy's; pure, `Tests/checks/text-field-keyboard`; pbxproj A64A/F64A) with its glue `TextFieldKeyboardLink`
  (the InputOverlayProxy's: the session's kind 64 and clicks in, the keyboard up and away through the proxy;
  `TextFieldInView`, the picture's move; the client's side of kind 64; DEBUG `-SillTextField`; pbxproj A64B/F64B),
  `KeyboardTrapRules` and `KeyboardTrap` (DEBUG alone, and only while Debug Mode is on, its key `debugMode`: the trap for the
  keyboard's flash, docs/steps/2026-12-26-keyboard-flash-trap.md, which makes the Debug record of the keyboard,
  `KeyboardRecorder`'s Documents/keyboard-flash.log, able to show it and finds nothing by itself. The rules, pure: when the
  display link runs, never at rest; what a refresh writes, only what changed; which of the console's lines go in, never what
  was typed; what a trim keeps, the seconds round each mark; a mark's video. The glue: the display link's look at every window,
  the keyboard's own views, Sill's rows by `keyboardTrapProbe`, the first responder and the input views; `asked`, before each
  of UIKit's calls that move a keyboard; the console read through a pipe, `ConsoleTee`; the mark, a screenshot; `trim`;
  `KeyboardTrapClip`, the whole screen's last seconds at a mark by ScreenCaptureKit, iOS 27 on a device alone, with
  `-SillKeyboardTrapClip 1`. `Tests/checks/keyboard-trap`; pbxproj A9F3/F9F3 and A9F4/F9F4. `Scripts/keyboard-record.py`
  reads a record: each mark as a timeline, and what is worth a look),
  `SystemSuggestions` (Autocorrect and Suggestions, Settings › Keyboard and Dictation, off unless turned on,
  `Sill.systemSuggestions`: what iOS's keyboard is asked for in each kind of place, `traits`; `Turn`, one turn's edits as one
  correction, checked by a Mac that can; `SentenceLead`, what iOS is told stands before what was typed, so it makes no capital in
  the middle of a sentence; pure, `Tests/checks/system-suggestions`; pbxproj A5B1/F5B1) with its glue `SystemSuggestionsLink`
  (the InputOverlayProxy's: the Mac's word on the place in, the traits out; pbxproj A5B2/F5B2),
  `DictatedLines` (with that switch on, each dictated line goes to the Mac once: iOS
  takes a finished phrase back whole and hands it over again, and of a text written on
  lines the Mac has for good only what follows them is typed, `rest`; what was taken
  back waits up to `wait` for the finished text, `TextComposition.behind`; pure,
  `Tests/checks/dictated-lines`, a model of iOS's dictation; pbxproj AC1223/FC1223),
  `RowTyping` (the key row's latched or locked modifiers on what is typed: `chord`, a
  character that goes as a key, `Capitals`, what its shift makes of text, `carrying`,
  on a hardware key; and `HIDKey`, a US keyboard's keys by character; pure,
  `Tests/checks/row-typing`; pbxproj AC1222/FC1222),
  `DictationRecord` (DEBUG builds only, the whole file: while Dictated Line Breaks
  is on, the shape of each text system call, never a character of it, copied from
  Settings › Keys › Copy Dictation Record; `Tests/checks/dictation-record`, whose
  `release.py` holds that a Release build has none of it; a line that goes to the Mac twice is said, by its length; pbxproj A554/F554), `HardwareKeyboardPolicy` (when the stream's input
  view holds the keyboard for a hardware keyboard, a Mac running the iPad app
  counting as one attached (`isAttached`, #129), and when it is the person's
  own; `PointerScroll`, where a trackpad's or a wheel's scroll goes, the
  pointer's place as it began, and its readings added up; and `MacKeyCommands`,
  Send ⌘ Shortcuts to ‹Mac› (#129's key commands behind a switch: Settings ›
  This iPad › Keys, a Mac running the iPad app alone, on unless turned off,
  `Sill.macKeyCommands`, never sent; `claims`, the input view's key commands on a
  Mac with it on, DEBUG `-SillMacKeyCommands` over both; its words; `AppsKeyboard`,
  Keyboard When Apps Opens, off unless turned on, `Sill.appsKeyboard`, under Settings › Keys: whether the
  Apps list opens with the keyboard in its search box, #447; and `PictureFocus`, when the
  picture can have iPadOS's own focus, which gets a key before the first responder does, and asks for
  it, #471); pure,
  `Tests/checks/hardware-keyboard`; pbxproj AC01/FC01), `HardwareKeyMap` (what the hardware
  keyboard means to the Mac where iPadOS keeps a key for itself, #549 and #482: `OptionAsCommand`,
  Settings › This iPad › Keys, Use Option as ⌘ (`Sill.optionAsCommand`, off), and `CapsLockUse`,
  its Caps Lock (`Sill.capsLock`: Automatic unless chosen otherwise, Language on the Mac,
  Hyper Key, This iPad Only), neither ever sent; `HardwareKeyMap`, each press and release
  made the key the Mac is to have before ForwardedKeys sends it; `InputSourceFollow`, which changes
  of the iPad's keyboard the Mac's input source follows; the words; pure, `Tests/checks/hardware-keys`;
  pbxproj A549/F549), `DeviceIdlePolicy` (when Sill
  holds the device's own auto-lock off: while a window the person can see streams,
  until 10 minutes after the person last used it, and what counts as the person's
  use, a transfer of files' progress, the camera and the microphone used by the Mac among it; pure,
  `Tests/checks/device-idle`; pbxproj AE30/FE30; StreamScreen's
  `DeviceIdleTimer` carries it out, PR #230), `PictureInPicturePolicy` (Picture in Picture,
  #291: when a window's picture is offered and which window, what counts as watched, heard and
  running while it shows, the pause, what ends it, the session's end when it ends with Sill in the
  background (#379), the Lifecycle; pure,
  `Tests/checks/picture-in-picture`; pbxproj A291/F291), `WindowSessionPolicy` (one window, one session,
  #359: what a session does when its window goes out of sight, ten seconds and then an end until it is
  seen again, unless Picture in Picture, Stay Connected in the Background or a transfer keeps it, and
  when the window is gone, for good; what a window nobody sees dials and searches: nothing; `Life`, one
  window over time; pure, `Tests/checks/window-session`; pbxproj A359/F359; carried out by
  `StreamClient+Window`, from the window's own scene, which `WindowSessionObserver` names; A35A/F35A) and `PictureInPicture` (AVKit's
  controller on the display layer, its delegates, `PictureInPictureHub`; A29A/F29A),
  `PinchRouting` (who a two-finger pinch belongs to, PR #261 and its review: the picture's
  zoom, the Mac's own pinch or nobody's, from fingers on the picture, a trackpad of Sill's
  own or one connected to an iPad; the Settings panel's Pinch, Zoom Picture or Zoom on
  ‹Mac›, and Rotate on ‹Mac›, their keys, defaults and words; `MacPinchSent`, what a
  surface has open on the Mac; pure, `Tests/checks/pinch-routing`; pbxproj AC12/FC12;
  StreamZoom.Stroke's `Target.mac` is its rule for fingers, the input view's
  `pointerPinch` and `pointerRotation` take a connected trackpad's, and TrackpadSurface's
  `pinchStroke` the on-screen trackpad's, at the pointer),
  `CameraPolicy` (Share Camera, docs/camera-plan.md §6.1: the row and its words, when the device offers and
  when it captures, the capture session's run, the offer on the wire (its claim, its stop, said again after a
  refusal), the pause and its order, the format inside the Mac's demand, the heat's steps (`Heat`: a rise at once, a fall a step every 30 s), the
  bitrate and its steps,
  the keyframes, Mirror Camera: `turn` sets the capture connection's angle and mirroring, `CameraConnection` what it sets) and `CameraPacing` (§6.2: the camera's share of the uplink, a picture skipped
  before the encoder while the bytes the connection has not taken pass the budget or a move's fence
  stands); pure, `Tests/checks/camera`; pbxproj A462/F462), `CameraStream` (§6.1 points 4 to 8: what becomes of
  each picture and each encoded frame, one reducer: encoders and epochs, an epoch's format right before its first
  frame, keyframes, the budget's skips and drops, nothing but a keyframe after a drop, the frame's cap, the
  bitrate's steps; pure, `Tests/checks/camera-stream`; A468/F468), `CameraEncoder` (VideoToolbox's HEVC session
  for one encoder: real time, no B-frames, no frame held back, keyframes only when asked, the bitrate and its data-rate limit, a
  keyframe's parameter sets; `software` refuses a hardware session: the simulator, and the Mac's
  `Scripts/camera-check/encoder.sh`; builds for macOS too; A464/F464), `CameraPattern` (a moving pattern with the
  frame's number in blocks along its top, and the reader of that number; DEBUG `-SillCameraSource pattern` and
  the Mac's encoder check; A465/F465), `CameraCapture` (the seam, `CameraSource`, and the camera behind it: one
  AVCaptureSession on `sill.camera.session`, the front or back wide camera, the active format for the size and
  rate, NV12, upright by AVCaptureDevice.RotationCoordinator, mirrored only while Mirror Camera is on, never the app's audio session,
  iOS's interruptions and the system pressure as `Event`s; and `PatternSource`, DEBUG's pattern instead;
  A463/F463), `StreamClient+Camera` (Share Camera's glue, docs/camera-plan.md §8, §9: the switch, off at every
  launch, `Sill.shareCamera`, `Sill.cameraPosition` and `Sill.cameraMirrored`; the offer, its `claim`, pause and `stop`; kind 16's
  camera and type 3's demand; `updateCamera`, the one decision, with CameraPolicy; the capture's short stop
  delay; `DeviceCamera`, the stream on `sill.camera.media` from the source through CameraStream and the
  encoder to SessionLink; ClientStats' camera fields and DeviceIdlePolicy's camera; A466/F466) and
  `SystemDots` (what iOS draws on the Duo while the microphone or a camera runs, and what makes way: the cover's picture for its
  disc, the inner display's bar, sideways, for its own front camera's pill, nothing else; `BarParting`, that bar; pure,
  `Tests/checks/system-dots`; pbxproj A467/F467; StreamScreen's `dotShows`, `pillShows` and `DotLinger` ask it) and
  `ChipCorner` (how far
  the one chip over the picture begins from its edge, past the recording's light; pure, `Tests/checks/chip-corner`; pbxproj
  A911/F911); the key row's Mic, Camera and Flip (`flipCamera`, the same choice as Camera: Front | Back) are `ShareKeys` in StreamClient+Trust.swift; the Settings panel's This iPad
  group has Share Camera (a beta), Camera: Front | Back and Mirror Camera,
  `FullScreenPolicy` (full screen, docs/full-screen-plan.md: Sill's controls hidden from Settings › Full
  Screen, the picture in the screen's room; the swipe in from the left edge, `EdgeSwipe` (a finger landing
  within max(24 pt, the left safe-area inset), judged after 8 pt: right and no steeper than 45°, let go by
  0.3 s), its finish or spring back, `EdgeReveal` (min(a third of the width, 80 pt), a 300 pt/s flick
  after 12, back at 200), the preview's cut, `RevealCut` (each layout's picture's place, from its own
  geometry with DuoPosture's split and PhonePortraitLayout), the pointer's dwell at the edge, when it is
  offered, when the controls come back by themselves, the shake (`Sill.shakeToShowControls`), the Settings
  rows' place, the hint, Start in Full Screen (`Start`: once, at a session's start, after the tour; `SessionClock`, when a
  session and its connection began, a move keeping the first), the room (and `hiddenRoom`, the same room measured while the controls show: the
  viewport's `room`, by which the Mac's Virtual Desktop tells a turn from a tap, phase 2b), the words; pure,
  `Tests/checks/full-screen`;
  pbxproj A279/F279),
  `RevealEdgePan` (the swipe in's recognizer, a UIPanGestureRecognizer of Sill's on its window, only while
  hidden, which other recognizers wait for it, `EdgeRecognizers.waits` (never one that only watches,
  `WatchesTouchesOnly`), where a held stroke landed, `heldLanding`, for the picture's scroll, and a stroke
  it held until its lift, `releasedAtLift`; UIKit only, so Tests/touchrig compiles it; A27B/F27B) and `FullScreen`
  (`FullScreenEdges`, which puts it and a hover on the window and says whether the window covers the screen
  and its safe area, `FullScreenSystem` for the status bar, the home indicator and the deferred left edge, the
  shake through `UIWindow.motionEnded`, the hint, the swipe in's preview cut, `RevealCutMask`, the hidden
  picture's element, DEBUG `FullScreenDebug`; A27A/F27A), `KeyChords`
  (`KeyModifiers`; a
  shortcut with its modifiers' own keys pressed around it, the Spotlight key's
  ⌘Space, the trackpad's modifier keys around a click; `ForwardedKeys`, a
  hardware key's up after its down, its way (a key, or the text system's)
  decided at the down by `KeyTyping` (`characterUsages`; a letter with Caps Lock
  on carries Shift, `carried`) and, for ⌥ with an ISO keyboard's extra key, by
  whether the Mac has them (`isoTyped`: iPadOS types it for a Mac before them), Kana and Eisu a key while the Mac
  types and has them (`LanguageKeys`), `menusTakenOut` (iPadOS's Find menu, #503), and Esc's key command sent once beside
  pressesBegan; `HeldCap`, the portrait key row's esc, tab and arrows down from
  a finger's touch to its release, so the Mac repeats them (#162); pure,
  on carries Shift, `carried`), and Esc's key command sent once beside
  pressesBegan, and on a Mac running the iPad app the ⌘ shortcuts' (#129:
  `shortcutCommandKeys`, each character as the key a US keyboard types it with,
  never ⌘Q); `HeldCap`, the portrait key row's esc, tab and arrows down from
  a finger's touch to its release, so the Mac repeats them (#162), and a tap one press whichever of its
  action and its press is told first (`latePress`); `ModifierLock`,
  the key row's modifier caps (#268, PR #276): a tap latches one for one use,
  and with Hold to Lock Modifiers on (`switchKey`, `Sill.holdToLockModifiers`,
  off unless turned on: Settings › This ‹device› › Keys) a finger held a second
  locks it until it is tapped again; what is latched or locked rides a key, a
  character or a click only while a key row is on screen to show it
  (`keyRowOnScreen`, `carried`: none on the device's side, in full screen or
  under the laptop pose's Keyboard toggle, where it is set aside, not
  forgotten); `used`, what the input view and the trackpad spend; the switch
  turned off lets every lock go (`switchedOff`); the words, `Copy`;
  `ModifierHold`, each cap's hold under a finger on its own (its timer, and
  whether the action at its lift is a tap); pure,
  `Tests/checks/key-strokes` with the
  host's KeyStrokes), `TrackpadView` (the relative pad: its
  cursor a `PadCursor`, from the anchor; a recognizer that only counts fingers,
  `WatchesTouchesOnly`; `verticalSpan`, a phone's width ÷ 1.6; its two-finger scroll and coast in
  Reverse Scrolling's direction, `ScrollDirection`; and the DEBUG input test; in Trackpad mode, #178, the
  same pad laid over the picture, `overPicture`: its recognizers take fingers alone, it hands the Apple
  Pencil's touches and a connected trackpad's or mouse's clicks on to the picture's input view
  (`pointerTouch`) and lets their hover, scrolls and pinch through to it (`point(inside:with:)`), all by
  `TouchMode.taker`, and a stroke full screen's swipe in held carries its travel, `heldLanding`), `StreamZoom` (pinch to zoom on
  the picture, 1× to 5× around the point between the fingers, Photos-like, and `StreamZoom.Stroke`, which two
  fingers belong to; pure, `Tests/checks/stream-zoom`; `StreamZoomModel` and `ZoomedStreamView` in
  HEVCDisplayView.swift scale the picture inside the pane's clip; StrokeObserver's `onTouch` feeds it; every
  touch and scroll lands through it: PR #196, issue #65; `StreamZoom.FollowPointer`, Follow the Pointer, PR #327:
  this device's switch, Settings › This iPad (This iPhone), after Reverse Scrolling, dimmed in Trackpad mode, off unless
  turned on, `Sill.followPointer`, never sent, over the trackpad's pointer moving a
  zoomed picture near the pane's edges, `followTrackpadPointer`, and its step undone by the zoom, `padStep`; the
  portrait stream screen gives every trackpad on it the picture's zoom and follow, `TrackpadFollow` in
  TrackpadView.swift, through the environment, which `TrackpadSurface.moveCursor` reads at each move and follows
  only with the switch on), `ThumbnailHold` (how long a window's thumbnail is
  held before its lights show and its drag can start: 0.2 to 2 s in tenths, 0.5 s unless changed, the words
  of the Settings panel's stepper; pure, `Tests/checks/thumbnail-hold`; WindowStrip and HoldDragOverlay
  in StreamScreen.swift take it, issue #113), `BackgroundStay` (Stay Connected in the Background, PR #448:
  `Sill.keepInBackground`, on unless turned off since 2026-12-22, a choice made by hand kept; when iOS is asked for
  time as Sill leaves; how soon after it the picture stops, `settle`; the row's words; pure, `Tests/checks/background-stay`; pbxproj A941/F941), `PhoneKeyRow` (a phone's key row upright and its two switches, both
  off unless turned on: Arrow Keys, `Sill.arrowKeys`, offered on an iPhone alone, issue #287, PR #315, and Function
  Keys, `Sill.functionKeys`, on every device, issue #297: Settings › Bar and Keys › Keys; both off the six
  caps that name a key, as before; on the arrows, then F1 to F12 after shift in a row that slides by whole pages, `Strip`:
  as many caps as fit at 44 pt or wider and never fewer than six are a page, `stops` each page's first cap and the only
  places it rests, one page a slide, `turned`; no page ends among the four arrows, which begin the next one, and the caps
  of the page they left widen to fill it, `width`; the page and its lit dot, `Paging`; the page kept through another width or
  other caps, `page(keeping:)`, and through a turn or a fold, `KeyRowPlace`; the cut caps fading while it moves, `moving`; `Pages`: the halves' row and F1 to F12 beside it, Keyboard the last cap of both, `FunctionLine`; VoiceOver's actions, `Copy`; pure,
  Mic and Camera (`Toggle`: Share Microphone and Share Camera, each while the Mac takes it from this device; Flip beside Camera,
  grey while that is off, `live`, so no tap changes the row) right after
  shift on every screen, before the arrows; in the halves' one line (`halves`) Keyboard stands still after what slides
  (`Pinned`: every arrow in its first view from a row of 625 pt up, Spotlight first on the next page where there is no room); every cap has one name wherever it
  stands (`Cap`); a row is one ordered list of `Group`s, from which all else
  follows; Sound between Mic and Camera (SoundKey), with which the caps stand closer where one more is then in view, `gap`,
  `narrowest`; a row that holds all of its caps stands still, `Strip.still`; `Tests/checks/phone-key-row` with PhonePortraitLayout's row; pbxproj A315/F315; KeyRow, `PhoneKeyStrip`, `KeyPages`,
  `SlidingKeys`, `KeyRowSnap` and the dots under the row, `KeyRowDots`, in PortraitStreamScreen.swift draw it, the Settings
  panel's `rowKeys` group has the switches), `KeyRowLayout` (a key row of one's own, Noah 2026-12-27, for each of a device's screens: its
  keys in order, each Regular, Wide or Extra Wide, the pinned ones and their side; how it falls on a row of any width, `fit`: keys of
  45 by 45 points, never closer than 4, never stretched, the pinned under half the row; every change of it; where a preset starts,
  `start`; where a drop lands, `KeyRowAim`; the editor's hint, `KeyRowHint`; the mockup's rule and numbers; pbxproj A1227010/F1227010),
  `KeyRowKeys` (every key a row can have, `KeyRowKey`: its face, its sentence, what a tap sends, what it needs, `Need`, where
  `mac` is a key only Sill for Mac can do, hidden until a Mac says so; Switch App's hold, `AppSwitchHold`; the eleven presets,
  `KeyRowPreset`; pbxproj A1227020/F1227020), `KeyRowStore` (what this device keeps, `Sill.keyRow.phone` and `Sill.keyRow.halves`, nothing until
  something is changed, with Undo; pbxproj A1227030/F1227030), `KeyRowMac` (the keys the Mac does itself, as the row and its editor see them: which of the
  Mac's each is, what its answer says over the picture, Sleep's hold, where Open goes; pbxproj A1227080/F1227080), `KeyRowCopy` (the editor's words; pbxproj A1227040/F1227040), all pure,
  `Tests/checks/key-row-layout`; `KeyRowOwn` (KeyRow draws such a row: `ownRow`, `KeyRowFace`, and a key the Mac does, `macCap`; pbxproj A1227050/F1227050), `KeyRowEditor` (Settings ›
  Bar and Keys › Key Row: presets, the pages, iOS's own drag, a key's choices, More Keys, setting up a combination, a snippet, a shortcut and what Open opens, the hint; pbxproj A1227060/F1227060), `KeyRowCopyText` (Copy Text: the picture held still, a box drawn on it, the words in it read by Vision on the device and copied; pbxproj A1227070/F1227070), `SoundKey` (the key row's Sound, Noah 2026-12-27: its state from Send Audio, this device's Mute and the
  Mac's note, what a tap does in each, its look and words, the line on the other devices when Send Audio goes off, `tellsOff`; Sound Key,
  `Sill.soundKey`, on unless turned off; pure, `Tests/checks/sound-key`; pbxproj AD27/FD27; ShareKeys reads and taps it, KeyRow's
  `soundCap` draws it with its menu, `SoundOffLine` in StreamScreen.swift the line), `VersionLabel` (this app's version and build as its bundle says
  them, CFBundleShortVersionString and CFBundleVersion cleaned: "Sill 0.6.2 (1400)", spoken "Sill version 0.6.2,
  build 1400"; pure, `Tests/checks/version-label`; pbxproj AE01/FE01; `VersionLine` in ContentView.swift shows it,
  with Copy on a long press, at the bottom of the connect screen's footer and as the Settings panel's last line),
  `LastClose` (how the last run of Sill ended when nobody ended it, issue #526: the few words a run keeps of itself, which
  ends count, iOS's crash report cut to one line, what Copy Details for Support copies beside Copy, and the line for a paired
  Mac's log; pure, `Tests/checks/last-close`; pbxproj 5261/5262; `LastCloseKeeper`, 5263/5264, hears iOS (its notices, the
  network, MetricKit) and StreamClient, and keeps it in UserDefaults, on this device alone),
  `TipJar` (the Tip Jar, docs/tip-jar-plan.md: the products' ids, the 27 App Store countries with no tips,
  `noTipsIn`, the buttons, what a typed amount finds, the steps `TipFlow` whose Are You Sure? makes the only `ConfirmedTip`
  and whose Yes waits 0.7 s, every word; no switch, the App Store's products are it; pure, `Tests/checks/tip-jar`; pbxproj
  71B071A1/71F071A1), `TipStore` (its App Store side, the only purchase in the app, and DEBUG `-SillTips`'s `TipMock`; 71A2),
  `TipJarPage` (its page, a sheet from Settings › About and Help; 71A3; no other file imports StoreKit),
  `TipJar.storekit` (the first 39 products for Xcode's stand-in App Store, in no target),
  `ThanksPage` (issue #154: the thank-you page, a sheet from the Settings panel's Sponsors and Contributors row above
  the version: the sponsors, how many more sponsor privately, the contributors and what each brought, every name
  opening the person's GitHub page; its list is `Thanks`, `Sources/SillMenuBar/Thanks.swift`, compiled in from Sill for
  Mac's folder, pbxproj B155/C155; no tip link; pbxproj B154/C154), `Trials` (what to try by hand in a test build and what was said
  of it, in DEBUG builds alone: the list from the bundle's Trials.json, empty in the repository, the answers kept for each
  tree and still to send, the file that goes to the Mac, every word; pure, `Tests/checks/trials`; pbxproj B7B1/C7B1) and
  `TrialsPage` (its row over Settings' version line, its page as a sheet, `TrialsBoard`, which keeps the answers in
  Application Support/Trials and hands them to Send Files when the page closes; pbxproj B7B2/C7B2, Trials.json B7B3/C7B3; the
  Release configuration's `EXCLUDED_SOURCE_FILE_NAMES` leaves all three out and release-ios.sh refuses an app with them;
  `Scripts/trials.py` writes the list and reads the answers),
  `ConnectionCard` (the connection's line, card and mark, `Sources/SillMenuBar/ConnectionCard.swift`, one file for both apps;
  pbxproj ACD2/FCD2), `ConnectionPane` (that card over Settings: a sheet, in the middle, or a page beside the Duo's fold,
  `SettingsPane.Layout.cardPlace`; pbxproj ACD1/FCD1), `ColorSegments` (Color's control, SDR
  and HDR, HDR in colour while chosen; one file for both apps, `Sources/SillMenuBar/ColorSegments.swift`,
  compiled in as `Thanks` is; VoiceOver meets the system's own segmented control; its words can't be
  selected, which a Form's `LabeledContent` would allow on the Mac; pbxproj AD53/FD53),
  `LaptopKeyboard` (Sill's own keyboard over the trackpad in the iPhone
  Duo's laptop pose and on an iPad upright, issue #403: its switch, `Sill.laptopKeyboard`, off unless turned on; when it shows, `Situation`, and while the
  keyboard of the place is its (`takesPlace`) nothing but the person's hold brings iOS's up;
  the board's 65 keys, a Mac's 64 and its own, and where they are, `Board`, how large on a larger screen, `keyHeight(width:room:)`, which one a finger is for; what stands on the caps, `Face`, by the
  Mac's layout, `Legends`; the words; pure, `Tests/checks/laptop-keyboard`; pbxproj A403A/F403F),
  `LaptopFlat` (Use When Open Flat under it, `Sill.laptopKeyboardFlat`, off unless turned on and nothing without Laptop Keyboard: the Duo open
  flat and upright takes the laptop pose's posture, `DuoPosture.asLaptop`, before any layout reads it, so both are one layout; iOS's own
  keyboard and Settings go by the display itself, `bentInfo`, `\.duoBentFold`; `PanelSizes`, the size the Mac is told by the layout on screen and not one on its way out;
  `LaptopScreen`, in the same file: Laptop Keyboard on a screen without a fold, held upright and at least the Duo's inner one, 669 × 951: where its crease would be, `place`, and which devices have the switch, `offered`; pure, `Tests/checks/laptop-flat`; pbxproj A4071/F4071), `LaptopKeys` (its fingers, and
  what goes to the Mac: each key down and up with its finger, the modifiers held or latched, fn, caps, the holds;
  pure, `Tests/checks/laptop-keys`; A403B/F403E), `LaptopKeyboardView` (`LaptopTyping`, which runs them and sends, the
  caps, and one touch surface over them; `LaptopKeyboardPlace`, which tells the stream screen's `InputOverlayProxy` of the place; A403C/F403D),
  `OwnFieldKeys` (Sill's own text fields typed on Laptop Keyboard, `OwnField`: when its keys stand over a field and when iOS's come, `Situation`; whose a key
  is, the Mac's or the field's, `Route`; what each key does in a field, `Typing`; the cursor, `Caret`; where the keys stand, `Place`; pure,
  `Tests/checks/own-field-keys`; A4090/F4090), `OwnFieldKeyboard` (its glue: `OwnFieldBoard`, the small window the keys stand in, over sheets and alerts
  too, and what goes into the field; `OwnFieldPlace` and `ConnectFields`, by which a screen says where they go; `typedOnLaptopKeyboard()`, on every text
  field of Sill's own; A4091/F4091), `TypingPalms` (hands at rest on the trackpad under it: which
  fingers there click, which only move the pointer, which do nothing; pure, `Tests/checks/typing-palms`; A403D/F403C;
  TrackpadView.swift's `TypingHands` links the two),
  `CreaseStrip` (Controls in the Crease, `Sill.creaseStrip`, on unless turned off: the strip of icons across the bend, from the
  picture to the keys, while Laptop Keyboard shows, on an iPad too, which has no bend and calls it Controls Above the Keys; where it is, `Place`, moved for a try by `Trial`; what is on it and what a finger is for, `Layout`; Aa's `Ruler`; the
  words; pure, `Tests/checks/crease-strip`; pbxproj A4051/F4051), `CreaseStripFace` (its look, SwiftUI alone; A4052/F4052),
  `CreaseStripView` (its icons at work, the ground that takes every miss, a held window's card, which PortraitStreamScreen draws;
  A4053/F4053),
  `SwipeWords` (Swipe to Type, a trial on Laptop Keyboard: the words, half a megabyte for 30,000, and `SwipeWordHunt`, which asks a
  spelling checker that only completes beginnings for them, the commonest first, and can be kept and gone on with; `SwipeHuntPace`, when; pbxproj A403E/F403B), `SwipeMatcher` (a finger's way over the keys against
  the words' ways, and `SwipeGate`, swipe or slip; A403F/F403A), `SwipeToType` (its switch, `Sill.swipeToType`, off unless turned
  on; when a finger may swipe; what goes to the Mac, `SwipeTyping`; the fingers, `SwipeSession`; the three words as they show, `SwipeShelf`, and where, `Place`; why a finger
  typed no word, `SwipeWhy`, and its lines for the Mac's log, `SwipeDiary`; the words people read; A4040/F4040),
  `SwipeToTypeView` (the glue: `SwipeDesk`, `SwipeWordBook`, which asks iOS's checker once and keeps the list in the caches, the
  line under the finger and the three choices over the picture's foot, `SwipeWordsOver`; A4041/F4041) and `SwipeRecorder` (DEBUG alone: a person's swipes kept on the
  device to be measured; A4042/F4042); the pure ones in `Tests/checks/swipe-typing`,
  `TapSuggestions` (Word Suggestions on Laptop Keyboard, `Sill.tapSuggestions`, as Swipe to Type until it is touched: the letters of the word being tapped
  and what forgets them, `TapWord`; the three words as they show, `TapShelf`; both at work, `TapSession`; which words, `SwipeWords.suggestions`; the one checked edit a Mac that looks first is sent, `looked`; pure,
  `Tests/checks/tap-suggestions`; its glue is `SwipeToTypeView`'s and `LaptopTyping`'s; A4045/F4045),
  `AppIconChoice` (the Home Screen icon, the person's choice: the original, the primary, or one of ten alternates,
  the community's three and Sill's own seven; their categories, Sill, Community, Devices, Retro and Playful; which
  shows for any name iOS keeps, what a tap asks; pure, `Tests/checks/app-icon`, which checks the project's icon
  wiring and the previews too; pbxproj A1C2/F1C2; docs/app-icons-plan.md) and `AppIconPicker` (Settings' App Icon
  group beside the version: a row of icons a category, each row scrolling sideways when they do not fit, each icon's
  Default look as the system draws it, `setAlternateIconName`; A1C3/F1C3; and `AppIconNow`, iOS's own word for the
  icon and the name the hello and the stats tell the Mac, #495),
  `PictureFit` (where the picture is drawn in its pane: aspect-fit in its middle, but one for one from its top-left
  pixel where the picture is the pane's own pixels less at most two a side, so an iPhone's pixel-for-pixel Virtual
  Desktop is never scaled by a hair; the stream view's frame, the pointer sprite and every touch ask it; pure,
  `Tests/checks/picture-fit`; pbxproj A7F1/F7F1),
  `PictureSmoothing` (Picture Smoothing, issue #106 on addhumal's #107: This iPad's five levels, Automatic the
  system's layer and the default; which layer is fed the frames, `route`, with Picture in Picture; where the renderer
  draws, `plan`, with pinch zoom; what becomes of a frame once iOS took the renderer's decoder, `feed`, a new one starting
  at a keyframe alone; the filters' kernels and the reference resampler; pure, `Tests/checks/picture-smoothing`;
  pbxproj AB21/FB21), `StreamShader` (the renderer's two-pass Metal shader as text, held to the reference on the GPU by
  the same check; AB22/FB22) and `MetalStreamRenderer` (every level but Automatic: VideoToolbox's decode off the network
  queue, the newest frame drawn on its own queue, two drawables, a `CAMetalLayer` over the system's; AB23/FB23),
  `HDRPicture` (HDR: the curve a stream's format says, an ordinary picture of an HDR frame for a tile, and what light a frame holds),
  `HDRCompare` (DEBUG, `-SillHDRCompare`: the device's own drawing beside the stream, or beside itself; the picture is
  `Scripts/hdr-check/ComparePicture.swift`, its frames in `HDRTestFrames`),
  `HDRNoticeCard` (the notice when the Mac's encoder can't hold the rate in HDR, its buttons, the shape of a small card with an X, `noticeCard`, and `HDRScreen`, whether this
  device shows HDR, by `HDRDevices`, and how bright its screen goes, for Stats for Nerds),
  `HDRTest` (DEBUG, `-SillHDRTest` and `-SillHDRLog`: whether the screen goes over white for Sill, with no Mac in it), its steps, picture and
  verdict in `HDRTestPlan` (pure, `Tests/checks/hdr`), the pictures it is held against, with nothing of Sill's in them, in `HDRTestReferences`
  (Metal, and a video written on the device in iOS's layer), its frames in `HDRTestFrames` (written by `Scripts/hdr-check/run.sh --write`),
  `HEVCDisplayView` (shared display view, the one pointer sprite + DEBUG HUD;
  the picture's interruptions on the network queue: `checkLayer` flushes a layer
  that failed, could not decode a frame or needs a flush to decode again, at each
  frame, at its notifications and when the window becomes active, and says so,
  `onNeedsKeyframe`, then `onPictureBack`, both, back first, for a keyframe the
  flush throws away; DEBUG `-SillLayerFail` and `-SillKeyframeLost`),
  `KeyframeRecovery` (when the device asks the Mac for a keyframe, kind 44,
  after its picture was interrupted: one ask per interruption while its keyframe
  is due, again when none came within `answerWait`, max(4 s, 4 round trips);
  only while the picture's window is active and something streams; 2 s apart,
  4 to 32 s for a picture that keeps failing or a Mac that never answers, 2 s
  again after a trip away; pure, `Tests/checks/keyframe-recovery`; pbxproj
  AC11/FC11),
  `DiagnosticsHUD` (client stats reporter),
  `StatsForNerds` (Stats for Nerds' rules and words, docs/stats-plan.md: the switch and the size kept, the ask for kind 58,
  the figures, the strip's and the panel's rows with VoiceOver's words, the Copy button's text without the Mac's name,
  and `place`, the first free corner of the picture's area clear of every rectangle kept off, else the best free band
  (`better`: the tallest, then the highest, then the leftmost; `band` in each column of `bandColumns`: the left edge and
  just right of each rectangle), and `placePanel`, the panel at 120 points or else 88; `draws`, never over the open Apps
  list; `Holders`, one battery watch for every window's overlay; pure,
  `Tests/checks/stats-for-nerds`; pbxproj A5D1/F5D1), `StatsOverlay` (the overlay on the stream screen, the strip or the
  panel with Copy and the minute's graph; `StatsSampler`, the figures once a second from `linkStats` only while the
  switch is on, battery monitoring while on; the client's ask,
  `updateStatsAsk`; `.statsKeepOff()`, what the overlay keeps off; pbxproj A5D2/F5D2),
  `MicrophoneLevel` (how loud a capture buffer is, for the overlay's microphone: five levels of 20 ms, the loudest held, the
  packets' rate; pure; A943/F943), `MicrophoneMeter` (one capture's levels and packet counts for the overlay, measured
  only while a meter is on screen; Foundation only; A944/F944; both `Tests/checks/stats-for-nerds`) and `MicrophoneMeterView`
  (the meter's layers in the strip and the panel; A945/F945),
  `StreamClient+Viewport`, `StreamFrameRate` (the viewport's requested fps from the screen, Low Power Mode,
  the route, High Frame Rate Away, `Sill.highFrameRateAway`, #561, and this device's own Frame Rate, `Sill.frameRate`, 2026-12-27; its words, the warning's gigabytes an hour
  among them; when the switch is why a stream is fast, `rateFromSwitch`; pure, `Tests/checks/away-rate`; pbxproj
  A091/F091) and `RemoteRoute` (a remote session's way in: a VPN, the internet, by address; pbxproj A092/F092),
  `ContentView` (connect screen with rows ending in
  `FullRate` (since 2026-12-23, docs/full-rate-plan.md: every animation and move of Sill's at the screen's full rate; one a window,
  `runsAtFullRate()`: the display link that asks, SwiftUI's own clock kept fast while something is animated, the watch of the fingers and what they scroll;
  `ScreenPace`, whether the screen runs fast now and at what; pbxproj A6B4/F6B4), `FullRatePolicy` (when it is asked, and `ClockWatch`, when SwiftUI's clock is started again; pure; A6B5/F6B5),
  `FullRateAnimation` (SwiftUI's curves and `withAnimation` declared under their own names, each watched; `Settling`, Settings' motion; `FastClock`, what has SwiftUI run at 120; `Moves`; A6B6/F6B6),
  `MoveCount` (DEBUG, the frames a second of each move, at the screen's foot while `DebugMode`, its switch in Settings under Stats for Nerds, is on; A6B7/F6B7), all in `Tests/checks/full-rate`,
  `FramePace` (how the picture's frames meet the screen, docs/frame-pace-plan.md: what Sill asks the screen for and for how
  long, `ask` for the stream, `full` for a touch, `Follow`, the screen after the pictures that arrive; the steps a flick coasts in; a pointer move's turn, `MovePace`; one second's count of what became of its frames, `Counts` and
  `Second`; why the Mac streams at fewer than the screen shows, `reason`; pure, `Tests/checks/frame-pace`; pbxproj
  A1000001000000120120A001/F001), `FrameCushion` (docs/frame-pacing-plan.md: `Grid`, the screen's refreshes; `Evenness`, those
  that repeated a frame and which of them the Mac skipped; Even Motion: `Cushion`, a refresh of its own for each frame, one held
  at most, `Lead`, how long before it a frame must have come, from this device's decoding time, and `EvenMotion`, the switch and its
  words; what times the decoding for iOS's layer is `DecodeTimer`, beside `MetalStreamRenderer`; pure, the same check; A004/F004), `FrameClock` (the display link beside the picture on the main run loop: the ask (`FramePace.Follow`)
  while frames or touches come, the ticks and the counts, one per `HEVCDisplayView`, found by window for a coast's steps;
  A002/F002), `FrameTest` (DEBUG, `-SillFrameTest`: what this device's own screen shows of 120 frames a second, no Mac and
  no network in it; A003/F003),
  `LatencyMath` (the two clocks, a run's pictures and taps as figures and words; pure, `Tests/checks/latency`; the Connection Test reads
  the Mac's clock by it; A006/F006), `PictureLook` (which picture iOS's layer shows at each refresh, and its brightness, for the
  latency test and the Connection Test; A0C7/F0C7), `ConnectionTester` (the device's run of a Connection Test, its last result, what
  the network queue hands it, this device's own link; A0C8/F0C8), `ConnectionTestPage` (its two pages in Settings; A0C9/F0C9), `LatencyTest` (DEBUG, `-SillLatency`: the test in a session, its hooks and its panel; A007/F007),
  `StreamClient+Viewport`, `ContentView` (connect screen with rows ending in
  Wired, Wi-Fi, Direct or Remote, the hint and Search Nearby, Add a Mac…, and
  a footer along the bottom, "Needs the free Sill app on your Mac." with links
  to the download, support and the privacy policy, which open in Safari (one
  line while they fit, else the download link over the other two, as wide as
  the column); the column stays where it would be without the footer
  (centred; in the top half on the Duo's 710×1000, the footer still along the
  bottom; at the top while a field has the keyboard), rises only to keep 24 pt
  clear of the footer, never closer than 16 pt to the top, and scrolls above
  it, 16 pt from the top, when even that does not fit (a 12 pt fade, then
  12 pt clear, both inside the gap); one scroll view
  whatever the fit (`ColumnOverFooter`, measuring a hidden copy of the
  footer), so a fit that changes never builds the card anew (its fields, the
  camera); in the footer, at its trailing edge on a line it already has wherever
  it fits there, this app's version (`VersionLine`; docs/version-label-plan.md);
  + DEBUG harness, and `InputScript`, `-SillInputScript`'s steps),
  `SillLinks`
  (the site's addresses, written once; getsill.app is live since 2026-09-25;
  and the App Store address for a Mac's update notice, the App Store Connect
  record's since PR #27),
  `HarnessDevice` (DEBUG, 2026-12-22: what the harness has for `-SillLayout device`, the mock in the simulator's own
  window: `MockVirtualDesktop`, `HarnessDesktop`, and `HarnessDo`, harness-photos' `--then=S:do=…`; pbxproj AD2201/FD2201),
  `SmallTrackpadMock` (DEBUG, 2026-12-22: the three mockups of a Small Trackpad on the Duo open flat, `-SillSmallTrackpad
  under|beside|corner`; pbxproj AD2203/FD2203),
  `MockCatalog` (harness data and the settings cases; the Virtual Desktop's `vdesk…`, `vdeskappsoff`), `HostSettingsLedger`
  (the Mac's settings with this device's unanswered picks, nine fields, the Virtual Desktop's and Open Apps on the Virtual
  Desktop's only on a session the Mac says is paired, rule 11; `opensAppsOnVirtualDesktop`, whether the Apps list opens an app
  on the Mac's Virtual Desktop now; pure logic, checked with swiftc), `HostSettingsPanel` (Settings, a whole-screen pane over the
  stream screen on every device (2026-11-18, docs/settings-pane-plan.md):
  the pinned header with the Mac's name, the readout and route line, the away
  line and Done, then the Mac's part (`macPart`: the callouts, the link's callout
  and its button, the slow-link callout for older Macs, its groups (the Virtual
  Desktop's switch after Virtual Display's, Open Apps on the Virtual Desktop under it, from VirtualDesktopWords), Away from
  home, the footnote) and this device's part (`devicePart`: This iPad's group,
  Take the Tour with What's New under it, its last line this app's version, `VersionLine`), placed by
  `SettingsPane.Layout`: in one column both in one scroll view with Disconnect
  under them (right under the rows where they all fit, else pinned at the
  foot), and in the iPhone Duo's book pose each in a scroll view of its own
  with Disconnect under the Mac's; each scroll view across its page, the
  whole screen in one column, out to the screen's edges through the safe area
  beside it (which the pager takes once, `ignoresSafeArea`; every width inside
  is said), the header, the rows and Disconnect in their
  column inside it (`inColumn`; the rows that scroll by their scroll view's
  content margins), so a drag anywhere scrolls; DEBUG
  `-SillSettingsScrollArea 1` outlines them; their edges the pane's own
  12 pt fade (`ScrollEdgeFade`), iOS 26's scroll edge effect kept off them
  (`SystemEdgeEffect`; DEBUG `-SillSettingsSystemEdge 1` leaves it on); a feature's group
  goes into the part whose it is; since 2026-12-21 the first screen holds Quality, Resolution, Frame Rate and Full
  Screen, then More Settings, a card of twelve menus, each opening its page in the pane with "‹ Settings" back,
  the version and Disconnect: what each screen holds is `SettingsMenus`', each group of rows its own getter behind
  its own `AnyView` (`rowView`), `SettingsBackSwipe` (a file of its own since 2026-12-25, with its pan, `SettingsBackPan`; pbxproj A7C7/F7C7) the swipe in
  from the leading edge back a page, `SettingsBackDrag` which stroke is one and when it goes back (pure, on
  FullScreenPolicy's `EdgeSwipe` and `EdgeReveal`; `Tests/checks/settings-menus`; pbxproj A7C6/F7C6),
  `MenuRow` a menu's row), `SettingsPager` (since 2026-12-22 what draws Settings' first screen with a menu's page over
  its own `AnyView` (`rowView`), `SettingsBackSwipe` the swipe in from the leading edge back to the first screen,
  `MenuRow` a menu's row; since 2026-12-25 every single setting's row is a getter of its own, `control`, drawn by its menu's
  group, `one`, and by Favorites alike, with its name, choices, value and notes in words for a search, `entry` and `state`),
  `SettingsFavorites` (Settings' Favorites, Noah 2026-12-25: `SettingsMenus.Setting`, every single setting by a name that never
  changes, and which have a row here; the list, this device's own, never sent; the sums of a row carried to another place,
  `FavoriteDrag`; the words; pure, `Tests/checks/settings-favorites`; pbxproj A7C2/F7C2), `SettingsFavoritesView`
  (`FavoritesSection`, the list under Full Screen with Edit and Add a Favorite, its handle `FavoriteGrip`; `FavoritePicker`, the menu
  they are added from; `KeyboardEdge` and `ClearOfKeyboard`, what stays above the keyboard
  under Settings; pbxproj A7C3/F7C3), `SettingsSearch` (finding a setting by typing: its name, its choices and everyday words, its
  menu's name, its notes; pure, `Tests/checks/settings-favorites`; pbxproj A7C4/F7C4), `SettingsSearchView` (`SettingsFound`, what
  the search over the list of menus finds, the settings' own rows under their menus' names; `SettingsSearchKept`, what was found
  last; `SettingsSearchField` and `MarkedText`, which the menu favorites are added from has too; `RowName`, a row's name with what
  was typed marked in it; pbxproj A7C5/F7C5), `SettingsPager` (since 2026-12-22 what draws Settings' first screen with a menu's page over
  it: the first screen stays, the page slides over it whole, nothing in either animated or measured by where it is, and
  comes back with a finger; `SettingsPlaceKeeper`, `SettingsScreen` and `SettingsMark`, where the rows are left through a
  turn, a fold and a closing; `SettingsPageHeader`, a page's header; `MovedWhole`, since 2026-12-23, how Settings, a page and the first screen under it
  are moved: as they are drawn, rows and ground as one, never as they are laid out; `AnyTransition.lettingGo`, since 2026-12-24, for
  everything in the app that can be touched and leaves: no touch from then on; `Animation.settingsMove`;
  `SettingsRuler`, DEBUG `-SillSettingsRulers`; pbxproj A6B3/F6B3), `SettingsCovers` (in SettingsPager: tells StreamClient that
  Settings covers the stream screen, `underSettings`), `SettingsPlace` (its rules, pure:
  `SettingsMotion`, how far each screen stands aside and how dark, and how far two pages side by side have gone, `SettingsPlace` and `SettingsPlaceMemory`, a place told by a row and not
  by a distance, `SettingsStarts`, where each scroll view begins as Settings is opened again; `Tests/checks/settings-look`; pbxproj A6B1/F6B1),
  `SettingsBook` (since 2026-12-25, Settings on two pages side by side, which slide on as menus open: the Duo half open like a book
  or flat on its side, an iPad on its side; `Turned`, the slide; `OpenRow`, the row whose page is open beside it; read by
  `Tests/checks/settings-look`; pbxproj A7C1/F7C1), `SettingsLook` (the four looks of the first screen,
  `standard` the one Sill has, three offered to Noah on 2026-12-22: its footnotes, its menus' cards and the words under
  their names; pure, `Tests/checks/settings-look`; pbxproj A6B2/F6B2), `SettingsHarness` (DEBUG `-SillSettingsGo`: Settings' moves at
  set times for photos; pbxproj A6B0/F6B0), `SettingsMenus` (Settings' first screen and its menus: every group of rows, `Row`, on
  exactly one page or the first screen, each page's order, which menus show here, `Here`, their summaries, the two
  parts of a screen and how they go around the fold, the pages side by side, `Leaf` and `leaves`, where each `-SillSettingsScroll` key and `-SillSettingsPage`
  open; pure, `Tests/checks/settings-menus`; pbxproj A5ED/F5ED), `SettingsPane` (where the pane's two parts
  go: two pages side by side on a screen wider than tall and at least 800 by 560 pt
  (`sideBySide`; Noah, 2026-12-25), around the book pose's fold or each half the screen, `turn` and `stands` how they
  move on; else one column (Noah, 2026-11-23), the Duo's laptop pose among them (Noah, 2026-12-25), each part's scroll view across its
  page out to the screen's edges (`macScroll`, `deviceScroll`, `page(_:)`: the
  whole screen in one column, the side strips of the safe area included), nothing
  on the book pose's fold, right to left mirrored, the room under Disconnect, the home
  indicator's (`footBottom`), iOS's own scroll edge effect off every edge of
  each scroll view (`systemEdgeEffectHidden`, `Edges`), where the card a tapped badge opens goes (`note`); and `Close`, what each way of closing it
  brings; pure, `Tests/checks/settings-pane`; pbxproj A5E1/F5E1), `SettingsFold` (since 2026-12-28, where Settings' one list comes
  to rest with the half-open Duo's fold across it: between two rows, at most half a row further; pure,
  `Tests/checks/settings-fold`; pbxproj A7D8/F7D8) and `SettingsFoldRest` (the scroll view's question as a finger lifts,
  `FoldMark`, a row saying where it is, asked only with a fold across the list; pbxproj A7D9/F7D9), `AwayCopy` (every
  string of away from home and the link on the device, which callout shows (60 fps first where High Frame Rate
  Away made the stream fast),
  and `LinkLine`, the stream screen's line over time; pure,
  `Tests/checks/away-copy`; pbxproj A801/F801). Remote access: `DeviceQuantumIdentity` (this device's
  ML-DSA-65 key in its Keychain, AFFE/FFFE) and `StreamClient+QuantumIdentity` (its proof on each connection and its verdict on the
  Mac's, AFFD/FFFD), `DeviceIdentity`
  (the device key in the Keychain, carrying out `DeviceKeyPolicy`),
  `Names` (pure: `CustomDeviceName`, this device's own name, #199's `Sill.customDeviceName`, sent only on a
  session pinned to a saved Mac's key; and `MacTitles`, this device's names for its saved Macs,
  `Sill.macNicknames`, shown only on proven rows and pinned sessions; docs/names-plan.md, `Tests/checks/names`;
  pbxproj AD80/FD80),
  `SavedMacs` (pure; `homeTLS` and `revoked` for pairing at home; the VPN
  addresses a later list lacks, `remembering` and `remembered`, 90 days, four;
  with `DeviceKeyPolicy`, the device key's rules: when the launch clears the saved
  Macs, when a key is made, when a key made is used; `Tests/checks/remote-rules`'
  `launch.swift`, #140; and its `kind`, what kind of Mac it is, from its verified kind 18),
  `MacIcon` (the shape that stands for a Mac everywhere the app draws one: the connect screen's rows and tiles, Connection
  Test; Foundation alone; pure, `Tests/checks/mac-kind`; pbxproj A4C1/F4C1),
  `StoredList` (pure: a list this device keeps, with several of Sill's windows open: what one window stores
  every other has at once, so no window's older copy is stored over it; the saved Macs, their groups, names and
  favorites and the Macs with Direct Wireless go through it, `SavedLists` in `StreamClient+Remote`;
  `Tests/checks/stored-list`; pbxproj A712/F712),
  `RemoteDialPolicy` (pure: the dial order, a remembered address's second group,
  what a failure means, `failed`, and `RemoteCopy`'s words), `RemoteConnector`,
  `DialReport` (which way each address of a remote dial went, a VPN's tunnel or this device's own networks,
  how it ended and how long it took, #525: the line under a dial that failed, and Copy's whole report, which
  names no Mac and no address; pure, `Tests/checks/dial-report`; pbxproj A525/F525), `StreamClient+Remote`
  (pairing, remote dials, the reconnect order, links), `StreamClient+Home`
  (pairing at home: `DeviceTLS`, the one TLS builder for every connection to
  a Mac, the session gate at the first window list, the ask, the cable's
  proof-less ok, the proofs sent to a row, how a session at home ends;
  pbxproj A601/F601), `AddMacCard` (the card, the fields, `EscapeKey`; the
  home card for a row), `AddressCard` (a saved Mac's Add an Address card: an
  address onto its record without pairing again, `SavedMacs.addingTyped`;
  pbxproj A0FE/F0FE), `CodeScanner` (VisionKit),
  `PairingOverlay` (Pair This iPad…), `GoodbyePolicy` (the words and the
  reconnect after a session ends, a Mac's notice included; pure, checked with
  swiftc). The Mac's menus (docs/menu-bar-plan.md §7): `MacMenuState` (one
  connection's view: the top level, the menus asked for and the choices sent,
  each opened menu's completion settled exactly once, the rows and sections;
  pure, `Tests/checks/menu-state`), `MacMenuElements` (the one builder of
  `UIMenuElement`s for the iPad's bar and the button: uncached deferred
  elements, `UIAction` leaves with the Mac's shortcut as the subtitle, never a
  `UIKeyCommand` or `UICommand`), `SillAppDelegate` (`SillApp`'s
  `@UIApplicationDelegateAdaptor`; which ways up Sill takes, each window's `SillSceneDelegate`, and `buildMenu(with:)`, which first takes iPadOS's Find menu out,
  `ForwardedKeys.menusTakenOut`) with `MacMenuBar`
  (where the Mac's menus go in the iPadOS 26 bar, once per build, every
  anchor looked up first), `MacMenuHub` (whose session the bar shows: the
  app's one window's while exactly one window scene is connected, none with
  two or more; from each scene's `WindowSessionObserver`; asks for a rebuild)
  and `MacMenuButton` (the bars' Menus button: the bar's look, and
  `MacMenuTrigger`'s clear UIButton with the pull-down over it).
  `PointerPresence` (the rules of the one pointer sprite: the Mac's
  arrow while the Mac or another device moved it last, this device's own only
  for the portrait trackpad; a kind 26's freshness; the network queue's feed
  with a hand-over's carry-over; the key row keeping what shows; the portrait
  pad's cursor; `TouchMode` (Touch Mode, #178: Direct Touch or the whole picture as
  the Mac's trackpad, `Sill.touchMode`, never sent; the pad's arrow in every layout
  in Trackpad mode, `showsPointer`; who takes what lands on the picture there,
  `taker`: a finger the pad, the Pencil, a connected trackpad's clicks, hover and
  scrolls and a pinch the picture; offered on an iPhone and an iPad, never on a Mac,
  `offered`; the row's badge by the mode chosen, `badge`, drawn by HostSettingsPanel.swift's `TouchModeBadge`, and what a tap on it says, `why`, in its `BadgeCard`; Hold, Then Drag and Follow the Pointer Direct Touch's, dimmed in Trackpad
  mode, `directTouchRowsAct`; Settings' words); `TrackpadSpeed` (Trackpad Speed, #86:
  how far the pointer moves for a stroke on the pad, `Sill.trackpadSpeed`, never sent; since
  2026-12-22 a slider from 0.5× to 1.8× in tenths, 1.0×, the default, in its middle and the pad's 1.25 frames a stroke,
  the five steps' stored words at their places; `step`, the pad's whole rule before Follow the Pointer's zoom; its row in
  Settings `TrackpadSpeedRow.swift`, pbxproj A942/F942); pure,
  `Tests/checks/pointer-presence`; pbxproj A301/F301),
  `TrackpadGestures` (which stroke on the glass goes silent and which arms,
  the gesture decided as one of its three fingers lifts, and whether it goes
  to the Mac; pure, `Tests/checks/gestures`; pbxproj A701/F701), `FunctionKey` (F1 to F12
  on Sill's own keys, FunctionKeys.swift, issue #297: each one's icon, words, F key and `SpecialKey`; what a tap and a
  hold press, `presses`, by Standard Function Keys, `Sill.standardFunctionKeys`, and by whether the Mac takes the icons;
  `FunctionCaps`, the caps under fingers: a tap at its lift, a hold after half a second, down until the finger leaves;
  pure, `Tests/checks/function-keys`; pbxproj A297/F297) and `FunctionCapFace` (its cap, the icon over the F number;
  pbxproj A297A/F297F), `TouchHold` (the
  picture's touch and hold in Direct Touch, issue #178, PR #292: with this
  device's Hold, Then Drag on, `Sill.holdThenDrag`, on unless turned off (Noah,
  2026-11-20), never sent, a right click at the lift, or a drag with the left
  button from where it was pressed once it moves past 8 pt, a cancel letting the
  button up; off, a right click at once, as before; the switch's words; pure,
  `Tests/checks/touch-hold`;
  InputOverlay's long press feeds it, `StreamClient.holdThenDragOn` as each hold
  begins; Settings' row after Touch Mode, dimmed in Trackpad mode; pbxproj A178/F178) and, in
  InputOverlay.swift, `StrokeObserver` (the recognizer on both surfaces that
  feeds it every direct touch and takes none). The clipboard:
  `StreamClient+Clipboard` (the subscription at the first window list that
  says `clipboard` and on a move's new connection, saying `accepts` 2 with
  Include Images on, `stop` when the switch goes off, the Mac's text or image
  (decoded off the main thread) written `.localOnly` for 10 minutes, the chip's
  look when Sill becomes active and its time while it shows, Paste's send and its
  receipt, a ping whose pong says the Mac read it; pbxproj AC64/FC64) and `ClipboardChip`
  (the chip and `ClipboardPasteButton`, the system's Paste control, an image
  fitted to 8 MB, 2 MB away; AD64/FD64); StreamScreen places the chip, the
  Settings panel's This iPad group has Share Clipboard, Paste on ‹Mac› Right
  Away, Include Images (`Sill.clipboardImages`) and Paste on ‹Mac›. Files and photos, the
  device's sending (docs/files-plan.md §8): `DeviceFiles` (the session's one
  outgoing transfer on `sill.files`: the sources' sizes read off its queue
  under NSFileCoordinator, the offer, parts of 64 KiB read in place and
  hashed, within FileFlow's window, through SessionLink's `sendFile`; a
  transfer belongs to the connection it was offered on; Foundation, Network
  and CryptoKit only, checked against the Mac's own FileHub on loopback,
  `Tests/checks/device-files`; and the Sill Folder's device side, docs/files-sync-plan.md:
  Documents › Sill Folder listed while it syncs, the plan's steps, its sync offers both
  ways, removed files into Documents › Removed from Sill Folder, `SyncStatus` for the
  rows, which StreamClient+Files shows under Sync the Sill Folder (`Sill.syncFolder`, off);
  pbxproj A188/F188), `FilesCopy+Device`
  (`DeviceFilesCopy`, the Files rows' words, which show and which are
  enabled, the chip's lines; `OutgoingFiles`, a transfer as the chip shows
  it, and `holdsMoves`; pure, `Tests/checks/files`; A189/F189),
  `StreamClient+Files` (the window list's `files` and kind 16's pairing to
  the rows, the sources to DeviceFiles, its snapshots to the chip, VoiceOver,
  the background task, auto-lock and the moves a transfer holds; a file
  shared into Sill and its question; A18A/F18A), `FilePickers` (the Files
  picker's URLs as sources, `PhotosPickerSheet`, PHPicker's originals copied
  into the outbox; A18B/F18B) and `FileChip` (the chip over the stream, in
  the clipboard chip's corner, which waits while it shows, and a transfer from
  the Mac: its question, Get Files waiting, the end with Preview, Open and
  Save to Photos, and what the Sill Folder's sync did, SyncNotices; A18C/F18C), and `FilesOverStream` (Preview's Quick Look and
  Open's folder, the system's document picker started at From ‹Mac›, over the stream and outliving the chip;
  AF0E/FF0E). Files from the Mac (docs/files-plan.md §8.4): the hello
  says `files` 1; `DeviceFiles`' incoming side (asked about, or taken at once
  for this device's own pick; parts written as they come and acknowledged)
  and `DeviceInbox` (in DeviceFiles.swift: staging, the checks, 0644,
  protection, the move into place; no stat-family call),
  `SillDocuments` (the one owner of Documents: From ‹Mac›, the staging folder
  in Library/Application Support/Sill/Incoming, the share sheet's Inbox;
  A18D/F18D) and `PhotoSaver` (Save to Photos, add-only access; A18E/F18E).
  The Settings panel's This ‹device› group has Send Files and Send Photos
  before the clipboard's rows, and, where the Mac gives files, Get Files
  from ‹Mac›…, Ask Before Receiving Files and Save Photos and Videos to
  Photos; both Info.plists declare one document type (`public.item`,
  Alternate), open documents in place, share Documents in the Files app
  (UIFileSharingEnabled) and ask for add-only Photos access. Native Touch: `NativeTouchStroke` (pure: a stroke's fingers as
  kind 57 says them, and when they go; `Tests/checks/native-touch`), Touch Mode's third choice (`TouchMode.native`,
  PointerPresence.swift), listed after Direct Touch and before Trackpad, only with a Mac that says it has it; Direct Touch, the first, until one is chosen. Game controllers (docs/game-controller-plan.md §6):
  `GamepadPolicy` (pure: when states go, the coalescer with its taps, 1 ms spacing and 250 ms heartbeat, nothing pressed
  while nothing went, a refused message owed again; the list the Mac is owed, `ListLedger`; all controllers as
  one, `Combiner`, `union` and `list` (Combine Controllers); Settings' Connected Controllers, `rows`; the
  paddles from a grip's extra buttons, the live readout, the rows' words; `Tests/checks/gamepad`),
  `StreamClient+Gamepad` (`PadReader`: every controller, Bluetooth or wired, read once for every window, report by report
  from GameController's buffered input on `sill.pad`; `GamepadLink`, a window's: those reports
  and the touch controller's states, sent through
  `SessionLink.sendPad`, never kept behind a fence, and the list, tried again until a move's fence is down; `PadReadings`, the live lines for Settings; the switch
  `Sill.gameController`, off, and `Sill.combineControllers`, off), `TouchPadLayout` (pure: the touch controller's arrangement A at the largest scale that
  fits an area, upright or on its side (`Style`, `Side`), `Placement` (where it goes upright and that the
  trackpad takes no touches while it is on), View and Menu out of the middle for the trackpad (`cleared`), which control or the trackpad a touch takes, the sticks, the D-pad's eight ways and what lights for each (`dpadLight`), L3 and R3 beside their sticks, and the fingers' tracker; `Tests/checks/gamepad`),
  `TouchPadRoom` (pure: where the touch controller stands on every screen, the same in and out of Full Screen, what it
  keeps clear of there, from edge to edge on the Duo's cover but for the camera, how much an iPad's small window gives it, whether the picture takes touches beside it (`pictureTakesTouches`: upright yes, on its side and in Full Screen no), and where the line that says why no game has it goes; `Tests/checks/gamepad`),
  `TouchPadTrackpad` (pure: the outline of the trackpad in the controller's middle, one trapezoid above the sticks and away from
  every control, and when its pane of glass is drawn, from the fingers and the clock (`Pane`); the switch `Sill.touchControllerTrackpad`, on; `Scripts/trackpad-mockup/build.sh` draws it on every device;
  `Tests/checks/gamepad`) and
  `TouchPadView` (`TouchPadLayer`, which StreamScreen draws over its layouts, `PictureTouchSink` over the picture while it lies over it (`PictureTouchGate`),
  `TouchPadView` its UIKit view, with a `TrackpadSurface` for its trackpad and `TouchPadPane`, that trackpad's pane (the system's Liquid Glass
  in the pad's shape from iOS 26 on, drawn before, and the light that spreads through it and follows the finger); the switch `Sill.touchController`, off; docs/game-controller-plan.md §10). The Apple Pencil as a pen
  (docs/pencil-pressure-plan.md §5): `PenStrokes` (whether a stroke goes to the
  Mac as a pen's, kind 45, or the mouse's, kind 8, fixed as the tip lands: this
  device's switch `Sill.pencilPressure` and the Mac's `pencil`; a touch's force
  and angles as the wire's samples, every reading of a callback in messages of
  32 at most, each with its time since the stroke's down (`strokeBegan`); the
  leave, only when a Pencil that can hover is neither touching
  nor hovering 0.1 s later; `Palm`, the finger strokes that say nothing while
  the tip is on the glass, to their end, and for 0.5 s after it lifts;
  `PenSmoothing`, Smooth Pencil Lines' 1€ filter, #381's with its numbers, over a
  pen stroke's moves only; `PencilSettings`, this iPad's four switches (Pencil
  Pressure and Tilt `Sill.pencilPressure`, off unless turned on; under it, while
  it is on and the Mac takes a pen, Ignore Fingers While Drawing
  `Sill.pencilIgnoreFingers` (on), Smooth Pencil Lines `Sill.pencilSmoothing` and
  Brush Outline While Hovering `Sill.pencilBrushOutline` (off), each only for a
  pen's stroke or hover), their rows and words; pure,
  `Tests/checks/pen` with the host's PenTablet; pbxproj A045/F045).
  InputOverlayView feeds it its Pencil touches (every coalesced reading) and
  hover and sends what it says through `PenLink` (`StreamClient.penLink`:
  `sendPen`, which counts as input and sends a hover as pointer moves go, the
  newest only; `pencilTouching` and `fingersSilent`, the palm rule shared with
  the portrait trackpad under the picture, where the hand rests, while Ignore
  Fingers While Drawing is on; `settings`, the four switches); a palm's
  taps, long presses, scrolls and gestures are dropped on both surfaces (never
  the trackpad's press-and-hold drag, whose button must come up).
  `SessionLink` counts kind 45 as input, as the Mac does. The
  first-time setup (docs/first-run-setup-plan.md), an app's own questions to a new person before any Mac:
  `SetupPolicy` (who sees it, by what Sill has stored, `Sill.setup`; put off by a pairing code and at which opening it comes then; the
  pages; `SetupFinds`, what Find your Mac says; `SetupPicks`, where each starts;
  `SetupRun`, what Continue stores, what Not Now takes back, where each button goes), `SetupCopy` (every sentence),
  `SetupLayout` (where the page goes on every screen, the Duo's fold and the camera's column clear, how much it says to fit without scrolling, the buttons whole at the
  bottom), `SetupDevice` (which device the pictures draw, the one in the hand; what it looks like with Sill on it, where it
  stands; `SetupCamera`, the camera page's two devices and its closer view) and `DeviceBody` (each device's own body, the iPhone Duo's among them, which
  every picture of a Duo draws: square and with the hinge's spine on one side when closed, round on the other; open, half open,
  either way round), all pure, `Tests/checks/setup`; `SetupScreen`
  (`SetupMemory`, decided at launch, or as Sill comes back where it was put off, and holding the search for a Mac until the setup lets go; the page, its cards,
  buttons and motion; `SetupGlyph`; DEBUG `SetupHarness`), `SetupPicture` (`SetupArt`, the live pictures as Core Animation
  layers that play twice and end; `SetupHue`, each page's colours; `SetupGround`, the colour behind it) and
  `SetupCameraPicture` (the camera page's picture: the app's own styles, `CameraCornerPicture`, on Sill's screen drawn small,
  `SetupSillScreen`).
  ContentView shows it where the connect screen goes, StreamScreen over the stream for Settings' Set Up Sill Again.
  `StreamClient+Setup` takes the Desktop page's answer to each Mac once (SetupCarry), holds the first ask for the Desktop until it
  has gone out, and has the notice where a Mac kept its own (`SetupKeptCard`, in SetupScreen.swift), and says whether anything is going on that a setup put off may not
  cover, and which Macs are found. The
  first-run tour: `TourPolicy` (the basics' steps and targets per layout, the
  halves, a phone's rows and sideways, and What's New, one card owed apart from
  them, `whatsNewRun`, `whatsNewRows`; when it shows by
  itself, what it remembers and the tour's version (`version`, 4 since 0.8;
  `basicsSince`, 2; `upgraded`: 0.6's and 0.7's memory keeps its basics and owes What's
  New, an older one or none shows the basics once more), what a session decided
  and the reconnect's, a rotation mid-run, the crease, where the card goes,
  whether its shadow would fall on what it points at (`shades`: then none),
  every word (`marked`: a sentence in one piece, its controls' names between **), with `TourFeatures`, what this Mac and this
  device have (`TourMac`, `TourKeyRow`, `TourLaptop`), Trackpad mode's picture card
  (`trackpadCardTitle`) and What's New's five for 0.8; pure,
  Foundation and CoreGraphics, `Tests/checks/tour`) and
  `TourOverlay` (the dim with the lit cutout and its ring, the card placed by a
  Layout, Back beside Next, What's New's Open Settings where Skip would be, the targets'
  preference in the stream screen's named space `sill.screen`, `TourStore` for
  `Sill.tourSeen`, `Sill.tourSkipped` and `Sill.tourVersion` (the upgrade, in
  Release and under `-SillTourState saved` only), `TouchWatcher`, a recognizer
  on the window that counts every touch and takes none, and DEBUG `TourDebug`);
  StreamScreen runs it (targets, the rule's inputs, `tourFeatures`, the layer
  above the layouts and under the pairing overlay, Take the Tour and What's New
  from Settings' tour group), the bars report the Desktop button as the target
  `desktop`, and MacMenuButton reports the Menus button as the target `menus`. The
  Settings Tour (Noah, 2026-12-28), a tour over Settings itself, offered once to everyone at the top of Settings' first screen:
  `SettingsTourPolicy` (who is offered it, `Sill.settingsTour`; its cards on this device and Mac, `SettingsTourFacts`; what each
  lights, where the card stands, every word; pure, `Tests/checks/settings-tour`) and `SettingsTourOverlay` (`SettingsTourStore`,
  the offer, `SettingsTourMark`, which measures a lit row while a card shows, and the layer: TourOverlay's own dim and card);
  HostSettingsPanel runs it. `SetupSkips` (SetupPolicy.swift) keeps the setup's questions passed over, `Sill.setupSkipped`, for its
  last card. The
  connect screen's tiles and groups (issue #116, PR #117): `ConnectionList`
  (rows or tiles, `Sill.connectionStyle`, tiles by default since 2026-10-27
  (`defaultStyle`; a stored choice always wins); when a session's
  end keeps a picture, `takesPreview`: only with tiles, from the session's own
  window in front, for a saved Mac; the saved Mac a row stands for, `tileMac`:
  its tag's or record's, else the one it is taken for by name, so every row
  of one Mac (Wired, Wi-Fi, Direct, Remote) shows its one picture and is listed
  under its group; what a launch or a change of style does,
  `previewPlan`: the list hides the pictures and keeps their files, tiles show
  them again, only the files of Macs no longer saved go; the picture's size,
  `previewPixels`, 640 pixels wide at most, and `looksBlack`;
  `keepsDecodedPicture`; whether Disconnect asks the Mac for a keyframe
  first, `freshPicture`, every Mac whatever version it says; group names,
  `Sill.macGroups`, and the sections' order; a superseded record's group; the
  pictures' file names; the tiles' places, `tileFrames`, a row's all as tall as
  its tallest, drawn by ContentView's `TileGrid`; pure, with KeyframeRecovery's spacing,
  `Tests/checks/connection-list`; pbxproj AF01/FF01). ConnectScreen draws them
  (the switch beside the title, the tiles, a saved Mac's Group menu and New
  Group…), StreamClient+Remote keeps them (`savePreview` with complete file
  protection in Library/Caches/SillPreviews, `syncPreviews` at launch and at a
  change of style; only Remove Preview Picture and Forget delete a Mac's),
  and StreamClient takes the picture: the session's last keyframe with its
  parameter sets (`lastKeyframe`, on the network queue, one frame, dropped at
  `tearDown`), decoded at the session's end by `KeyframePicture` (a
  VTDecompressionSession of its own, off the main thread, 1 s at most;
  pbxproj AF02/FF02), never a snapshot of the screen, which a device draws
  black where the video is; Disconnect waits up to 300 ms for a fresh keyframe
  first (kind 44, every Mac; one that skips it, Sill for Mac 0.5.1, costs that
  pause, its picture the keyframe kept).
  `AudioOutput` (its queue, SillAudio's `AudioDecoder` and `AudioPlayout`, and the
  engine; no video frame handed to its queue before the session's first format, the last 32 kept
  for the guard) and `StreamClient+Audio` (this device's mute, `soundMuted`, the Settings panel's
  Mute; `macHasSound`, whether it shows): pbxproj AA03–AA04, and AA05/DA01 for SillAudio's product
  (AA01 and AA02 were the decoder's and the playout's). The Settings panel (`HostSettingsPanel`)
  holds the sound's two switches: the Mac's group's Send Audio (for every device, with a "Beta"
  tag) and Mute right under it; the key row has Sound (SoundKey, 2026-12-27), and no bar a Sound button (Noah, 2026-10-27).
  This device's microphone as Sill Microphone on the Mac (docs/microphone-plan.md, the first part):
  `MicrophoneSender` (a capture buffer's 48 kHz mono frames in, kind 48's messages out: SillAudio's
  packetizer and its encoder, mono at 64 kbps, ten packets a message, the epoch and seq, each stamp the
  capture time on the wall clock; no AVFAudio; pbxproj A190/F190), `MicrophoneCapture` (its queue
  `sill.mic`: the tap's buffers copied off AVFAudio's tap thread, converted to 48 kHz if the route gives
  another rate, through the sender to the session's link; the test tone in the simulator, whose
  microphone is never opened, and in DEBUG with `-SillMicSource tone`; A191/F191; both checked on the
  Mac, `Tests/checks/mic-send`) and `StreamClient+Microphone` (A192/F192: `MicrophoneSwitch`, Share
  Microphone, the app's one switch, off at every launch, and the permission, asked only as it is turned
  on; `MicrophoneHub`, the window the microphone goes from; the glue that steps MicrophonePolicy's
  DeviceLink on every change and starts or stops the recording; an interruption's pause; and `microphoneHeard`,
  whether the Mac hears this window's microphone now) and `DeviceMicrophone` (the device's own
  rules beside MicrophonePolicy's: `Hold`, a call or an engine that would not start, and when it is tried again, since iOS
  need not say a call's end; `Restarts`, the voice engine started again at most five times in ten seconds, each after a longer wait for the
  route to settle, a start without sound counted as failed; `Report`, the device's line of each start in the Mac's log
  (`ClientStats.note`, 2026-12-25); `Starts`, the
  recording started at the Mac's word as often at most, then a minute's rest (2026-12-22); the auto-lock
  while it records and the row's sentence about it; pure, `Tests/checks/mic-device`; A912/F912). AudioOutput's
  engine runs in its voice mode while the window's microphone records (`setMicrophone`: voice
  processing, the tap on its input, other audio ducked as little as iOS allows), and `SharedSession`
  holds two needs, playing (`.playback`, mixing) and recording (`.playAndRecord`, `.voiceChat`, mixing,
  to the speaker, Bluetooth in call quality). `SessionLink.sendMicrophone` sends its packets only while
  no fence or hold stands and at most two are unsent, never queued, counted in the uplink ledger's own
  `microphone` lane, so a file's message waits behind them (`Tests/checks/fence`'s `microphone` mode). The Settings panel's Share Microphone row (with a "Beta" tag) follows the clipboard's, its
  words MicrophonePolicy's; Info.plist's `NSMicrophoneUsageDescription`, which release-ios.sh checks.
  Recording the stream (#284, docs/recording-plan.md; addhumal's #303 began it): `StreamRecorder`
  (pbxproj AE90/FE90, #303's) records the stream as it came, never re-encoded, into a movie per
  picture size in Documents/Sill Recordings, which Files shows as On My iPad › Sill › Sill Recordings
  (both Info.plists' `UIFileSharingEnabled` and `LSSupportsOpeningDocumentsInPlace`): taps on `sill.net`
  before the display (the pre-roll from "1", then every frame, parameter set and sound message, at most
  32 MB of frames queued), its own queue `sill.recorder` carrying out `RecordingTimeline`'s actions
  (AVAssetWriter, its own samples with deltas marked not sync, the Mac's sound through its own
  AudioDecoder to AAC at 160 kbps, fragments every 4 s, each picture held until the next gives its duration and the
  last until the part's end at the stop's time, the
  writer's status, the light's numbers and space once a second); AVFoundation, CoreMedia and
  AudioToolbox only, its folder, protection and free space from its caller, so the rig compiles it on
  the Mac. `StreamClient+Recording` (A287/F287): Start (space first), the count, the keyframe ask at
  "1" kept a second from every other kind 44 on the connection (`sendKeyframeRequest`,
  `lastKeyframeAskAt`) or the picture recovery's awaited, the light, "Starting…"'s asks and give-up,
  every ending (Stop, Cancel, the session's end in `tearDown`, the app or this window's scene to the
  background, the device's lock, space, the writer), the finish in a background task, the note
  (`recordingNote`, its own), `RecordingStatus` for the views, `recordingHoldsAwake` for
  DeviceIdleTimer; StreamClient's `handle` and `receiveAudio` hand each message to `recordingTap`, the
  kept keyframe carries its stamp and arrival, and `hostRecordings` is the Mac's
  `WindowList.recordings`; ClientStatsReporter sends `recording` from the light until the movie is
  closed. `RecordingLight` (A288/F288): the count and the light over both stream screens (Full Screen
  too), `RecordingNoteView` in the clipboard chip's corner and on the connect screen. The Settings
  panel: Start Recording (Cancel, Stop), Record Sound (`Sill.recordSound`, #303's key, on) and the
  footnote as This iPad's first rows, and Stop pinned under the header while it records (into the
  whole-screen pane's device part and header when draft #393 lands). DEBUG: `-SillRecording`,
  `-SillRecordingNote`, `-SillRecordingSpace`, `-SillRecordFor S`, `-SillSettingsScroll recording`.
  The recording's rules, pure (Foundation only) and checked together by `Tests/checks/recording`
  with mutants: `RecordingPolicy` (what is offered, the count and the keyframe ask, where the movie
  starts and the pre-roll, the picture's chain, parts and names, what ends it, space, the light, what
  the Mac is told, and every sentence in `Copy`; A284/F284), `RecordingClock` (the movie's timeline
  from the Mac's stamps: the floor, the anchor, the Mac clock's steps, the stop) with
  `RecordingTimeline` (the recorder's order of things: parts, the chain, the clock and the sound
  together, as actions StreamRecorder carries out; A285/F285) and `RecordedSound` (the movie's sound
  track from the Mac's packets: segments, joins, gaps, overlaps, silence; A286/F286) with
  `SoundDecoder` (the recorder's one decoder, the newest epoch's; #643, notlikki's #644).
  `SillDocuments` is the one owner of Documents, which Files shows (Sill Recordings,
  `completeUnlessOpen`; the files work adds its folder there): no other file of the app names the
  Documents directory, and `Tests/checks/recording` fails if one does (A289/F289).
  `Info-Debug.plist` is the Debug configuration's Info.plist: Info.plist's
  keys, with `_silltest._tcp` beside `_sill._tcp` for the harness's
  `-SillServiceType` (Release declares `_sill._tcp` alone), and `NSScreenCaptureUsageDescription`, the words iOS shows
  before the keyboard trap's video (`KeyboardTrapClip`; Release has neither the words nor the video).
  `PrivacyInfo.xcprivacy`, a resource of the target, is the privacy manifest:
  it declares UserDefaults (CA92.1), `systemUptime` (35F9.1) and the active
  keyboards (54BD.1: `UITextInputMode.activeInputModes`, which decides whether ⌃Space is
  iPadOS's keyboard switch or the Mac's, #138; found by release-ios.sh's check on 2026-10-29,
  which refuses an export App Store Connect would refuse, ITMS-91053) and the disk space (E174.1 and
  85F4.1: the recording's space rule, `SillDocuments.availableCapacity`, #284), and any new use of a
  required-reason API (file dates, disk space, `mach_absolute_time`) must add its category
  and reason there before the next upload. New files need their four pbxproj entries by hand.
  Swift 5 language mode.
- `docs/BRIEF.md` — product decisions, competition, scope, risks.
- `docs/steps/` — what each piece of work did: one file per branch, release or finding,
  `<date>-<branch>.md` (the date its work began), written by the branch that does the work and by
  nobody else (CLAUDE.md, "Steps"); `README.md` lists the ones that were this file's "Current step"
  until 2026-11-12, in their old order, frozen. `Scripts/steps.sh` makes this branch's (`new`), lists
  the newest (`list`) and finds one (`find 349`); `Scripts/migrate-notes.py` moves the notes of a
  branch opened before then out of CLAUDE.md, the checks' table and ci.yml once it merges main.
- `docs/PRIVATE-CALLS.md` — the calls of macOS's Apple does not publish that Sill for Mac looks up by name, and how to tell that one
  broke (`Tests/checks/private-calls`).
- `docs/DEVELOPMENT.md` — building, running and testing from source; the
  README's developer material until 2026-09-25, so a plan's "README" means a
  section there: the toolchain, make-app.sh, Sill.app's menu and Quality, the
  CLI's flags, the iOS project, Permissions (the TCC reset), settings from a
  device, Direct Wireless, pairing at home (the cable, Require pairing, older
  builds, starting over), remote access (setup, troubleshooting, reset), the
  test tools in brief (Build and run below has them all), measuring latency,
  troubleshooting (slow, frozen, the encoder), releasing, known limitations.
- `README.md` — the public front page: the site's lede, links to getsill.app
  and its download, support, privacy and terms pages, the App Store badge
  (live since 2026-10-10), requirements, how it works, tips, building from
  source in brief,
  contributing, the license. `LICENSE` — the Apache License 2.0.
  `design/screenshots/` — the README's screenshots: the App Store's iPad set at
  half size. Their raw URLs go to open-source app lists: keep the names. `ipad-3.jpg` ("Sharp and
  smooth", the settings panel) is out of the README and the App Store since 0.7.0, kept for its URL.
  `.github/FUNDING.yml` — the Sponsor button: GitHub Sponsors, Buy Me a
  Coffee and Ko-fi (since 2026-12-14). Tip links live there, in the
  README's Tips and on the site (its home page, contribute page and terms), never in the iOS app
  (its own Tip Jar goes through the App Store alone, docs/tip-jar-plan.md):
  a platform added to one is added to all of them. `SECURITY.md` — how to
  report a vulnerability (support@getsill.app, never a public issue) and what
  is in scope. `.github/ISSUE_TEMPLATE/` — issue forms: a bug report, an idea,
  a question, no blank issue. `.gitignore` also leaves out signing keys,
  profiles, keychains and design/reel/.
- `.github/workflows/` — GitHub Actions on the `xcode-27` runner (macOS 27
  with Xcode 27, a public preview; the only image with Xcode 27). `ci.yml`:
  pull requests and pushes to main that touch more than documents or the site
  (`design/` counts: `dmg-layout` reads its SVG), and by hand; a newer push to a pull request
  cancels its older commit's run, waiting or going, and nothing cancels a run of main
  (`repo-rules` holds both); five Macs side by side since 2026-12-28 (`check-shards`): `mac` (`swift build -c release`,
  the app bundle, and the CLI's paths that exit before the host starts: `--internet` alone, exit 2;
  `--print-reachability`), `checks` (three, `Tests/checks/run-all.sh --shard I/3`) and `ios` (the iOS app
  for the generic simulator, Debug and Release, arm64, `CODE_SIGNING_ALLOWED=NO`; with Xcode 27.1, its beta while
  the image has no 27.1 release), then `build`, "Build and check", green only when all of them passed; by hand
  with "mutants", each check's mutants in a job of its own (up to 120 minutes), the checks read
  from the folders by `Tests/checks/mutant-checks.py`, which stops the run on a list that is empty
  or leaves one out. A draft pull request is checked only when asked (marked ready, by hand, or the
  label `run-checks`): `draft.yml`, seconds of a Linux machine, puts a waiting commit status on its commits
  until then and starts `ci.yml` for the label (`ci.yml` then puts its result in that status), but not for a fork's (GitHub lets those only read); its token
  may write, so it fetches nothing of the pull request's (`repo-rules` holds all of it). `release.yml`: a
  pushed tag `v*`, or by hand with one; verify only (the tag, the checks,
  `make-app.sh` signed ad hoc, zipped, and `make-dmg.sh`'s image of it, ad hoc
  too, as two artifacts) unless the repository
  variable `SILL_SIGN_IN_CI` is `true`, then, in the environment `release`
  (only `v*` tags, Noah its required reviewer; its first step names a missing
  secret and refuses a run by hand not started from its tag; it checks out
  the run's own commit, `github.sha`, and stops when the tag no longer names
  it), the Developer
  ID .p12 into a temporary keychain, the notary key stored as a profile in it, the Developer ID
  profile decoded from `SILL_PROVISION_PROFILE` into
  `Packaging/embedded.provisionprofile` (since the nightlies), `release.sh
  --publish`, the published zip kept as the artifact `sill-zip-<tag>` for 30 days
  (`sign-update.sh --run`), Apple's notary logs kept as an artifact (`include-hidden-files:
  true`: upload-artifact skips whatever is under a folder whose name starts
  with a dot, `.build` included), and the keychain deleted in an always()
  step. Secrets,
  variables, rotation and costs: docs/release-checklist.md, "Releasing from
  GitHub Actions". `testflight.yml`: by hand from main only (the environment
  `nightly`); `release-ios.sh
  --unsigned` without an App Store Connect key, `--sign-at-export` with one
  (the secrets `SILL_TESTFLIGHT_KEY_ID`, `SILL_TESTFLIGHT_ISSUER_ID`,
  `SILL_TESTFLIGHT_KEY_P8`, an Admin key: cloud signing, no certificate or
  profile stored), and `--upload` too when the variable `SILL_TESTFLIGHT_IN_CI`
  is `true` and the commit is on main's first-parent line (another branch's
  count can be a later nightly's), the build number the commit count
  (`--build-number`); the .ipa is
  the artifact for 14 days (docs/release-checklist.md, "TestFlight from GitHub
  Actions"). `nightly.yml`: 09:17 UTC while the variable `SILL_NIGHTLY` is
  `true`, and by hand (`verify_only`); decide (the skip rule against the
  pre-release's sha, the date, the build number, the notes once), Sill for Mac
  (`release.sh --nightly --publish` with `SILL_SIGN_IN_CI`, else ad hoc
  artifacts), Sill for iPhone and iPad (`release-ios.sh --build-number`, the
  upload with `SILL_TESTFLIGHT_IN_CI`, then `asc.swift distribute`: every
  internal group, the public beta group only while `SILL_NIGHTLY_PUBLIC_BETA` is
  `true`, the night's notes replacing What to Test only on a build that run
  uploaded, `--replace-whats-new` after the upload step's `uploaded=true`), and the nightly
  signed for Use nightly builds (`Scripts/sign-nightly.sh`: `Sill-nightly.zip` and its
  manifest on the pre-release, only with the secret `SILL_NIGHTLY_UPDATE_KEY` and a
  nightly key compiled in; green without them); only main builds: both jobs run in the environment `nightly` (only
  main, no reviewer), which holds the nine secrets, none of them a repository
  secret (docs/release-checklist.md, "Nightlies", "Secrets and variables").
  `.github/actions/select-xcode` —
  selects the newest Xcode of the `version` asked for (27; CI's build 27.1)
  whose folder is not a beta and prints `xcodebuild -version`; with
  `allow-beta: 'true'` (CI's build alone, never a build for App Store
  Connect), a version with no release yet takes its newest release candidate
  or beta; without one, CI warns and takes the newest Xcode there and a
  release (`fallback: false`) fails (CI only: it runs `sudo xcode-select`). The runner's `bash` is 3.2: try `run:`
  steps with `/bin/bash`. Actions are pinned by commit hash.
- `Tests/checks/` — the pure checks, a folder each, which says what it checks and what it compiles in
  its own `README.md`: `main.swift`, `run.sh` (compiles the app's files it names with swiftc into
  `.build/checks/<name>/` and runs; `--mutants` runs `mutants.py`, passing only when every mutant is
  caught), and `build.sh` where a check compiles a module (StreamProtocol's sources with `import
  StreamProtocol` stripped), or a `module.txt` naming the files `module.py` compiles as one module.
  `module.py` gives each run of such a check a scratch folder (`SILL_CHECK_SCRATCH`,
  `.build/checks/<name>/scratch-<pid>`) and removes it however the run ends (a crash, its 300 s limit, a
  signal), and at the next run any such folder whose process is gone; a check that writes files writes
  only there (file-store, file-hub, device-files). `list.sh` prints every check with what it checks (no table is kept by hand); `run-all.sh
  [--mutants] [-v] [name…]` runs them and exits with the number that failed (a folder whose `run.sh`
  is not executable fails), `--shard I/N` a part of them (`shards.py`, by the times in `shard-seconds.tsv`: a new check needs no line there); `common.sh` is sourced by each `run.sh`; `mutants_once.py` (every `--mutants` run goes
  through it) compiles the mutants that can be a switch in one build, chosen by `SILL_CHECK_MUTANT` as it starts, and
  leaves the others and every verdict to the check's own `mutants.py`, `swift_bodies.py` finds the places in Swift source
  that can hold a switch, and `mutants-once` checks both, with a toy check run both ways; `mutant-checks.py` gives CI the
  checks with mutants, read from the folders; `repo-rules` fails a check folder without its
  README.md, a static mutants list in ci.yml, and a step entry written back into CLAUDE.md;
  `harness-lists` type-checks every harness outside this folder that compiles the apps' files from a
  list kept by hand (`check.py`'s `HARNESSES`; a new one is added there), through its own script;
  `HISTORY.md` is the old README with its table, frozen. A change to a checked file updates its
  check (and a mutant's pattern) in the same commit.
- `Tests/checks/wire-registry/` — the wire's registry and its check (2026-12-26): `registry.tsv`, one line for every kind
  number (those held for work named there too), every field of every Codable type in `Sources/StreamProtocol`, every case of an
  enum a peer decodes, every generation number and every key the two apps keep in UserDefaults, each with its owner, the
  release it first shipped in and what an older peer does with it; `check.py` (Python, compiles nothing) reads the source as
  text and fails what has no line, a number or a name taken twice, a field retyped or renamed, a required field added to a
  message that shipped, a later case without its gate and a stored key dropped; `run.sh --lines` prints the lines a change
  needs; `mutants.py` changes the source and the registry in memory. A new kind, field, case, generation or stored key adds
  its line there first, in the same pull request (docs/COMPATIBILITY.md, "The registry").
- `Tests/checks/wire-floor/` — the first public build's readers against everything this build can say (2026-12-26):
  `floor.swift`, Sill 0.3.0's Codable types exactly as the tag v0.3.0 has them, frozen and never edited; `main.swift` gives
  them each message that build had as this build writes it with every registered field set at once, and gives this build
  the messages of 0.3.0, then the enums 0.3.0 decoded, case by case. The samples are made from the registry
  (`wire-registry/check.py --samples`), so a new field is in them from the day it has its line.
- `Tests/update-harness/` — Update Now's mechanism end to end (docs/one-click-update-plan.md
  §11, G2): `run.sh` compiles UpdateInstaller and the pure update files with `main.swift`,
  makes ad hoc test apps (`me.saffer.sill.updater-test`) and their zips (ditto's, and
  `make-zip.py`'s hostile kinds), starts `server.py` (a stand-in for GitHub on 127.0.0.1),
  and checks the installs and every refusal (the installed copy's tree unchanged), the
  requests, the launch check, where an app runs (a disk image too) and the staging; with
  the genuine v0.6.1 zip in `.build/updater-scratch`, `Trust.release`'s every rule with
  the harness's own key; a nightly feed; the watcher on scratch copies. `sign-test.sh` runs
  `Scripts/sign-update.sh` and `Scripts/sign-nightly.sh` against a stand-in `gh` with
  throwaway keys in files. Local only (not CI): no /Applications, no keychain, no launch.
- `Tests/touchrig/` — the touch rig (docs/trackpad-gestures-plan.md §9.2): the
  real `TrackpadView.swift` and `InputOverlay.swift` in a scratch simulator
  app, driven with synthesized touches (`TouchSynth`, private UIKit calls, test
  only, never in the app), every event logged; `run.sh [--rev REV] [--switch
  off] NAME` builds and runs it on a simulator of its own
  (`SILL_TOUCHRIG_SIM`; `RIG_ONLY=hold` the picture's touch and hold alone, #178,
  with Hold, Then Drag on as on a fresh install, #292, and `RIG_HOLD=off` off in
  any run; the log's `RIG hold:` line says which, and compare.py judges the
  picture's holds that move only between logs that agree on it), `compare.py` judges a run against the surfaces
  before, and a stroke made right after a gesture against the same stroke
  made fresh; `compare.py --all` every stroke against main's, and, where the
  sources have full screen's RevealEdgePan (on the rig's window),
  `compare.py --edge` its strokes at the left edge (`RIG_ONLY=edge`): the
  controls shown, every stroke main's exactly; hidden, a swipe in from the
  band brings them and sends nothing, anything else goes on whole and in order
  (`RIG_ONLY=reveal RIG_ORIENT=landscape`: the hidden strokes with the scene
  on its side, on an iPhone-idiom simulator); `RIG_ONLY=pad` and `compare.py --pad
  NEW.log`: Trackpad mode's pad laid over the picture (#178) at the left edge, the
  swipe in listening and not: a swipe in sends nothing, every other stroke what it
  sends unheld (its pointer's travel too), the pad still answers after a stroke the
  swipe in held, and nothing reaches the picture under it; `RIG_TRACE=1` logs every
  recognizer's state (and the swipe in's trace). It compiles StreamProtocol
  whole, and DuoPosture.swift and PinchRouting.swift, as the surfaces need.
- `Tests/duorig/` — TEST ONLY, private interfaces, simulator only: folds and
  turns the iPhone Duo simulator with Device Hub's own events (usage page
  0xFF61, usage 0x5B, an IOCFSerialize dictionary from
  `com.apple.Virtualization.VirtualMachines`), posted from a virtual HID
  service inside the simulator (`xcrun simctl spawn`); `run.sh build`, `run.sh
  UDID pose <closed-upright|closed-side|flat-portrait|flat-landscape|laptop|book>`,
  `run.sh UDID shot <pose> FILE.png`, `hinge`, `orient`, `watch`; only a
  booted iPhone Duo simulator, by UDID (its README).
- `Tests/keyrig/` — TEST ONLY, private interfaces, simulator only: a hardware
  keyboard and a mouse for the iOS Simulator, key presses, pointer moves and
  wheel scrolls posted from a virtual HID device inside the simulator (`xcrun
  simctl spawn`, as duorig), which UIKit routes as a real one's
  (pressesBegan, key commands, the text system, GameController, hover, scroll
  pans); `run.sh build`, `run.sh UDID keys SPEC` (`wait:S` among its steps holds
  a key: `13:down,wait:2,13:up`), `run.sh UDID point SCRIPT`;
  only a booted simulator of your own, by UDID (its README has what it showed:
  after its keys UIKit there counts a hardware keyboard for good).
- `Tests/touchprobe/` — TEST ONLY, NOAH ONLY to run: Sill Touch Probe (`me.saffer.sill.touchprobe`, never
  part of Sill.app): whether macOS takes a virtual touchscreen as a real one. One virtual HID digitizer at a time made
  with IOKit's `IOHIDUserDevice` (as Sill's game controllers) and the label of the display it belongs to (`Descriptors.swift`), playing a tap, a
  drag, a pinch, five taps for where touches land and a cancel at the probe's own window (`Script.swift`); every
  touch, mouse, tablet and gesture event that arrives is logged with its time, place and display, and sorted
  into a verdict per step (`Report.swift`) in `report.txt`, `events.log` and `summary.json`; `run.sh build
  [--sign]`, `selftest` (pure, no device), `trials` (Noah, macOS 27.3, the signed build with the HID Virtual
  Device entitlement and its development profile), `lock` (Noah: a touchscreen's touches while the Mac is locked),
  `window` (no device: a Sidecar baseline), `displays`, `clean` (its README: signing, outcomes, the table to fill in).
- `Scripts/harness-photos/` — the DEBUG harness photographed on the agents' shared simulators,
  never one an agent makes for itself: `Scripts/agent-simulators.sh create` makes them once ("Sill
  agents Duo", iPhone Duo on iOS 27.1, whose runtimes take only the Duo; since 2026-12-24, on iOS 27.3, "Sill agents
  iPad mini", iPad mini (A17 Pro), "Sill agents iPad Pro", iPad Pro 11-inch (M5), and "Sill agents iPhone", iPhone 17)
  and `list` shows their state and size;
  `Scripts/harness-photos.sh CASES [--commit REV] [--baseline REV] [--device duo|ipad-mini|ipad-pro|iphone] [--repo DIR] [--sheet]`
  builds each commit's committed tree once (cached by commit and Xcode build in
  `~/Library/Caches/SillAgents`, one shared DerivedData), boots one of them inside the heavy lock,
  takes a photo per case (a name and launch arguments a line, `example.cases`; a case's `--appearance=light|dark`
  sets the simulator's appearance for it and the cases after it, and the one it had is put back at the end; `--then=`
  folds and turns the Duo with the app running before the photo, `--log=1` keeps its console, `cover-turning-duo.cases`;
  `--then=S:WHAT`, repeated, folds, bends or turns the Duo while that launch goes on (a pose, `hinge=DEG`), does what a
  finger would on the mock (`do=keyboard|fullscreen|swipe`) or takes a photo between, and `--log` keeps the app's console
  beside the photo: `duo-layout-state.cases`; `duo-small-trackpad.cases` the mockups;
  `SILL_DISK_FLOOR_GB=N` gives the day's disk floor in place of 25 GB; a case's `--log` keeps what the app printed; `clipboard-chip-duo.cases` (the chip's rule played), `clipboard-images-duo.cases` and
  `clipboard-images-ipad.cases`, the Share Clipboard group with Include Images; `recording.cases` the recording's; `key-row-own-duo.cases`, `key-row-own-iphone.cases` and `key-row-own-ipad-mini.cases` a key row of one's own, `words-languages-duo.cases` the words on its keys and Connection Test's lines in German, Japanese and four more languages, `key-row-mac-duo.cases`, `key-row-mac-iphone.cases` and `key-row-mac-ipad-mini.cases` the keys the Mac does itself in it (with a Mac that has them and one that has not, the shortcuts to pick from, Open, what a key says), its editor, the hint's steps and Bar and Keys, and the row nobody changed, for a comparison with its baseline; `settings-menus-duo.cases` Settings' first screen and every menu's page; `settings-look-duo.cases` its looks, moves and places; `settings-two-pages-duo.cases` and `settings-two-pages-ipad.cases` its two pages side by side; `settings-favorites-duo.cases` and `settings-favorites-ipad.cases` its Favorites, the menu they are added from and Edit; `settings-favorites-drag-duo.cases` and `settings-favorites-drag-ipad.cases` a favorite carried by a finger on its handle; `settings-search-duo.cases` and `settings-search-ipad.cases` its search; `settings-open-duo.cases` it opening and closing and a page coming and going, five stills of each; `full-rate-duo.cases` the frames it draws meanwhile, counted;
  `clipboard-images-ipad.cases`, the Share Clipboard group with Include Images; `recording.cases` the recording's; `settings-menus-duo.cases` Settings' first screen and every menu's page; `settings-look-duo.cases` its looks, moves and places; `language-row-duo.cases` the Language row; `settings-open-duo.cases` it opening and closing and a page coming and going, five stills of each; `full-rate-duo.cases` the frames it draws meanwhile, counted;
  `sync-notices-duo.cases` the Sill Folder's notices and Get Files' lines;
  `full-screen-refused-duo.cases` the card of a Settings › Full Screen that hid nothing, #472), compares a baseline's
  pixel for pixel (`pixeldiff.swift`: how many pixels, by how much, where; a picture of the
  differences) and shuts it down. It refuses another name than "Sill agents …", any other booted
  simulator, a case without `-SillLayout` or with `-SillLive` or anything that dials or sends input,
  a Duo size or `-SillHinge` on an iPad or the iPhone, and building or a first boot under 25 GB free
  (`SILL_DISK_FLOOR_GB`, the day's floor from DISK-FLOOR.txt, in its place); it never
  taps or types and needs no `no-device.sh` (no host, no encoder, stills only). `--device ipad`, which the
  `*-ipad.cases` files say, is the iPad Pro (their 13-inch screens drawn scaled down there; the 13-inch simulator went
  with iOS 27.0). A screen on its side is turned back in the iPads' and the iPhone's photos, and `--sheet` makes contact
  sheets of twelve (`contactsheet.swift`). `main-ipad-mini.cases`, `main-ipad-pro.cases` and `main-iphone.cases`: the
  screens a person sees most, upright, on their side and in Split View and Slide Over, 71, 71 and 67 photos
  (docs/steps/2026-12-24-sim-273.md: what would be a fault in each). Its rules are checked by `Tests/checks/harness-photos`.
