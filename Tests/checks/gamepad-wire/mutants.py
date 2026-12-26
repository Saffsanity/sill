"""Mutants of Gamepad.swift and the flags (Sources/StreamProtocol): each copies StreamProtocol, applies one change,
compiles it with the check and must make it fail. usage: mutants.py WORKTREE"""
import os, shutil, subprocess, sys, tempfile
WT = sys.argv[1]
HERE = os.path.dirname(os.path.abspath(__file__))
G = "Gamepad.swift"
MUTANTS = [
    ("kind 251 (56 is the dictated break's)", "StreamMessage.swift", "case gamepad = 55", "case gamepad = 251"),
    ("the held bits sent unmasked", G, "d.appendBigEndian(p.held.intersection(.known).rawValue)", "d.appendBigEndian(p.held.rawValue)"),
    ("the tapped bits sent unmasked", G, "d.appendBigEndian(p.tapped.intersection(.known).rawValue)", "d.appendBigEndian(p.tapped.rawValue)"),
    ("held read unmasked", G, "held: PadButtons(rawValue: d.readBigEndian(UInt32.self, at: at + 1)).intersection(.known)",
     "held: PadButtons(rawValue: d.readBigEndian(UInt32.self, at: at + 1))"),
    ("tapped read from held's place", G, "tapped: PadButtons(rawValue: d.readBigEndian(UInt32.self, at: at + 5))", "tapped: PadButtons(rawValue: d.readBigEndian(UInt32.self, at: at + 1))"),
    ("−32768 kept", G, "max(-32767, d.readBigEndian(Int16.self, at: at + o))", "d.readBigEndian(Int16.self, at: at + o)"),
    ("ly read as lx", G, "lx: axis(9), ly: axis(11)", "lx: axis(9), ly: axis(9)"),
    ("the triggers swapped", G, "lt: d.readBigEndian(UInt16.self, at: at + 17), rt: d.readBigEndian(UInt16.self, at: at + 19)",
     "lt: d.readBigEndian(UInt16.self, at: at + 19), rt: d.readBigEndian(UInt16.self, at: at + 17)"),
    ("a short payload read", G, "d.count == Self.headBytes + count * Self.padBytes", "d.count >= Self.headBytes + count * Self.padBytes"),
    ("the rules unchecked on reading", G, "        guard Self.valid(pads) else { return nil }\n        self.pads = pads", "        self.pads = pads"),
    ("the type byte unchecked", G, "              d[d.startIndex] == Gamepad.TypeByte.states.rawValue else { return nil }\n        let count",
     "              true else { return nil }\n        let count"),
    ("a slot twice allowed", G, "            && Set(pads.map(\\.slot)).count == pads.count", "            && true"),
    ("a slot past 3 allowed", G, "pads.allSatisfy { Int($0.slot) < Gamepad.maxPads }", "pads.allSatisfy { Int($0.slot) <= Gamepad.maxPads }"),
    ("five controllers allowed", G, "    public static let maxPads = 4", "    public static let maxPads = 5"),
    ("seq little endian", G, "        d.appendBigEndian(seq)\n", "        d.appendBigEndian(seq.byteSwapped)\n"),
    ("an axis not rounded", G, "return Int16((max(-1, min(1, value)) * 32767).rounded())", "return Int16((max(-1, min(1, value)) * 32767).rounded(.down))"),
    ("an axis not held", G, "return Int16((max(-1, min(1, value)) * 32767).rounded())", "return Int16((max(-1.0001, min(1, value)) * 32767).rounded())"),
    ("a NaN axis traps", G, "        guard value.isFinite else { return 0 }\n        return Int16(", "        return Int16("),
    ("a trigger below 0 kept", G, "return UInt16((max(0, min(1, value)) * 65535).rounded())", "return UInt16((abs(min(1, value)) * 65535).rounded())"),
    ("a trigger held at 4 %", G, "public static let triggerHeld: UInt16 = 3277", "public static let triggerHeld: UInt16 = 2621"),
    ("a stick held at 5 %", G, "public static let stickHeld: Int16 = 3277", "public static let stickHeld: Int16 = 1638"),
    ("the right stick never held", G, "[lx, ly, rx, ry].contains", "[lx, ly].contains"),
    ("reserved bits count as held", G, "!held.intersection(.known).isEmpty", "held.rawValue != 0"),
    ("an unknown kind kept", G, 'Self.kinds.contains(kind ?? "") ? kind! : "other"', 'kind ?? "other"'),
    ("combined not read", G, "        combined = list.combined\n", ""),
    ("combined always said", G, "self.pads = pads; self.combined = combined }", "self.pads = pads; self.combined = combined ?? false }"),
    ("one part named as several", G, "guard let parts, parts.count > 1 else", "guard let parts, parts.count > 0 else"),
    ("a part's name not cleaned", G, "parts.prefix(Gamepad.maxPads).map { Gamepad.name($0) }", "parts.prefix(Gamepad.maxPads).map { $0 }"),
    ("any number of parts", G, "parts.prefix(Gamepad.maxPads).map", "parts.map"),
    ("the one player in another slot", G, "public static let combinedSlot: UInt8 = 0", "public static let combinedSlot: UInt8 = 1"),
    ("a list's bad slot kept", G, "guard let s = p.slot, (0..<Gamepad.maxPads).contains(s), !seen.contains(s)", "guard let s = p.slot, !seen.contains(s)"),
    ("a list's second entry kept", G, "(0..<Gamepad.maxPads).contains(s), !seen.contains(s) else", "(0..<Gamepad.maxPads).contains(s) else"),
    ("a list past its cap read", G, "guard d.count >= 1, d.count <= Gamepad.maxJSONBytes, d[d.startIndex] == Gamepad.TypeByte.list.rawValue",
     "guard d.count >= 1, d[d.startIndex] == Gamepad.TypeByte.list.rawValue"),
    ("a list's cap one byte short", G, "public static let maxJSONBytes = 4096", "public static let maxJSONBytes = 4095"),
    ("an unknown state is on", G, "state.flatMap(State.init(rawValue:)) ?? .off", "state.flatMap(State.init(rawValue:)) ?? .on"),
    ("type 4 skipped", G, "        case .status: return PadStatus(payload: payload).map(Message.status) ?? .skipped", "        case .status: return .skipped"),
    ("a name not cut", G, "SafeText.label(raw ?? \"\", limit: nameLimit)", "SafeText.label(raw ?? \"\", limit: 200)"),
    ("no name is empty", G, 'return clean.isEmpty ? "Controller" : clean', "return clean"),
    ("the hello's gamepads always sent", "Compatibility.swift", "    public var gamepads: Int?\n", "    public var gamepads: Int? = 1\n"),
    ("the list's gamepads renamed", "Switcher.swift", "    public var gamepads: Int?\n", "    public var gamepad: Int?\n    public var gamepads: Int? { get { gamepad } set { gamepad = newValue } }\n"),
]
caught = 0
for name, f, old, new in MUTANTS:
    src = open(os.path.join(WT, "Sources/StreamProtocol", f)).read()
    if src.count(old) != 1:
        print(f"{name}: NOT APPLIED (pattern found {src.count(old)} times)"); continue
    with tempfile.TemporaryDirectory() as t:
        sp = os.path.join(t, "sp"); shutil.copytree(os.path.join(WT, "Sources/StreamProtocol"), sp)
        open(os.path.join(sp, f), "w").write(src.replace(old, new, 1))
        exe = os.path.join(t, "c")
        files = [os.path.join(sp, x) for x in sorted(os.listdir(sp)) if x.endswith(".swift")]
        subprocess.run(["swiftc", "-O", *files, os.path.join(HERE, "main.swift"), "-o", exe], capture_output=True, text=True)
        if not os.path.exists(exe): print(f"{name}: did not compile"); continue
        r = subprocess.run([exe], capture_output=True, text=True, timeout=600)
        failed = [l for l in r.stdout.splitlines() if l.startswith("FAIL")]
        if r.returncode != 0:
            caught += 1
            print(f"{name}: caught ({len(failed)} FAIL lines; first: {failed[0][:150] if failed else r.stdout.strip()[-150:]})")
        else:
            print(f"{name}: SURVIVED")
print(f"mutants caught: {caught} of {len(MUTANTS)}")
sys.exit(0 if caught == len(MUTANTS) else 1)
