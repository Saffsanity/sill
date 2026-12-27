# Names: the Mac's and the device's, given from either side — the plan

2026-11-18. Written read-only against main at 4e00c805 (Sill 0.6.2; origin/main at 8dbbb500 adds only the
0.6.3 version bump, no source this plan reads), issue #118, pull request #199 at 6fd0cf2c and a support mail
of 2026-10-16; nothing was built or run. Noah, 2026-11-18: "also scope a feature to be able to customize the
name of a host or a client bidirectionally" (host: the Mac running Sill for Mac; client: the iPhone or iPad),
with his rule for the night's features: "Anything that it would make sense to add a toggle to you should add
a toggle". Proposed branch `names` from main, #199's head merged in as it is (as #355 carried #173, so #199
shows as merged), our commits on top; this file becomes `docs/names-plan.md` there and the branch's notes
`docs/steps/2026-11-18-names.md` (`Scripts/steps.sh new`). Both apps change. No new message kind.

## What it is, in a person's words

"In Sill's Settings › General on my Mac I call this Mac **Studio** for Sill, without renaming the computer.
Every iPhone and iPad lists it as Studio, and when my Mac has several accounts, each account's Sill can have
a name of its own. In Sill's Settings › This iPad › **Name** I call my iPad **Kitchen iPad**, and the Macs I
paired list it that way, in their menu and in Settings › Devices, instead of two identical "iPad
(iPad15,7)". Either side can also give the other a name of its own: touch and hold a Mac's tile on the iPad
and choose **Rename…**, or double-click a device in Settings › Devices on the Mac. A name I give the other
side stays where I gave it: it never changes what the other side calls itself, and clearing it brings that
name back."

Not this: renaming the computer itself (Sharing settings) or iOS's own device name; names shared between a
person's iPhone and iPad (no iCloud before milestone 5); names for windows or apps.

## What exists today (read 2026-11-18)

### The Mac's name

- **Source.** `Host.current().localizedName ?? "Mac"`, the computer name from Sharing settings, read once at
  launch in two places: `StreamCoordinator.macName` (a `private let`, StreamCoordinator.swift:294) and
  `StreamServer.init`'s `serviceNameAndType` (a `let`, StreamServer.swift:464). A rename of the computer
  reaches devices only after Sill restarts. Neither copy is cleaned; SafeText applies only inside
  RemoteAccess (`attach`, RemoteAccess.swift:191). Tailscale's MagicDNS guess uses LocalHostName
  (AddressList), not this name.
- **Where it travels.**
  - The Bonjour service `_sill._tcp` under that name. mDNS appends " (2)" on a clash, and
    `serviceRegistrationUpdateHandler` reports the registered name (`onServiceRegistered`, then
    `HostStatusSnapshot.Network.advertising`). That feeds the menu's "Open Sill on your iPhone or iPad.
    This Mac appears as “‹name›”." (StatusText.swift:227) and Settings › General's "Visible on your network
    as", with "This is the Mac’s name. Change It in Sharing Settings…" (SettingsPanes.swift:130).
  - Kind 2 `WindowList.macName`, a required String, sent raw (StreamCoordinator.swift:3579).
  - Kind 18 `MacInfo.name`, signed: in every catalog, and again from `broadcastIfChanged` whenever the info
    changes.
  - Kind 20 `PairResult.name`, and the pairing link's `n=` (`PairLink`: at most 64 characters, SafeText).
  - The Mac's own words in kind 22: the update refusal "Update Sill on your iPad to keep using ‹Mac›…"
    (`DeviceGate.message`, `server.macName`) and the restarting goodbye (StreamServer.swift:1038).
- **On the device.**
  - Rows: a network or Direct row is titled by its Bonjour name (`FoundMac.name`, which is also its id,
    `network:‹name›`). A Remote row and Forget use the saved record's name, with "Mac mini (2)" for the
    second of a name (`SavedMacs.displayNames`).
  - The saved record's `name` comes from kind 20, then from each verified, newer kind 18
    (`SavedMacs.refreshed`, SavedMacs.swift:185).
  - In a session, `StreamClient.macName` is kind 2's: the Settings panel's header, the locked cover, the
    tour, the clipboard chip and Picture in Picture's footnote. Status lines use `hostName` (the name
    dialed). The device cleans neither kind 2's name nor the Bonjour names it shows.
- **What recognises a saved Mac is never its name.** A row is matched by its TXT tag (`RecognitionTag`,
  made with the recognition key, which only kind 20 carries) and dialed pinned to the saved key. A name
  decides only for a row with no tag (an older host): `DiscoveryPolicy.rowMac` takes such a row for the
  saved Mac whose `bonjourName` it has, and dials it pinned to that Mac's key. A row whose tag names no saved
  Mac, under a saved Mac's name, is dialed as a door that needs pairing (`otherTagUnderSavedName`).
- **Kept by the name, so a rename loses them.**
  - The window order (`Sill.windowOrder.‹macName›`), reloaded whenever kind 2's name changes
    (StreamClient.swift:4473).
  - The memory of Macs with Direct Wireless on (`Sill.directWirelessMacs`, by Bonjour name).
  - In a session, the session's own rows for the path's moves (`$0.name == hostName`: the move off AWDL,
    to the cable, to Wi‑Fi; StreamClient.swift:2228, 2975, 3011, 3036).

### The device's name

- **Source.** On iOS 16 and later `UIDevice.current.name` is the generic "iPad" or "iPhone". Apple returns
  the person's own name ("Settings › General › About › Name") only to an app it granted
  `com.apple.developer.device-information.user-assigned-device-name`. That holds when the name is shown to
  the person to tell their own devices apart in a multi-device feature, is never used for tracking, and is
  never shared with third parties; Apple's request form wants screenshots (checked in Apple's documentation,
  2026-11-18). Sill has no entitlements file. `ClientStatsReporter.deviceName` (a `static let`,
  DiagnosticsHUD.swift:48) adds the hardware identifier: "iPad (iPad14,1)".
- **Where it travels.**
  - Kind 23 `Hello.device`, in a hello built once per process (`helloPayload`, a `static let`,
    StreamClient.swift:2186). It gives the host's "Client hello: iPad (iPad14,1), Sill 0.6.2 (1400),
    protocol 1 (…)" (`DeviceGate.helloLine`) and the card's name until the first stats.
    `DeviceGate.deviceWord` reads "iPhone" or "iPad" off the start of this string, for the update refusal.
  - Kind 12 `ClientStats.device`, every second. It names the device in every log line (`client.device`,
    `deviceName(connection)`), and it replaces the card's paired name one second after the device connects
    (StreamCoordinator.swift:745–753). The card picks its symbol by
    `name.localizedCaseInsensitiveContains("iphone")`. The header ("iPad Connected", "Streaming to iPad")
    comes from `StatusText.shortName`, which cuts at " (".
  - Kind 19 `PairRequest.name` (`UIDevice.current.name`, at five call sites in StreamClient+Home and +Remote)
    and `model`. These make the paired record (`PairedDevice.name`, `model`; `displayName` is "iPad
    (iPad14,1)"), which shows in Settings › Devices, in the trust snapshot's name for a session
    (`ClientRoute.pairedName`), in the cable notice ("iPad (iPad14,1) is paired with this Mac."), in the
    pairing window ("iPad (iPad14,1) on this network asked to pair.") and in the menu's "iPad Wants to Pair".

### What can be renamed today, where it is kept, who sees it

- **A paired device, on the Mac.** In Settings › Devices, double-click its name (Return saves, Esc cancels;
  VoiceOver's action Rename). The path is `PairedDeviceRow`, then `AppModel.renameDevice`, then
  `RemoteAccess.rename(fingerprint:to:)`: SafeText, refused when empty, `model` set to nil, saved in the
  keychain item `paired-devices` beside the key (never in UserDefaults). It is the Mac's own label: nothing
  reaches the device. It has five gaps:
  - the card and the header show the device's stats name a second after it connects, never the label;
  - a re-pairing of the same key replaces the record with the request's name (RemoteAccess.swift:576–583
    keeps `cableDevice`, not the name);
  - the model is dropped for good;
  - the field starts with "iPad (iPad14,1)", parentheses and all;
  - log lines use the stats name.
- **On the device: nothing.** The nearest thing is a group per saved Mac (`Sill.macGroups`, Mac ID → name,
  at most 32 characters, `ConnectionList.cleanGroup`), set from a tile's menu and its New Group… alert.
- **Neither app has a name for itself** other than the computer's and iOS's.

### How names are made safe

`SafeText.label` (StreamProtocol/SafeText.swift) does this:

- every kind of whitespace becomes one space, and runs of spaces collapse;
- control, format, surrogate, private-use and unassigned scalars are removed (among them the bidirectional
  overrides and isolates, and zero-width characters);
- the ends are trimmed;
- at most 64 characters are kept (`labelLimit`), counted as grapheme clusters, so an emoji or an accented
  letter stays whole;
- the result is empty when nothing printable is left.

What it does not handle:

- look-alike letters from other scripts (by design: a name may be in any script);
- Unicode normalization;
- length in bytes. A Bonjour instance name is at most 63 bytes of UTF-8, in NFC, with no ASCII control
  characters (RFC 6763 §4.1.1 and §7.2). 64 emoji are about 256 bytes.

### Who asked

- **#118** (robled, 2026-10-15, open). Two iPads paired, both listed as "iPad (iPad15,7)" in Settings ›
  Devices: "I don't see a way to tell them apart". It asks for the name from iOS's Settings › General. The
  Mac's own rename cannot fix this, because the person cannot tell which record is which iPad: the name has
  to come from the device. Noah's one reply there (2026-10-18) is "Should be a quick toggle to make it
  universal. I don't have an AVP to test…". It reads as meant for #119, the visionOS port, which he answered
  39 seconds earlier. This plan treats it as not about names (open decision 11).
- **PR #199** (addhumal, 2026-10-21, open, no review and no comment). It adds a Name field in This iPad
  (`Sill.customDeviceName`), puts the name into `PairRequest.name` and inside `Hello.device` and
  `ClientStats.device` ("Studio iPad (iPad15,7)"), and adds checks in `home-device`. It works against every
  Mac as it is. Its problems:
  - The name inside `device` breaks `DeviceGate.deviceWord` and the card's symbol for any name without
    "iPad" or "iPhone" in it, older Macs included.
  - The hello keeps the first name of the process, since `helloPayload` is untouched.
  - Every keystroke is stored and sent, so the stats carry "S", "St", "Stu"…
  - The name goes to any Mac, paired or not.
  - The Mac changes nothing, so its record keeps the pairing's name.
  - It edits the checks table that has been frozen since 2026-11-12.
  This plan keeps its idea, its key and its row, and changes the wire (below).
- **A support mail** (2026-10-16, "nicknames for local accounts"). On the device, one Mac whose several user
  accounts each run Sill shows as "Mac mini", "Mac mini (2)" and "Mac mini (3)". The reply drafted on
  2026-10-26 offered groups as a stopgap.
- `sill-handoff/roadmap-1.0.md` lists "#199 device names (#118)" under "Need a rebase and a decision".

## What "bidirectionally" can mean

| | What a person can do | Verdict |
|---|---|---|
| 1. Each side names itself | On the Mac, a name for Sill instead of the computer name. On the device, a name instead of "iPad". Each own name goes to the other side by itself. | **Yes.** The only fix for #118 and for the mail. The Mac's name rides fields the wire already has; the device's needs two optional ones. |
| 2. Each side names the other | On the device, a name of its own for a saved Mac (new). On the Mac, a name of its own for a paired device (exists; its gaps fixed). | **Yes.** Kept where it was given and never sent; it wins there. |
| 3a. The Mac's name for a device, shown on the device | The device's Name row says "Mac mini shows this iPad as “Kitchen iPad”." | Not in this version: a static footnote says a Mac may keep its own name for it (open decision 2) |
| 3b. A device changes the Mac's own name | The device's Settings renames the Mac for every device and for the network, behind a switch on the Mac | Not in this version (open decision 1): about one more agent run |
| 3c. One shared name per Mac and per device, edited from either side | A rename on either side changes the thing's own name; the newest edit wins | No. A Mac would then set what an iPad calls itself at every other Mac, and deciding "newest" needs both clocks. |

**Recommended: 1 and 2.** "Bidirectionally" then holds both ways at once:

- the person can name the Mac and the device from either end;
- the Mac's own name and the device's own name each travel to the other side;
- a name given for the other side stays on the side that gave it.

So nothing typed on one device changes what another device shows, except the Mac's own name, which only
the Mac's own user sets.

## Decision (recommended)

### In one paragraph

**On the Mac:** Settings › General gets a **Name** field above "Visible on your network as". Empty means
the computer name, now followed live. Whatever it holds is the Mac's own name everywhere it goes today:
Bonjour, kinds 2, 18 and 20, the link, the goodbyes. A change re-registers the service and re-sends kinds 2
and 18 to every device at once.

**On the device:** Settings › This iPad gets a **Name** row (#199's). Its name goes in kind 19 when the
device pairs, and in two new optional fields, `Hello.name` and `ClientStats.name`, but only on a session
pinned to a saved Mac's key. `device` stays the model description.

**The Mac takes a device's name** only from a key on its trust list. The device's own name shows in the
card, the header, the Devices pane, the notices and the log, unless the Mac's user renamed that device
there. The Mac's rename now keeps the model, survives a re-pairing of the same key, wins over the device's
own name on the Mac, and can be undone ("Use “Noah’s iPad”").

**The device names a saved Mac** with Rename… in the tile's menu. The name is kept in the saved record and
shown only where that Mac is proven: a row its tag resolved, its Remote row, a session pinned to its key.
It is never shown on a row taken by its name alone.

### Whose name wins where

| Shown on | For | Order |
|---|---|---|
| The Mac (Devices pane, card, header, notices, log) | a paired device | the Mac's name for it (renamed) › the device's own name › its model description, "iPad (iPad15,7)", as today |
| The Mac | an unpaired session (open door, plain door) | its model description, as today |
| The Mac | a pairing ask or a proof (kind 19) | the device's claimed name in quotes, beside its model and route: "“Kitchen iPad” (iPad15,7) on this network asked to pair." |
| The device (rows, tiles, header, status lines) | a saved Mac, where proven | the device's name for it (nickname) › the Mac's own name as sent |
| The device | any other row, and a row taken by its name alone (`savedByName`) | its Bonjour name, as today; never a nickname |
| The Mac (General, the menu) | itself | its name for Sill › the computer name |
| The device (This iPad › Name) | itself | its name in Sill › iOS's own name, if Apple grants the entitlement › "iPad" |

Two names alike:

- On the Mac, when two paired devices would read alike, the Devices pane and the card add the model, then
  the key's first characters: "iPad · iPad15,7 · 5KD2Q7". That alone answers #118 for devices that send no
  name.
- On the device, two saved Macs of one title keep "(2)" (`displayNames`, now by title).

How a person tells which name they are seeing:

- On the Mac, a renamed device's detail line says "Calls itself “Noah’s iPad”", with **Use “Noah’s iPad”**
  in its menu.
- On the device, the Rename… alert shows the Mac's own name, and VoiceOver reads both ("Studio, Mac mini,
  Wi‑Fi").

## The wire

**No new kind.** If a later decision needs one: 45 and 46 are claimed (the microphone #191, three Apple
Pencil pull requests, the camera), 47 has shipped, 48 is proposed by both the microphone and files, and
files' alternative also takes 49. `next/OVERVIEW.md` did not exist when this was written, so this plan
would assume 50 and leave the number to OVERVIEW.

| Kind | Field | Way | What | An older peer |
|---|---|---|---|---|
| 23 `Hello` | `name: String?` (new) | device → host | This device's own name (NameRules). Sent only on a session pinned to a saved Mac's key, left out otherwise. | An older host ignores the key (a plain JSONDecoder). Its card shows "iPad (iPad15,7)", as today. |
| 12 `ClientStats` | `name: String?` (new) | device → host | The same, in every report while set. A change is a rename, so a name typed in a session reaches the Mac within a second. | Ignored |
| 19 `PairRequest` | `name` (exists) | device → host | Now the device's own name, else "iPad" or "iPhone" as today | Stored as before: an older Mac's Devices pane shows it for every pairing made after it was set |
| 23, 12 | `device` (exists) | device → host | Unchanged: the model word and identifier, now always from `UIDevice.current.model`, never `.name` (which the entitlement would make personal) | Unchanged, so `deviceWord` and the card's symbol keep working |
| 2 `macName`, 18 `name`, 20 `name`, link `n`, the Bonjour name | (exist) | host → device | The Mac's own name: its name for Sill, else the computer name, cleaned, at most 63 bytes, one value everywhere. A change re-sends 2 and 18 to every device and re-registers the service. | An older device shows the new name everywhere with no change of its own. Its window order for that Mac starts again once, and in a session that is under way at the rename its path's moves wait for its next session (risk 2). |

**For the Compatibility floor** (written into CLAUDE.md when a public build ships it):

- `Hello.name` and `ClientStats.name` are optional strings. A host shows them only from a key on its trust
  list, cleaned.
- `device` stays the model description.
- The Mac's own name is the value of kind 2's `macName`, kind 18's `name`, kind 20's `name` and the link's
  `n`, never more than 63 bytes.

## The rules, as pure policy types

### `NameRules` (Sources/StreamProtocol/Names.swift; Foundation only; `Tests/checks/names`)

1. **`clean`**: SafeText.label, then NFC (`precomposedStringWithCanonicalMapping`), at most 64 characters.
   Every name goes through it, on both ends, as it is typed and as it arrives.
2. **`macName`**: `clean`, then cut by whole characters to 63 bytes of UTF-8 (`bonjourBytes`). It is the
   Mac's own name in every message, so the device never sees two versions of it.
3. **`own`**: nil for a name that is empty after cleaning, or is only the device word ("iPad", "iPhone",
   any case). Such a name counts as none, and the model description stands, as today.

### The Mac: `DeviceNames` (Sources/SillHost/DeviceNames.swift; Foundation and StreamProtocol; `Tests/checks/names`)

1. **Shown.**
   - A paired device: the Mac's name for it while `renamed`, else its own name, else its model description.
   - An unpaired session: its model description.
   - A pairing request: its claimed name in quotes, beside its model.
2. **Taken.** A device's own name is taken from `Hello.name` and `ClientStats.name` only while its key is
   on the trust list now (`DeviceSettings.paired`, read on the network queue from the lock-protected
   snapshot). Nothing is taken from a plain door, or from an unpaired key at an open door. It is taken at
   any lock reading: it is the device's own word, like its stats.
3. **Kept.**
   - The card and the header follow a taken name at once.
   - The record (`ownName`, and `name` while not `renamed`) changes in memory at once. It is written to the
     keychain at most once a minute per key, the last value winning, and again at quit; one log line per
     write.
   - A record without a model takes the identifier from that device's `device` (the model 0.6.x's rename
     dropped).
4. **Renamed.**
   - Rename sets `name` and `renamed` and keeps `model`. An empty field is refused, as today.
   - **Use “‹own›”** clears `renamed`; `name` becomes the own name, else the model word.
   - The field starts with the shown name, never with "(iPad14,1)".
5. **Re-paired, same key.** `renamed` and its `name` stay; `ownName` comes from the request; `cableDevice`
   as today. A new key is a new record, as today.
6. **Alike.** When two shown names are equal, each gets its model, then its key's first characters.
7. **Words.**
   - The header ("Kitchen iPad Connected"): `shortName` only cuts a model description, never a chosen name
     such as "Noah (work)".
   - The card's symbol comes from the model, never from the name.
   - The ask's quoted claim, and the log lines.

### The device: `MacTitles` and `CustomDeviceName` (iOSClient/Names.swift; Foundation only; `Tests/checks/names`, device half)

1. **A row's title.** The nickname only where the row is proven: `macID` from its tag, or a Remote row.
   A row taken by its name alone (`savedByName`) and every other row keep their Bonjour name, cleaned.
2. **A session's title.** The nickname when the session is pinned to that saved Mac's key, else kind 2's
   `macName`, cleaned. Status lines, the Settings panel's header and every "‹Mac›" in the session's words
   use it. The Mac's own words (kind 22's messages) are shown word for word.
3. **displayNames** by title.
4. **Sending.** The own name goes in the hello and the stats only on a pinned session, and in kind 19
   always: the person is pairing with that Mac.
5. **Editing.** A name is committed on Return or on leaving the field, never per keystroke. An empty field
   means the default.
6. **Records.**
   - `SavedMacs.adding` keeps the nickname of the same Mac ID.
   - `superseding` and `replacingNewKey` carry it to the record that takes the old one's place, unless that
     one has its own (as `carryingGroup` does for groups).
   - `refreshed` never touches it, and Forget removes it with the record.
7. **The window order** is kept by Mac ID for a saved Mac; the name's key is read once, then dropped. Kind
   2's name changing within one launch of the Mac (the same `launchID`) reloads nothing.
8. **The session's rows** for the path's moves are found by Mac ID when the session's Mac is saved and its
   rows' tags resolve, else by Bonjour name. A rename during the session (kind 2's name changed, the same
   `launchID`) takes the new row's name as `hostName`.

## Storage, and what Forget, Remove and a re-pairing do

| Name | Where | Forget / Remove | Re-pairing | Reset |
|---|---|---|---|---|
| The Mac's name for Sill | Sill.app's UserDefaults key `macName` in me.saffer.sill.mac (absent or empty: the computer name); `-macName X` overrides it for one run, like any setting; the CLI's `--name=NAME` for its run | Kept | Kept | Empty the field |
| The Mac's name for a device, and the device's own name as last heard | The paired record in the keychain (`paired-devices`). `name` stays the name the Mac shows, so an older Sill reading the list (a downgrade, an update's hand-over) shows the same. New: `renamed: Bool?` and `ownName: String?`, each left out when nil. `model` is kept. | Remove deletes the record | Same key: the Mac's name kept. New key: a new record, as today. | Use “‹own›” |
| The device's own name | UserDefaults `Sill.customDeviceName` (#199's key) | — | Sent in the request | Empty the field |
| The device's name for a Mac | The saved record in `Sill.savedMacs`: `nickname: String?` | Forget deletes it | The same Mac ID keeps it; a new key carries it | Empty the alert's field |

**Records from before.** A paired record whose `model` is nil was renamed by the Mac's user (0.6.x's rename
drops the model), or paired by a client that sent no model. It reads as `renamed`, so its name is kept and
never overwritten by the device's. `home-records` proves the rest: older records decode, lists with the new
fields nil encode byte for byte as before, and an older reader reads the new ones (JSONDecoder ignores
unknown keys; an older Sill that writes the list again drops them, losing only `ownName` and `renamed`).

## The Bonjour name, recognition, and two Macs under one name

- **A name stays a label.** Nothing new recognises a Mac by name. A saved Mac is found by its tag and
  proven by its key, as now. The nickname shows only on proven rows (MacTitles 1), so it never lends a
  look-alike the person's own word for their Mac.
- **A look-alike gains nothing.**
  - A Mac that takes a saved Mac's name, old or new, has a tag that resolves to no saved Mac. Its row reads
    "Not paired", and a tap asks.
  - A tagless look-alike under a saved Mac's old `bonjourName` is dialed pinned and fails (-9808), as now.
  - A Mac that takes another's old name after that Mac renamed itself falls under `otherTagUnderSavedName`,
    as now.
  - Any Mac can already advertise any name (`dns-sd -R`), so the setting gives an attacker nothing.
- **Two of the person's Macs named alike.** On one link mDNS adds " (2)"; on two links both rows read
  alike, as they can today. The General pane says when the registered name differs from the chosen one
  ("Another device on your network uses “Studio”."), and a nickname tells them apart on the device.
- **Several accounts on one Mac** (the mail). Each account's Sill has its own key, tag and settings, so
  each can have its own name, and distinct names end the " (2)" clash between them.
- **A live rename** re-registers at once, after spike S1 says how (below):
  - devices find the Mac under its new name by its tag;
  - the saved record's name follows the next kind 18, which `broadcastIfChanged` sends at once to every
    session;
  - an open pairing window's QR code keeps the old `n` until it reopens, and kind 20 then names the Mac
    anew.
- **Following the computer name.** With no name for Sill, the Mac follows the computer name live (an
  SCDynamicStore watch of the ComputerName key, beside SessionLock's), where today it reads it once.

## Security and abuse

- **Who may name what.**
  - The Mac's own name: the Mac's user only, through Settings, `-macName` or the CLI's `--name`.
  - The Mac's name for a device: the Mac's user only.
  - The device's own name, and its name for a Mac: the device's user only.
  - No message changes the other side's own name. 3b would, behind the Mac's switch.
- **Only paired.** The device sends its name only on a session pinned to a saved Mac's key. The host takes
  it only from a key on its trust list now. So none of these can put a name on the Mac's card or in its
  records, and their card shows the model description:
  - an unpaired device at an open door (Require pairing off);
  - the CLI's plain door;
  - a test client without a paired identity.

  A pairing request carries the device's claimed name, as today, shown in quotes as a claim, beside the
  model and the route. The ask limits (one device-opened window at a time, three in 10 minutes) bound how
  often.
- **Locked.**
  - A paired device's own name is taken at any lock reading, as its stats are.
  - Nothing from a device renames the Mac. If 3b ships, it is refused while locked or off console
    (LockPolicy).
  - The Mac's name is in its locked window list as before ("‹Mac› is locked").
- **The text.**
  - NameRules on both ends, as typed and as received. The device now also cleans kind 2's `macName` and the
    Bonjour names it shows.
  - One line; no control or format characters (bidirectional overrides and isolates, zero-width
    characters); NFC; at most 64 characters, and the Mac's name at most 63 bytes.
  - Look-alike letters are allowed (names in any script). No rule depends on a name, the device's row word
    and the proven-only nickname cover the Mac's side, and the Mac's alike rule and the always-shown model
    cover the device's.
- **Rates.**
  - The card follows a paired device's name at once.
  - The keychain is written at most once a minute per key, with one line per write. A device that flips its
    name every second costs one write a minute.
  - Kind 12 comes once a second by itself, and kind 17's four changes a second per connection already
    bounds 3b's path.

## Privacy

- **The device's own name** goes only to Macs it paired with, and to a Mac it asks to pair with. It never
  goes into Bonjour, to Apple or to the developer. On the Mac it is kept in the paired record (keychain) and
  in Sill.log, where device names already are. Remove deletes the record; the log keeps its lines until it
  rotates, as today.
- **The Mac's name for Sill** is public on its networks (Bonjour, and nearby with Direct Wireless), and it
  goes to every device that connects. The field's footnote says so.
- **Nicknames and the Mac's names for devices** never leave the side that made them.
- **Logs.** The Mac's log names a device as its card does. The hello line keeps the model too, for support:
  "Client hello: Kitchen iPad — iPad (iPad15,7), Sill 0.6.4 (1450), protocol 1 (…)". A Release build of
  the device logs nothing.
- **App Store privacy details** stay "Data Not Collected": names go only between the person's own devices.
  The entitlement's criteria (no tracking, no third parties) fit this design; Apple decides.

## Accessibility

- **Fields.** Every name field has a label ("Name"). Return saves; Cancel or Esc leaves it.
- **VoiceOver.**
  - A nicknamed Mac reads "Studio, Mac mini, Wi‑Fi".
  - A renamed device on the Mac reads its name, then "calls itself Noah’s iPad".
  - Rename is a named action on the device's rows and tiles. On the Mac, Rename stays and "Use the Device’s
    Name" joins it.
- **Text size.** Dynamic Type at accessibility sizes, in photos. Long names take one line, truncated with
  "…", and VoiceOver reads them whole.
- **Right-to-left names** inside a sentence are wrapped in isolation marks by the words (U+2068 … U+2069),
  since SafeText strips any a name brings. To check in photos with a Hebrew or Arabic name.

## The words

**Sill for Mac.**

- **Settings › General**, above "Visible on your network as":
  - **Name**: a field whose placeholder is the computer name.
  - Footnote: "Your iPhone and iPad list this Mac by this name, and anyone on your network with Sill can see
    it. Leave it empty to use this Mac’s name, “Noah’s MacBook Pro”." It keeps "Change It in Sharing
    Settings…".
  - When the registered name differs: "Another device on your network uses “Studio”, so this Mac shows as
    “Studio (2)”."
- **Settings › Devices**:
  - Title: the shown name.
  - Detail: "iPad15,7 · Paired Sep 25 over the USB cable · last connected 2 minutes ago over Wi‑Fi". It
    starts with "Calls itself “Noah’s iPad” · " when renamed and the device's own name differs.
  - Menu: Rename…, Use “Noah’s iPad”, Remove. The double-click stays.
  - Section footnote adds: "Devices show the name they call themselves. Double-click one to call it
    something else on this Mac."
- **Menu and windows**:
  - "Kitchen iPad Connected", "Streaming to Kitchen iPad", "“Kitchen iPad” Wants to Pair".
  - The pairing window: "“Kitchen iPad” (iPad15,7) on this network asked to pair." and "In Sill on your
    iPhone or iPad, tap “Studio”, or tap Add a Mac… when you’re away, then point it at this code." (the
    registered name).
  - The cable notice: "Kitchen iPad is paired with this Mac."
- **Log**: "This Mac’s name for Sill: “Studio” (was “Noah’s MacBook Pro”).", "Advertised as “Studio”.",
  "Devices: iPad (key 5KD2Q7…) now calls itself “Kitchen iPad”."

**Sill for iPhone and iPad.**

- **Settings › This iPad**:
  - First row, **Name**: a field with the placeholder "iPad".
  - Footnote: "Macs you paired list this iPad by this name; no other Mac gets it. A Mac can also give it a
    name of its own in Sill’s Settings there." With kind 16's `sessionPaired` false it adds "‹Mac› isn’t
    paired with this iPad, so it doesn’t get this name."
- **A saved Mac's menu**: **Rename…** (pencil), after Group.
  - The alert: "Rename Mac", "Only this iPad uses this name. Leave it empty to use “Mac mini”.", with the
    placeholder "Mac mini" and the buttons Cancel and Save.
  - Forget then reads "Forget Studio".
- **Status lines** use the title: "Connecting to Studio…", "Studio quit Sill.".

## Toggles under Noah's rule

| Candidate | Verdict |
|---|---|
| Mac: Let paired devices rename this Mac | Only with 3b (open decision 1); then off by default, in Settings › Devices |
| Mac: Show the names devices give themselves (otherwise the models) | No. The Devices pane shows both, the Mac's Rename covers anyone who wants another name, and hiding a name the person typed on their own device helps nobody. |
| Device: Share This iPad’s Name | Only if Apple grants the entitlement (open decision 6): iOS's name would then go without being typed, so a switch, on by default, decides. Without it, an empty Name sends none: the field is the switch. |
| Device: Show nicknames | No: a nickname is typed on purpose, and cleared in the same alert |
| Mac: Follow the computer name | No: an empty Name follows it |

So the recommended scope has no new switch, and says so with these reasons. A switch comes with 3b or the
entitlement.

## File by file

- **StreamProtocol**:
  - `Compatibility.swift`: `Hello.name`, an init parameter defaulting to nil.
  - `Viewport.swift`: `ClientStats.name`.
  - New `Names.swift`: NameRules.
- **SillHostCore** (`package` access; never `MainActor.assumeIsolated` in core code):
  - New `DeviceNames.swift` (pure).
  - New `MacName.swift` (main actor): the name for Sill, or the computer name with its SCDynamicStore
    watch; changes published.
  - `HostIdentity.swift`: PairedDevice's two fields.
  - `RemoteAccess.swift`:
    - `rename` keeps the model and sets `renamed`;
    - `useOwnName`;
    - `heard(own:)` with its write limit;
    - a re-pairing keeps the Mac's name;
    - `setMacName` feeds the PairResult, the link and `broadcastIfChanged`.
  - `StreamServer.swift`:
    - `serviceNameAndType` and `macName` change on the queue (`setServiceName`, held during a Direct
      Wireless swap, as `updateService` is);
    - `took(hello)` and the stats read `name` for a paired key.
  - `StreamCoordinator.swift`:
    - `macName` from MacName;
    - a change re-sends every device's list;
    - the card's name by DeviceNames (the stats no longer overwrite a paired name);
    - `deviceName(connection)`.
  - `HostStatus.swift`: the device's model on the card; `ownName` and `renamed` in PairedDeviceSummary.
  - `DeviceGate.swift`: the hello line.
- **The CLI** (`main.swift`): `--name=NAME`, which also names a test registration under
  SILL_TEST_SERVICE_TYPE.
- **Sill.app**:
  - `HostSettings` (the key, its load and save);
  - `SettingsPanes` (the field);
  - `DevicesPane`;
  - `StatusText` (the symbol and `shortName`);
  - `PairDeviceWindow` (the lines);
  - `AppModel`;
  - `DebugHooks`: `-SillSetAfter '<s> macName=X'`, a bare-binary hook to rename a paired device, and the
    previews' states.
- **iOSClient**:
  - New `Names.swift` (pure; four pbxproj entries).
  - `DiagnosticsHUD.swift`: `device` from `UIDevice.current.model`, and the own name.
  - `StreamClient.swift`:
    - the hello per connection, from the dial's trust;
    - titles;
    - the window order by Mac ID;
    - the session's rows by Mac ID.
  - `StreamClient+Home` and `+Remote`: the request's name, `setNickname`, `displayName` by title.
  - `SavedMacs.swift`: `nickname` and its transitions.
  - `ContentView.swift`: Rename… and its alert; titles, labels.
  - `HostSettingsPanel.swift`: the Name row (#199's, committing on submit); the header.
  - `MockCatalog.swift`: a connect case `names` and the panel's scroll target `name`.

## Beside the other workstreams (for next/OVERVIEW.md)

- **settings-pane** (Settings as a whole-screen pane, in flight): This iPad › Name lands in the pane.
  Whichever branch merges second moves the row.
- **camera** (`holder`), **microphone** (kind 16's `other` with a name), **files** (Where From "‹device›,
  through Sill", "Send Files to ‹device›…") and **recording** ("‹Mac›" in its words): every name of a
  device the Mac shows or relays comes from `DeviceNames.shown`, and every Mac name the device shows from
  its title. A name is relayed to another device only between paired sessions.
- **#104** (Spotlight for saved Macs) would index titles. **Milestone 5** (iCloud) could later sync
  nicknames between a person's devices.

## Tests

**Pure checks** (each folder with its README.md; mutants, every one caught; CI's matrix comes from the
folders):

- **New `Tests/checks/names`**:
  - NameRules: cleaning, NFC, the 63 bytes cut by whole characters (emoji, accents, CJK), the device word;
  - DeviceNames: every row of the table; taken only from a paired key; the write limit; rename, use own,
    re-pairing; alike; the words;
  - MacTitles: proven rows only; the session's title; displayNames; when the name is sent; commit on
    submit;
  - SavedMacs' nickname transitions;
  - 20,000 seeded random histories (renames on both sides, re-pairings, removals, forgets, paired and
    unpaired sessions, older records) held to these invariants:
    - a nickname never titles an unproven row;
    - no name reaches the Mac's card or records from an unpaired session;
    - the Mac's name for a device survives every re-pairing of its key;
    - the Mac's own name is at most 63 bytes in every message;
    - every name shown is clean.
- **Changed**:
  - `home-records`: the new keys of both records.
  - `compatibility` and `protocol`: the hello and the stats with and without `name`, and `{}`.
  - `device-gate`: `deviceWord` unchanged with a name present.
  - `home-device`: #199's cases move to `names`.
  - `connection-list`: groups beside nicknames.

**S1, a spike before the Mac's live rename** (no host):

- A scratch NWListener on 127.0.0.1 registers "Names A" under `_silltest._tcp`, then its `service` is set
  to "Names B" after 3 s, with `dns-sd -B _silltest._tcp local` beside it.
- It records the registration callbacks, how long both names are listed, a 63-byte name, and a second
  listener of the same name (" (2)"). Under 20 s, no AWDL.
- It decides between setting `service` and replacing the listener, as Direct Wireless does.

**Headless gates** (H list):

Each gate runs `SillHost --synthetic` on loopback with SILL_TEST_LOOPBACK, SOFTWARE_ENCODER, NO_ROUTER
and NO_SCREEN, so nothing touches the hardware encoder. `sillclient.py` gains `--name=NAME` and
`--rename=NAME@T`, and prints kind 2's `macName`.

- **H1, the Mac's name.** `--pairing --name=Studio`: kinds 2, 18 and 20 and the printed link say Studio. A
  70-byte name arrives cut at 63 bytes, the same in all four.
- **H2, a live rename.** The bare app with `-SillSetAfter '5 macName=Kitchen'` and SILL_TEST_SERVICE_TYPE:
  within a second every client gets a new kind 2 and kind 18, `dns-sd` shows the test registration under
  the new name, and the status line follows.
- **H3, a paired device's name.** `--tls --identity` after `--pair-code`, with `--name='Kitchen iPad'`:
  - the hello line names it;
  - the card names it (`-SillMenuAfter`);
  - the record in SILL_TEST_REMOTE_DIR has the name.

  Then `--rename=Studio@5`: the card follows at once, with one write.
- **H4, unpaired.** SILL_TEST_REQUIRE_PAIRING=0 and `--pin=none` with `--name`: nothing is taken, and the
  card shows the model.
- **H5, churn.** `--rename` every second for 70 s: at most two writes, two lines.
- **H6, the Mac's name for a device.** Rename it with the bare-binary hook, re-pair the same key: the name
  stays, and the device's own name in its hello does not replace it.
- **H7, older peers.** Today's sillclient against the branch, and origin/main's SillHost against the new
  flags: nothing fails.

**Mac previews.** `-SillRenderPreviews` from the bare SillMenuBar binary, never the built Sill.app:

- General's field: empty, set, a clash, long;
- Devices: renamed with "Calls itself", an own name, two alike, a long name, a right-to-left name;
- the card and the header;
- the pairing window's lines;
- the cable notice.

**Harness photos** (`Scripts/harness-photos.sh` on the agents' "Sill agents Duo" (iOS 27.1) and "Sill
agents iPad"; mock data only; pixel for pixel against origin/main where nothing should change):

- This iPad › Name: `-SillSettings 1 -SillSettingsScroll name`, with and without `-Sill.customDeviceName`,
  and with a settings case where the session is not paired;
- tiles and rows with nicknames: the new `-SillConnectCase names`;
- the Rename alert;
- the panel's header with a nickname.

Each in the Duo's four sizes, an iPad's and an iPhone's, at the default text size and at
accessibility-extra-large. A live run in a simulator against a synthetic host is not possible through that
script, which refuses any case that dials; the pure checks and N list cover it.

**On Noah's devices** (N list; a branch build of each app):

- **N1, #118.** Two iPads of one model: name each. The Mac's Devices pane and card tell them apart within a
  second, without pairing again.
- **N2, the Mac's name.** Set Studio. Both devices' rows follow within seconds; a session's header
  follows; the Remote row follows after a session; "Visible on your network as" follows.
- **N3, a clash.** Two Macs, or two accounts, named alike: " (2)" and the General pane's line; nicknames
  tell them apart.
- **N4, the mail's case.** Two accounts on one Mac (fast user switching), each named: the device lists both
  by their names.
- **N5, both sides.** The Mac renames a device, then the device renames itself: the Mac keeps its name,
  says "Calls itself…", and Use… brings the device's name back.
- **N6, a nickname.** The tile, the row, the header, the status lines, Forget's words, VoiceOver.
- **N7, typing.** The Name field with the Magic Keyboard in a session: no key reaches the Mac (Sill.log has
  no input line), and Return saves.
- **N8, older peers.** The App Store's current build against the branch's Mac (a rename: the header and
  rows follow; the window order starts again once). The branch's iPad against the current release of Sill
  for Mac: the name shows only after a new pairing.
- **N9, the path.** Rename the Mac while an iPad streams over Wi‑Fi, then plug the cable in: the session
  still moves to the cable.
- **N10, the entitlement**, if Apple grants it.

## Docs, site and App Store words

- **CLAUDE.md**: the Layout's new files; Build and run (`SillHost --name=NAME`, sillclient's flags); the
  floor's bullet.
- **docs/DEVELOPMENT.md**: names, the CLI's flag, the bare binary's hooks.
- **site/privacy.html**:
  - the report "the device’s name and model" (line 84) and "iOS gives apps a generic name": now "the name
    you give it in Sill, and only to Macs you paired";
  - pairing's exchange of names (89);
  - "its name" on the network (111): "its name for Sill";
  - "The Mac computers you paired: each one’s name…" (125): and the name you give each one;
  - the Mac's keychain (133): each device's name as it gives it and as you renamed it.
- **site/support.html**: one answer, "Two devices look the same on my Mac".
- **Release notes for both apps.** Replies to #118 and to the mail are Noah's.

## Order of commits, and the estimate

1. Merge #199's head as it is. It was opened before 2026-11-12, so `python3 Scripts/migrate-notes.py`
   follows: its row moves to its check's README. Its conflicts with today's This iPad group are resolved by
   hand.
2. The wire, NameRules, the `names` check and its mutants.
3. The Mac's own name: S1, MacName and its watch, the re-registration, kinds 2 and 18 re-sent, General's
   field, `--name`; H1 and H2.
4. The Mac's names for devices: DeviceNames, the records, RemoteAccess, the card, the header and the
   symbol, the log, the Devices pane, the pairing words; H3 to H7; the previews.
5. The device: #199 reworked:
   - `device` from the model;
   - the hello per connection;
   - the stats' name;
   - commit on submit;
   - pinned only;
   - the request's name;
   - nicknames, titles everywhere;
   - the window order and the session's rows by Mac ID;
   - the harness cases and the photos.
6. Docs, site, CLAUDE.md, the step file. An independent read-only review, its fixes, a draft pull request.

**Estimate: four agent runs** (1–2 with S1; 3–4; 5; 6 with the review), about Picture in Picture's size.
3b adds one run, and 3a half of one. The entitlement is Noah's request (a form with screenshots), then a
small run that adds it and checks `release-ios.sh`'s export with it.

## Risks

1. **NWListener renamed live** may drop the registration, or list both names for a while. S1 measures it
   before any code. The fallback is replacing the listener, which Direct Wireless already does without
   dropping sessions.
2. **Name-keyed paths on older devices.** At a live rename, an older device's session pauses its path's
   moves (cable, Wi‑Fi, off AWDL) until its next session, and its window order for that Mac starts again
   once. New devices go by Mac ID (MacTitles 7 and 8). The alternative is open decision 9.
3. **The Name field in a session and a hardware keyboard.** The Settings panel's first text field must take
   the keyboard from the stream's input view (HardwareKeyboardPolicy's "another responder") without one key
   reaching the Mac (N7).
4. **#199 conflicts with today's main.** Its This iPad hunk predates Picture in Picture, the version line
   and full screen, and it edits the frozen table, so its merge is done by hand.
5. **Two devices of one person named alike**, or a paired device naming itself like another: the alike rule
   and the model in every row of the Devices pane.
6. **Long and right-to-left names** in fixed places (the Duo's cover, the card, the tiles): the photos and
   previews.
7. **A downgrade**: an older Sill that writes the paired list loses `ownName` and `renamed`, and its own
   rename drops the model again. Nothing breaks.
8. **The entitlement**: Apple may refuse it, and whether automatic and cloud signing (`--sign-at-export`)
   carry a managed capability is unverified. The feature does not depend on it.

## What could not be verified by reading (V list)

- **V1.** What NWListener does when its service's name changes while it runs (S1).
- **V2.** mDNSResponder's " (2)" on a 63-byte name: is the name cut first?
- **V3.** NWBrowser on a device reporting a renamed service promptly, so the rows follow (N2).
- **V4.** The entitlement's grant; signing with it; `release-ios.sh`'s checks of an .ipa that has it.
- **V5.** The Name field against HardwareKeyboardPolicy on a device (N7).
- **V6.** #199's head building against today's main: not built, read-only.
- **V7.** Right-to-left names inside the words.
- **V8.** The released Sill for Mac's Devices pane with a 64-character name from a device (read: SafeText
  at 64; never seen).
- **V9.** `UIDevice.current.model` on a device that holds the entitlement. Apple documents "iPhone" and
  "iPod touch" as examples, so the model word should stay generic.

## Open decisions for Noah

Each recommendation is what the work does if Noah says nothing.

1. **What "bidirectionally" means.**
   - (a) Each side's own name travels; each side's name for the other stays where it was given.
   - (b) (a), and a paired device may also change the Mac's own name from its Settings: kinds 16 and 17
     `macName`; never while locked or off console; at most once a minute; behind the Mac's switch "Let
     paired devices rename this Mac", off by default. About one more agent run.
   - (c) One shared name for each, edited from either side, the newest edit winning.

   *Recommend (a).*
2. **Does the device show what a Mac calls it?**
   - (a) No: a static footnote says a Mac may keep its own name.
   - (b) Yes: kind 16 per connection, `shownAs`.

   *Recommend (a).*
3. **On the Mac, which name wins for a device?**
   - (a) The Mac's own name for it, with Use “‹own›” to go back.
   - (b) The newest of that and the device's own name.

   *Recommend (a).*
4. **A device's own name and unpaired Macs.**
   - (a) Sent and shown only between paired devices (and in a pairing request).
   - (b) Sent to any Mac it connects to.

   *Recommend (a).*
5. **Naming the device before its first pairing.**
   - (a) Only in a session's Settings; the Mac updates its record at the first session after.
   - (b) Also from the connect screen's pairing cards ("Pairs as “iPad” · Name…").

   *Recommend (a).*
6. **Ask Apple for the user-assigned device name entitlement?**
   - (a) Yes. Noah sends the request with screenshots. If it is granted, iOS's name becomes the default,
     sent only to paired Macs, with the switch Share This iPad’s Name (on). The feature does not wait for
     it.
   - (b) No.

   *Recommend (a).*
7. **#199.**
   - (a) Merge its head as it is, then change the wire (addhumal's credit, #118 closed by the merge).
   - (b) A fresh branch crediting addhumal.

   *Recommend (a).*
8. **The Mac's name limit.**
   - (a) 63 bytes everywhere, Bonjour's limit, so one value goes everywhere.
   - (b) 64 characters, with Bonjour cut alone.

   *Recommend (a).*
9. **A Mac renamed while devices are connected.**
   - (a) Re-register at once.
   - (b) Kinds 2 and 18 at once, the network's name when the last device leaves, which spares older devices
     risk 2.

   *Recommend (a).*
10. **With no name for Sill, follow the computer name live** (today: read at launch)?
    - (a) Yes.
    - (b) No.

    *Recommend (a).*
11. **#118.** Noah's reply there reads as meant for #119.
    - (a) Treat #118 as answered by this feature, and reply once it ships.
    - (b) Something else he meant.

    *Recommend (a).*

## Progress

- 2026-11-18: plan written read-only. Read:
  - the code at 4e00c805;
  - #118, #119's replies and #199's diff;
  - the handoff's roadmap and mail notes;
  - the sibling plans' kind claims;
  - Apple's documentation of `UIDevice.name`, `UIDevice.model` and the entitlement;
  - RFC 6763's limits.

  Nothing built or run. Next: Noah's answers to the open decisions, then the branch.
- 2026-12-15 (branch `names`, pull request #542): built, open decisions taken as recommended (1a, 2a, 3a, 4a, 5a,
  6 not asked, 7a, 8a, 9a, 10 not done: read at launch). What was done, what was not and what was verified:
  docs/steps/2026-12-15-names.md. Changes from this plan: the device's nicknames are kept beside the groups
  (`Sill.macNicknames`, Mac ID to name), not in the saved record; the device's own name in the wire is "" on a
  pinned session for none, and no key elsewhere; StreamProtocol's file is `NameRules.swift` (a check's module
  cannot hold two `Names.swift`).
