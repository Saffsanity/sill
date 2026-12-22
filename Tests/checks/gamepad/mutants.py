"""Mutants of GamepadPolicy.swift and TouchPadLayout.swift (iOSClient): each changes one in one place, is compiled with the check by build.sh
and must make the check fail. usage: mutants.py WORKTREE"""
import os, subprocess, sys, tempfile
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
    ("none connected: Bluetooth only", "Pair one in Settings › Bluetooth, or plug one in.", "Connect one in Settings › Bluetooth."),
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
    ("the D-pad four ways", "let ways: [PadButtons] = [.right, [.right, .up], .up, [.up, .left], .left, [.left, .down], .down, [.down, .right]]",
     "let ways: [PadButtons] = [.right, .right, .up, .up, .left, .left, .down, .down]"),
    ("no D-pad dead zone", "hypot(offset.dx, offset.dy) > radius * dpadDead", "hypot(offset.dx, offset.dy) >= 0"),
    ("the far control wins", "return under.min(by: { distance(controls[$0].center, p) < distance(controls[$1].center, p) })",
     "return under.max(by: { distance(controls[$0].center, p) < distance(controls[$1].center, p) })"),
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
    ("View and Menu on the fold", "let viewX = fold.map { $0.minX - z.small - g } ?? mid - apartFromMiddle", "let viewX = fold.map { $0.minX + z.small } ?? mid - apartFromMiddle"),
    ("View and Menu low", "let smallY = rows.viewBetween ? outerY : top + z.small + 4", "let smallY = rows.viewBetween ? outerY : top + z.small + 40"),
    ("View and Menu between everywhere", "let smallY = rows.viewBetween ? outerY : top + z.small + 4", "let smallY = outerY"),
    ("the sticks not inset", "let inset = max(0, min(max(least(outerY), (right - left) * 0.27), most))", "let inset = dpadX - left"),
    ("View and Menu leave the top for the sticks' room", "        if roomy && rows.viewBetween { return nil }\n", ""),
    ("the sticks crowded first", "let limit = roomy ? min(most, (right - left) / 3) : most", "let limit = most"),
    ("the D-pad never raised", "while least(outerY) > limit && outerY - 4 >= highest { outerY -= 4 }", "while false && outerY - 4 >= highest { outerY -= 4 }"),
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
    ("the least face buttons crowded", "static let least = Sizes(stick: 34, pad: 32, face: 21, spread: 37,", "static let least = Sizes(stick: 34, pad: 32, face: 21, spread: 33,"),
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
    ("full screen on the fold", "let top = foldBand?.maxY ?? screen.height / 2", "let top = foldBand?.minY ?? screen.height / 2"),
]]
W = "iOSClient/TouchPadRoom.swift"
MUTANTS += [(F, *m) for m in [
    ("why no game has it left out of the touch controller's footnote", "        guard on, let waiting else { return what }\n        return waiting", "        guard on, let waiting, false else { return what }\n        return waiting"),
    ("why said with the touch controller off", "        guard on, let waiting else { return what }", "        guard let waiting else { return what }"),
    ("why said twice", "pads || (touch && waiting == nil)", "pads || touch"),
    ("the touch controller's line lost", "pads || (touch && waiting == nil)", "pads"),
]] + [(W, *m) for m in [
    ("the cover's column kept all the way down", "guard let camera, !camera.isEmpty, safe.left > 0", "guard false, let camera, !camera.isEmpty, safe.left > 0"),
    ("the column used beside the camera", "              !camera.contains(where: { overlaps($0, CGRect(origin: .zero, size: area)) }) else {", "              true else {"),
    ("the column used with no camera read", "guard let camera, !camera.isEmpty,", "guard let camera,"),
    ("edge to edge without a column", "safe.left > 0 || safe.right > 0,", "true,"),
    ("a sliver counts as the camera", "return !c.isNull && c.width > 0.5 && c.height > 0.5", "return !c.isNull && c.width > 0 && c.height > 0"),
    ("the camera's sliver a whole point", "return !c.isNull && c.width > 0.5 && c.height > 0.5", "return !c.isNull && c.width > 1.5 && c.height > 1.5"),
    ("the swipe in's band forgotten", "insets.left = max(insets.left, swipe + screen.minX - TouchPadLayout.tightMargin)", "insets.left = max(0, insets.left)"),
    ("the swipe in's band forgotten on the cover", "place == .fullScreen ? max(coverSide, swipeOnCover) : coverSide", "coverSide"),
    ("the band kept with the controls shown", "place == .fullScreen ? max(coverSide, swipeOnCover) : coverSide", "max(coverSide, swipeOnCover)"),
    ("the trackpad's place inset twice", "let inside = place == .trackpad ? 0 : coverInside", "let inside = coverInside"),
    ("nothing inside a picture that stands in", "let inside = place == .trackpad ? 0 : coverInside", "let inside: CGFloat = 0"),
    ("the left edge alone", "edge + screen.minX, edge - (screen.maxX - area.width))", "edge + screen.minX)"),
    ("not mirrored", "bottom: safe.bottom, right: side)", "bottom: safe.bottom, right: inside)"),
    ("under the home indicator", "bottom: safe.bottom, right: side)", "bottom: 0, right: side)"),
    ("against the picture's top", "top: safe.top + (place == .trackpad ? 0 : coverTop)", "top: safe.top"),
    ("a gap over the trackpad's place", "top: safe.top + (place == .trackpad ? 0 : coverTop)", "top: safe.top + coverTop"),
    ("the usual margins on the cover too", "margins: coverMargins, wide: true)", "margins: TouchPadLayout.usualMargins, wide: true)"),
    ("the cover's margins everywhere", "margins: TouchPadLayout.usualMargins, wide: false)", "margins: coverMargins, wide: false)"),
    ("the line on the sticks", "(top, bottom) = (max(view.maxY, lb.maxY), stick.minY)", "(top, bottom) = (max(view.maxY, lb.maxY), stick.midY)"),
    ("the line on View and Menu", "(top, bottom) = (max(view.maxY, lb.maxY), stick.minY)", "(top, bottom) = (view.minY, stick.minY)"),
    ("the line across the fold", "fold?.minX ?? west.minX", "west.minX"),
    ("the line on the D-pad", "(left, right) = (dpad.maxX, fold?.minX", "(left, right) = (dpad.midX, fold?.minX"),
    ("the line on the shoulders", "(left, right) = (lb.maxX, rb.minX)", "(left, right) = (lb.minX, rb.maxX)"),
    ("the line down onto View and Menu", "min(dpad.minY, view.minY))", "dpad.maxY)"),
    ("the line as wide as the room", "right - gap - middle), noteMost)", "right - gap - middle), 9_999)"),
    ("the line however small", "guard width >= noteLeast.width, height >= noteLeast.height else { return nil }", "guard width > 0, height > 0 else { return nil }"),
]]
# MUTANTS_ONLY=<text>: only the mutants of the file whose path holds it (a re-run after a change to that file alone).
if os.environ.get("MUTANTS_ONLY"):
    MUTANTS = [m for m in MUTANTS if os.environ["MUTANTS_ONLY"] in m[0]]
# MUTANTS_NAMED=<text>: only the mutants whose name holds it (a re-run for a case added to the check).
if os.environ.get("MUTANTS_NAMED"):
    MUTANTS = [m for m in MUTANTS if os.environ["MUTANTS_NAMED"] in m[1]]
caught = 0
for f, name, old, new in MUTANTS:
    src = open(os.path.join(WT, f)).read()
    if src.count(old) != 1:
        print(f"{name}: NOT APPLIED (pattern found {src.count(old)} times)"); continue
    with tempfile.TemporaryDirectory() as t:
        exe = os.path.join(t, "c")
        base = os.path.basename(f)
        mf = os.path.join(t, base); open(mf, "w").write(src.replace(old, new, 1))
        subprocess.run([os.path.join(HERE, "build.sh"), WT, exe, f"{base}={mf}"], capture_output=True, text=True)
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
