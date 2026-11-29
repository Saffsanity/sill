#!/usr/bin/env python3
r"""Minimal Sill wire-format client for testing a host without a device.

usage: sillclient.py PORT [seconds] [desktop|none|window:ID] [flags...]
  --junk             also send two unknown message kinds (the host must skip them)
  --no-select        send no select at the start (the positional source is not sent): a device that
                     joins while something streams, as a device asks for the Desktop only when nothing
                     does (docs/remote-bundle-plan.md, H8: the flip waits for its viewport)
  --fps=N            send a viewport asking for N fps right after the select
  --fps-after=N@T    send a second viewport asking for N fps after T seconds
  --set=K=V[,K=V]@T  send a settings change (kind 17) T seconds in, with integer tokens 1, 2, 3...
                     in send order. Keys: maxFPS, bitrate, captureScale, prioritizeSpeed,
                     virtualDisplay, directWireless, sendAudio, virtualDesktop; booleans accept
                     1/0/true/false/on/off
  --room=WxH         every viewport this client sends (--fps=, --fps-after=, --room-after=) carries a room of
                     W×H device points (Viewport.room, phase 2b: the picture's room with Sill's controls hidden,
                     which tells the Mac a turn from a tap on Full Screen)
  --room-after=WxH@T a viewport with this room T seconds in (the --fps= rate, else 60), its panel as before
  --panel=WxH        the panel every viewport carries (its width and height: the space the picture has, which the
                     Mac fits a window and its Virtual Desktop to), 1117x642 when left out
  --view-after=PANEL[,ROOM]@T  from T seconds in the panel PANEL (WxH), and the room ROOM when given: one viewport
                     carrying them, as a device's when Full Screen goes on or off (the panel alone) or it turns (both)
  --screen=WxH@S[:phone]  every viewport carries the screen its picture is on (Viewport.screen, 2026-11-25): W×H
                     pixels held upright at S pixels a point, an iPhone's with ":phone" (an iPhone 15 Pro:
                     1179x2556@3:phone), else an iPad's; a Mac makes an iPhone's Virtual Desktop pixel for pixel
  --raw17=JSON@T     send this literal kind 17 payload T seconds in (split on the last @)
  --raw9=JSON@T      send this literal kind 9 payload (a viewport) T seconds in (split on the last @);
                     a host refuses one outside 1 to 16384 points a side or 0.25 to 4 for its scale,
                     and one that does not decode, with a "Viewport from … refused" line
  --pick=SRC@T       a timed selectSource: none, desktop or window:ID
  --stats            send ClientStats (kind 12) once a second as device "sillclient", so the host
                     logs a name for this client
  --expect=K=V[,...] at exit, compare the last kind 16's settings (and its top-level persistent,
                     virtualDisplayAvailable and sessionPaired; away from home, docs/remote-bundle-plan.md: its
                     away's homeBitrate, homeCaptureScale, awayBitrate, awayCaptureScale,
                     thisConnectionAway and awayRunning, missing when the host sent no away; and
                     linkState, its link's state, "fine" when it sent none): prints EXPECT ok or
                     EXPECT FAIL, exits 1 on failure
  --host=H           connect to H instead of 127.0.0.1 (an IPv4 or IPv6 address, or a name)
  --device=NAME      the name ClientStats reports (implies --stats); \n, \t, \xHH and \uXXXX escapes
                     are decoded, so control and bidi characters can be sent
  --big-payload=N    right after the select, send a header of an unknown kind announcing N payload
                     bytes (and none of them); the host should close the connection
  --flood=N          before the session, open N connections to the same door and reset each one
                     (SO_LINGER 0) before sending a byte
  --ping=S           a ping (kind 10) every S seconds (0.05 to 10; 1 when left out): 0.25 pings as a
                     device does, which a host's key repeat needs to hear a held key's device (KeyRepeat)
  --stop-ping@T      from T seconds in, send no more pings and no stats: a silent client
  --stop-read@T      from T seconds in, read nothing more (pings go on): a client that stopped draining
  --pairing-wanted@T send kind 21 ("show your pairing code") T seconds in
  --keyframe@T       send kind 44 (a keyframe request, empty: a device's picture was interrupted) T
                     seconds in: the host's encoder makes a keyframe, which every client gets (the
                     summary's "keyframes at"), at most one request a second per connection
  --next-display@T   send kind 47 (the Desktop button's tap while the Desktop streams, empty) T seconds in:
                     the Desktop moves to the Mac's next stop (DesktopDisplays). Only to a --synthetic host on
                     this Mac, whose stops are SILL_TEST_DISPLAYS' (any other host would step this Mac's own
                     displays and move its pointer). Each window list prints desktopDisplays=, desktopDisplay=
                     and names= when it says them, and desktopVirtual= (phase 2b: which stop is the Mac's Virtual
                     Desktop); --expect=desktopDisplay=N (or none), desktopDisplays=N and desktopVirtual=N (or none)
                     check the last list's at exit
  --gesture=NAME[,FINGERS]@T  send a trackpad gesture (kind 28) T seconds in: swipeUp, swipeDown,
                     swipeLeft, swipeRight, pinch or spread, and 3 or 4 fingers (3 when left out)
  --raw28=JSON@T     send this literal kind 28 payload T seconds in (split on the last @)
                     --gesture and --raw28 go only to a --synthetic host on this Mac, as input does:
                     it logs the shortcut it would post and posts nothing; any other host posts it
  --hello=VER[,PROTO] send a hello (kind 23) first, before the select, as a device from 2026-09-25 on does:
                     {"appVersion": VER, "protocol": PROTO, "device": the --device name, else "sillclient"};
                     --hello=none sends {} (a hello with nothing in it). Without it no hello is sent: an
                     older device, which a host with a device floor above 0 refuses
  --hello-delay=S    with --hello (or --audio): send it S seconds after the connection is up (TLS
                     included), and nothing before it: a device whose hello a host's device gate waits
                     for while the Mac changes something (its gate gives up after 2 s)
  --off-console-view the hello (sent even without --hello) says offConsoleView 1: this client shows a Mac's
                     off-console view (docs/off-console-plan.md); lists print offConsoleView=1 when they say it.
  --audio            the hello (sent even without --hello) lists "aac-eld": this client plays the Mac's
                     sound, so a host with Send Audio on sends it kind 43. Each format (type 1) is printed
                     on one line; the packets (type 2) are counted each second (aud=) with their seq
                     gaps, and summed at exit (AUDIO line: packets, epochs, segment starts, seq gaps,
                     the first and last packet's arrival, their age: arrival minus stamp)
The Mac's menus (kinds 24, 25 and 27; docs/menu-bar-plan.md). Tokens are shared with --set's: 1, 2, 3...
in send order. Each kind 24 is printed on one line: a top level ("menus v3 at 1.234s: File ▸ | …"),
a menu's items ("menu 4 v3 (answering 2) at …: 4.0 Set Label A ⌥⌘A | — | …"), a press's answer
("press 4.0 v3 (answering 3) at …: pressed=1"), with note=, stale=1 and more= when sent:
  --menus            a kind 27 without an id right after the select: the subscription (a top level is
                     read on the Mac, nothing is activated)
  --fetch=ID[xN][,TITLE]@T  N kind 27s for menu ID back to back (default 1), with the last top level's
                     version and TITLE, the title the menu was shown under (default: the one the last top
                     level or answer listed for ID; the host reads a menu only under its title)
  --press=ID[,TITLE]@T  a kind 25 for item ID; TITLE defaults to the one the last answer listed for ID
  --raw25=JSON@T, --raw27=JSON@T   these literal payloads (split on the last @)
  --expect-menus=TITLE[,TITLE...]  at exit, the last top level's titles in order: EXPECT-MENUS ok or
                     EXPECT-MENUS FAIL, exits 1 on failure
--fetch, --press, --raw25 and --raw27 open and choose the menus of whatever app the host has in front,
so they run only with SILL_TEST_MENU_PID set in this script's own environment, as for the host started
against the fixture (Scripts/menufixture.swift); without it they exit 2.
The Mac's pointer (kind 26; docs/pointer-visibility-plan.md):
  --pointer          print each kind 26 as "pointer at 1.234s x=0.5000 y=0.5000 inside=1 seen=0"
                     (inside=0 without x and y): where the Mac's pointer is while this client is not
                     moving it, and how many input messages (kind 8) the host had read from it
  --move=X,Y@T       a pointer move (kind 8) to the frame fractions X, Y, T seconds in
  --tap=X,Y@T        a move there, a left down and a left up: three kind 8 messages
  --key=USAGE@T      a key down and up (a USB HID usage, no modifiers): two kind 8 messages
  --key=USAGE,HOLD@T the down T seconds in and the up HOLD seconds later (a held key, which the Mac
                     repeats: KeyRepeat); meanwhile pings go four a second, as a device sends them (a
                     host repeats a key only while its device is heard from)
  --input=JSON@T     this literal kind 8 payload T seconds in (split on the last @), as written: an
                     input the flags above do not make, such as a scroll or a scroll gesture's phase
                     ({"scrollGesture":{"_0":"began","x":0.5,"y":0.5}}); one kind 8 message
                     --move, --tap, --key and --input go only to a --synthetic host on this Mac (the
                     process listening on PORT, by lsof and ps), which never posts input: anything
                     else exits 2
The clipboard (kind 32; docs/clipboard-plan.md). Each kind 32 received is printed on one line,
"clipboard at 1.234s: 12 bytes 'text…'", and the window list's clipboard= when the host says it:
  --clipboard        a kind 32 {} right after the select: the subscription (the host sends this client
                     what is copied on its pasteboard from then on; a --synthetic host's is a pasteboard of
                     its own, SILL_TEST_PASTEBOARD's name, never this Mac's clipboard)
  --copy=TEXT@T      a kind 32 with this text T seconds in (\n, \t, \xHH and \uXXXX escapes decoded), as a
                     device's Paste sends it: the host's pasteboard is set to it, and the other subscribers get it
  --copy-bytes=N@T   the same with N bytes of "x" (the cap is 262,144)
  --raw32=JSON@T     this literal kind 32 payload T seconds in (split on the last @), as written:
                     {"stop":true} ends the subscription
A locked Mac (docs/locked-mac-plan.md): the window list's line ends in locked=1 while the host says it is
locked (its lists then have no windows and no clipboard), and offConsole=1 while it says another user, the
login window or nobody is on its console; and these send what a locked Mac refuses:
  --dump=DIR         every message's arrival in DIR/messages.tsv (seconds in, kind, keyframe, bytes, and a
                     window list's windows, locked and offConsole), each parameter sets payload as
                     DIR/ps-N.bin and each keyframe as DIR/key-N.bin (N in arrival order, and DIR/index.tsv
                     says which parameter sets each keyframe came after): Scripts/lock-check/frames.swift
                     decodes them
  --raw7=JSON@T      this literal kind 7 payload (an app launch) T seconds in; its bundleID must start with
                     me.saffer.sill.test., which no app has, so an unlocked host launches nothing either
  --raw15=JSON@T     this literal kind 15 payload (a window's traffic light, {"id":N,"action":"close"}) T
                     seconds in, only to a --synthetic host on this Mac; one without SILL_TEST_NO_SCREEN lists
                     this Mac's windows and would press the button of the one with that id
  --expect=clipboard=TEXT  (with --expect's other keys, or alone) at exit, the last kind 32's text;
                     clipboard=none: none came
The remote door (TLS 1.3, both keys pinned; PORT is the remote door's):
  --tls              a session (ALPN sill/1) with this client's identity, pinning the Mac's key saved by
                     an earlier pairing in --identity (or given with --pin)
  --identity=DIR     this client's P-256 key and certificate, made on first use with /usr/bin/openssl
                     (DIR/key.pem, DIR/cert.pem), and the paired Mac (DIR/mac.json); required with --tls
  --pair-url=URL     pair first with a sill://pair link (the QR path: the Mac is pinned to its k before
                     a byte is sent), save the Mac, then run the session
  --pair-code=CODE   pair first with the typed code (no pin: the proofs bind both keys), then the session
  --pin=FP|none      pin this base64url fingerprint instead of the saved one; none accepts any key
  --expect-tls-fail  the session must be refused (a TLS error, or closed before any message): exits 0
                     when it is, 1 when a session is served
Pairing at home (a TLS home door: SillHost --pairing, or the bare app; PORT is the home door's):
  --pair-ask[=cable] ask to pair first (kind 19 "ask", with "cable": true given =cable), taking any Mac
                     key (or --pin's), and print kind 20. An ok with method "cable" is accepted only for
                     =cable: its macID must be the Mac's key's and its recognition key 32 bytes; the Mac
                     is saved, then the session runs
  --then-code=FILE   after "shown", read the code from FILE (waiting up to 5 s for 12 digits) and pair with
                     it over the same door, pinned to the key the ask saw; with --pair-url instead, pair by
                     the link after "shown"
  --pair-hold=S      open a pairing connection (ALPN sill-pair/1) that sends nothing for S seconds, then
                     print whether the host closed it first (HOLD closed at T s, or HOLD open); nothing else
  --pair-cancel      the device's Cancel: kind 19 "cancel" on a new pairing connection, after --pair-ask's
                     "shown" pinned to the key the ask saw, or alone (any key, or --pin's); prints kind 20
                     (always closed). The window that ask opened closes, withdrawn, its asker not quiet
  --pair-v=N         the kind 19's v (1 unless given): a host answers any other closed, with no try
                     counted (the compatibility floor: a later method or proof comes with a later v)
  --expect-pair=R    the pairing's last kind 20 must be R: ok (a proof checked), cable, shown, openOnMac,
                     locked, closed, code, busy, expired or stopped; prints EXPECT-PAIR ok or EXPECT-PAIR
                     FAIL (exit 1). A match that is not a pairing ends the run with exit 0
The camera (kind 46; docs/camera-plan.md §13.2), only to a --synthetic test host with SILL_TEST_CAMERA. Each type 3
(the Mac's demand) is printed on one line, "camera demand at 1.234s: 640x360@30 keyframe=1 maxBitrate=625000 token=1",
each change of kind 16's camera as "camera state at 1.234s: inUse app=Test" (holder= with another), and the window
list's camera= when it says it:
  --camera=FILE      the hello (sent even without --hello) says camera 1; when a list says camera 1 this client
                     offers its front camera (type 1), and while kind 16's camera says inUse it sends FILE's
                     frames (Scripts/camera/fixture-640x360.bin, made by Scripts/camera/make-fixture.swift with
                     VideoToolbox's software encoder) at their rate: a new epoch's format each time it becomes
                     wanted, then type 2 frames from the keyframe on, looping, again from the keyframe when a
                     demand asks for one. A CAMERA line at exit counts them
  --camera-claim@T   a type 1 claim T seconds in: Share Camera just turned on, so this client becomes the camera
  --camera-stop@T    a type 1 stop T seconds in: Share Camera off; no frame after it
  --camera-pause=REASON@T  a type 1 pause (background, multitasking, busy, scanner, thermal, denied, unavailable,
                     or none to end it) T seconds in; no frame while it pauses
  --raw46=HEX@T      this literal kind 46 payload T seconds in, as hex (a hostile or malformed one)
  --camera-corrupt=N with --camera: the Nth frame this session sends (from 1) carries bytes no decoder reads instead of
                     its access unit (its header and keyframe flag kept), once; a line says when it went
  --expect=cameraState=S,camera=N  (with --expect's other keys, or alone) at exit, the last kind 16's
                     camera state (none when it said none) and the last window list's camera (none)
  --camera-pad=N     with --camera: each frame padded to N bytes with a filler-data NAL unit (HEVC type 38, which a
                     decoder skips), so the fixture loads a slow link as a 720p camera does (H11)
  --camera-pace      with --camera: a stand-in for the device's pacing (CameraPacing, docs/camera-plan.md §6.2): a frame
                     goes only while the bytes this Mac's kernel holds for the connection unacknowledged (SO_NWRITE)
                     are within the budget, the larger of 16 KB and 40 ms of what the connection carried in the last
                     second; otherwise it is skipped, and the next to go is the fixture's keyframe. The CAMERA line
                     counts the skips
  --wall             each key and tap's line also says when it was due and when it went, in this Mac's wall clock
                     ("due 1732456789.123456 sent 1732456789.124001"), so a gate can time its arrival at the host
The camera's flags (and the input flags) may also go to a Scripts/sillrelay.py on this Mac whose --to is a --synthetic
host's port on this Mac.
A pin mismatch exits 3 before sending a byte. Kinds 18 (verified with `openssl dgst -sha256 -verify`
and against the Mac ID), 20 and 22 (its reason, then message, minimumVersion and reconnect when sent)
are printed one line each; a session prints the order of the
kinds it received first (the catalog). Pairing prints PAIR ok or PAIR FAIL with the reason.
At exit a LINK line gives the pong round trip (p50/p95/max over every pong), the keyframes' arrival
times, the frames received in each 5 s window, and the frames' age (host timestamp to arrival; the
same clock when both run on one Mac).
Once a second it prints the frames, their payload in kB (the encoder's output), ticks, cursor
shapes and the last ping's round trip. Every kind 16 (host settings) is printed on one line with
its arrival time; dw= is Direct Wireless
(1, 0, or - when the host did not report it: an older host); paired= is sessionPaired, whether this
session's key is on the Mac's trust list, the one kind of session it takes Direct Wireless from (1, 0,
or - from a host before 2026-10-29); away= (only when the host sent it) is
h:HOME_BITRATE/SCALE,a:AWAY_BITRATE/SCALE,this=1|0,run=1|0, and link= (only while the host reports
the link behind or stalled) STATE,withheld=N,bitrate=B,carried=KBPS|-,suggested=B/SCALE|-. Flags may come in any
order after the positional arguments. Everything is checked before connecting: an unknown flag, a
--set or --expect key that is not one of theirs, or a value that does not parse stops the script
with status 2 (--raw17, --raw9 and --input go out as written). Find PORT with: lsof -nP -iTCP -sTCP:LISTEN -a -p <pid>.
The --synthetic hosts do not advertise over Bonjour, so this is the only way to reach them."""
import json, re, socket, struct, sys, time

KIND = {0:"ps",1:"frame",2:"list",3:"thumb",4:"icon",5:"apps",11:"pong",13:"tick",14:"cursor",16:"settings",18:"macinfo",20:"pairresult",22:"goodbye",24:"menu",26:"pointer",32:"clipboard",43:"audio",46:"camera"}
BOOL = {"1": True, "0": False, "true": True, "false": False, "on": True, "off": False, "yes": True, "no": False}
BOOL_KEYS = {"prioritizeSpeed", "virtualDisplay", "directWireless", "sendAudio", "persistent", "virtualDisplayAvailable",
             "thisConnectionAway", "awayRunning", "sessionPaired", "virtualDesktop", "virtualDesktopAvailable", "virtualDesktopShown"}
# What --set may send: HostSettingsChange's eight fields. The host drops any other key without a
# word, so a misspelt one would only show up as an unchanged answer.
SET_KEYS = {"maxFPS", "bitrate", "captureScale", "prioritizeSpeed", "virtualDisplay", "directWireless", "sendAudio", "virtualDesktop"}
# The Virtual Desktop as this connection sees it (kind 16's virtualDesktopState, phase 2b): available, shown, its size
# ("1218x800@2", or none) and rate.
VD_KEYS = {"virtualDesktopAvailable", "virtualDesktopShown", "virtualDesktopSize", "virtualDesktopHz"}
# Away from home (docs/remote-bundle-plan.md): read from the state's `away`, and its `link`'s state.
AWAY_KEYS = {"homeBitrate", "homeCaptureScale", "awayBitrate", "awayCaptureScale", "thisConnectionAway", "awayRunning"}
# The Desktop's stops (DesktopDisplays), from the last window list: a number, or none for a list without it.
LIST_KEYS = {"desktopDisplay", "desktopDisplays", "desktopVirtual"}
# The camera (kind 46): kind 16's camera state, and the window list's camera.
CAMERA_KEYS = {"cameraState", "camera"}
CAMERA_PAUSES = ("waiting", "background", "multitasking", "busy", "scanner", "thermal", "denied", "unavailable", "none")
EXPECT_KEYS = SET_KEYS | {"persistent", "virtualDisplayAvailable", "sessionPaired", "linkState", "clipboard"} | AWAY_KEYS | LIST_KEYS | VD_KEYS | CAMERA_KEYS
TIMED = ("set", "raw17", "raw9", "pick", "fps-after", "room-after", "view-after", "stop-ping", "stop-read", "pairing-wanted", "keyframe", "fetch", "press", "raw25",
         "raw27", "move", "tap", "key", "input", "gesture", "raw28", "copy", "copy-bytes", "raw32", "raw7", "raw15", "next-display",
         "camera-claim", "camera-stop", "camera-pause", "raw46")
INPUT = ("move", "tap", "key", "input")
# What --gesture may send: TrackpadGesture's six names (Gesture.swift). Anything else goes with --raw28.
GESTURES = ("swipeUp", "swipeDown", "swipeLeft", "swipeRight", "pinch", "spread")
VALUED = ("host", "device", "big-payload", "flood", "identity", "pair-url", "pair-code", "pin", "hello", "hello-delay", "then-code",
          "pair-hold", "expect-pair", "pair-v", "expect-menus", "ping", "dump", "room", "panel", "screen", "camera", "camera-corrupt",
          "camera-pad")
PAIR_RESULTS = ("ok", "cable", "shown", "openOnMac", "locked", "closed", "code", "busy", "expired", "stopped")
# Sends that read or press the host's menus: only against a host started with the fixture's pid.
MENU_SENDS = ("fetch", "press", "raw25", "raw27")

def msg(kind, payload=b"", key=False):
    return struct.pack(">BdBI", kind, time.time(), 1 if key else 0, len(payload)) + payload

def source(spec):
    if spec == "desktop": return {"desktop": {}}
    if spec == "none": return {"none": {}}
    if spec.startswith("window:") and spec[7:].isdigit(): return {"window": {"_0": int(spec[7:])}}
    raise ValueError(f"not a source: {spec!r} (desktop, none or window:ID)")

def number(v, what, kind=int):
    try: return kind(v)
    except ValueError: raise ValueError(f"{what}: not a number: {v!r}") from None

def value(k, v):
    if k in BOOL_KEYS:
        if v.lower() not in BOOL: raise ValueError(f"{k}: not a boolean: {v!r} (1/0/true/false/on/off)")
        return BOOL[v.lower()]
    if k == "linkState":
        if v not in ("fine", "behind", "stalled"): raise ValueError(f"linkState: fine, behind or stalled, got {v!r}")
        return v
    if k == "clipboard":
        return None if v == "none" else unescape(v)
    if k in LIST_KEYS or k == "camera":
        return None if v == "none" else number(v, k)
    if k == "virtualDesktopSize":
        return None if v == "none" else v
    if k == "cameraState":
        return None if v == "none" else v
    if k in ("captureScale", "homeCaptureScale", "awayCaptureScale"):
        f = number(v, k, float); return int(f) if f.is_integer() else f   # an integer, as a device-less script would send it
    return number(v, k)

def room_size(text, flag):
    m = re.fullmatch(r"(\d+(?:\.\d+)?)x(\d+(?:\.\d+)?)", text)
    if not m: raise ValueError(f"{flag}: WxH in points, got {text!r}")
    return (float(m.group(1)), float(m.group(2)))

def screen_of(text):
    """--screen's WxH@S[:phone]: Viewport.screen's JSON object."""
    m = re.fullmatch(r"(\d+)x(\d+)@(\d+(?:\.\d+)?)(:phone)?", text)
    if not m: raise ValueError(f"--screen: WxH@S[:phone] in pixels, got {text!r}")
    return {"pixelWidth": int(m.group(1)), "pixelHeight": int(m.group(2)), "scale": float(m.group(3)), "phone": m.group(4) is not None}

def view_sizes(text):
    """--view-after's PANEL[,ROOM]: the panel, and the room or None."""
    p, comma, r = text.partition(",")
    return (room_size(p, "--view-after"), room_size(r, "--view-after") if comma else None)

def pairs(body, keys, flag):
    out = {}
    for kv in body.split(","):
        k, eq, v = kv.partition("=")
        if not eq: raise ValueError(f"{flag}: expected K=V, got {kv!r}")
        if k not in keys: raise ValueError(f"{flag}: unknown key {k!r} (keys: {', '.join(sorted(keys))})")
        out[k] = value(k, v)
    return out

def gesture(text):
    name, _, fingers = text.partition(",")
    if name not in GESTURES: raise ValueError(f"--gesture: not a gesture: {name!r} ({', '.join(GESTURES)})")
    n = number(fingers, "--gesture's fingers") if fingers else 3
    if n not in (3, 4): raise ValueError(f"--gesture: 3 or 4 fingers, not {n}")
    return {"gesture": name, "fingers": n}

def fractions(text, flag):
    """X,Y for --move and --tap: two finite numbers, frame fractions (outside 0…1 is allowed)."""
    x, comma, y = text.partition(",")
    if not comma: raise ValueError(f"{flag}: expected X,Y, got {text!r}")
    xy = (number(x, f"{flag}'s X", float), number(y, f"{flag}'s Y", float))
    if not all(v == v and abs(v) != float("inf") for v in xy): raise ValueError(f"{flag}: X and Y must be finite")
    return xy

def usage(text):
    """--key's USB HID usage, 0 to 65535."""
    u = number(text, "--key")
    if not 0 <= u <= 65535: raise ValueError(f"--key: a HID usage from 0 to 65535, got {u}")
    return u

def held_key(text):
    """--key's USAGE[,HOLD]: the usage, and how long it is held (None: down and up at once)."""
    u, comma, hold = text.partition(",")
    if not comma: return usage(u), None
    h = number(hold, "--key's HOLD", float)
    if not (h == h and 0 < h < 3600): raise ValueError(f"--key: HOLD is seconds, more than 0, got {hold!r}")
    return usage(u), h

def synthetic_listener(port, through_relay=True):
    """Whether every process listening on this Mac's TCP `port` is a --synthetic host (lsof, ps): the only
    hosts that never post input, whatever their launcher may do. Nothing listening is not one. A
    Scripts/sillrelay.py counts when its --to is 127.0.0.1 (or ::1, localhost) and a --synthetic host listens
    there (one relay deep): the camera's pacing gate (H11) shapes the link in front of a test host."""
    try:
        pids = subprocess.run(["/usr/sbin/lsof", "-nP", f"-iTCP:{port}", "-sTCP:LISTEN", "-t"],
                              capture_output=True, text=True, timeout=10).stdout.split()
        if not pids: return False
        for pid in set(pids):
            args = subprocess.run(["/bin/ps", "-o", "args=", "-p", pid], capture_output=True, text=True, timeout=10).stdout.split()
            if "--synthetic" in args: continue
            if not through_relay or not any(a.endswith("/sillrelay.py") or a == "sillrelay.py" for a in args): return False
            to = next((args[i + 1] for i, a in enumerate(args[:-1]) if a == "--to"), None) \
                or next((a[len("--to="):] for a in args if a.startswith("--to=")), None)
            h, _, p = (to or "").rpartition(":")
            if h.strip("[]") not in ("127.0.0.1", "::1", "localhost") or not p.isdigit(): return False
            if not synthetic_listener(int(p), through_relay=False): return False
        return True
    except (OSError, subprocess.SubprocessError):
        return False

def unescape(text):
    """\\n, \\t, \\r, \\\\, \\xHH and \\uXXXX in a --device value, so a test can send control and bidi characters."""
    def repl(m):
        e = m.group(0)
        if e[1] in "xu": return chr(int(e[2:], 16))
        return {"n": "\n", "t": "\t", "r": "\r", "\\": "\\"}[e[1]]
    return re.sub(r"\\(x[0-9a-fA-F]{2}|u[0-9a-fA-F]{4}|[ntr\\])", repl, text)

# MARK: the remote door's crypto (standard library, and /usr/bin/openssl for keys and signatures)
import base64, hashlib, hmac, os, ssl, subprocess, tempfile, urllib.parse
def b64u(b): return base64.urlsafe_b64encode(b).decode().rstrip("=")
def b64u_decode(t):
    if not re.fullmatch(r"[A-Za-z0-9_-]*", t or ""): raise ValueError(f"not base64url: {t!r}")
    return base64.urlsafe_b64decode(t + "=" * (-len(t) % 4))
CROCK = "0123456789ABCDEFGHJKMNPQRSTVWXYZ"
def macid(fp):
    n = int.from_bytes(fp[:10], "big")
    return "".join(CROCK[(n >> (75 - 5 * i)) & 31] for i in range(16))
DAMM = [[0,3,1,7,5,9,8,6,4,2],[7,0,9,2,1,5,4,8,6,3],[4,2,0,6,8,7,1,3,5,9],[1,7,5,0,9,8,3,4,2,6],[6,1,2,3,0,4,5,9,7,8],
        [3,6,7,4,2,0,9,5,8,1],[5,8,6,9,7,2,0,1,3,4],[8,9,4,5,3,6,2,0,1,7],[9,4,3,8,6,1,7,2,0,5],[2,5,8,1,4,3,6,7,9,0]]
def damm(digits):
    i = 0
    for d in digits: i = DAMM[i][int(d)]
    return i
def tlv(b, i):
    tag = b[i]; n = b[i + 1]; i += 2
    if n & 0x80:
        k = n & 0x7F; n = int.from_bytes(b[i:i + k], "big"); i += k
    return tag, i, i + n
def spki(der):
    """A certificate's SubjectPublicKeyInfo TLV: the 6th field of TBSCertificate after the optional [0] version."""
    _, cs, _ = tlv(der, 0); _, ts, te = tlv(der, cs)
    fields, i = [], ts
    while i < te:
        tag, _, end = tlv(der, i); fields.append((tag, i, end)); i = end
    if fields[0][0] == 0xA0: fields = fields[1:]
    _, start, end = fields[5]
    return der[start:end]
SPKI_PREFIX = bytes.fromhex("3059301306072a8648ce3d020106082a8648ce3d030107034200")
def parse_link(url):
    u = urllib.parse.urlsplit(url)
    if u.scheme.lower() != "sill" or u.netloc.lower() != "pair": raise ValueError("--pair-url: not a sill://pair link")
    q = urllib.parse.parse_qs(u.query, keep_blank_values=True)
    one = lambda k: (q.get(k) or [None])[0] if len(q.get(k, [])) == 1 else None
    if one("v") != "1": raise ValueError("--pair-url: v is not 1")
    k = b64u_decode(one("k") or ""); sec = b64u_decode(one("s") or "")
    if len(k) != 32 or len(sec) != 16: raise ValueError("--pair-url: k or s malformed")
    if one("m") != macid(k): raise ValueError("--pair-url: m is not the Mac ID of k")
    p = int(one("p") or "0")
    if not 1 <= p <= 65535: raise ValueError("--pair-url: p malformed")
    return {"fp": k, "secret": sec, "port": p, "name": one("n") or "Mac", "addresses": q.get("a", []), "macID": one("m")}
def ensure_identity(d):
    os.makedirs(d, mode=0o700, exist_ok=True)
    key, cert = os.path.join(d, "key.pem"), os.path.join(d, "cert.pem")
    if not os.path.exists(cert):
        subprocess.run(["/usr/bin/openssl", "ecparam", "-name", "prime256v1", "-genkey", "-noout", "-param_enc", "named_curve", "-out", key],
                       check=True, capture_output=True)
        os.chmod(key, 0o600)
        subprocess.run(["/usr/bin/openssl", "req", "-x509", "-new", "-key", key, "-subj", "/CN=sillclient", "-days", "3650", "-out", cert],
                       check=True, capture_output=True)
    der = base64.b64decode("".join(l for l in open(cert).read().splitlines() if "-----" not in l))
    return key, cert, hashlib.sha256(spki(der)).digest()
def tls_connect(alpn, pin):
    """TLS 1.3 to the remote door with this client's identity and one ALPN. `pin` (32 bytes) must equal
    the Mac's SPKI hash or the script exits 3 before sending a byte; None accepts any key (the typed
    pairing path, and --pin=none). Returns (socket, the Mac's fingerprint)."""
    key, cert, _ = ensure_identity(identity_dir)
    ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_CLIENT)
    ctx.minimum_version = ssl.TLSVersion.TLSv1_3; ctx.maximum_version = ssl.TLSVersion.TLSv1_3
    ctx.check_hostname = False; ctx.verify_mode = ssl.CERT_NONE        # trust is the pin below
    ctx.load_cert_chain(cert, key)
    ctx.set_alpn_protocols([alpn])
    raw = socket.create_connection((host, port), timeout=10)
    s = ctx.wrap_socket(raw, server_hostname="sill")
    fp = hashlib.sha256(spki(s.getpeercert(binary_form=True))).digest()
    if pin is not None and fp != pin:
        print(f"PIN MISMATCH: the Mac presented {b64u(fp)[:10]}…, expected {b64u(pin)[:10]}…; nothing sent"); s.close(); sys.exit(3)
    got = s.selected_alpn_protocol()
    if got != alpn:
        print(f"ALPN MISMATCH: {got!r}"); s.close(); sys.exit(4)
    print(f"  tls {s.version()} {s.cipher()[0]} alpn {got}, the Mac {b64u(fp)[:10]}…{' (pinned)' if pin else ''}")
    return s, fp
def read_message(s, timeout):
    s.settimeout(timeout); buf = b""
    while len(buf) < 14:
        c = s.recv(14 - len(buf))
        if not c: return None
        buf += c
    kind, ts, key, ln = struct.unpack(">BdBI", buf)
    payload = b""
    while len(payload) < ln:
        c = s.recv(ln - len(payload))
        if not c: return None
        payload += c
    return kind, payload
def verify_macinfo(payload, pin):
    """kind 18: the signature with openssl over the exact info bytes, the Mac ID against the key,
    and the key against the pin when there is one. Returns (verified, info dict)."""
    d = json.loads(payload)
    info = base64.b64decode(d["info"]); point = base64.b64decode(d["key"]); sig = base64.b64decode(d["sig"])
    spki_der = SPKI_PREFIX + point
    with tempfile.TemporaryDirectory() as t:
        open(os.path.join(t, "pub.pem"), "w").write("-----BEGIN PUBLIC KEY-----\n" + base64.encodebytes(spki_der).decode() + "-----END PUBLIC KEY-----\n")
        open(os.path.join(t, "info"), "wb").write(info); open(os.path.join(t, "sig"), "wb").write(sig)
        r = subprocess.run(["/usr/bin/openssl", "dgst", "-sha256", "-verify", os.path.join(t, "pub.pem"), "-signature", os.path.join(t, "sig"),
                            os.path.join(t, "info")], capture_output=True, text=True)
    fp = hashlib.sha256(spki_der).digest(); i = json.loads(info)
    ok = r.returncode == 0 and "Verified OK" in r.stdout and i.get("macID") == macid(fp) and (pin is None or fp == pin)
    return ok, i
pair_results = []      # every kind 20 of the pairing phase, in order (--expect-pair checks the last)
def pair(url=None, code=None, pin=None):
    """One pairing connection (ALPN sill-pair/1): kind 19 out, kind 20 back. Saves the Mac on ok.
    `url` pairs by the QR link (pinned to its k), `code` by the typed code (pinned to `pin` when the
    ask saw the Mac's key, else to nothing: the proofs bind both keys)."""
    url = url if url is not None else pair_url
    code = code if code is not None else pair_code
    key, cert, fp_dev = ensure_identity(identity_dir)
    if url:
        lk = parse_link(url) if url != pair_url else link
        s, fp_mac = tls_connect("sill-pair/1", lk["fp"])
        k, method = lk["secret"], "qr"
    else:
        s, fp_mac = tls_connect("sill-pair/1", pin)
        t0 = time.time()
        k = hashlib.pbkdf2_hmac("sha256", code.encode(), b"sill-pair-v1" + fp_mac, 600_000, 32); method = "code"
        print(f"  code key derived in {1000 * (time.time() - t0):.0f} ms")
    proof = hmac.new(k, b"sill-pair-v1 device\x00" + fp_dev + fp_mac, hashlib.sha256).digest()
    req = {"v": pair_v, "method": method, "proof": b64u(proof), "name": device, "model": "sillclient"}
    s.sendall(msg(19, json.dumps(req).encode()))
    try:
        m = read_message(s, 15)
    except (OSError, ssl.SSLError) as e:
        print(f"PAIR FAIL: {e}"); return False
    s.close()
    if m is None or m[0] != 20: print(f"PAIR FAIL: no kind 20 ({m[0] if m else 'EOF'})"); return False
    r = json.loads(m[1]); print(f"  pairResult: {json.dumps(r, sort_keys=True)}")
    pair_results.append(r)
    if not r.get("ok"): print(f"PAIR FAIL: {r.get('reason')}"); return False
    want = hmac.new(k, b"sill-pair-v1 mac\x00" + fp_mac + fp_dev, hashlib.sha256).digest()
    if not hmac.compare_digest(b64u_decode(r.get("proof", "")), want): print("PAIR FAIL: proof_M does not check"); return False
    if r.get("macID") != macid(fp_mac): print("PAIR FAIL: macID is not the Mac's key"); return False
    with open(os.path.join(identity_dir, "mac.json"), "w") as f:
        json.dump({"fingerprint": b64u(fp_mac), "macID": r["macID"], "name": r.get("name"), "recognitionKey": r.get("recognitionKey")}, f)
    print(f"PAIR ok: {r.get('name')} ({r['macID']}), proof_M checked, pin saved")
    return True

def ask(cable, pin=None):
    """The home door's "pair me" (kind 19 "ask"): returns (kind 20 as a dict or None, the Mac's key).
    A proof-less ok is taken only as the answer to an ask that said cable: true, with the macID of
    the key this connection saw and a 32-byte recognition key; then the Mac is saved."""
    ensure_identity(identity_dir)
    s, fp_mac = tls_connect("sill-pair/1", pin)
    req = {"v": pair_v, "method": "ask", "proof": "", "name": device, "model": "sillclient"}
    if cable: req["cable"] = True
    s.sendall(msg(19, json.dumps(req).encode()))
    try:
        m = read_message(s, 15)
    except (OSError, ssl.SSLError) as e:
        print(f"ASK FAIL: {e}"); return None, fp_mac
    s.close()
    if m is None or m[0] != 20: print(f"ASK FAIL: no kind 20 ({m[0] if m else 'EOF'})"); return None, fp_mac
    r = json.loads(m[1]); print(f"  pairResult: {json.dumps(r, sort_keys=True)}")
    if not r.get("ok"):
        pair_results.append(r)
        print(f"ASK {r.get('reason')}"); return r, fp_mac
    # An ok this client refuses counts as "refused" for --expect-pair, never as a pairing.
    if not cable or r.get("method") != "cable" or r.get("proof"):
        pair_results.append({"ok": False, "reason": "refused"})
        print("ASK FAIL: an ok without a proof for an ask that did not claim the cable; nothing saved"); return None, fp_mac
    rk = b64u_decode(r.get("recognitionKey") or "")
    if r.get("macID") != macid(fp_mac) or len(rk) != 32:
        pair_results.append({"ok": False, "reason": "refused"})
        print("ASK FAIL: the cable's ok names another Mac key, or no recognition key; nothing saved"); return None, fp_mac
    pair_results.append(r)
    with open(os.path.join(identity_dir, "mac.json"), "w") as f:
        json.dump({"fingerprint": b64u(fp_mac), "macID": r["macID"], "name": r.get("name"), "recognitionKey": r.get("recognitionKey")}, f)
    print(f"PAIR ok: {r.get('name')} ({r['macID']}) over the cable, pin saved")
    return r, fp_mac

def cancel_ask(pin=None):
    """--pair-cancel: the device's Cancel (kind 19 "cancel"); the answer is always closed."""
    ensure_identity(identity_dir)
    s, fp_mac = tls_connect("sill-pair/1", pin)
    req = {"v": pair_v, "method": "cancel", "proof": "", "name": device, "model": "sillclient"}
    s.sendall(msg(19, json.dumps(req).encode()))
    try:
        m = read_message(s, 15)
    except (OSError, ssl.SSLError) as e:
        print(f"CANCEL FAIL: {e}"); return None
    s.close()
    if m is None or m[0] != 20: print(f"CANCEL FAIL: no kind 20 ({m[0] if m else 'EOF'})"); return None
    r = json.loads(m[1]); print(f"  pairResult: {json.dumps(r, sort_keys=True)}")
    pair_results.append(r)
    print(f"CANCEL {r.get('reason')}")
    return r

def read_code(path, wait=5.0):
    """--then-code: the 12 digits in `path`, waiting up to `wait` s for the file to hold them."""
    deadline = time.time() + wait
    while True:
        try:
            text = re.sub(r"[ -]", "", open(path).read().strip())
            if re.fullmatch(r"\d{12}", text) and damm(text) == 0: return text
        except OSError:
            pass
        if time.time() >= deadline: return None
        time.sleep(0.05)

def result_word(r):
    if r is None: return None
    if r.get("ok"): return "cable" if r.get("method") == "cable" else "ok"
    return r.get("reason")

def check_expect_pair():
    """--expect-pair: the pairing phase's last kind 20 against the wanted word; exits 1 on a miss."""
    got = result_word(pair_results[-1]) if pair_results else None
    if got == expect_pair: print("EXPECT-PAIR ok"); return True
    print(f"EXPECT-PAIR FAIL: want {expect_pair}, got {got}"); sys.exit(1)

args = sys.argv[1:]
pos = [a for a in args if not a.startswith("--")]
flags = [a for a in args if a.startswith("--")]
# Timed sends as (time, argument order, name, text, parsed), sorted: equal times go out in the
# order given. Every body is parsed here, before connecting, so a bad one fails at once instead of
# after the stream has started.
events = []
holds = []     # (from, to) seconds in: a key held (--key=USAGE,HOLD@T), while pings go four a second
try:
    if not pos: raise ValueError("no PORT (usage: sillclient.py PORT [seconds] [desktop|none|window:ID] [flags...])")
    port = number(pos[0], "PORT"); dur = number(pos[1], "seconds", float) if len(pos) > 1 else 12
    sel = source(pos[2] if len(pos) > 2 else "desktop")
    for i, a in enumerate(flags):
        bare = re.fullmatch(r"--(stop-ping|stop-read|pairing-wanted|keyframe|next-display|camera-claim|camera-stop)@([^=]*)", a)     # timed flags without a value
        name, _, body = (bare.group(1), "", "@" + bare.group(2)) if bare else a[2:].partition("=")
        if name in TIMED:
            text, at, t = body.rpartition("@")
            if not at: raise ValueError(f"--{name}: no @T (seconds in) in {a!r}")
            if name in ("stop-ping", "stop-read", "pairing-wanted", "keyframe", "next-display", "camera-claim", "camera-stop") and text: raise ValueError(f"--{name}@T takes no value")
            if name == "camera-pause" and text not in CAMERA_PAUSES: raise ValueError(f"--camera-pause: one of {', '.join(CAMERA_PAUSES)}")
            if name == "raw46":
                try: bytes.fromhex(text)
                except ValueError: raise ValueError(f"--raw46: hex bytes, got {text[:40]!r}") from None
            if name in MENU_SENDS and not os.environ.get("SILL_TEST_MENU_PID"):
                raise ValueError("--fetch and --press would open and choose the menus of whatever app this Mac has in front; "
                                 "run them against a host started with SILL_TEST_MENU_PID.")
            if name == "fetch":
                idpart, comma, ftitle = text.partition(",")
                m = re.fullmatch(r"(.+?)(?:x(\d+))?", idpart)
                if not m: raise ValueError(f"--fetch: ID[xN][,TITLE], got {text!r}")
                parsed = (m.group(1), int(m.group(2) or 1), ftitle if comma else None)
            elif name == "press":
                pid_, comma, ptitle = text.partition(",")
                if not pid_: raise ValueError(f"--press: ID[,TITLE], got {text!r}")
                parsed = (pid_, ptitle if comma else None)
            else:
                parsed = (pairs(text, SET_KEYS, "--set") if name == "set" else source(text) if name == "pick"
                          else number(text, "--fps-after") if name == "fps-after"
                          else room_size(text, "--room-after") if name == "room-after"
                          else view_sizes(text) if name == "view-after"
                          else fractions(text, f"--{name}") if name in ("move", "tap")
                          else gesture(text) if name == "gesture"
                          else unescape(text) if name == "copy"
                          else "x" * number(text, "--copy-bytes") if name == "copy-bytes"
                          else held_key(text) if name == "key" else text)
            at_t = number(t, f"--{name}'s @T", float)
            if name == "key" and parsed[1] is not None:
                # A held key: its down now and its up HOLD seconds later, pinging as a device meanwhile.
                events.append((at_t, i, name, text, (parsed[0], "down")))
                events.append((at_t + parsed[1], i, name, text, (parsed[0], "up")))
                holds.append((at_t, at_t + parsed[1]))
            else:
                events.append((at_t, i, name, text, (parsed[0], None) if name == "key" else parsed))
        elif name in VALUED:
            if not body: raise ValueError(f"--{name} needs a value")
            if name in ("big-payload", "flood") and number(body, f"--{name}") < 1: raise ValueError(f"--{name} must be at least 1")
        elif a not in ("--junk", "--stats", "--tls", "--expect-tls-fail", "--menus", "--pointer", "--audio", "--no-select", "--pair-ask",
                       "--off-console-view", "--camera-pace", "--wall",
                       "--clipboard", "--pair-ask=cable", "--pair-cancel") and not a.startswith(("--fps=", "--expect=")):
            raise ValueError(f"unknown flag {a!r}")
    events.sort(key=lambda e: (e[0], e[1]))
    expect = next((pairs(a[9:], EXPECT_KEYS, "--expect") for a in flags if a.startswith("--expect=")), None)
    fps_now = next((number(a[6:], "--fps") for a in flags if a.startswith("--fps=")), None)
    def valued(name, default=None):
        return next((a.partition("=")[2] for a in flags if a.startswith(f"--{name}=")), default)
    host = valued("host", "127.0.0.1")
    dump_dir = valued("dump")
    room = room_size(valued("room"), "--room") if valued("room") is not None else None
    panel = room_size(valued("panel"), "--panel") if valued("panel") is not None else (1117.0, 642.0)
    screen = screen_of(valued("screen")) if valued("screen") is not None else None
    if dump_dir is not None: os.makedirs(dump_dir, exist_ok=True)
    device = unescape(valued("device")) if valued("device") is not None else None
    big_payload = number(valued("big-payload"), "--big-payload") if valued("big-payload") else None
    flood = number(valued("flood"), "--flood") if valued("flood") else 0
    pair_ask = "--pair-ask" in flags or "--pair-ask=cable" in flags
    pair_cancel = "--pair-cancel" in flags
    ask_cable = "--pair-ask=cable" in flags
    then_code = valued("then-code"); expect_pair = valued("expect-pair")
    pair_v = number(valued("pair-v"), "--pair-v") if valued("pair-v") is not None else 1
    pair_hold = number(valued("pair-hold"), "--pair-hold", float) if valued("pair-hold") else None
    tls = ("--tls" in flags or valued("pair-url") is not None or valued("pair-code") is not None or pair_ask or pair_cancel
           or pair_hold is not None)
    identity_dir = valued("identity")
    pair_url = valued("pair-url"); pair_code = valued("pair-code"); pin_arg = valued("pin")
    expect_tls_fail = "--expect-tls-fail" in flags
    if tls and not identity_dir: raise ValueError("--tls, --pair-url, --pair-code, --pair-ask and --pair-hold need --identity=DIR")
    if pair_url and pair_code: raise ValueError("--pair-url or --pair-code, not both")
    if then_code and not pair_ask: raise ValueError("--then-code needs --pair-ask")
    if then_code and (pair_url or pair_code): raise ValueError("--then-code, --pair-url or --pair-code after an ask, not two")
    if pair_ask and pair_code: raise ValueError("--pair-ask with --then-code=FILE (its code is read after the ask), not --pair-code")
    if expect_pair is not None and expect_pair not in PAIR_RESULTS: raise ValueError(f"--expect-pair: one of {', '.join(PAIR_RESULTS)}")
    if expect_pair is not None and not (pair_ask or pair_url or pair_code or pair_cancel): raise ValueError("--expect-pair needs --pair-ask, --pair-url, --pair-code or --pair-cancel")
    if pair_cancel and (then_code or pair_url or pair_code): raise ValueError("--pair-cancel ends the pairing: not with --then-code, --pair-url or --pair-code")
    if pair_hold is not None and (pair_hold <= 0 or pair_ask or pair_url or pair_code): raise ValueError("--pair-hold=S (S > 0) runs alone")
    if pair_url: link = parse_link(pair_url)
    if pair_code:
        pair_code = re.sub(r"[ -]", "", pair_code)
        if not re.fullmatch(r"\d{12}", pair_code): raise ValueError("--pair-code: 12 digits")
        if damm(pair_code) != 0: raise ValueError("--pair-code: the check digit does not match (a typo)")
    if pin_arg and pin_arg != "none" and len(b64u_decode(pin_arg)) != 32: raise ValueError("--pin: a base64url SHA-256 or none")
    hello_arg = valued("hello")
    expect_menus = valued("expect-menus")
    expect_menus = expect_menus.split(",") if expect_menus is not None else None
    if hello_arg is not None and hello_arg != "none":
        hv, _, hp = hello_arg.partition(",")
        if not hv: raise ValueError("--hello: VERSION[,PROTOCOL] or none")
        if hp: number(hp, "--hello's protocol")
    hello_delay = number(valued("hello-delay"), "--hello-delay", float) if valued("hello-delay") else 0
    ping_every = number(valued("ping"), "--ping", float) if valued("ping") else 1
    if not (ping_every == ping_every and 0.05 <= ping_every <= 10): raise ValueError("--ping=S: seconds from 0.05 to 10")
    if hello_delay and hello_arg is None and "--audio" not in flags: raise ValueError("--hello-delay needs --hello or --audio")
    if hello_delay < 0: raise ValueError("--hello-delay must be 0 or more")
    # Input reaches only a host that never posts it: a --synthetic host on this Mac (every one is a
    # dry run). A variable in this client's environment would say nothing about the host it reaches;
    # the listener's own arguments do (neither Sill.app nor a real SillHost carries --synthetic).
    if any(e[2] in INPUT for e in events):
        if host not in ("127.0.0.1", "::1", "localhost") or not synthetic_listener(port):
            raise ValueError(f"--move, --tap, --key and --input only go to a --synthetic host on this Mac, which never posts input; nothing on port {port} is one.")
    # A gesture likewise: a --synthetic host logs the shortcut it would post and posts nothing
    # (docs/trackpad-gestures-plan.md §7.4); any other host would post it on this Mac.
    if any(e[2] in ("gesture", "raw28") for e in events):
        if host not in ("127.0.0.1", "::1", "localhost") or not synthetic_listener(port):
            raise ValueError(f"--gesture and --raw28 only go to a --synthetic host on this Mac, which posts no gesture; nothing on port {port} is one.")
    # A step likewise: a --synthetic host steps through its SILL_TEST_DISPLAYS and moves nothing; any other
    # host would step this Mac's own displays and move its pointer to the next one's centre.
    if any(e[2] == "next-display" for e in events):
        if host not in ("127.0.0.1", "::1", "localhost") or not synthetic_listener(port):
            raise ValueError(f"--next-display only goes to a --synthetic host on this Mac; nothing on port {port} is one.")
    # A launch is real on any host (a --synthetic one too): only a bundle no app has.
    for e in events:
        if e[2] == "raw7":
            try:
                bundle = json.loads(e[3]).get("bundleID", "")
            except (ValueError, AttributeError):
                bundle = ""
            if not isinstance(bundle, str) or not bundle.startswith("me.saffer.sill.test."):
                raise ValueError("--raw7's bundleID must start with me.saffer.sill.test. (no app has one), so nothing is ever launched.")
    if any(e[2] == "raw15" for e in events):
        if host not in ("127.0.0.1", "::1", "localhost") or not synthetic_listener(port):
            raise ValueError(f"--raw15 only goes to a --synthetic host on this Mac; nothing on port {port} is one.")
    # The camera: only to a --synthetic test host on this Mac (one with SILL_TEST_CAMERA decodes into a counter
    # or PNGs of its own; no other host takes a camera from this script).
    camera_file = valued("camera")
    camera_corrupt = number(valued("camera-corrupt"), "--camera-corrupt") if valued("camera-corrupt") is not None else None
    if camera_corrupt is not None and (camera_file is None or camera_corrupt < 1):
        raise ValueError("--camera-corrupt=N takes a frame's number from 1, with --camera")
    camera_pad = number(valued("camera-pad"), "--camera-pad") if valued("camera-pad") is not None else 0
    if valued("camera-pad") is not None and (camera_file is None or not 16 <= camera_pad <= 200_000):
        raise ValueError("--camera-pad=N takes 16 to 200000 bytes, with --camera")
    camera_pace = "--camera-pace" in flags
    if camera_pace and camera_file is None: raise ValueError("--camera-pace needs --camera")
    wall = "--wall" in flags
    if camera_file is not None or any(e[2] in ("camera-claim", "camera-stop", "camera-pause", "raw46") for e in events):
        if host not in ("127.0.0.1", "::1", "localhost") or not synthetic_listener(port):
            raise ValueError(f"--camera and its flags only go to a --synthetic host on this Mac; nothing on port {port} is one.")
    camera_frames = []; camera_ps = b""; camera_size = (0, 0, 30)
    if camera_file is not None:
        raw = open(camera_file, "rb").read()
        if raw[:8] != b"SILLCAM1": raise ValueError(f"--camera: {camera_file} is not a camera fixture (make-fixture.swift's)")
        cw, ch, cfps, cn = struct.unpack(">HHHH", raw[8:16]); off = 16
        (pl,) = struct.unpack(">I", raw[off:off + 4]); camera_ps = raw[off + 4:off + 4 + pl]; off += 4 + pl
        for _ in range(cn):
            k = raw[off] == 1; (fl,) = struct.unpack(">I", raw[off + 1:off + 5]); camera_frames.append((k, raw[off + 5:off + 5 + fl])); off += 5 + fl
        if not camera_frames or not camera_frames[0][0]: raise ValueError(f"--camera: {camera_file}'s first frame is not a keyframe")
        camera_size = (cw, ch, cfps)
except ValueError as e:
    print(f"sillclient.py: {e}", file=sys.stderr); sys.exit(2)
show_pointer = "--pointer" in flags
stats = "--stats" in flags or device is not None
device = device if device is not None else "sillclient"
# The hello (kind 23), the first message of the session when asked for: a device from 2026-09-25 on.
hello = None
if hello_arg == "none":
    hello = {}
elif hello_arg is not None:
    hv, _, hp = hello_arg.partition(",")
    hello = {"appVersion": hv, **({"protocol": int(hp)} if hp else {}), "device": device}
# --audio: this client plays the Mac's sound (the hello lists the codec, as a device from 2026-09-27 on).
plays_audio = "--audio" in flags
if plays_audio:
    hello = dict(hello if hello is not None else {"device": device}, audio=["aac-eld"])
# --off-console-view: this client shows a Mac's off-console view (the hello says offConsoleView 1, as a device from
# 0.6.1 on: docs/off-console-plan.md), so a host with the switch on sends it the view's list (windows, offConsoleView).
if "--off-console-view" in flags:
    hello = dict(hello if hello is not None else {"device": device}, offConsoleView=1)
# --camera: this client sends its camera as generation 1 and reads type 3 (the hello says camera 1).
if camera_file is not None:
    hello = dict(hello if hello is not None else {"device": device}, camera=1)

if flood:
    # Connections that are reset before a byte is sent: the door must not keep them (no descriptor
    # growth) and must not log them as clients.
    for _ in range(flood):
        f = socket.create_connection((host, port), timeout=5)
        f.setsockopt(socket.SOL_SOCKET, socket.SO_LINGER, struct.pack("ii", 1, 0))
        f.close()
    print(f"  flood: {flood} connections opened and reset before sending")
mac_pin = None
if pair_hold is not None:
    # A pairing connection still pending: TLS up (ALPN sill-pair/1), then silence. The host's
    # deadline for its kind 19 (4 s after the handshake, 10 s at most from accept, a TLS door's
    # DoorPolicy.deadline) or a Direct Wireless change may close it first.
    ensure_identity(identity_dir)
    hs, _ = tls_connect("sill-pair/1", b64u_decode(pin_arg) if pin_arg and pin_arg != "none" else None)
    t_hold = time.time(); closed_at = None
    hs.settimeout(0.1)
    while time.time() - t_hold < pair_hold:
        try:
            c = hs.recv(65536)
            if not c: closed_at = time.time() - t_hold; break
        except socket.timeout: pass
        except (OSError, ssl.SSLError): closed_at = time.time() - t_hold; break
    hs.close()
    print(f"HOLD closed at {closed_at:.2f} s" if closed_at is not None else f"HOLD open for {pair_hold:.0f} s")
    sys.exit(0)
if tls:
    ask_pin = b64u_decode(pin_arg) if pin_arg and pin_arg != "none" else None
    if pair_ask:
        r, asked_fp = ask(ask_cable, ask_pin)
        word = result_word(r)
        if word == "shown" and pair_cancel:
            cancel_ask(asked_fp)
        elif word == "shown" and then_code:
            code_text = read_code(then_code)
            if code_text is None: print(f"PAIR FAIL: no code in {then_code}"); sys.exit(1)
            if not pair(code=code_text, pin=asked_fp) and expect_pair is None: sys.exit(1)
        elif word == "shown" and pair_url:
            if not pair() and expect_pair is None: sys.exit(1)
        elif word != "cable" and expect_pair is None:
            sys.exit(1)
    elif pair_url or pair_code:
        if not pair() and expect_pair is None: sys.exit(1)
    elif pair_cancel:
        cancel_ask(ask_pin)
    if expect_pair is not None:
        check_expect_pair()
        if result_word(pair_results[-1] if pair_results else None) not in ("ok", "cable"): sys.exit(0)
    saved = os.path.join(identity_dir, "mac.json")
    if pin_arg == "none": mac_pin = None
    elif pin_arg: mac_pin = b64u_decode(pin_arg)
    elif os.path.exists(saved): mac_pin = b64u_decode(json.load(open(saved))["fingerprint"])
    elif pair_url: mac_pin = link["fp"]
    else: print("sillclient.py: no saved Mac in --identity; pair first or give --pin", file=sys.stderr); sys.exit(2)
    if dur <= 0: sys.exit(0)
    try:
        s, _ = tls_connect("sill/1", mac_pin)
    except (OSError, ssl.SSLError) as e:
        print(f"TLS refused: {e}"); sys.exit(0 if expect_tls_fail else 1)
else:
    s = socket.create_connection((host, port), timeout=5)
s.settimeout(0.25)
try:
    if hello is not None:
        if hello_delay:
            time.sleep(hello_delay)
        s.sendall(msg(23, json.dumps(hello).encode())); print(f"  sent hello {json.dumps(hello)}" + (f" after {hello_delay:g} s" if hello_delay else ""))
    if "--no-select" not in flags: s.sendall(msg(6, json.dumps(sel).encode()))
    if "--menus" in flags:
        # The subscription (kind 27 without an id); its token is the first of the shared counter.
        s.sendall(msg(27, json.dumps({"token": 1}).encode())); print("  sent menus subscription (token 1)")
    if "--clipboard" in flags:
        # The clipboard's subscription (kind 32 {}), as a device whose Share Clipboard is on sends it.
        s.sendall(msg(32, b"{}")); print("  sent clipboard subscription")
except (OSError, ssl.SSLError) as e:
    print(f"TLS refused: {e}"); sys.exit(0 if expect_tls_fail else 1)
if big_payload:
    # A header that announces far more than any client message; nothing of it follows.
    s.sendall(struct.pack(">BdBI", 200, time.time(), 0, big_payload))
    print(f"  sent a header announcing {big_payload} payload bytes")
if "--junk" in flags:
    # Kinds this host does not know: it must skip their payloads and keep serving.
    s.sendall(msg(200, b"hello") + msg(201) + msg(6, json.dumps(sel).encode()))
    print("  sent two unknown-kind messages (200 with 5 bytes, 201 empty)")
def pointer_input(action, x, y):
    """A kind 8 pointer event, as the Swift InputEvent encodes it."""
    return msg(8, json.dumps({"pointer": {"_0": action, "x": x, "y": y}}).encode())
def key_input(hid, down):
    return msg(8, json.dumps({"key": {"down": down, "hidUsage": hid, "modifiers": 0}}).encode())
def viewport(fps, room_wh=None):
    v = {"width": panel[0], "height": panel[1], "scale": None, "fps": fps}
    r = room_wh or room
    if r is not None: v["room"] = {"width": r[0], "height": r[1]}
    if screen is not None: v["screen"] = screen
    return msg(9, json.dumps(v).encode())
if fps_now is not None:
    s.sendall(viewport(fps_now)); print(f"  sent viewport fps={fps_now}")

def describe(d):
    st = d.get("settings", {})
    b = lambda x: 1 if x else 0
    stream = d.get("stream")
    running = (f"{stream['width']}x{stream['height']}@{stream['fps']}/{stream['mbps']}Mbps" + (" vd" if stream.get("onVirtualDisplay") else "")
               if stream else "none")
    note = d.get("virtualDisplayNote")
    dw = "-" if st.get("directWireless") is None else b(st.get("directWireless"))   # "-": an older host
    au = "-" if st.get("sendAudio") is None else b(st.get("sendAudio"))             # "-": a host without sound
    sp = "-" if d.get("sessionPaired") is None else b(d.get("sessionPaired"))       # "-": a host before 2026-10-29
    away = d.get("away"); link = d.get("link")
    vds = "-" if st.get("virtualDesktop") is None else b(st.get("virtualDesktop"))      # "-": a host before 2b
    vstate = d.get("virtualDesktopState")
    dash = lambda x: "-" if x is None else x
    extra = ""
    if isinstance(away, dict):
        extra += (f" away=h:{away.get('homeBitrate')}/{away.get('homeCaptureScale')},a:{away.get('awayBitrate')}/{away.get('awayCaptureScale')},"
                  f"this={b(away.get('thisConnectionAway'))},run={b(away.get('awayRunning'))}")
    if isinstance(link, dict):
        suggested = "-" if link.get("suggestedBitrate") is None else f"{link.get('suggestedBitrate')}/{dash(link.get('suggestedCaptureScale'))}"
        extra += (f" link={link.get('state')},withheld={link.get('withheldPerSecond')},bitrate={link.get('bitrate')},"
                  f"carried={dash(link.get('carriedKbps'))},suggested={suggested}")
    if isinstance(vstate, dict):
        extra += (f" vdesk={vds},avail:{b(vstate.get('available'))},shown:{b(vstate.get('shown'))},size:{vstate.get('size') or '-'},"
                  f"hz:{vstate.get('hz') or '-'}" + (f",note:{vstate.get('note')!r}" if vstate.get('note') else ""))
    elif vds != "-":
        extra += f" vdesk={vds}"
    return (f"maxFPS={st.get('maxFPS')} bitrate={st.get('bitrate')} scale={st.get('captureScale')} speed={b(st.get('prioritizeSpeed'))} "
            f"vd={b(st.get('virtualDisplay'))} dw={dw} paired={sp} audio={au} persistent={b(d.get('persistent'))} vdAvail={b(d.get('virtualDisplayAvailable'))} "
            f"sw={b(d.get('softwareEncoder'))} stream={running}" + (f" note={note!r}" if note else "")
            + (f" audioNote={d['audioNote']!r}" if d.get("audioNote") else "") + extra)

buf = b""; t0 = time.time(); last = t0; nextping = t0; nextstats = t0
per = {}; tot = {}; frames = 0; keys = 0; kb = 0; kb_sec = 0; rtt = None; first_frame = None; ps_seen = []
# --dump: what arrived when, and the parameter sets and keyframes themselves (a locked Mac's tests).
dump_log = open(os.path.join(dump_dir, "messages.tsv"), "w") if dump_dir is not None else None
dump_index = open(os.path.join(dump_dir, "index.tsv"), "w") if dump_dir is not None else None
dump_ps = 0; dump_keys = 0
if dump_log is not None: dump_log.write(f"# t0 {t0:.6f}\n"); dump_log.flush()    # this run's start, epoch seconds
token = 2 if "--menus" in flags else 1; last_state = None; settings_msgs = 0
# The Mac's menus: the last top level (its version and titles), every title an answer listed by id,
# and what each token asked for (a fetch's id, a press's id).
menu_version = None; menu_top = None; menu_titles = {}; menu_asked = {1: ("menus", None)} if "--menus" in flags else {}
def menu_line(it):
    if it.get("separator"): return "—"
    t = f"{it.get('id')} {it.get('title')}"
    if it.get("submenu"): t += " ▸"
    if it.get("key"): t += f" {it['key']}"
    if it.get("mark"): t += f" {it['mark']}"
    if it.get("enabled") is False: t += " (off)"
    return t
pinging = True; reading = True; rtts = []; key_times = []; window_frames = {}; first_kinds = []; served = False; ages = []
clipboards = []        # every kind 32's text, in order (--expect=clipboard checks the last)
last_list = None       # the last window list (--expect=desktopDisplay checks it)
# The Mac's sound (kind 43): packets this second, and in all; each epoch's next seq; gaps; the arrival
# times of the first and the last packet; each packet's age (arrival minus its stamp: the same clock
# when the host runs on this Mac).
aud_sec = 0; aud_total = 0; aud_epochs = []; aud_next = {}; aud_gaps = 0; aud_starts = 0; aud_first = None; aud_last = None; aud_ages = []
aud_formats = 0; aud_orphans = 0
# The camera (kind 46): offered to the Mac (its list said camera 1), the last kind 16 camera, sending now, the
# epoch and the fixture's next frame, and what went and came.
cam_offered = False; cam_state = None; cam_sending = False; cam_paused = False; cam_stopped = False
cam_epoch = 0; cam_index = 0; cam_seq = 0; cam_next = 0.0
cam_sent = 0; cam_keys = 0; cam_epochs = 0; cam_demands = 0; cam_demand_keys = 0; cam_states = []; last_camera_list = None
cam_sec_frames = 0; cam_sec_bytes = 0; cam_pause_reason = ""
cam_skipped = 0; cam_carried = []   # --camera-pace: frames skipped for the budget; (time, bytes carried in all) samples
SO_NWRITE = 0x1024                  # macOS: the bytes in a socket's send buffer, not yet acknowledged
def camera_unsent():
    try: return s.getsockopt(socket.SOL_SOCKET, SO_NWRITE)
    except OSError: return 0
def camera_budget(now):
    """§6.2's budget: the larger of 16 KB and 40 ms of what the connection carried over the last second (the camera's
    bytes handed over less what still waits, as this stand-in reads them)."""
    carried = cam_handed - camera_unsent()
    cam_carried.append((now, carried))
    while cam_carried and now - cam_carried[0][0] > 1: cam_carried.pop(0)
    rate = (carried - cam_carried[0][1]) / max(0.25, now - cam_carried[0][0]) if len(cam_carried) > 1 else 0
    return max(16384, 0.04 * rate)
cam_handed = 0
def camera_filler(n):
    """An HEVC filler-data NAL unit (type 38) of n bytes with its 4-byte length: decoders skip it."""
    body = b"\x4c\x01" + b"\xff" * max(0, n - 4 - 3) + b"\x80"
    return struct.pack(">I", len(body)) + body
def camera_send(payload, key=False, stamp=None):
    s.sendall(struct.pack(">BdBI", 46, stamp if stamp is not None else time.time(), 1 if key else 0, len(payload)) + payload)
def camera_format(body):
    camera_send(bytes([1]) + json.dumps(body).encode())
def camera_start(now):
    """Wanted: a new epoch's format, then frames from the keyframe on."""
    global cam_sending, cam_epoch, cam_index, cam_seq, cam_next, cam_epochs
    cam_epoch = (cam_epoch + 1) % 65536; cam_index = 0; cam_seq = 0; cam_next = now; cam_epochs += 1; cam_sending = True
    w, h, f = camera_size
    camera_format({"position": "front", "codec": "hevc", "width": w, "height": h, "fps": f, "epoch": cam_epoch,
                   "parameterSets": base64.b64encode(camera_ps).decode(), "bitrate": 400000})
    print(f"  camera epoch {cam_epoch} at {now - t0:.3f}s: {w}x{h}@{f}")
def bump(k, n=1):
    per[k] = per.get(k, 0) + n; tot[k] = tot.get(k, 0) + n
def fire(e, now):
    global token, panel, room
    _, _, name, text, parsed = e
    at = f"{now - t0:.3f}s"
    if name == "set":
        change = {"token": token, **parsed}; token += 1
        s.sendall(msg(17, json.dumps(change).encode())); print(f"  sent change {json.dumps(change)} at {at}")
    elif name == "raw17":
        s.sendall(msg(17, text.encode())); print(f"  sent raw kind 17 {text} at {at}")
    elif name == "raw9":
        s.sendall(msg(9, text.encode())); print(f"  sent raw kind 9 {text} at {at}")
    elif name == "pick":
        s.sendall(msg(6, json.dumps(parsed).encode())); print(f"  sent pick {text} at {at}")
    elif name == "fps-after":
        s.sendall(viewport(parsed)); print(f"  sent viewport fps={parsed} at {at}")
    elif name == "room-after":
        s.sendall(viewport(fps_now or 60, parsed)); print(f"  sent viewport fps={fps_now or 60} room={parsed[0]:g}x{parsed[1]:g} at {at}")
    elif name == "view-after":
        panel = parsed[0]
        if parsed[1] is not None: room = parsed[1]
        s.sendall(viewport(fps_now or 60)); print(f"  sent viewport fps={fps_now or 60} panel={panel[0]:g}x{panel[1]:g}"
                                                  + (f" room={room[0]:g}x{room[1]:g}" if room else "") + f" at {at}")
    elif name == "stop-ping":
        global pinging; pinging = False; print(f"  stopped pinging at {at}")
    elif name == "stop-read":
        global reading; reading = False; print(f"  stopped reading at {at}")
    elif name == "pairing-wanted":
        s.sendall(msg(21)); print(f"  sent kind 21 (pairing wanted) at {at}")
    elif name == "keyframe":
        s.sendall(msg(44)); print(f"  sent kind 44 (keyframe request) at {at}")
    elif name == "next-display":
        s.sendall(msg(47)); print(f"  sent kind 47 (next display) at {at}")
    elif name == "fetch":
        mid, n, ftitle = parsed
        ftitle = ftitle if ftitle is not None else menu_titles.get(mid)
        for _ in range(n):
            body = {"version": menu_version, "id": mid, "title": ftitle, "token": token}
            menu_asked[token] = ("fetch", mid); token += 1
            s.sendall(msg(27, json.dumps({k: v for k, v in body.items() if v is not None}).encode()))
        print(f"  sent fetch {mid} {ftitle!r}{f' x{n}' if n > 1 else ''} (v{menu_version}, tokens {token - n}–{token - 1}) at {at}")
    elif name == "press":
        mid, ptitle = parsed
        body = {"version": menu_version, "id": mid, "title": ptitle if ptitle is not None else menu_titles.get(mid), "token": token}
        menu_asked[token] = ("press", mid); token += 1
        s.sendall(msg(25, json.dumps({k: v for k, v in body.items() if v is not None}).encode()))
        print(f"  sent press {mid} {body.get('title')!r} (v{menu_version}, token {token - 1}) at {at}")
    elif name in ("raw25", "raw27"):
        s.sendall(msg(int(name[3:]), text.encode())); print(f"  sent raw kind {name[3:]} {text} at {at}")
    elif name == "move":
        s.sendall(pointer_input("move", *parsed)); print(f"  sent move {text} at {at}")
    elif name == "tap":
        s.sendall(pointer_input("move", *parsed) + pointer_input("leftDown", *parsed) + pointer_input("leftUp", *parsed))
        print(f"  sent tap {text} (move, down, up) at {at}" + (f" due {t0 + e[0]:.6f} sent {time.time():.6f}" if wall else ""))
    elif name == "key":
        u, part = parsed
        if part is None:
            s.sendall(key_input(u, True) + key_input(u, False))
            print(f"  sent key {u} (down, up) at {at}" + (f" due {t0 + e[0]:.6f} sent {time.time():.6f}" if wall else ""))
        else:
            s.sendall(key_input(u, part == "down")); print(f"  sent key {u} {part} at {at}")
            if part == "down":
                global nextping; nextping = min(nextping, now + 0.25)   # a device's next ping is at most 0.25 s off
    elif name == "input":
        s.sendall(msg(8, text.encode())); print(f"  sent input {text} at {at}")
    elif name == "gesture":
        s.sendall(msg(28, json.dumps(parsed).encode())); print(f"  sent gesture {json.dumps(parsed)} at {at}")
    elif name == "raw28":
        s.sendall(msg(28, text.encode())); print(f"  sent raw kind 28 {text} at {at}")
    elif name in ("copy", "copy-bytes"):
        body = json.dumps({"text": parsed}, ensure_ascii=False).encode()
        s.sendall(msg(32, body)); print(f"  sent clipboard text, {len(parsed.encode())} bytes ({len(body)} of JSON) at {at}")
    elif name == "raw32":
        s.sendall(msg(32, text.encode())); print(f"  sent raw kind 32 {text} at {at}")
    elif name in ("raw7", "raw15"):
        s.sendall(msg(int(name[3:]), text.encode())); print(f"  sent raw kind {name[3:]} {text} at {at}")
    elif name == "camera-claim":
        global cam_offered, cam_stopped
        camera_format({"position": "front", "claim": True}); cam_offered = True; cam_stopped = False; print(f"  sent camera claim at {at}")
    elif name == "camera-stop":
        global cam_sending
        camera_format({"stop": True}); cam_offered = False; cam_sending = False; cam_stopped = True; print(f"  sent camera stop at {at}")
    elif name == "camera-pause":
        global cam_paused, cam_pause_reason
        cam_paused = text != "none"; cam_pause_reason = text
        camera_format({"position": "front", **({"pause": text} if cam_paused else {})}); print(f"  sent camera pause {text} at {at}")
        if cam_paused: cam_sending = False
        elif cam_state == "inUse" and not cam_stopped: camera_start(now)
    elif name == "raw46":
        camera_send(bytes.fromhex(text)); print(f"  sent raw kind 46, {len(text) // 2} bytes, at {at}")
while time.time() - t0 < dur:
    now = time.time()
    try:
        while events and now - t0 >= events[0][0]:
            fire(events.pop(0), now)
    except OSError as e:
        print(f"send failed at {now - t0:.2f}s: {e}"); break
    try:
        if pinging and now >= nextping:
            # Four a second while a key is held, as a device pings (StreamClient.pingInterval), else one.
            s.sendall(msg(10, struct.pack(">d", now)))
            nextping = now + (min(0.25, ping_every) if any(a <= now - t0 < b for a, b in holds) else ping_every)
        if pinging and stats and now >= nextstats:
            report = {"fps": 0, "frameAgeMs": 0, "rttMs": 0, "device": device}
            if cam_sent > 0:
                # The camera's second, once it has run this session, as a device reports it (ClientStats' camera fields).
                report.update(cameraFps=cam_sec_frames, cameraKbps=cam_sec_bytes * 8 // 1000, cameraDropped=0)
                if cam_paused: report["cameraPause"] = cam_pause_reason
            cam_sec_frames = 0; cam_sec_bytes = 0
            s.sendall(msg(12, json.dumps(report).encode())); nextstats = now + 1
        while cam_sending and now >= cam_next:
            k, data = camera_frames[cam_index]
            if camera_pace and camera_unsent() > camera_budget(now):
                # Over the budget: this picture is skipped, and the next to go is a keyframe (the fixture's first), as
                # the device's encoder would make one after a gap; nothing waits in front of input meanwhile.
                cam_skipped += 1; cam_index = 0; cam_next += 1 / camera_size[2]
                continue
            if camera_pad and len(data) < camera_pad: data = data + camera_filler(camera_pad - len(data))
            if camera_corrupt is not None and cam_sent + 1 == camera_corrupt:
                # A length of 0xFFFFFFFF before the first NAL unit: no decoder reads it.
                data = b"\xff" * len(data)
                print(f"  camera frame {cam_sent + 1} (epoch {cam_epoch}, seq {cam_seq}) sent corrupted at {time.time()-t0:.3f}s")
            camera_send(bytes([2]) + struct.pack(">HI", cam_epoch, cam_seq) + data, key=k, stamp=time.time())
            cam_handed += 14 + 7 + len(data)
            cam_sent += 1; cam_keys += 1 if k else 0; cam_seq += 1; cam_sec_frames += 1; cam_sec_bytes += 7 + len(data)
            cam_index = (cam_index + 1) % len(camera_frames); cam_next += 1 / camera_size[2]
    except OSError as e:
        print(f"send failed at {now - t0:.2f}s: {e}"); break
    if not reading:
        # A client that stopped draining: nothing is read, so the host's queue to it fills.
        time.sleep(0.25 if not events else min(0.25, max(0.001, t0 + events[0][0] - now)))
        if now - last >= 1: print(f"t={now-t0:4.1f}s (not reading)"); last = now
        continue
    # Wake in time for the next timed send (a few ms matter for the race checks).
    wait = 0.25 if not events else min(0.25, max(0.001, t0 + events[0][0] - now))
    if (holds or ping_every < 1) and pinging: wait = min(wait, max(0.001, nextping - now))    # pings on time
    if cam_sending: wait = min(wait, max(0.001, cam_next - now))                              # camera frames on time
    s.settimeout(wait)
    try:
        chunk = s.recv(1 << 20)
        if not chunk: print(f"EOF from host at {time.time() - t0:.2f}s"); break
        buf += chunk
    except socket.timeout: pass
    except OSError as e:
        print(f"read failed at {time.time() - t0:.2f}s: {e}"); break
    while len(buf) >= 14:
        kind, ts, key, ln = struct.unpack(">BdBI", buf[:14])
        if len(buf) < 14 + ln: break
        payload = buf[14:14+ln]; buf = buf[14+ln:]
        name = KIND.get(kind, str(kind)); bump(name); served = True
        if len(first_kinds) < 400 and kind not in (0, 1, 3, 11, 13, 26, 43): first_kinds.append(kind)
        if dump_log is not None and kind not in (11, 13):
            at = time.time() - t0
            extra = ""
            if kind == 2:
                try:
                    d = json.loads(payload)
                    extra = f"\twindows={len(d.get('windows', []))} locked={1 if d.get('locked') else 0} offConsole={1 if d.get('offConsole') else 0} offConsoleView={1 if d.get('offConsoleView') else 0} active={json.dumps(d.get('active'))}"
                except ValueError:
                    extra = "\tundecodable"
            elif kind == 0:
                dump_ps += 1; open(os.path.join(dump_dir, f"ps-{dump_ps}.bin"), "wb").write(payload); extra = f"\tps-{dump_ps}.bin"
            elif kind == 1 and key:
                dump_keys += 1; open(os.path.join(dump_dir, f"key-{dump_keys}.bin"), "wb").write(payload); extra = f"\tkey-{dump_keys}.bin"
                dump_index.write(f"key-{dump_keys}.bin\tps-{dump_ps}.bin\t{at:.3f}\n"); dump_index.flush()
            dump_log.write(f"{at:.3f}\t{kind}\t{key}\t{ln}{extra}\n"); dump_log.flush()
        if kind == 1:
            frames += 1; kb += ln / 1024; kb_sec += ln / 1024
            ages.append((time.time() - ts) * 1000)       # the host's clock is this Mac's: a true age
            w = int((time.time() - t0) // 5); window_frames[w] = window_frames.get(w, 0) + 1
            if key: keys += 1; key_times.append(round(time.time() - t0, 2))
            if first_frame is None:
                first_frame = time.time() - t0; print(f"  first frame at {first_frame:.2f}s, {ln} bytes, key={key}")
        elif kind == 0:
            ps_seen.append(round(time.time() - t0, 2)); print(f"  parameter sets at {ps_seen[-1]}s ({ln} bytes)")
        elif kind == 11:
            rtt = (time.time() - struct.unpack(">d", payload)[0]) * 1000; rtts.append(rtt)
        elif kind == 2:
            d = json.loads(payload)
            last_list = d
            print(f"  windowList: {len(d.get('windows', []))} windows, active={d.get('active')}"
                  + (f" clipboard={d['clipboard']}" if "clipboard" in d else "")
                  + (f" desktopDisplays={d['desktopDisplays']}" if "desktopDisplays" in d else "")
                  + (f" desktopDisplay={d['desktopDisplay']}" if "desktopDisplay" in d else "")
                  + (f" desktopVirtual={d['desktopVirtual']}" if "desktopVirtual" in d else "")
                  + (f" names={json.dumps(d['desktopDisplayNames'], ensure_ascii=False)}" if "desktopDisplayNames" in d else "")
                  + (f" locked={1 if d['locked'] else 0}" if "locked" in d else "")
                  + (f" offConsole={1 if d['offConsole'] else 0}" if "offConsole" in d else "")
                  + (f" offConsoleView={1 if d['offConsoleView'] else 0}" if "offConsoleView" in d else "")
                  + (f" camera={d['camera']}" if "camera" in d else ""))
            last_camera_list = d.get("camera")
            if camera_file is not None:
                # Offered once each time the Mac says camera 1 anew; nothing to a Mac that says none or 0.
                if (d.get("camera") or 0) >= 1 and not cam_offered and not cam_stopped:
                    camera_format({"position": "front"}); cam_offered = True; print(f"  sent camera offer at {time.time()-t0:.3f}s")
                elif (d.get("camera") or 0) < 1:
                    cam_offered = False; cam_sending = False
        elif kind == 32:
            try:
                d = json.loads(payload)
            except ValueError:
                print(f"  clipboard at {time.time()-t0:.3f}s: undecodable {payload[:80]!r}"); continue
            t = d.get("text")
            clipboards.append(t)
            shown = "no text" if t is None else f"{len(t.encode())} bytes {t[:60]!r}" + ("…" if len(t) > 60 else "")
            print(f"  clipboard at {time.time()-t0:.3f}s: {shown}" + (f" keys={sorted(d)}" if set(d) - {"text"} else ""))
        elif kind == 18:
            ok, i = verify_macinfo(payload, mac_pin)
            addrs = ",".join(f"{a['host']}{':' + str(a['port']) if a.get('port') else ''}/{a['kind']}/{a['via']}" for a in i.get("addresses", []))
            print(f"  macInfo at {time.time()-t0:.3f}s: verified={1 if ok else 0} macID={i.get('macID')} name={i.get('name')!r} "
                  f"remoteAccess={1 if i.get('remoteAccess') else 0} port={i.get('remotePort')} internet={1 if i.get('internet') else 0} addresses=[{addrs}]")
        elif kind == 20:
            print(f"  pairResult at {time.time()-t0:.3f}s: {payload.decode(errors='replace')}")
        elif kind == 26 and show_pointer:
            try:
                d = json.loads(payload)
            except ValueError:
                print(f"  pointer at {time.time()-t0:.3f}s: undecodable {payload[:80]!r}"); continue
            where = (f"x={d['x']:.4f} y={d['y']:.4f} inside=1" if d.get("inside") and isinstance(d.get("x"), (int, float))
                     and isinstance(d.get("y"), (int, float)) else "inside=0")
            print(f"  pointer at {time.time()-t0:.3f}s {where} seen={d.get('seen') or 0}")
        elif kind == 43:
            at = time.time() - t0
            if not payload: continue
            if payload[0] == 1:
                aud_formats += 1
                try:
                    f = json.loads(payload[1:])
                except ValueError:
                    print(f"  audio format at {at:.3f}s: undecodable"); continue
                aud_epochs.append(f.get("epoch"))
                print(f"  audio format at {at:.3f}s: epoch {f.get('epoch')} {f.get('codec')} {f.get('sampleRate')} Hz {f.get('channels')} ch, "
                      f"{f.get('framesPerPacket')} frames (priming {f.get('primingFrames')}), {f.get('bitrate')} bps, "
                      f"{f.get('source')}{' ' + f['app'] if f.get('app') else ''}, cookie {len(f.get('cookie') or '')} base64 chars")
            elif payload[0] == 2 and len(payload) >= 9:
                epoch, seq, pflags, count = struct.unpack(">HIBB", payload[1:9])
                if epoch not in aud_epochs: aud_orphans += 1          # a packet before its epoch's format
                if epoch in aud_next and seq != aud_next[epoch]: aud_gaps += 1
                aud_next[epoch] = seq + count
                if pflags & 1: aud_starts += 1
                aud_sec += count; aud_total += count
                aud_ages.append((time.time() - ts) * 1000)
                if aud_first is None: aud_first = at; print(f"  first audio packet at {at:.3f}s (epoch {epoch}, seq {seq})")
                aud_last = at
        elif kind == 46:
            if payload[:1] == b"\x03":
                try:
                    dm = json.loads(payload[1:])
                except ValueError:
                    print(f"  camera demand at {time.time()-t0:.3f}s: undecodable"); continue
                cam_demands += 1; cam_demand_keys += 1 if dm.get("keyframe") else 0
                print(f"  camera demand at {time.time()-t0:.3f}s: {dm.get('width')}x{dm.get('height')}@{dm.get('fps')} "
                      f"keyframe={1 if dm.get('keyframe') else 0} maxBitrate={dm.get('maxBitrate')} token={dm.get('token')}")
                if dm.get("keyframe") and cam_sending: cam_index = 0       # the fixture's keyframe next, as an encoder makes one
            else:
                print(f"  camera message at {time.time()-t0:.3f}s of type {payload[:1].hex() or 'none'} (a host sends type 3 alone)")
        elif kind == 22:
            g = json.loads(payload)
            extra = "".join(f"; {k}: {json.dumps(g[k], ensure_ascii=False)}" for k in ("message", "minimumVersion", "reconnect") if k in g)
            print(f"  goodbye at {time.time()-t0:.3f}s: {g.get('reason')}{extra}")
        elif kind == 24:
            try:
                d = json.loads(payload)
            except ValueError:
                print(f"  menu at {time.time()-t0:.3f}s: undecodable {payload[:80]!r}"); continue
            v = d.get("version"); ans = d.get("answering")
            ans_text = f" (answering {ans})" if ans is not None else ""
            extra = (f" more={d['more']}" if d.get("more") else "") + (" stale=1" if d.get("stale") else "") + (f" note={d['note']!r}" if d.get("note") else "")
            asked = menu_asked.get(ans, (None, None)) if ans is not None else (None, None)
            for it in (d.get("menus") or []) + (d.get("items") or []):
                if it.get("id") is not None and it.get("title") is not None: menu_titles[it["id"]] = it["title"]
            if "menus" in d:
                menu_version = v; menu_top = [it.get("title") for it in d["menus"]]
                print(f"  menus v{v}{ans_text} at {time.time()-t0:.3f}s: " + " | ".join(f"{it.get('title')} ▸" + (" (off)" if it.get("enabled") is False else "") for it in d["menus"])
                      + f" ({d.get('app')}, stale={1 if d.get('stale') else 0})" + (f" note={d['note']!r}" if d.get("note") else ""))
            elif "pressed" in d:
                print(f"  press {asked[1]} v{v}{ans_text} at {time.time()-t0:.3f}s: pressed={1 if d['pressed'] else 0}" + extra)
            else:
                items = d.get("items") or []
                print(f"  menu {d.get('menu', asked[1])} v{v}{ans_text} at {time.time()-t0:.3f}s: {len(items)} items: "
                      + " | ".join(menu_line(it) for it in items) + extra)
        elif kind == 16:
            settings_msgs += 1
            try:
                d = json.loads(payload)
            except ValueError:
                print(f"  settings at {time.time()-t0:.3f}s: undecodable {payload[:80]!r}"); continue
            last_state = d
            print(f"  settings at {time.time()-t0:.3f}s answering={d.get('answering')} {describe(d)}")
            c = d.get("camera") if isinstance(d.get("camera"), dict) else None
            st = c.get("state") if c else None
            if st != cam_state:
                cam_state = st; cam_states.append(st or "none")
                print(f"  camera state at {time.time()-t0:.3f}s: {st or 'none'}" + (f" app={c['app']}" if c and c.get("app") else "")
                      + (f" holder={c['holder']}" if c and c.get("holder") else ""))
                if camera_file is not None:
                    if st == "inUse" and cam_offered and not cam_paused and not cam_stopped: camera_start(time.time())
                    elif st != "inUse": cam_sending = False
    if now - last >= 1:
        f = per.get("frame", 0)
        # kB: the frames' payload this second (the encoder's output; ×8/1000 for Mbps).
        line = (f"t={now-t0:4.1f}s frames={f:3d} kB={kb_sec:6.0f} ticks={per.get('tick',0):3d} cursor={per.get('cursor',0)} "
                f"rtt={rtt:.1f}ms" if rtt is not None else f"t={now-t0:4.1f}s frames={f:3d} kB={kb_sec:6.0f} ticks={per.get('tick',0):3d}")
        print(line + (f" aud={aud_sec}" if plays_audio else ""))
        per = {}; kb_sec = 0; aud_sec = 0; last = now
print(f"TOTAL {frames} frames ({keys} key) {kb:.0f} kB in {dur:.0f}s = {frames/dur:.1f} fps; kinds={tot}")
print(f"settings messages: {settings_msgs}")
def runs(ks):
    out = []
    for k in ks:
        if out and out[-1][0] == k: out[-1][1] += 1
        else: out.append([k, 1])
    return " ".join(f"{k}×{n}" if n > 1 else str(k) for k, n in out)
print(f"first kinds: {runs(first_kinds[:200])}")
if expect_tls_fail:
    print("EXPECT-TLS-FAIL ok: refused" if not served else "EXPECT-TLS-FAIL FAIL: a session was served")
    if served: sys.exit(1)
def pct(v, q):
    v = sorted(v); return v[min(len(v) - 1, int(round(q * (len(v) - 1))))] if v else float("nan")
windows = [window_frames.get(w, 0) for w in range(int(dur // 5))]
print(f"LINK rtt p50 {pct(rtts, .5):.1f} p95 {pct(rtts, .95):.1f} max {max(rtts) if rtts else float('nan'):.1f} ms over {len(rtts)} pongs; "
      f"keyframes at {key_times}; frames per 5 s {windows}; frame age p50 {pct(ages, .5):.2f} p95 {pct(ages, .95):.2f} ms")
if plays_audio:
    first_at = f"{aud_first:.3f}s" if aud_first is not None else "none"
    last_at = f"{aud_last:.3f}s" if aud_last is not None else "none"
    print(f"AUDIO {aud_total} packets, {aud_formats} formats, epochs {aud_epochs}, {aud_starts} segment starts, {aud_gaps} seq gaps, "
          f"{aud_orphans} before their format; first at {first_at}, last at {last_at}; "
          f"age p50 {pct(aud_ages, .5):.2f} p95 {pct(aud_ages, .95):.2f} max {max(aud_ages) if aud_ages else float('nan'):.2f} ms")
if camera_file is not None or cam_states:
    print(f"CAMERA sent {cam_sent} frames ({cam_keys} keyframes) in {cam_epochs} epochs; {cam_demands} demands ({cam_demand_keys} with a keyframe); "
          f"states {' > '.join(cam_states) or 'none'}" + (f"; skipped {cam_skipped} for the budget" if camera_pace else ""))
s.close()
menus_failed = False
if expect_menus is not None:
    menus_failed = menu_top != expect_menus
    print("EXPECT-MENUS ok" if not menus_failed else f"EXPECT-MENUS FAIL: want {expect_menus}, got {menu_top}")
if expect is not None:
    problems = []
    if "clipboard" in expect:
        want = expect.pop("clipboard"); got = clipboards[-1] if clipboards else None
        if got != want: problems.append(f"clipboard: want {want!r}, got {got!r} ({len(clipboards)} received)")
    if "cameraState" in expect:
        want = expect.pop("cameraState"); got = ((last_state or {}).get("camera") or {}).get("state")
        if got != want: problems.append(f"cameraState: want {want}, got {got}")
    if "camera" in expect:
        want = expect.pop("camera")
        if last_camera_list != want: problems.append(f"camera: want {want}, got {last_camera_list}")
    for k in sorted(LIST_KEYS & set(expect)):
        want = expect.pop(k); got = (last_list or {}).get(k)
        if got != want: problems.append(f"{k}: want {want}, got {got}" + ("" if last_list is not None else " (no window list)"))
    if not expect:
        pass
    elif last_state is None:
        problems.append("no settings received")
    else:
        for k, want in expect.items():
            if k in ("persistent", "virtualDisplayAvailable", "sessionPaired"): got = last_state.get(k)
            elif k in AWAY_KEYS: got = (last_state.get("away") or {}).get(k)
            elif k in VD_KEYS:
                vs = last_state.get("virtualDesktopState") or {}
                got = vs.get({"virtualDesktopAvailable": "available", "virtualDesktopShown": "shown",
                              "virtualDesktopSize": "size", "virtualDesktopHz": "hz"}[k])
            elif k == "linkState": got = (last_state.get("link") or {}).get("state", "fine")
            else: got = last_state.get("settings", {}).get(k)
            if want is None: same = got is None
            elif isinstance(want, str): same = got == want
            else: same = (got == want) if isinstance(want, bool) else (got is not None and not isinstance(got, bool) and float(got) == float(want))
            if not same: problems.append(f"{k}: want {want}, got {got}")
    print("EXPECT ok" if not problems else "EXPECT FAIL " + "; ".join(problems))
    if problems: sys.exit(1)
if menus_failed: sys.exit(1)
