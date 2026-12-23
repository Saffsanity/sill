"""Mutants of GamepadHostPolicy.swift, PadReports.swift and PadWatch.swift (Sources/SillHost): each changes one file in one place, is
compiled with the check by build.sh and must make the check fail. usage: mutants.py WORKTREE"""
import os, subprocess, sys, tempfile
WT = sys.argv[1]; HERE = os.path.dirname(os.path.abspath(__file__))
P = "Sources/SillHost/GamepadHostPolicy.swift"
R = "Sources/SillHost/PadReports.swift"
W = "Sources/SillHost/PadWatch.swift"
MUTANTS = [
    # Taken or refused
    ("the switch ignored", P, "        if !mac.on { return .off }\n", ""),
    ("a build that can't takes them", P, "        if !mac.canMake { return .notReady }\n", ""),
    ("the switch said before a build that can't", P, "        if !mac.canMake { return .notReady }\n        if !mac.on { return .off }\n",
     "        if !mac.on { return .off }\n        if !mac.canMake { return .notReady }\n"),
    ("off console read as locked", P, "        if mac.lock == .offConsole { return .offConsole }\n", ""),
    ("a locked screen takes them", P, "        if mac.lock == .screenLocked { return .locked }\n", ""),
    ("unpaired taken", P, "guard let peer = peers[session], peer.paired, peer.key != nil else { return .unpaired }",
     "guard let peer = peers[session], peer.key != nil else { return .unpaired }"),
    ("the unpaired line every time", P, "        if refusalSaid[session] != why {\n", "        if true {\n"),
    # Players
    ("five players", P, "guard players.count < Gamepad.maxPads else {", "guard players.count <= Gamepad.maxPads else {"),
    ("a turned-away device hears on", P, "return PadStatus(state: full ? .full : .on,", "return PadStatus(state: .on,"),
    ("a turned-away slot stays turned away", P, "        turnedAway[session]?.remove(slot)\n", ""),
    ("the highest free number", P, "let number = (1...Gamepad.maxPads).first { n in", "let number = (1...Gamepad.maxPads).reversed().first { n in"),
    ("a missing slot kept", P, "for p in players where p.key == peer.key && named[p.slot] == nil { effects += remove(p.number) }", "for p in players where false { effects += remove(p.number) }"),
    ("a reconnect makes a new player", P, "if let i = players.firstIndex(where: { $0.key == key && $0.slot == slot }) {\n            players[i].session = session",
     "if let i = players.firstIndex(where: { $0.session == session && $0.slot == slot }) {\n            players[i].session = session"),
    ("a reconnect keeps the grace", P, "            players[i].goneAt = nil\n", ""),
    # Reports
    ("taps dropped", P, "            if !state.tapped.isEmpty {", "            if false {"),
    ("a tap's up skipped", P, "for s in [down, up] where s != players[i].state {", "for s in [down] where s != players[i].state {"),
    ("a tap's down skipped", P, "for s in [down, up] where s != players[i].state {", "for s in [up] where s != players[i].state {"),
    ("reports carry tapped", P, "            plain.tapped = []\n", ""),
    ("the same state reported again", P, "            if plain != players[i].state {\n", "            if true {\n"),
    # The watchdog
    ("no watchdog", P, "} else if p.session != nil, !p.quieted, p.state.holdsAnything, now - p.heardAt >= Self.quiet {", "} else if false {"),
    ("the watchdog's line without letting go", P, "                effects += letGo(p.number)\n                if let i = index(p.number) { players[i].quieted = true }",
     "                if let i = index(p.number) { players[i].quieted = true }"),
    ("the watchdog at rest too", P, "!p.quieted, p.state.holdsAnything, now", "!p.quieted, now"),
    ("a state does not rearm it", P, "            players[i].quieted = false\n", ""),
    ("half a second", P, "package static let quiet = 1.0", "package static let quiet = 0.5"),
    # Leaving and the grace
    ("a leaving player keeps its buttons", P, "        for p in mine {\n            effects += letGo(p.number)\n", "        for p in mine {\n"),
    ("a leaving player removed at once", P, "if let i = index(p.number) { players[i].session = nil; players[i].goneAt = now }", "effects += remove(p.number)"),
    ("never removed after the grace", P, "            if let gone = p.goneAt, now - gone >= Self.grace {", "            if let gone = p.goneAt, now - gone >= 1e9 {"),
    ("five seconds' grace", P, "package static let grace = 10.0", "package static let grace = 5.0"),
    ("a pairing removed keeps the player", P, "for p in players where p.session == id || (peer.key != nil && p.key == peer.key) { effects += remove(p.number) }",
     "for p in players where false { effects += remove(p.number) }"),
    # The switch and the lock
    ("the switch off keeps players", P, "        if !new.on || !new.canMake {", "        if !new.canMake {"),
    ("off console keeps players", P, "        } else if new.lock == .offConsole {", "        } else if false {"),
    ("a locked screen keeps buttons down", P, "            for p in held { effects += letGo(p.number) }\n", ""),
    # Rates
    ("no rate for states", P, "return list ? r.lists <= Self.maxListsPerSecond : r.states <= Self.maxStatesPerSecond", "return list ? r.lists <= Self.maxListsPerSecond : true"),
    ("no rate for lists", P, "return list ? r.lists <= Self.maxListsPerSecond : r.states <= Self.maxStatesPerSecond", "return list ? true : r.states <= Self.maxStatesPerSecond"),
    ("the second never turns", P, "        if r.second != second { r = (second, 0, 0) }\n", ""),
    # Status
    ("every device hears it", P, "guard let peer = peers[session], peer.takes else { return nil }", "guard peers[session] != nil else { return nil }"),
    # Words
    ("the list says and", P, 'return "players " + n.dropLast().joined(separator: ", ") + " and " + n.last!', 'return "players " + n.joined(separator: ", ")'),
    # Reports
    ("the bottom button is button 2", R, "        .south, .east, .west, .north,", "        .east, .south, .west, .north,"),
    ("y not turned", R, "        put16(flipped(state.ly), at: 7)", "        put16(signed(state.ly), at: 7)"),
    ("ry not turned", R, "        put16(flipped(state.ry), at: 11)", "        put16(signed(state.ry), at: 11)"),
    ("−32768 sent", R, "func signed(_ v: Int16) -> UInt16 { UInt16(bitPattern: max(-32767, v)) }", "func signed(_ v: Int16) -> UInt16 { UInt16(bitPattern: v) }"),
    ("big endian", R, "func put16(_ v: UInt16, at i: Int) { r[i] = UInt8(v & 0xFF); r[i + 1] = UInt8(v >> 8) }", "func put16(_ v: UInt16, at i: Int) { r[i + 1] = UInt8(v & 0xFF); r[i] = UInt8(v >> 8) }"),
    ("the triggers swapped", R, "        put16(state.lt >> 1, at: 13)\n        put16(state.rt >> 1, at: 15)", "        put16(state.rt >> 1, at: 13)\n        put16(state.lt >> 1, at: 15)"),
    ("a trigger past its axis", R, "put16(state.lt >> 1, at: 13)", "put16(state.lt, at: 13)"),
    ("the last buttons lost", R, "r[3] = UInt8((bits >> 16) & 0x3F)", "r[3] = UInt8((bits >> 16) & 0x03)"),
    # The places a reader without a map goes by (Noah, 2026-12-23: "LB maps to the menu button and the menu button maps to LB")
    ("LB in View's place, as until 2026-12-23", R, ".south, .east, .west, .north, .view, .home, .menu, .leftStick, .rightStick, .leftShoulder, .rightShoulder,",
     ".south, .east, .west, .north, .leftShoulder, .rightShoulder, .leftStick, .rightStick, .menu, .view, .home,"),
    ("LB and Menu swapped", R, ".view, .home, .menu, .leftStick, .rightStick, .leftShoulder, .rightShoulder,", ".view, .home, .leftShoulder, .leftStick, .rightStick, .menu, .rightShoulder,"),
    ("L3 and R3 swapped", R, ".leftStick, .rightStick, .leftShoulder,", ".rightStick, .leftStick, .leftShoulder,"),
    ("the D-pad as buttons too", R, "        nil, nil, nil, nil, .share,", "        .up, .down, .left, .right, .share,"),
    ("the right stick and the triggers in each other's places", R, "(.rightX, 0x32), (.rightY, 0x33), (.leftTrigger, 0x34), (.rightTrigger, 0x35),", "(.rightX, 0x33), (.rightY, 0x34), (.leftTrigger, 0x32), (.rightTrigger, 0x35),"),
    ("the hat's degrees left on the sticks", R, "        0x45, 0x00,                    //   Physical Maximum (0: as the logical)\n", ""),
    ("the hat's unit left on the sticks", R, "        0x65, 0x00,                    //   Unit (None)\n", ""),
    ("the places' version as before", R, "package static let version = 2", "package static let version = 1"),
    # The log's watch
    ("the log's button numbers one off", W, "down (button \\(i + 1))", "down (button \\(i))"),
    ("the log without the time held", W, "                s.downAt[button.rawValue] = now\n", ""),
    ("the log's sticks at every report", W, "rest || now - s.axesAt >= Self.every", "true"),
    ("the log misses the rest", W, "if axes != s.axes, rest || now", "if axes != s.axes, now"),
    ("the log's hold starts again at each direction", W, "            if was == 8 { s.hatAt = now }", "            s.hatAt = now"),
    ("the log never forgets", W, "{ seen[number] = nil }", "{}"),
    ("the log says Menu for View", W, '(.view, "View")', '(.view, "Menu")'),
    ("opposite directions both", R, "let up = held.contains(.up) && !held.contains(.down)", "let up = held.contains(.up)"),
    ("up-right is right", R, "        case (true, true, false, false): return 1", "        case (true, true, false, false): return 2"),
    ("no direction is 0", R, "        default: return 8", "        default: return 0"),
    ("the hat without its null state", R, "        0x81, 0x42,                    //   Input (Data, Variable, Absolute, Null State)", "        0x81, 0x02,                    //   Input (Data, Variable, Absolute, Null State)"),
    ("21 buttons declared", R, "        0x95, 0x16,                    //   Report Count (22)", "        0x95, 0x15,                    //   Report Count (22)"),
    ("the axes' maximum read as −1", R, "        0x26, 0xFF, 0x7F,              //   Logical Maximum (32767)", "        0x26, 0xFF, 0xFF,              //   Logical Maximum (32767)"),
    ("a collection left open", R, "        0xC0,                          // End Collection", ""),
    ("another company's vendor", R, "package static let vendorID = 0x1209", "package static let vendorID = 0x045E"),
]
caught = 0
for name, rel, old, new in MUTANTS:
    src = open(os.path.join(WT, rel)).read()
    if src.count(old) != 1:
        print(f"{name}: NOT APPLIED (pattern found {src.count(old)} times)"); continue
    with tempfile.TemporaryDirectory() as t:
        exe = os.path.join(t, "c")
        mf = os.path.join(t, os.path.basename(rel)); open(mf, "w").write(src.replace(old, new, 1))
        subprocess.run([os.path.join(HERE, "build.sh"), WT, exe, f"{os.path.basename(rel)}={mf}"], capture_output=True, text=True)
        if not os.path.exists(exe): print(f"{name}: did not compile"); continue
        try:
            r = subprocess.run([exe], capture_output=True, text=True, timeout=600)
        except subprocess.TimeoutExpired:
            caught += 1; print(f"{name}: caught (timed out)"); continue
        failed = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
        if r.returncode != 0:
            caught += 1
            print(f"{name}: caught ({len(failed)} FAIL lines; first: {failed[0][:150] if failed else r.stdout.strip()[-150:]})")
        else:
            print(f"{name}: SURVIVED")
print(f"mutants caught: {caught} of {len(MUTANTS)}")
sys.exit(0 if caught == len(MUTANTS) else 1)
