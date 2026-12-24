"""Mutants of GamepadPolicy.swift, TouchPadLayout.swift, TouchPadRoom.swift and TouchPadTrackpad.swift (iOSClient): each changes one in one place, is compiled with the check by build.sh
and must make the check fail. usage: mutants.py WORKTREE"""
import concurrent.futures, os, subprocess, sys, tempfile
WT = sys.argv[1]; HERE = os.path.dirname(os.path.abspath(__file__))
F = "iOSClient/GamepadPolicy.swift"
MUTANTS = [
    ("on unless turned off: another key", 'static let switchKey = "Sill.gameController"', 'static let switchKey = "Sill.gamepad"'),
    ("sends while covered", "switchOn && connected && active && !covered && (hostGamepads ?? 0) >= Gamepad.generation",
     "switchOn && connected && active && (hostGamepads ?? 0) >= Gamepad.generation"),
    ("sends in the background", "switchOn && connected && active && !covered && (hostGamepads ?? 0) >= Gamepad.generation",
     "switchOn && connected && !covered && (hostGamepads ?? 0) >= Gamepad.generation"),
    ("sends to a Mac that says 0", "switchOn && connected && active && !covered && (hostGamepads ?? 0) >= Gamepad.generation",
     "switchOn && connected && active && !covered && hostGamepads != nil"),
    ("lists to an older Mac", "        switchOn && connected && (hostGamepads ?? 0) >= Gamepad.generation\n", "        switchOn && connected\n"),
    ("no tap", "            if !unsent.isEmpty { tapped[slot, default: []].formUnion(unsent) }\n", ""),
    ("every release a tap", "let unsent = released.intersection(pressedSinceSend[slot] ?? [])", "let unsent = released"),
    ("presses never noted", "            pressedSinceSend[slot, default: []].formUnion(state.held.subtracting(was))\n", ""),
    ("taps kept after a send", "for p in pads { dirty.remove(p.slot); tapped[p.slot] = nil; pressedSinceSend[p.slot] = nil }",
     "for p in pads { dirty.remove(p.slot); pressedSinceSend[p.slot] = nil }"),
    ("sends while in flight", "guard !inFlight, now - lastSent >= spacing else { return nil }", "guard now - lastSent >= spacing else { return nil }"),
    ("no spacing", "guard !inFlight, now - lastSent >= spacing else { return nil }", "guard !inFlight else { return nil }"),
    ("4 ms spacing again", "static let spacing = 0.001", "static let spacing = 0.004"),
    ("the coalescer ignores its spacing", "init(spacing: Double = GamepadPolicy.spacing) { self.spacing = spacing }", "init(spacing: Double = GamepadPolicy.spacing) { self.spacing = GamepadPolicy.spacing }"),
    ("no heartbeat", "                slots.formUnion(newest.filter { $0.value.holdsAnything }.map(\\.key))\n", ""),
    ("a heartbeat at rest", "slots.formUnion(newest.filter { $0.value.holdsAnything }.map(\\.key))", "slots.formUnion(newest.keys)"),
    ("every other beat skipped", ">= GamepadPolicy.heartbeat - GamepadPolicy.heartbeatSlack {", ">= GamepadPolicy.heartbeat {"),
    ("beats far too early", "static let heartbeatSlack = 0.02", "static let heartbeatSlack = 0.03"),
    ("half a second's heartbeat", "static let heartbeat = 0.25", "static let heartbeat = 0.5"),
    ("never in flight", "            seq &+= 1\n            inFlight = true\n            lastSent = now\n            return PadStates(seq: seq, pads: Array(pads))",
     "            seq &+= 1\n            lastSent = now\n            return PadStates(seq: seq, pads: Array(pads))"),
    ("taken does nothing", "    mutating func taken() { inFlight = false }", "    mutating func taken() {}"),
    ("a reset keeps it in flight", "    mutating func reset() { inFlight = false }", "    mutating func reset() {}"),
    ("dirty kept", "for p in pads { dirty.remove(p.slot); tapped", "for p in pads { tapped"),
    # A controller gone; sending starts; a send refused; the list; a player's number (the 0.7.1 reviews).
    ("a controller gone still sends its neutral state", "            newest[slot] = nil\n            tapped[slot] = nil\n            pressedSinceSend[slot] = nil\n            dirty.remove(slot)",
     "            newest[slot] = .neutral(slot: slot)\n            tapped[slot] = nil\n            pressedSinceSend[slot] = nil\n            dirty.insert(slot)"),
    ("a controller gone left owed", "            pressedSinceSend[slot] = nil\n            dirty.remove(slot)\n", "            pressedSinceSend[slot] = nil\n"),
    ("a controller gone still known", "            newest[slot] = nil\n            tapped[slot] = nil\n", "            tapped[slot] = nil\n"),
    ("the presses under Settings go when it closes", "mutating func begin() { tapped = [:]; pressedSinceSend = [:] }", "mutating func begin() {}"),
    ("the presses under Settings are taps at their release", "mutating func begin() { tapped = [:]; pressedSinceSend = [:] }", "mutating func begin() { tapped = [:] }"),
    ("a controller at rest keeps the device awake", "var inUse: Bool { !tapped.isEmpty || newest.values.contains(where: \\.holdsAnything) }", "var inUse: Bool { !newest.isEmpty }"),
    ("a tap is no use", "var inUse: Bool { !tapped.isEmpty || newest.values.contains(where: \\.holdsAnything) }", "var inUse: Bool { newest.values.contains(where: \\.holdsAnything) }"),
    ("a refused message is lost", "            for p in m.pads where newest[p.slot] != nil {", "            for p in m.pads where newest[p.slot] != nil && false {"),
    ("a refused tap is lost", "                if !p.tapped.isEmpty { tapped[p.slot, default: []].formUnion(p.tapped) }\n", ""),
    ("a refused press let go is lost", "                pressedSinceSend[p.slot, default: []].formUnion(p.held)\n", ""),
    ("a refused message still in flight", "        mutating func refused(_ m: PadStates) {\n            inFlight = false\n", "        mutating func refused(_ m: PadStates) {\n"),
    ("a controller gone comes back with a refused message", "            for p in m.pads where newest[p.slot] != nil {", "            for p in m.pads {"),
    ("the list told at every look", "if on { return told == now && !doubtful ? nil : now }", "if on { return now }"),
    ("the list never told again after a lock", "if on { return told == now && !doubtful ? nil : now }", "if on { return told == now ? nil : now }"),
    ("a list to a Mac that takes none", "            guard takes else { return nil }\n            if on", "            if on"),
    ("the switch off leaves them plugged in", "            return told?.pads?.isEmpty ?? true ? nil : PadList(pads: [])", "            return nil"),
    ("off from the start sends a list", "            return told?.pads?.isEmpty ?? true ? nil : PadList(pads: [])", "            return told?.pads?.isEmpty ?? false ? nil : PadList(pads: [])"),
    ("the Mac's stop forgotten", "mutating func macStopped() { doubtful = true }", "mutating func macStopped() {}"),
    ("doubtful for good", "mutating func sent(_ list: PadList) { told = list; doubtful = false }", "mutating func sent(_ list: PadList) { told = list }"),
    ("a move keeps what the old connection was told", "mutating func newConnection() { self = ListLedger() }", "mutating func newConnection() {}"),
    ("the list tried again once a second", "static let listRetry = 0.05", "static let listRetry = 1.0"),
    ("a player's number not judged", "player.flatMap { (1...Gamepad.maxPads).contains($0) ? $0 - 1 : nil }", "player.flatMap { $0 != .min ? $0 - 1 : nil }"),
    ("no light for player 4", "(1...Gamepad.maxPads).contains($0)", "(1..<Gamepad.maxPads).contains($0)"),
    ("the leave is empty", "return PadStates(seq: seq, pads: slots.prefix(Gamepad.maxPads).map { .neutral(slot: $0) })", "return nil"),
    ("the leave keeps what was pending", "            tapped = [:]; pressedSinceSend = [:]; dirty = []\n", "            tapped = [:]; pressedSinceSend = [:]\n"),
    ("the leave without a controller", "            guard !slots.isEmpty else { return nil }\n            seq &+= 1", "            seq &+= 1"),
    ("slots unsorted", "let pads = slots.sorted().prefix(Gamepad.maxPads)", "let pads = slots.sorted().reversed().prefix(Gamepad.maxPads)"),
    ("west is north", "(west, .west), (north, .north)", "(west, .north), (north, .west)"),
    ("paddles off by one", "for (i, on) in paddles.prefix(4).enumerated() where on { b.insert(paddleBits[i]) }",
     "for (i, on) in paddles.prefix(4).enumerated() where on { b.insert(paddleBits[min(3, i + 1)]) }"),
    ("Joy-Con is other", 'if c.contains("switch") || c.contains("joy-con") { return "switch" }', 'if c.contains("switch") { return "switch" }'),
    ("an older Mac says to turn it on", 'if hostGamepads == nil, status == nil { return "Update Sill on \\(mac) to use it there." }\n', ""),
    ("a locked Mac says Update Sill", "if hostGamepads == nil, status == nil {", "if hostGamepads == nil {"),
    ("a Mac that can't says to turn it on", "        case .notReady?:\n", "        case .notReady? where false:\n"),
    ("locked words when off console are missing", "        case .locked?, .offConsole?:", "        case .locked?:"),
    ("wired left out of the words", "with a controller connected to this \\(device) by Bluetooth or a cable.", "with a controller connected to this \\(device). Connect one in Settings › Bluetooth."),
    ("none found: Bluetooth only", "Pair one in Settings › Bluetooth, or plug one in.", "Connect one in Settings › Bluetooth."),
    # What this device sees, whatever the Mac says (Noah's Xbox controller, 2026-12-22).
    ("the Mac's word in place of the controllers", "return (seen + [waiting].compactMap { $0 }).joined(separator: \"\\n\")", "return waiting ?? seen.joined(separator: \"\\n\")"),
    ("the Mac's reason first", "return (seen + [waiting].compactMap { $0 }).joined(separator: \"\\n\")", "return ([waiting].compactMap { $0 } + seen).joined(separator: \"\\n\")"),
    ("the Mac's reason lost beside a controller", "return (seen + [waiting].compactMap { $0 }).joined(separator: \"\\n\")", "return (seen + (controllers.isEmpty ? [waiting].compactMap { $0 } : [])).joined(separator: \"\\n\")"),
    ("none found is not said", 'let seen = controllers.isEmpty ? ["No controller found.', 'let seen = controllers.isEmpty && waiting == nil ? ["No controller found.'),
    ("only extended gamepads read", "-> Bool { extended || (a && (stick || dpad)) }", "-> Bool { extended }"),
    ("anything read", "-> Bool { extended || (a && (stick || dpad)) }", "-> Bool { extended || a || stick || dpad }"),
    ("an A button alone read", "-> Bool { extended || (a && (stick || dpad)) }", "-> Bool { extended || a }"),
    ("an unread controller silent", "} + (pads ? seen.unread.map(unreadLine) : [])", "}"),
    ("an unread controller with the switch off", "} + (pads ? seen.unread.map(unreadLine) : [])", "} + seen.unread.map(unreadLine)"),
    ("the real controllers with the switch off", "seen.names.keys.sorted().filter { pads || $0 == seen.touch }", "seen.names.keys.sorted()"),
    ("the touch controller's line only with the switch", "seen.names.keys.sorted().filter { pads || $0 == seen.touch }", "seen.names.keys.sorted().filter { _ in pads }"),
    ("the readings lost", 'return readings[slot].map { line + "\\n" + $0 } ?? line', "return line"),
    ("touch shows while covered", "touchOn && connected && active && !covered\n", "touchOn && connected && active\n"),
    ("touch shows in the background", "touchOn && connected && active && !covered\n", "touchOn && connected && !covered\n"),
    ("touch shows without a session", "touchOn && connected && active && !covered\n", "touchOn && active && !covered\n"),
    ("touch on unless turned off: another key", 'static let touchSwitchKey = "Sill.touchController"', 'static let touchSwitchKey = "Sill.touch"'),
    ("side buttons override back buttons", "guard let side, let free = places.first(where: { slots[$0] == nil }) else { continue }", "guard let side, let free = places.first else { continue }"),
    ("back buttons left and right swapped", "[backRight.first ?? nil, backRight.dropFirst().first ?? nil, backLeft.first ?? nil, backLeft.dropFirst().first ?? nil]",
     "[backLeft.first ?? nil, backLeft.dropFirst().first ?? nil, backRight.first ?? nil, backRight.dropFirst().first ?? nil]"),
    ("an Elite's paddles ignored", "xbox.count == 4 && xbox.contains(where: { $0 != nil }) ? xbox", "false ? xbox"),
    ("the readout's y unsigned", '.replacingOccurrences(of: "-", with: "−")', '.replacingOccurrences(of: "-", with: "")'),
    ("the readout says nothing when at rest", '[held.isEmpty ? "Nothing pressed" : held.joined(separator: " "),', '[held.joined(separator: " "),'),
    ("the readout's time when there is none", "if let ms, ms.isFinite, ms >= 0 {", "if let ms {"),
    ("a controller line without its player", 'playerIndex(player).map { "\\(name) · Player \\($0 + 1)" } ?? name', "name"),
    ("a controller line one player off", 'playerIndex(player).map { "\\(name) · Player \\($0 + 1)" } ?? name', 'playerIndex(player).map { "\\(name) · Player \\($0)" } ?? name'),
]
T = "iOSClient/TouchPadLayout.swift"
MUTANTS = [(F, *m) for m in MUTANTS] + [(F, "the footnote says touches still reach the Mac",
    "the picture and the trackpad take no touches; turn it off here to use them again.", "touches between them still reach the Mac.")] + [(T, *m) for m in [
    ("no stick dead zone", "guard len > stickDead else { return (0, 0) }", "guard len > 0 else { return (0, 0) }"),
    ("a stick's y down", "PadState.axis(Double(-offset.dy / radius * scale))", "PadState.axis(Double(offset.dy / radius * scale))"),
    ("a stick never full", "let scale = min(1, (len - stickDead) / (1 - stickDead)) / len", "let scale = min(0.9, (len - stickDead) / (1 - stickDead)) / len"),
    ("the D-pad four ways", "let dpadWays: [PadButtons] = [.right, [.right, .up], .up, [.up, .left], .left, [.left, .down], .down, [.down, .right]]",
     "let dpadWays: [PadButtons] = [.right, .right, .up, .up, .left, .left, .down, .down]"),
    ("no D-pad dead zone", "hypot(offset.dx, offset.dy) > radius * (was.isEmpty ? dpadDead : dpadRelease)", "hypot(offset.dx, offset.dy) >= 0"),
    ("the far control wins", "return under.min(by: { beyond(controls[$0], p) < beyond(controls[$1], p) })",
     "return under.max(by: { beyond(controls[$0], p) < beyond(controls[$1], p) })"),
    ("the nearer centre wins, not the nearer edge", "return under.min(by: { beyond(controls[$0], p) < beyond(controls[$1], p) })",
     "return under.min(by: { distance(controls[$0].center, p) < distance(controls[$1].center, p) })"),
    # The D-pad held (Noah, 2026-12-23)
    ("a direction let go at the taking edge", "(was.isEmpty ? dpadDead : dpadRelease)", "dpadDead"),
    ("a direction never let go in the middle", "static let dpadRelease: CGFloat = 0.15", "static let dpadRelease: CGFloat = 0"),
    ("a thumb on a line flickers", "if off <= 22.5 + dpadStay { return was }", "if off <= 22.5 { return was }"),
    ("a direction sticks far past the line", "static let dpadStay: CGFloat = 5", "static let dpadStay: CGFloat = 15"),
    ("the D-pad's angle not wrapped", "abs((angle - CGFloat(i) * 45).remainder(dividingBy: 360))", "abs(angle - CGFloat(i) * 45)"),
    ("the D-pad keeps its first direction", "radius: c.radius, was: t.ways)\n", "radius: c.radius, was: t.ways).union(t.ways)\n"),
    ("the D-pad small", "static let full = Sizes(stick: 62, pad: 66,", "static let full = Sizes(stick: 62, pad: 52,"),
    ("the D-pad small at the least", "static let least = Sizes(stick: 34, pad: 40,", "static let least = Sizes(stick: 34, pad: 32,"),
    # The sticks' feel
    ("the cap pushes where the thumb rests", "<= c.radius * TouchPadLayout.capShare { origin = p }", "<= 0 { origin = p }"),
    ("no push at once by the rim", "<= c.radius * TouchPadLayout.capShare { origin = p }", "<= c.radius * 2 { origin = p }"),
    ("the stick all or nothing", "let scale = min(1, (len - stickDead) / (1 - stickDead)) / len", "let scale = 1 / len"),
    ("a quick push clicks", "                  TouchPadLayout.distance(t.point, t.landed) <= c.radius * TouchPadLayout.clickTravel\n", "                  true\n"),
    ("a tap by the rim clicks", "TouchPadLayout.distance(t.landed, c.center) <= c.radius * TouchPadLayout.capShare,", "true,"),
    # L3 and R3
    ("L3 let go as the finger slides", "            case .button(let b) where PadButtons.clicks.contains(b): return t.control\n", ""),
    ("L3 never steers", "                    t.steers = i\n", ""),
    ("L3 steers from where it landed", "                    t.origin = controls[i].center\n", ""),
    ("L3 steers the other stick", "$0.kind == .stick(right: b == .rightStick)", "$0.kind == .stick(right: b == .leftStick)"),
    ("L3 steers before it reaches the stick", "TouchPadLayout.distance(p, controls[i].center) <= controls[i].radius {", "true {"),
    ("L3 slid on, the stick dark", "                if let i = t.steers { out.insert(i) }\n", ""),
    ("the knob stays when L3 steers", "let i = t.steers ?? t.control", "let i = t.control"),
    ("L3 and R3 on top of one another", 'CGPoint(x: right - inset - dx, y: stickY - dy), z.small, "R3")', 'CGPoint(x: left + inset + dx, y: stickY - dy), z.small, "R3")'),
    ("L3 anywhere", "            if fits(out + two, area: area, gap: g) { return out + two }\n", "            return out + two\n"),
    ("L3 on the fold", "guard two[0].frame.maxX <= clearLeft - g / 2, two[1].frame.minX >= clearRight + g / 2 else { continue }", ""),
    ("no L3 and R3", "            if fits(out + two, area: area, gap: g) { return out + two }\n", "            if fits(out + two, area: area, gap: g) { return out }\n"),
    ("hits under 44 points", "return Control(kind: kind, frame: frame, hit: grown(frame, to: minHit, by: 4), label: label)", "return Control(kind: kind, frame: frame, hit: frame, label: label)"),
    ("no slide between face buttons", "            case .button(let b) where PadButtons.face.contains(b):", "            case .button(let b) where PadButtons.face.contains(b) && false:"),
    ("a trigger never lets go", "return c.hit.insetBy(dx: -24, dy: -24).contains(t.point) ? t.control : nil", "return t.control"),
    ("no click", "return right ? .rightStick : .leftStick", "return []"),
    ("clicks swapped", "return right ? .rightStick : .leftStick", "return right ? .leftStick : .rightStick"),
    ("a long hold clicks", "time - t.began <= TouchPadLayout.clickTime,", "time - t.began <= 10,"),
    ("triggers half", "if right { s.rt = UInt16.max } else { s.lt = UInt16.max }", "if right { s.rt = UInt16.max / 2 } else { s.lt = UInt16.max / 2 }"),
    ("sticks swapped", "if right { s.rx = v.x; s.ry = v.y } else { s.lx = v.x; s.ly = v.y }", "if !right { s.rx = v.x; s.ry = v.y } else { s.lx = v.x; s.ly = v.y }"),
    ("cancel keeps touches", "    mutating func cancelAll() { touches = [:] }", "    mutating func cancelAll() {}"),
    # Arrangement A
    ("the margin ignored", "let left = insets.left + m, right = size.width - insets.right - m", "let left = insets.left, right = size.width - insets.right"),
    ("the safe area ignored", "let left = insets.left + m, right = size.width - insets.right - m", "let left = m, right = size.width - m"),
    ("View and Menu close to the middle", "let apartFromMiddle = rows.viewBetween ? z.small + g / 2 : z.small + 24", "let apartFromMiddle = rows.viewBetween ? z.small + g / 2 : z.small - 4"),
    ("View and Menu on the fold", "var viewX = fold.map { $0.minX - z.small - g } ?? mid - apartFromMiddle", "var viewX = fold.map { $0.minX + z.small } ?? mid - apartFromMiddle"),
    ("View and Menu low", "var smallY = rows.viewBetween ? outerY : top + z.small + 4", "var smallY = rows.viewBetween ? outerY : top + z.small + 40"),
    ("View and Menu between everywhere", "var smallY = rows.viewBetween ? outerY : top + z.small + 4", "var smallY = outerY"),
    ("the sticks not inset", "let inset = max(0, min(max(least(outerY), style == .upright ? quarter : min(quarter, least(outerY) + 2 * g)), most))", "let inset = dpadX - left"),
    ("View and Menu leave the top for the sticks' room", "        if roomy && rows.viewBetween { return nil }\n", ""),
    ("the sticks crowded first", "let limit = roomy ? min(most, (right - left) / 3) : most", "let limit = most"),
    ("the D-pad never raised", "while least(outerY) > limit && outerY - 4 >= highest { outerY -= 4 }", "while false && outerY - 4 >= highest { outerY -= 4 }"),
    # On its side (Style.side)
    ("on its side as upright", "case .side: level = stickY - z.stick * sideDrop", "case .side: level = top + h * 0.48"),
    ("on its side higher", "static let sideDrop: CGFloat = 4 / 3", "static let sideDrop: CGFloat = 2.5"),
    ("the lowest as the row", "case .side(.lowest): level = bottom - z.faceReach - 4", "case .side(.lowest): level = stickY - z.stick * sideDrop"),
    ("the lowest level with the sticks", "case .side(.lowest): level = bottom - z.faceReach - 4", "case .side(.lowest): level = stickY"),
    ("on its side the tabs at the top", "let tabsTop = style == .upright ? top : outerY - z.faceReach - g - tabsHeight", "let tabsTop = top"),
    ("upright the tabs low", "let tabsTop = style == .upright ? top : outerY - z.faceReach - g - tabsHeight", "let tabsTop = outerY - z.faceReach - g - tabsHeight"),
    ("on its side the sticks a quarter in", "style == .upright ? quarter : min(quarter, least(outerY) + 2 * g)", "quarter"),
    ("on its side View and Menu in the middle", "(viewX, menuX, smallY) = (left + along, right - along, tabsTop + tab.height / 2)", "smallY = tabsTop + tab.height / 2"),
    ("on its side View and Menu off the row", "(viewX, menuX, smallY) = (left + along, right - along, tabsTop + tab.height / 2)", "(viewX, menuX, smallY) = (left + along, right - along, tabsTop - 20)"),
    ("on its side View and Menu not mirrored", "(viewX, menuX, smallY) = (left + along, right - along,", "(viewX, menuX, smallY) = (left + along, right - along - 12,"),
    ("stacked, View and Menu up", "case .side where rows.stacked: smallY = stickY", "case .side where rows.stacked: smallY = stickY - z.stick"),
    ("the row stacked", "case .side: return [Rows(stacked: false, viewBetween: false)]", "case .side: return [Rows(stacked: true, viewBetween: false), Rows(stacked: false, viewBetween: false)]"),
    ("the stacked never one row", "case .side(.stacked): return [Rows(stacked: true, viewBetween: false), Rows(stacked: false, viewBetween: false)]", "case .side(.stacked): return [Rows(stacked: true, viewBetween: false)]"),
    ("the sticks not mirrored", 'out.append(circle(.stick(right: true), CGPoint(x: right - inset, y: stickY), z.stick, "R"))',
     'out.append(circle(.stick(right: true), CGPoint(x: right - inset * 0.8, y: stickY), z.stick, "R"))'),
    ("the sticks high", "let stickY = bottom - z.stick - 4", "let stickY = top + z.stick + 4"),
    ("the D-pad off the edge", "let dpadX = left + z.pad + 4", "let dpadX = left + z.pad + 40"),
    ("the face buttons off the edge", "let faceX = right - z.faceReach - 4", "let faceX = right - z.faceReach - 40"),
    ("the D-pad not level", 'out.append(circle(.dpad, CGPoint(x: dpadX, y: outerY), z.pad, "D-pad"))', 'out.append(circle(.dpad, CGPoint(x: dpadX, y: outerY - 6), z.pad, "D-pad"))'),
    ("overlaps allowed", "            if apart(cs[i], cs[j]) < gap - 0.5 { return false }\n", ""),
    ("sticks across the fold", "let clearLeft = fold?.minX ?? mid, clearRight = fold?.maxX ?? mid", "let clearLeft = mid, clearRight = mid"),
    ("outside the area allowed", "            guard area.insetBy(dx: -0.5, dy: -0.5).contains(c.frame) else { return false }\n", ""),
    ("the tabs never side by side", "static let tried = [Rows(stacked: true, viewBetween: false), Rows(stacked: false, viewBetween: false),",
     "static let tried = [Rows(stacked: true, viewBetween: false), Rows(stacked: true, viewBetween: false),"),
    ("View and Menu never between", "                            Rows(stacked: true, viewBetween: true), Rows(stacked: false, viewBetween: true)]",
     "                            Rows(stacked: true, viewBetween: false), Rows(stacked: false, viewBetween: false)]"),
    ("View and Menu between before the top", "static let tried = [Rows(stacked: true, viewBetween: false), Rows(stacked: false, viewBetween: false),\n                            Rows(stacked: true, viewBetween: true),",
     "static let tried = [Rows(stacked: true, viewBetween: true), Rows(stacked: false, viewBetween: false),\n                            Rows(stacked: true, viewBetween: false),"),
    ("the tabs side by side first", "static let tried = [Rows(stacked: true, viewBetween: false), Rows(stacked: false, viewBetween: false),",
     "static let tried = [Rows(stacked: false, viewBetween: false), Rows(stacked: true, viewBetween: false),"),
    ("no tight margin", "static let usualMargins = [Margin(edge: margin, gap: gap), Margin(edge: tightMargin, gap: tightGap)]", "static let usualMargins = [Margin(edge: margin, gap: gap)]"),
    ("the smallest first", "let sizes = Sizes.at(1 - CGFloat(step) * 0.025)", "let sizes = Sizes.at(0.5 + CGFloat(step) * 0.025)"),
    ("the least face buttons crowded", "static let least = Sizes(stick: 34, pad: 40, face: 21, spread: 37,", "static let least = Sizes(stick: 34, pad: 40, face: 21, spread: 33,"),
    ("the least sizes never reached", "func f(_ a: CGFloat, _ b: CGFloat) -> CGFloat { max(b, (a * k).rounded()) }", "func f(_ a: CGFloat, _ b: CGFloat) -> CGFloat { max(b, a * max(k, 0.8)) }"),
    # Placement
    ("the picture takes touches with the controller on", "static func pictureTakesTouches(controllerOn: Bool) -> Bool { !controllerOn }",
     "static func pictureTakesTouches(controllerOn: Bool) -> Bool { true }"),
    ("the trackpad under the controller", "static func trackpadShown(controllerOn: Bool) -> Bool { !controllerOn }",
     "static func trackpadShown(controllerOn: Bool) -> Bool { true }"),
    ("a phone's key row never back with the keyboard", "static func phoneKeyRowShown(controllerOn: Bool, keyboardUp: Bool) -> Bool { !controllerOn || keyboardUp }",
     "static func phoneKeyRowShown(controllerOn: Bool, keyboardUp: Bool) -> Bool { !controllerOn }"),
    ("a phone's key row kept under the controller", "static func phoneKeyRowShown(controllerOn: Bool, keyboardUp: Bool) -> Bool { !controllerOn || keyboardUp }",
     "static func phoneKeyRowShown(controllerOn: Bool, keyboardUp: Bool) -> Bool { true }"),
    ("the phone's area the trackpad alone", "keyRowShown ? trackpad : CGRect(x: trackpad.minX, y: keys.minY,", "true ? trackpad : CGRect(x: trackpad.minX, y: keys.minY,"),
]]
W = "iOSClient/TouchPadRoom.swift"
MUTANTS += [(F, *m) for m in [
    ("why no game has it left out of the touch controller's footnote", "        guard on, let waiting else { return what }\n        return waiting", "        guard on, let waiting, false else { return what }\n        return waiting"),
    ("why said with the touch controller off", "        guard on, let waiting else { return what }", "        guard let waiting else { return what }"),
    ("why said twice", "pads || (touch && waiting == nil)", "pads || touch"),
    ("the touch controller's line lost", "pads || (touch && waiting == nil)", "pads"),
]] + [(W, *m) for m in [
    # One place, in and out of Full Screen (Noah, 2026-12-22)
    ("Full Screen's place the whole screen", "            guard hidden else { return CGRect(origin: .zero, size: size) }\n            return CGRect(x: safe.left, y: safe.top, width: max(0, size.width - safe.left - safe.right), height: max(0, size.height - safe.top))",
     "            return CGRect(origin: .zero, size: size)"),
    ("Full Screen's place without the bar", "let under = CGRect(x: 0, y: bar, width: shown.width, height: max(0, shown.height - bar))",
     "let under = CGRect(x: 0, y: screen.hidden ? 0 : bar, width: shown.width, height: max(0, shown.height - (screen.hidden ? 0 : bar)))"),
    ("Full Screen takes the hinge as open flat", "let posture = DuoPosture(hinge: screen.posture.hinge, fold: screen.posture.fold.map(inShown))",
     "let posture = DuoPosture(hinge: screen.posture.hinge, fold: screen.posture.fold.map(inShown)).forLayout(controlsHidden: screen.hidden)"),
    ("Full Screen's phone keeps the key row", "keyRowShown: keyRowShown)\n        }", "keyRowShown: keyRowShown || screen.hidden)\n        }"),
    ("the window as if hidden", "            guard !hidden else { return CGRect(origin: .zero, size: size) }\n", "            guard hidden else { return CGRect(origin: .zero, size: size) }\n"),
    ("the camera in another space", "let camera = screen.camera?.map(inShown)", "let camera = screen.camera"),
    ("the place not moved back", "rect: place.offsetBy(dx: shown.minX, dy: shown.minY)", "rect: place"),
    ("the fold in the screen's space", "fold.map { $0.offsetBy(dx: -place.minX, dy: -place.minY) }", "fold"),
    ("no fold down the picture", "            fold = folded.verticalBand\n", ""),
    ("on its side as upright", "            style = .side(side)\n", ""),
    ("on its side always the row", "            style = .side(side)\n", "            style = .side(.row)\n"),
    ("the pane against the bar", "place = CGRect(x: paneInset, y: under.minY + paneInset,", "place = CGRect(x: paneInset, y: under.minY,"),
    ("the cover's pane stops at the column", "if let column, column.edgeToEdge(barBottom: bar) {", "if false, let column {"),
    ("the cover's column on the wrong side", "place = CGRect(x: column.edge == .leading ? -column.width : 0, y: under.minY, width: under.width + column.width", "place = CGRect(x: 0, y: under.minY, width: under.width + column.width"),
    ("the halves' trackpad at the split", "y: from + controls - foot,", "y: from,"),
    ("the halves' trackpad to the foot", "height: max(0, shown.height - from - controls))", "height: max(0, shown.height - from - controls + foot))"),
    ("the split at the middle on the Duo", "DuoPosture.portraitSplit(shown.size, folded, aspect: aspect,", "DuoPosture.portraitSplit(shown.size, .inferred, aspect: aspect,"),
    ("the picture's shape ignored", "aspect: aspect, controls: controls).controls", "aspect: 1.6, controls: controls).controls"),
    ("Larger Picture ignored", "keyboard: keyboard, column: column)", "keyboard: nil, column: column)"),
    ("the cover's rows without the column", "keyboard: keyboard, column: column)", "keyboard: keyboard, column: nil)"),
    ("the home indicator ignored", "bottom: max(0, place.maxY - window.maxY + safe.bottom)", "bottom: 0"),
    ("the column's side ignored", "right: max(0, place.maxX - window.maxX + safe.right))", "right: 0)"),
    ("the other column's side ignored", "left: max(0, window.minX + safe.left - place.minX),", "left: 0,"),
    # The cover, from edge to edge
    ("the cover's column kept all the way down", "if let camera, !camera.isEmpty, insets.left > 0", "if false, let camera, !camera.isEmpty, insets.left > 0"),
    ("the column used beside the camera", ", !camera.contains(where: { overlaps($0, place) }) {", " {"),
    ("a sliver counts as the camera", "return !c.isNull && c.width > 0.5 && c.height > 0.5", "return !c.isNull && c.width > 0 && c.height > 0"),
    ("the camera's sliver a whole point", "return !c.isNull && c.width > 0.5 && c.height > 0.5", "return !c.isNull && c.width > 1.5 && c.height > 1.5"),
    ("the cover's edge the column's", "coverSide - (place.minX - window.minX), coverSide - (window.maxX - place.maxX))", "coverSide - (place.minX - window.minX) + 10)"),
    ("not mirrored on the cover", "            insets.right = edge\n", ""),
    ("the usual margins on the cover too", "(out.insets, out.margins, out.wide) = (insets, coverMargins, true)", "(out.insets, out.wide) = (insets, true)"),
    ("the cover's margins everywhere", "        var margins = TouchPadLayout.usualMargins\n", "        var margins = TouchPadRoom.coverMargins\n"),
    ("upright two points further left", "out.insets.left = max(insets.left, CGFloat(EdgeSwipe.band)", "out.insets.left = max(0 * insets.left, 0 * CGFloat(EdgeSwipe.band)"),
    # The line
    ("the line on the sticks", "(top, bottom) = (max(view.maxY, lb.maxY), stick.minY)", "(top, bottom) = (max(view.maxY, lb.maxY), stick.midY)"),
    ("the line on View and Menu", "(top, bottom) = (max(view.maxY, lb.maxY), stick.minY)", "(top, bottom) = (view.minY, stick.minY)"),
    ("the line on the D-pad", "            (left, right) = (dpad.maxX, fold?.minX ?? west.minX)", "            (left, right) = (dpad.midX, fold?.minX ?? west.minX)"),
    ("the line across the fold", "            (left, right) = (dpad.maxX, fold?.minX ?? west.minX)", "            (left, right) = (dpad.maxX, west.minX)"),
    ("the line on the shoulders", "(left, right) = (lb.maxX, rb.minX)", "(left, right) = (lb.minX, rb.maxX)"),
    ("the line down onto View and Menu", "min(dpad.minY, view.minY))", "dpad.maxY)"),
    ("the line as wide as the room", "right - gap - middle), noteMost)", "right - gap - middle), 9_999)"),
    ("no line on an iPhone upright", "        if across() < noteLeast.width { middle = (left + right) / 2 }\n", ""),
    ("the line always off the middle", "        if across() < noteLeast.width { middle", "        if across() < 9_999 { middle"),
    ("a narrow line on one row", "(width < noteNarrow ? noteNarrow : noteLeast.height)", "noteLeast.height"),
    ("the line on L3", "            if c.frame.maxX > left, c.frame.minX < right { bottom = min(bottom, c.frame.minY) }\n", ""),
    ("the line however small", "guard width >= noteLeast.width, height >= (width < noteNarrow ? noteNarrow : noteLeast.height) else { return nil }", "guard width > 0, height > 0 else { return nil }"),
    ("on its side the line across the fold", "fold?.minX ?? (inRow ? min(menu.minX, west.minX) : min(rb.minX, west.minX))", "inRow ? min(menu.minX, west.minX) : min(rb.minX, west.minX)"),
    ("on its side the line on View", "inRow ? max(view.maxX, dpad.maxX)", "inRow ? dpad.maxX"),
    ("on its side the line on the sticks", "min(stick.minY, inRow ? .infinity : view.minY)", "stick.midY"),
    ("on its side the line on the shoulders", ": max(lb.maxX, dpad.maxX),", ": dpad.maxX - 60,"),
]]
# The trackpad in the middle (a mockup's; nothing in the app uses it yet).
K = "iOSClient/TouchPadTrackpad.swift"
MUTANTS += [(K, *m) for m in [
    ("the pad nearer the controls", "static let margin: CGFloat = 12", "static let margin: CGFloat = 8"),
    ("the pad as wide as an iPad's middle", "static let widest: CGFloat = 520", "static let widest: CGFloat = 2000"),
    ("a pad too small to use", "static let least = CGSize(width: 120, height: 88)\n    static let leastArea: CGFloat = 10_000", "static let least = CGSize(width: 60, height: 40)\n    static let leastArea: CGFloat = 1_000"),
    ("the pad's thin tail kept", "guard width > 0 else { return run }", "guard width > 1_000 else { return run }"),
    ("the pad across the fold", "wall(fold.maxX + grown)", "wall(fold.minX + grown)"),
    ("the pad's sides never the same", "guard fold == nil, let even = best(even: true) else", "guard fold == nil, let even = best(even: false) else"),
    ("the pad wider again below its widest", "return own + [c.center.y < height ? .wall(x: x, from: top, to: c.center.y) : .wall(x: x, from: c.center.y, to: foot)]", "return own"),
    ("a tab's corners forgotten", "return [CGPoint(x: f.minX, y: f.minY), CGPoint(x: f.maxX, y: f.minY), CGPoint(x: f.minX, y: f.maxY), CGPoint(x: f.maxX, y: f.maxY)].map { .circle($0, grown) }\n            + ", "return "),
    ("the pad's hollows bulge", "clockwise: !outward)", "clockwise: outward)"),
    ("the pad's corners cut", "if to - from > 1e-3 { pieces.append(", "if to - from > 4 { pieces.append("),
    ("the plain pad tucked in too", "let heights = form == .plain ? [box.minY] : ", "let heights = "),
    ("the pad short of the controls' foot", "foot = box.maxY - corner", "foot = box.maxY - corner - 40"),
]]
# MUTANTS_ONLY=<text>: only the mutants of the file whose path holds it (a re-run after a change to that file alone).
if os.environ.get("MUTANTS_ONLY"):
    MUTANTS = [m for m in MUTANTS if os.environ["MUTANTS_ONLY"] in m[0]]
# MUTANTS_NAMED=<text>: only the mutants whose name holds it (a re-run for a case added to the check).
if os.environ.get("MUTANTS_NAMED"):
    MUTANTS = [m for m in MUTANTS if os.environ["MUTANTS_NAMED"] in m[1]]
def tried(mutant):
    """Whether the check caught it, and what to say."""
    f, name, old, new = mutant
    src = open(os.path.join(WT, f)).read()
    if src.count(old) != 1:
        return False, f"{name}: NOT APPLIED (pattern found {src.count(old)} times)"
    with tempfile.TemporaryDirectory() as t:
        exe = os.path.join(t, "c")
        base = os.path.basename(f)
        mf = os.path.join(t, base); open(mf, "w").write(src.replace(old, new, 1))
        subprocess.run([os.path.join(HERE, "build.sh"), WT, exe, f"{base}={mf}"], capture_output=True, text=True)
        if not os.path.exists(exe): return False, f"{name}: did not compile"
        try:
            r = subprocess.run([exe], capture_output=True, text=True, timeout=600)
        except subprocess.TimeoutExpired:
            return True, f"{name}: caught (timed out)"
        failed = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
        if r.returncode != 0:
            return True, (f"{name}: caught ({len(failed)} FAIL lines; first: {failed[0][:150] if failed else r.stdout.strip()[-150:]})")
        return False, f"{name}: SURVIVED"

# MUTANTS_JOBS=<n>: that many at a time (one takes about 40 s, nearly all of it compiling); one by default.
caught = 0
with concurrent.futures.ThreadPoolExecutor(int(os.environ.get("MUTANTS_JOBS") or 1)) as pool:
    for ok, line in pool.map(tried, MUTANTS):
        caught += ok
        print(line, flush=True)
print(f"mutants caught: {caught} of {len(MUTANTS)}")
sys.exit(0 if caught == len(MUTANTS) else 1)
