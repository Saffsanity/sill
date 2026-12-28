"""Mutants of GamepadHostPolicy.swift, PadReports.swift, PadIdentity.swift and PadWatch.swift (Sources/SillHost): each changes one file in one place, is
compiled with the check by build.sh and must make the check fail. usage: mutants.py WORKTREE"""
import concurrent.futures, os, subprocess, sys, tempfile
WT = sys.argv[1]; HERE = os.path.dirname(os.path.abspath(__file__))
P = "Sources/SillHost/GamepadHostPolicy.swift"
R = "Sources/SillHost/PadReports.swift"
W = "Sources/SillHost/PadWatch.swift"
I = "Sources/SillHost/PadIdentity.swift"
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
    ("a missing slot removed, as until 2026-12-24", P, "!elsewhere.contains(p.slot) { effects += putAway(p.number, session) }", "!elsewhere.contains(p.slot) { effects += remove(p.number) }"),
    ("a missing slot keeps its buttons", P, "for p in players where p.key == peer.key && named[p.slot] == nil && !elsewhere.contains(p.slot) { effects += putAway(p.number, session) }", "for p in players where false { effects += putAway(p.number, session) }"),
    ("combined, a second controller kept for a game started later", P, "effects += played ? putAway(p.number, session) : remove(p.number)", "effects += putAway(p.number, session)"),
    ("combined in a game, its second controller disconnects, as until 2026-12-28", P, "effects += played ? putAway(p.number, session) : remove(p.number)", "effects += remove(p.number)"),
    ("a second player goes though nothing is combined", P, "        if list.combined == true, let key = peer.key {\n", "        if let key = peer.key {\n"),
    ("combined, the one player goes with its last controller", P, "p.slot != Gamepad.combinedSlot && named[p.slot] == nil {\n", "named[p.slot] == nil {\n"),
    ("combined, another device's players go", P, "for p in players where p.key == key && p.slot != Gamepad.combinedSlot", "for p in players where p.slot != Gamepad.combinedSlot"),
    ("another device's game keeps this one's", P, "players.contains { $0.key == key && $0.used }", "players.contains { $0.used }"),
    ("no press is ever a use", P, "{ players[i].used = true }", "{}"),
    ("a tap is no use", P, "if state.holdsAnything || !state.tapped.isEmpty { players[i].used", "if state.holdsAnything { players[i].used"),
    ("a report at rest is a use", P, "if state.holdsAnything || !state.tapped.isEmpty { players[i].used", "if true { players[i].used"),
    ("combined, the player in the first slot, whichever it is", P, "            firstTakesCombinedSlot(key)\n", ""),
    ("combined, the last player is the one", P, ".map(\\.number).min(), let i", ".map(\\.number).max(), let i"),
    ("combined, another device's first player is the one", P, "guard let first = players.filter({ $0.key == key }).map", "guard let first = players.map"),
    ("two players in the first slot", P, "{ reslot(other, players[i].slot) }", "{ _ = other }"),
    ("a player's state in its old slot", P, "players[i].slot = slot; players[i].state.slot = slot", "players[i].slot = slot"),
    ("another controller in the same place not said", P, "                effects.append(.line(PadCopy.joinedLine(device: peer.name, controller: named[slot]!, player: players[i].number)))\n", ""),
    ("a new name not taken", P, "                players[i].name = named[slot]!\n", ""),
    ("a controller back said twice", P, "            players[i].name = lists[session]?[slot] ?? players[i].name\n            return [.line(PadCopy.joinedLine(device: peer.name, controller: players[i].name,", "            return [.line(PadCopy.joinedLine(device: peer.name, controller: lists[session]?[slot] ?? players[i].name,"),
    ("combined, its parts not named", P, "named[UInt8(s)] = pad.title }", "named[UInt8(s)] = Gamepad.name(pad.name) }"),
    ("put away without letting go", P, "return letGo(number) + [.line(PadCopy.awayLine", "return [.line(PadCopy.awayLine"),
    ("put away at every list", P, "        guard !players[i].away else { return [] }\n        players[i].away = true", "        players[i].away = true"),
    ("a controller back is still away", P, "            players[i].away = false\n", ""),
    ("the device hears of one that is away", P, "let mine = playing.filter { $0.session == session }", "let mine = players.filter { $0.session == session }"),
    ("Settings hears of one that is away", P, "players.filter { !$0.away }", "players"),
    ("one away keeps its place from a fifth", P, "let unused = players.first(where: \\.away) { effects", "let unused = players.first(where: { _ in false }) { effects"),
    ("a move without a controller loses it", P, "        players[i].goneAt = nil\n        guard !players[i].away", "        guard !players[i].away"),
    # A device with its switches off says nothing on a new connection (the review of 2026-12-25).
    ("kept without a controller, it goes 10 s after a move its device says nothing on", P, "            players[i].session = there\n", ""),
    ("back within the 10 s without a word, and still counted out", P, "            players[i].session = there\n            players[i].goneAt = nil\n", "            players[i].session = there\n"),
    ("another device's connection keeps it", P, "{ $0.value.key == players[i].key }", "{ _ in true }"),
    ("a player with its controller kept without its device's word", P, "for i in players.indices where players[i].away {", "for i in players.indices {"),
    ("silence nobody listened to counts, as until 2026-12-24", P, "if let last = tickedAt, now - last > Self.stall {", "if let last = tickedAt, false, now > last {"),
    ("a stall puts the silence off ten times as long", P, "min(now, players[i].heardAt + (now - last - Self.look))", "players[i].heardAt + 10 * (now - last)"),
    ("a state read as a stall ends counts as heard later than now", P, "min(now, players[i].heardAt + (now - last - Self.look))", "players[i].heardAt + (now - last - Self.look)"),
    ("looks that all come late never let go", P, "(now - last - Self.look)", "(now - last)"),
    ("a look that came late counts whole", P, "(now - last - Self.look)", "(now - last - Self.stall)"),
    # Two windows of one device (the review's leftovers, 2026-12-26).
    ("a second window's list takes the first's controller", P, " && !elsewhere.contains(p.slot) {", " {"),
    ("another device's list keeps this one's", P, "lists.filter { peers[$0.key]?.key == peer.key }", "lists.filter { _ in true }"),
    ("a window closed counts the other's player out", P, "                if let i = index(p.number) { players[i].session = has }\n", ""),
    ("a closed window's own controller counted out", P, "            } else if let there = others.first?.key {\n                effects += putAway(p.number, there)\n", ""),
    ("another device's connection takes one over", P, "lists.filter { new[$0.key]?.key == p.key }", "lists.filter { new[$0.key] != nil }"),
    ("a reconnect makes a new player", P, "if let i = players.firstIndex(where: { $0.key == key && $0.slot == slot }) {\n            players[i].session = session",
     "if let i = players.firstIndex(where: { $0.session == session && $0.slot == slot }) {\n            players[i].session = session"),
    ("a reconnect keeps the grace", P, "            players[i].goneAt = nil\n            players[i].device = peer.name\n", "            players[i].device = peer.name\n"),
    # A person's press
    ("held on is a press", P, ".subtracting(was.held).isEmpty\n", ".isEmpty\n"),
    ("a trigger is none", P, "            || state.lt > Gamepad.triggerHeld && was.lt <= Gamepad.triggerHeld || state.rt > Gamepad.triggerHeld && was.rt <= Gamepad.triggerHeld\n", ""),
    ("a trigger held on is a press", P, " && was.rt <= Gamepad.triggerHeld\n", "\n"),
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
    ("the log's button numbers one off", I, 'map { "button \\($0 + 1)" }', 'map { "button \\($0)" }'),
    ("the log without the time held", W, "                s.downAt[button.rawValue] = now\n", ""),
    ("the log's sticks at every report", W, "rest || now - s.axesAt >= Self.every", "true"),
    ("the log misses the rest", W, "if axes != s.axes, rest || now", "if axes != s.axes, now"),
    ("the log's hold starts again at each direction", W, "            if was == 8 { s.hatAt = now }", "            s.hatAt = now"),
    ("the log never forgets", W, "{ seen[number] = nil }", "{}"),
    ("the log says Menu for View", W, '(.view, "View (Back)")', '(.view, "Menu (Start)")'),
    ("opposite directions both", R, "let up = held.contains(.up) && !held.contains(.down)", "let up = held.contains(.up)"),
    ("up-right is right", R, "        case (true, true, false, false): return 1", "        case (true, true, false, false): return 2"),
    ("no direction is 0", R, "        default: return 8", "        default: return 0"),
    ("the hat without its null state", R, "        0x81, 0x42,                    //   Input (Data, Variable, Absolute, Null State)", "        0x81, 0x02,                    //   Input (Data, Variable, Absolute, Null State)"),
    ("21 buttons declared", R, "        0x95, 0x16,                    //   Report Count (22)", "        0x95, 0x15,                    //   Report Count (22)"),
    ("the axes' maximum read as −1", R, "        0x26, 0xFF, 0x7F,              //   Logical Maximum (32767)", "        0x26, 0xFF, 0xFF,              //   Logical Maximum (32767)"),
    ("a collection left open", R, "        0xC0,                          // End Collection", ""),
    ("the plain controller under another vendor", R, "package static let vendorID = 0x1209", "package static let vendorID = 0x045E"),
    # The log's triggers
    ("the log says no trigger's press", W, 'if pull == nil { out.append(who + "\\(name) down") }', ""),
    ("the log's trigger as far as its last value", W, "most: max(pull?.most ?? 0, value)", "most: value"),
    ("the log's trigger held from its last value", W, "Pull(at: pull?.at ?? now,", "Pull(at: now,"),
    ("a trigger never let go in the log", W, "                s.pulls[name] = nil\n", ""),
    ("a worn trigger pressed", W, "triggerDown = 0.05", "triggerDown = 0.01"),
    ("LT and RT swapped in the log", W, '[("LT", Double(state.lt) / 65535), ("RT", Double(state.rt) / 65535)]', '[("RT", Double(state.lt) / 65535), ("LT", Double(state.rt) / 65535)]'),
    ("the log says nothing of a button the controller lacks", W, 'identity.place(button) ?? "not on this controller"', 'identity.place(button) ?? "button 0"'),
    # The Xbox controller (Noah, 2026-12-23: "Yes, identify as an Xbox controller (called Sill controller)")
    ("plain unless the key says another", I, "map(PadChoice.named) ?? .sills }", "map(PadChoice.named) ?? .named(.plain) }"),
    ("the key says nothing", I, "self = setting.flatMap(PadIdentity.init(rawValue:)).map(PadChoice.named) ?? .sills", "self = .sills"),
    ("another name", I, 'product = "Sill controller"', 'product = "Sill Controller"'),
    ("the wired product, which speaks another protocol", I, "case .xbox: 0x0B13;", "case .xbox: 0x0B12;"),
    ("another vendor", I, "case .xbox: 0x045E;", "case .xbox: 0x045F;"),
    ("no version its maps have", I, "case .xbox: 0x0517;", "case .xbox: 0x0001;"),
    ("a virtual transport, which game libraries read as a cable's", I, 'case .xbox: "Bluetooth Low Energy";', 'case .xbox: "Virtual";'),
    ("USB, which macOS's reader turns away", I, 'case .xbox: "Bluetooth Low Energy";', 'case .xbox: "USB";'),
    ("the plain descriptor under the Xbox identity", I, "case .xbox, .xboxbluetooth: XboxReports.descriptor", "case .xbox, .xboxbluetooth: PadReports.descriptor"),
    ("the plain reports under the Xbox identity", I, "case .xbox, .xboxbluetooth: return [XboxReports.report(for: state)]", "case .xbox, .xboxbluetooth: return [PadReports.report(for: state)]"),
    ("the Xbox report without its gaps", I, ".south, .east, nil, .west, .north, nil, .leftShoulder, .rightShoulder, nil, nil, .view,", ".south, .east, .west, .north, .leftShoulder, .rightShoulder, nil, nil, nil, nil, .view,"),
    ("the Xbox LB and RB swapped", I, ".north, nil, .leftShoulder, .rightShoulder, nil, nil,", ".north, nil, .rightShoulder, .leftShoulder, nil, nil,"),
    ("the Xbox View and Menu swapped", I, "nil, nil, .view, .menu, .home,", "nil, nil, .menu, .view, .home,"),
    ("the Xbox L3 and R3 swapped", I, ".home, .leftStick, .rightStick,", ".home, .rightStick, .leftStick,"),
    ("the Xbox button where L3 is", I, ".menu, .home, .leftStick, .rightStick,", ".menu, .leftStick, .home, .rightStick,"),
    ("the Xbox triggers swapped", I, "put16(state.lt >> 6, at: 9)\n        put16(state.rt >> 6, at: 11)", "put16(state.rt >> 6, at: 9)\n        put16(state.lt >> 6, at: 11)"),
    ("the Xbox triggers past 10 bits", I, "put16(state.lt >> 6, at: 9)", "put16(state.lt >> 5, at: 9)"),
    ("the Xbox RT half way at the most", I, "put16(state.rt >> 6, at: 11)", "put16(state.rt >> 7, at: 11)"),
    ("the Xbox sticks signed", I, "v <= -32767 ? 0 : UInt16(Int(v) + 32768)", "UInt16(bitPattern: v)"),
    ("the Xbox sticks short of one end", I, "v <= -32767 ? 0 : UInt16(Int(v) + 32768)", "UInt16(Int(v) + 32768)"),
    ("the Xbox left stick's y not turned", I, "put16(stick(down(state.ly)), at: 3)", "put16(stick(state.ly), at: 3)"),
    ("the Xbox right stick's y not turned", I, "put16(stick(down(state.ry)), at: 7)", "put16(stick(state.ry), at: 7)"),
    ("the Xbox sticks in each other's places", I, "put16(stick(state.lx), at: 1)", "put16(stick(state.rx), at: 1)"),
    ("the Xbox D-pad from 0", I, "return h == 8 ? 0 : h + 1", "return h"),
    ("the Xbox Share lost", I, "r[16] = state.held.contains(.share) ? 1 : 0", "r[16] = 0"),
    ("the Xbox report without Share's byte", I, "package static let reportLength = 17", "package static let reportLength = 16"),
    ("AC Back in Record's place in the descriptor", I, "0x05, 0x0C, 0x0A, 0xB2, 0x00,", "0x05, 0x0C, 0x0A, 0x24, 0x02,"),
    ("Brake lost from the descriptor", I, "0x05, 0x02, 0x09, 0xC5,", "0x05, 0x02, 0x09, 0xC6,"),
    # Steam, which goes by a connection macOS always calls Virtual (Noah, 2026-12-24)
    ("xboxboth sends Bluetooth's alone, as xbox: Steam reads nothing", I, "case .xboxboth: return XboxCableReports.both(for: state, last: last, quiet: quiet, count: &count)", "case .xboxboth: return [XboxReports.report(for: state)]"),
    ("the Bluetooth report as it is: Steam makes packets of it", I, "var out = [bluetooth(for: state)]", "var out = [XboxReports.report(for: state)]"),
    # Not here: x's low four bits let be 0 (`low & 0xD0 == 0` alone). Nothing can tell: the packet is then for the controller itself, command 1,
    # which Steam's library ignores there too (HIDAPI_GIP_DispatchPacket: "Ignore this packet", or no case for it), and macOS reads the x no further off.
    ("the left stick's x and y each moved as the other's", I, "[(1, passedOver), (3, coversReport)]", "[(1, coversReport), (3, passedOver)]"),
    ("the left stick's x a packet to answer", I, "low & 0x0F != 0 && low & 0xD0 == 0", "low & 0x0F != 0 && low & 0xC0 == 0"),
    ("the left stick's x a part of a long packet", I, "low & 0x0F != 0 && low & 0xD0 == 0", "low & 0x0F != 0 && low & 0x50 == 0"),
    ("the left stick's y a packet too short", I, "low < 0x80 && Int(low) + 4 >= XboxReports.reportLength", "low < 0x80"),
    ("the left stick moved the long way", I, "for n in [Int(v) - d, Int(v) + d] where", "for n in [Int(v) - d - 512] where"),
    ("no last state again after a rest", I, "if quiet { out.append(cable(for: last,", "if false { out.append(cable(for: last,"),
    ("the last state again every time", I, "if quiet { out.append(cable(for: last,", "if true { out.append(cable(for: last,"),
    ("the cable's counter 0", I, "count = count == 255 ? 1 : count + 1; return count", "count = count &+ 1; return count"),
    ("the cable's length one short of Share", I, "r[3] = UInt8(stateLength - 4)", "r[3] = 14"),
    ("the cable's A and B swapped", I, "(.south, 0x10), (.east, 0x20), (.west, 0x40)", "(.south, 0x20), (.east, 0x10), (.west, 0x40)"),
    ("the cable's Menu and View swapped", I, "(PadButtons.menu, 0x04), (.view, 0x08)", "(PadButtons.menu, 0x08), (.view, 0x04)"),
    ("the cable's left and right swapped", I, "([5, 6, 7], 0x04), ([1, 2, 3], 0x08)", "([5, 6, 7], 0x08), ([1, 2, 3], 0x04)"),
    ("the cable's LB and L3 swapped", I, "(PadButtons.leftShoulder, 0x10), (.rightShoulder, 0x20), (.leftStick, 0x40)", "(PadButtons.leftShoulder, 0x40), (.rightShoulder, 0x20), (.leftStick, 0x10)"),
    ("the cable's triggers swapped", I, "put16(state.lt >> 6, at: 6)\n        put16(state.rt >> 6, at: 8)", "put16(state.rt >> 6, at: 6)\n        put16(state.lt >> 6, at: 8)"),
    ("the cable's y turned", I, "put16(stick(state.ly), at: 12)", "put16(stick(-max(-32767, state.ly)), at: 12)"),
    ("the cable's Share lost", I, "r[18] = state.held.contains(.share) ? 1 : 0", "r[18] = 0"),
    ("the Xbox button only over Bluetooth", I, "if down != last.held.contains(.home) {", "if false {"),
    ("the Xbox button's packet for the game", I, "[0x07, 0x20, count, 2,", "[0x07, 0x00, count, 2,"),
    ("the cable's report shorter in the descriptor", I, "0x85, 0x20, 0x09, 0x20, 0x95, 0x15,", "0x85, 0x20, 0x09, 0x20, 0x95, 0x14,"),
    ("xboxbluetooth asks nothing again", I, "asksAgain: Bool { self == .xboxbluetooth }", "asksAgain: Bool { false }"),
    # Sill's own choice, and the net under it (Noah, 2026-12-25)
    ("Sill's choice never asks again, as until 2026-12-25", I, "case .sills: .xboxbluetooth;", "case .sills: .xbox;"),
    ("no net where macOS does not take the connection", I, "        return .xboxboth\n", "        return nil\n"),
    ("the net a controller Steam does not read either", I, "        return .xboxboth\n", "        return .xbox\n"),
    ("the net under a word set by hand too", I, "guard self == .sills, connection?", "guard connection?"),
    ("the net where macOS took the connection", I, "guard self == .sills, connection?.hasPrefix(\"Bluetooth\") != true else", "guard self == .sills else"),
    ("no net where macOS says no connection", I, "connection?.hasPrefix(\"Bluetooth\") != true", "connection?.hasPrefix(\"Bluetooth\") == false"),
    ("only Low Energy taken for Bluetooth", I, "hasPrefix(\"Bluetooth\") != true", "hasPrefix(\"Bluetooth Low Energy\") != true"),
    ("the net's line without its form", P, "made as \\(form.rawValue) instead", "made another way instead"),
    # The DualShock 4
    ("another PlayStation controller", I, "case .dualShock: 0x09CC;", "case .dualShock: 0x0CE7;"),
    ("the DualShock 4's report as over Bluetooth", I, "package static let reportLength = 64", "package static let reportLength = 10"),
    ("Cross and Square swapped", I, "        .west, .south, .east, .north, .leftShoulder, .rightShoulder, nil, nil, .view,", "        .south, .west, .east, .north, .leftShoulder, .rightShoulder, nil, nil, .view,"),
    ("Options and Share swapped", I, "nil, nil, .view, .menu, .leftStick, .rightStick, .home, .touchpad,", "nil, nil, .menu, .view, .leftStick, .rightStick, .home, .touchpad,"),
    ("the DualShock 4's y not turned", I, "r[2] = stick(-Int(state.ly))", "r[2] = stick(Int(state.ly))"),
    ("the DualShock 4's sticks not in their middle at rest", I, "* 255 + 32767) / 65534)", "* 255) / 65534)"),
    ("L2 never pressed", I, "if r[8] > 0 { bits |= 1 << 6 }", ""),
    ("L2 pressed at rest: a reader takes it for all the way", I, "if r[8] > 0 { bits |= 1 << 6 }", "bits |= 1 << 6"),
    ("a finger on its touchpad", I, "r[35] = 0x80;", ""),
    ("its counter still", I, "            count &+= 1\n", ""),
    ("its counter over the PS button", I, "UInt8(bits >> 12) | count << 2", "UInt8(bits >> 12) | count << 1"),
    ("its address the wrong way round", I, "address(number).reversed()", "address(number)"),
    ("one address for all", I, "UInt8(truncatingIfNeeded: number)] }", "1] }"),
    ("its sensors without a measure", I, "540, 540, 8192, -8192", "0, 0, 8192, -8192"),
    ("Sill's own serial for it", I, "self == .playstation ? DualShockReports.address(number).map", "self == .plain ? DualShockReports.address(number).map"),
]
# MUTANTS_NAMED=<text>[,<text>]: only the mutants whose name holds one of them.
if os.environ.get("MUTANTS_NAMED"):
    MUTANTS = [m for m in MUTANTS if any(t in m[0] for t in os.environ["MUTANTS_NAMED"].split(","))]
# MUTANTS_ONLY=<text>[,<text>]: only the mutants of the files whose path holds one of them; MUTANTS_JOBS=<n>: that many at a time.
if os.environ.get("MUTANTS_ONLY"):
    MUTANTS = [m for m in MUTANTS if any(t in m[1] for t in os.environ["MUTANTS_ONLY"].split(","))]


def tried(mutant):
    """Whether the check caught it, and what to say."""
    name, rel, old, new = mutant
    src = open(os.path.join(WT, rel)).read()
    if src.count(old) != 1: return False, f"{name}: NOT APPLIED (pattern found {src.count(old)} times)"
    with tempfile.TemporaryDirectory() as t:
        exe = os.path.join(t, "c")
        mf = os.path.join(t, os.path.basename(rel)); open(mf, "w").write(src.replace(old, new, 1))
        subprocess.run([os.path.join(HERE, "build.sh"), WT, exe, f"{os.path.basename(rel)}={mf}"], capture_output=True, text=True,
                       env={**os.environ, "CHECK_OPT": "-Onone"})
        if not os.path.exists(exe): return False, f"{name}: did not compile"
        try:
            r = subprocess.run([exe], capture_output=True, text=True, timeout=600)
        except subprocess.TimeoutExpired:
            return True, f"{name}: caught (timed out)"
        failed = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
        if r.returncode == 0: return False, f"{name}: SURVIVED"
        return True, f"{name}: caught ({len(failed)} FAIL lines; first: {failed[0][:150] if failed else r.stdout.strip()[-150:]})"


caught = 0
with concurrent.futures.ThreadPoolExecutor(int(os.environ.get("MUTANTS_JOBS") or 1)) as pool:
    for ok, line in pool.map(tried, MUTANTS):
        caught += ok
        print(line, flush=True)
print(f"mutants caught: {caught} of {len(MUTANTS)}")
sys.exit(0 if caught == len(MUTANTS) else 1)
