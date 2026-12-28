import Foundation

// Kind 55 (Gamepad.swift) against docs/game-controller-plan.md §8. Compiled with StreamProtocol's sources.
var failures = 0
var checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what())") }
}
func hex(_ d: Data) -> String { d.map { String(format: "%02x", $0) }.joined() }
func json<T: Encodable>(_ v: T) -> String {
    let e = JSONEncoder(); e.outputFormatting = .sortedKeys
    return String(data: try! e.encode(v), encoding: .utf8)!
}

// MARK: The kind
check(StreamMessageKind.gamepad.rawValue == 55 && StreamMessageKind(rawValue: 55) == .gamepad, "kind 55 is gamepad")
check([51, 52, 53, 54, 56].allSatisfy { StreamMessageKind(rawValue: $0).map { $0 != .gamepad } == true }, "51 to 54 and 56 are the unlock's, the menu bar items', Bring Windows' and the dictated break's")
let framed = StreamMessage(kind: .gamepad, timestamp: 1, isKeyframe: false, payload: Data([1])).serialized()
check(StreamMessage.parseHeader(framed)?.kind == .gamepad, "a framed kind 55 reads back as gamepad")

// MARK: Type 1, byte for byte
let a = PadState(slot: 2, held: [.south, .up, .mute], tapped: [.east], lx: -32767, ly: 32767, rx: 256, ry: -1, lt: 65535, rt: 1)
let one = PadStates(seq: 0x0102, pads: [a]).encoded()!
check(one.count == 25, "one controller: 25 bytes, got \(one.count)")
check(hex(one) == "01" + "0102" + "01" + "02" + "00201001" + "00000002" + "8001" + "7fff" + "0100" + "ffff" + "ffff" + "0001",
      "type 1's layout: type, seq, count, slot, held, tapped, lx ly rx ry, lt rt, big endian: \(hex(one))")
check(PadStates(payload: one) == PadStates(seq: 0x0102, pads: [a]), "one controller round-trips")
check(Gamepad.read(one) == .states(PadStates(seq: 0x0102, pads: [a])), "read() gives type 1 its states")
let four = PadStates(seq: 65535, pads: (0..<4).map { PadState(slot: UInt8(3 - $0), held: PadButtons(rawValue: 1 << UInt32($0)), lx: Int16($0) * 1000) })
let fourBytes = four.encoded()!
check(fourBytes.count == 88 && Gamepad.maxStatesBytes == 88, "four controllers: 88 bytes, the cap")
check(PadStates(payload: fourBytes) == four, "four controllers round-trip in their order")
check(PadStates(seq: 1, pads: []).encoded() == nil, "no controller: never sent")
check(PadStates(seq: 1, pads: (0..<5).map { PadState(slot: UInt8($0 % 4)) }).encoded() == nil, "five controllers: never sent")
check(PadStates(seq: 1, pads: [PadState(slot: 4)]).encoded() == nil, "a slot past 3: never sent")
check(PadStates(seq: 1, pads: [PadState(slot: 1), PadState(slot: 1)]).encoded() == nil, "a slot twice: never sent")
var bad = one; bad[3] = 0
check(PadStates(payload: bad) == nil, "a count of 0 is refused")
bad = fourBytes; bad.append(contentsOf: [UInt8](repeating: 0, count: 21)); bad[3] = 5
check(PadStates(payload: bad) == nil, "a count of 5 is refused (109 bytes, past the cap)")
check(PadStates(payload: one.dropLast()) == nil, "a byte short is refused")
check(PadStates(payload: one + Data([0])) == nil, "a byte long is refused")
bad = one; bad[4] = 4
check(PadStates(payload: bad) == nil, "a slot past 3 is refused")
bad = PadStates(seq: 1, pads: [PadState(slot: 1), PadState(slot: 2)]).encoded()!; bad[4 + 21] = 1
check(PadStates(payload: bad) == nil, "a slot twice is refused")
bad = one; bad[0] = 2
check(PadStates(payload: bad) == nil, "another type's byte is refused as type 1")
check(PadStates(payload: Data()) == nil && PadStates(payload: Data([1, 0, 0])) == nil, "an empty or short payload is refused")
// Reserved bits and the axis floor
bad = one
bad.replaceSubrange(5..<9, with: [0xFF, 0xFF, 0xFF, 0xFF])
bad.replaceSubrange(13..<15, with: [0x80, 0x00])
if let r = PadStates(payload: bad) {
    check(r.pads[0].held.rawValue == PadButtons.known.rawValue && PadButtons.known.rawValue == 0x3FFFFF, "reserved bits 22–31 masked off on reading")
    check(r.pads[0].lx == -32767, "−32768 reads as −32767")
} else { check(false, "a payload with reserved bits set still reads") }
let reserved = PadStates(seq: 1, pads: [PadState(slot: 0, held: PadButtons(rawValue: 0xFFC0_0001), tapped: PadButtons(rawValue: 0x8000_0000))]).encoded()!
check(hex(reserved).hasPrefix("01000101" + "00" + "00000001" + "00000000"), "reserved bits sent as 0: \(hex(reserved))")
// Readings to the wire's range
check(PadState.axis(1) == 32767 && PadState.axis(-1) == -32767 && PadState.axis(0) == 0, "an axis's ends and middle")
check(PadState.axis(7) == 32767 && PadState.axis(-7) == -32767, "an axis past its ends is held to them")
check(PadState.axis(.nan) == 0 && PadState.axis(.infinity) == 0, "an axis that is no number is centred")
check(PadState.axis(0.5) == 16384, "half an axis: 16384, got \(PadState.axis(0.5))")
check(PadState.trigger(1) == 65535 && PadState.trigger(0) == 0 && PadState.trigger(-1) == 0 && PadState.trigger(2) == 65535, "a trigger's ends, held")
check(PadState.trigger(.nan) == 0, "a trigger that is no number is released")
// What counts as held
check(!PadState(slot: 0).holdsAnything && PadState.neutral(slot: 3).isNeutral, "neutral holds nothing")
check(PadState(slot: 0, held: [.home]).holdsAnything, "a button counts")
check(!PadState(slot: 0, held: PadButtons(rawValue: 1 << 30)).holdsAnything, "a reserved bit alone holds nothing")
check(!PadState(slot: 0, lt: 3277).holdsAnything && PadState(slot: 0, lt: 3278).holdsAnything, "a trigger counts past 5 %")
check(!PadState(slot: 0, ry: -3277).holdsAnything && PadState(slot: 0, ry: -3278).holdsAnything, "a stick counts past 10 % either way")
check(!PadState(slot: 0, rx: 3277).holdsAnything && PadState(slot: 0, rx: 3278).holdsAnything, "the right stick's x too")
check(!PadState(slot: 0, tapped: [.south]).isNeutral, "a tap is not neutral")

// MARK: Type 2
let list = PadList(pads: [PadList.Pad(slot: 0, kind: "xbox", name: "Xbox Wireless Controller", has: ["rumble"]),
                          PadList.Pad(slot: 1, kind: "dualsense", name: "DualSense")])
let listBytes = list.encoded()
check(listBytes.first == 2, "type 2's first byte")
check(PadList(payload: listBytes) == list && Gamepad.read(listBytes) == .list(list), "a list round-trips")
check(PadList(payload: Data([2]) + Data("{}".utf8))?.pads == [], "{} reads as no controller")
check(PadList.Pad(kind: "touch").family == "touch" && PadList.Pad(kind: "switch").family == "switch" && PadList.Pad(kind: "nes").family == "other" && PadList.Pad().family == "other",
      "an unknown kind reads as other")
let messy = PadList(pads: [PadList.Pad(slot: 4), PadList.Pad(slot: -1), PadList.Pad(), PadList.Pad(slot: 2, name: "a"),
                           PadList.Pad(slot: 2, name: "b"), PadList.Pad(slot: 0), PadList.Pad(slot: 1), PadList.Pad(slot: 3)])
check(PadList(payload: messy.encoded())?.pads?.map { $0.slot ?? -9 } == [2, 0, 1, 3]
      && PadList(payload: messy.encoded())?.pads?.first?.name == "a",
      "bad slots and a slot's second entry left out: \(String(describing: PadList(payload: messy.encoded())?.pads))")
var long = Data([2]); long.append(Data(("{\"pads\":[{\"name\":\"" + String(repeating: "x", count: 4100) + "\"}]}").utf8))
check(PadList(payload: long) == nil && Gamepad.read(long) == .skipped, "a list past 4,096 bytes is refused")
var edge = Data([2]); edge.append(Data(("{\"x\":\"" + String(repeating: "x", count: 4087) + "\"}").utf8))
check(edge.count == 4096 && PadList(payload: edge) != nil, "a list of exactly 4,096 bytes is read")
check(PadList(payload: Data([2]) + Data("[".utf8)) == nil, "broken JSON is refused")

// Combine Controllers (2026-12-25): two fields more, left out by every device that does not combine.
check(json(PadList(pads: [PadList.Pad(slot: 0, name: "A")])) == #"{"pads":[{"name":"A","slot":0}]}"#, "not combined: a list as it always was: \(json(PadList(pads: [PadList.Pad(slot: 0, name: "A")])))")
let together = PadList(pads: [PadList.Pad(slot: 0, kind: "other", name: "Combined Controllers", parts: ["Touch Controller", "Xbox Wireless Controller"])], combined: true)
check(json(together) == #"{"combined":true,"pads":[{"kind":"other","name":"Combined Controllers","parts":["Touch Controller","Xbox Wireless Controller"],"slot":0}]}"#, "combined: \(json(together))")
check(PadList(payload: together.encoded()) == together, "it round-trips: \(String(describing: PadList(payload: together.encoded())))")
check(Gamepad.combinedSlot == 0, "the one slot")
do {
    // A host before it: the same list, one controller by its name.
    struct Before: Codable { struct Pad: Codable { var slot: Int?; var kind: String?; var name: String?; var has: [String]? }; var pads: [Pad]? }
    let read = Wire.decode(Before.self, from: together.encoded().dropFirst())
    check(read?.pads?.count == 1 && read?.pads?[0].name == "Combined Controllers", "an older host reads one controller")
}
check(together.pads![0].title == "Touch Controller + Xbox Wireless Controller", "what the Mac calls it")
check(PadList.Pad(name: "DualSense").title == "DualSense" && PadList.Pad().title == "Controller" && PadList.Pad(name: "DualSense", parts: ["Another"]).title == "DualSense", "one alone: its own name")
check(PadList.Pad(name: "x", parts: Array(repeating: "a\nb" + String(repeating: "c", count: 60), count: 9)).title.components(separatedBy: " + ").map(\.count) == [40, 40, 40, 40]
      && !PadList.Pad(name: "x", parts: ["a\nb", "c"]).title.contains("\n"), "four parts at most, each a clean line of 40")

// MARK: Type 4
let status = PadStatus(state: .on, players: [PadStatus.Player(slot: 0, player: 2)])
check(json(status) == #"{"players":[{"player":2,"slot":0}],"state":"on"}"#, "type 4's JSON: \(json(status))")
check(PadStatus(payload: status.encoded()) == status && Gamepad.read(status.encoded()) == .status(status), "a status round-trips")
check(PadStatus(payload: Data([4]) + Data(#"{"state":"later"}"#.utf8))?.why == .off, "an unknown state reads as off")
check(PadStatus(payload: Data([4]) + Data("{}".utf8))?.why == .off, "no state reads as off")
check(PadStatus.State.allCases.map(\.rawValue) == ["on", "off", "notReady", "unpaired", "full", "locked", "offConsole"],
      "the states' words on the wire")
for s in PadStatus.State.allCases { check(PadStatus(payload: PadStatus(state: s).encoded())?.why == s, "\(s) round-trips") }

// MARK: Skipped
check(Gamepad.read(Data()) == .skipped, "an empty payload is skipped")
check(Gamepad.read(Data([3, 0, 0])) == .skipped, "type 3 (rumble, generation 2) is skipped")
check(Gamepad.read(Data([9, 1, 2])) == .skipped && Gamepad.read(Data([0])) == .skipped, "unknown types are skipped")

// MARK: 20,000 random payloads
var rng = SystemRandomNumberGenerator()
var readStates = 0
for i in 0..<20_000 {
    let n = Int.random(in: 0...120, using: &rng)
    var d = Data((0..<n).map { _ in UInt8.random(in: 0...255, using: &rng) })
    if i % 3 == 0, !d.isEmpty { d[0] = 1 }
    if i % 9 == 0, d.count >= 4 { d[3] = UInt8.random(in: 1...4, using: &rng); d = d.prefix(4 + Int(d[3]) * 21) }
    if case .states(let s) = Gamepad.read(d) {
        readStates += 1
        let ok = (1...4).contains(s.pads.count) && s.pads.allSatisfy { $0.slot < 4 && $0.lx > -32768 && $0.held.isSubset(of: .known) }
            && Set(s.pads.map(\.slot)).count == s.pads.count && d.count == 4 + 21 * s.pads.count
        if !ok { check(false, "a random type 1 read against the rules: \(hex(d))"); break }
    }
}
check(readStates > 0, "some random type 1s were read (\(readStates))")

// MARK: Names
check(Gamepad.name("Xbox Wireless Controller") == "Xbox Wireless Controller", "a plain name stays")
check(Gamepad.name(nil) == "Controller" && Gamepad.name("") == "Controller", "no name: Controller")
check(Gamepad.name("Pad\nINJECTED") != "Pad\nINJECTED" && !Gamepad.name("Pad\nINJECTED").contains("\n"), "a newline never reaches the log")
check(Gamepad.name(String(repeating: "y", count: 90)).count <= 40, "a name is cut to 40 characters")

// MARK: The flags, additive
var hello = Hello(appVersion: "0.7.1")
check(!json(hello).contains("gamepads"), "a hello without gamepads leaves it out")
hello.gamepads = Gamepad.generation
check(json(hello).contains(#""gamepads":1"#), "a hello that says gamepads 1: \(json(hello))")
check(Wire.decode(Hello.self, from: Data(#"{"appVersion":"0.7.0"}"#.utf8))?.gamepads == nil, "an older hello reads without it")
check(Wire.decode(Hello.self, from: Data(#"{"gamepads":1,"future":true}"#.utf8))?.gamepads == 1, "a newer hello's unknown field is skipped")
var wl = WindowList(macName: "Mac", windows: [], active: .desktop)
check(!json(wl).contains("gamepads"), "a list without gamepads leaves it out")
wl.gamepads = 0
check(json(wl).contains(#""gamepads":0"#), "a list that says gamepads 0")
wl.gamepads = 1
check(Wire.decode(WindowList.self, from: Wire.encode(wl))?.gamepads == 1, "gamepads round-trips in a list")
check(Gamepad.generation == 1 && Gamepad.maxPads == 4 && Gamepad.maxJSONBytes == 4096 && Gamepad.nameLimit == 40,
      "generation 1, four controllers, 4,096 bytes, 40 characters")

print(failures == 0 ? "gamepad-wire: all \(checks) checks passed" : "gamepad-wire: \(failures) of \(checks) checks FAILED")
exit(failures == 0 ? 0 : 1)
