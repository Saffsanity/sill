"""Mutants of GamepadPolicy.swift (iOSClient): each changes it in one place, is compiled with the check by build.sh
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
    ("sends while in flight", "guard !inFlight, now - lastSent >= GamepadPolicy.spacing else { return nil }", "guard now - lastSent >= GamepadPolicy.spacing else { return nil }"),
    ("no spacing", "guard !inFlight, now - lastSent >= GamepadPolicy.spacing else { return nil }", "guard !inFlight else { return nil }"),
    ("8 ms spacing", "static let spacing = 0.004", "static let spacing = 0.008"),
    ("no heartbeat", "                slots.formUnion(newest.filter { $0.value.holdsAnything }.map(\\.key))\n", ""),
    ("a heartbeat at rest", "slots.formUnion(newest.filter { $0.value.holdsAnything }.map(\\.key))", "slots.formUnion(newest.keys)"),
    ("half a second's heartbeat", "static let heartbeat = 0.25", "static let heartbeat = 0.5"),
    ("never in flight", "            seq &+= 1\n            inFlight = true\n            lastSent = now\n            return PadStates(seq: seq, pads: Array(pads))",
     "            seq &+= 1\n            lastSent = now\n            return PadStates(seq: seq, pads: Array(pads))"),
    ("taken does nothing", "    mutating func taken() { inFlight = false }", "    mutating func taken() {}"),
    ("a reset keeps it in flight", "    mutating func reset() { inFlight = false }", "    mutating func reset() {}"),
    ("dirty kept", "for p in pads { dirty.remove(p.slot); tapped", "for p in pads { tapped"),
    ("a detached controller sends nothing", "            newest[slot] = .neutral(slot: slot)\n            tapped[slot] = nil\n            pressedSinceSend[slot] = nil\n            dirty.insert(slot)",
     "            newest[slot] = .neutral(slot: slot)\n            tapped[slot] = nil\n            pressedSinceSend[slot] = nil"),
    ("the leave is empty", "return PadStates(seq: seq, pads: slots.prefix(Gamepad.maxPads).map { .neutral(slot: $0) })", "return nil"),
    ("the leave keeps what was pending", "            tapped = [:]; pressedSinceSend = [:]; dirty = []\n", "            tapped = [:]; pressedSinceSend = [:]\n"),
    ("the leave without a controller", "            guard !slots.isEmpty else { return nil }\n            seq &+= 1", "            seq &+= 1"),
    ("slots unsorted", "let pads = slots.sorted().prefix(Gamepad.maxPads)", "let pads = slots.sorted().reversed().prefix(Gamepad.maxPads)"),
    ("west is north", "(west, .west), (north, .north)", "(west, .north), (north, .west)"),
    ("paddles off by one", "for (i, on) in paddles.prefix(4).enumerated() where on { b.insert(paddleBits[i]) }",
     "for (i, on) in paddles.prefix(4).enumerated() where on { b.insert(paddleBits[min(3, i + 1)]) }"),
    ("Joy-Con is other", 'if c.contains("switch") || c.contains("joy-con") { return "switch" }', 'if c.contains("switch") { return "switch" }'),
    ("an older Mac says to turn it on", 'if hostGamepads == nil { return what + " " + "Update Sill on \\(mac) to use it there." }\n', ""),
    ("a Mac that can't says to turn it on", "        case .notReady?:\n", "        case .notReady? where false:\n"),
    ("locked words when off console are missing", "        case .locked?, .offConsole?:", "        case .locked?:"),
    ("a controller line without its player", 'player.map { "\\(name) · Player \\($0)" } ?? name', "name"),
]
caught = 0
for name, old, new in MUTANTS:
    src = open(os.path.join(WT, F)).read()
    if src.count(old) != 1:
        print(f"{name}: NOT APPLIED (pattern found {src.count(old)} times)"); continue
    with tempfile.TemporaryDirectory() as t:
        exe = os.path.join(t, "c")
        mf = os.path.join(t, "GamepadPolicy.swift"); open(mf, "w").write(src.replace(old, new, 1))
        subprocess.run([os.path.join(HERE, "build.sh"), WT, exe, f"GamepadPolicy.swift={mf}"], capture_output=True, text=True)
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
