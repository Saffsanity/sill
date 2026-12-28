import Foundation

// H3 of docs/update-notice-plan.md (its protocol part): SillVersion and the payloads, against
// Sources/StreamProtocol compiled into this binary:
//   swiftc -O Sources/StreamProtocol/*.swift Tests/checks/compatibility/main.swift -o check
// Given a path, it also writes the payloads that H4 read with an older StreamProtocol (cb0ec55's),
// the trackpad gestures plan's H6 (a kind 28 message, a window list with `gestures`), and the
// clipboard's (a kind 32 message, a window list with `clipboard`).
var failures = 0
var checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what())") }
}
func v(_ s: String) -> SillVersion? { SillVersion(s) }

// §3.2's examples.
check(v("v0.4.0")?.components == [0, 4], "v0.4.0")
check(v("V0.4")?.components == [0, 4], "V0.4")
check(v(" 0.4.0 ")?.components == [0, 4], "' 0.4.0 '")
check(v("\t0.4.0\n")?.components == [0, 4], "tab/newline")
check(v("1.2.3-beta.1")?.components == [1, 2, 3], "1.2.3-beta.1")
check(v("01.2")?.components == [1, 2], "01.2")
check(v("1..2") == nil, "1..2")
check(v("1.")?.components == [1], "1.")
check(v("1...")?.components == [1], "1...")
check(v("") == nil, "empty")
check(v("   ") == nil, "spaces")
check(v("dev") == nil, "dev")
check(v("v") == nil, "v")
check(v("vv1.0") == nil, "vv1.0")
check(v(".1") == nil, ".1")
check(v("v.1") == nil, "v.1")
check(v("-1") == nil, "-1")
check(v("+1") == nil, "+1")
check(v("1234567890") == nil, "10 digits")
check(v("123456789")?.components == [123456789], "9 digits")
check(v("1.1234567890") == nil, "a 10-digit part")
check(v("1.2.3.4.5.6.7.8")?.components == [1, 2, 3, 4, 5, 6, 7, 8], "eight parts")
check(v("1.2.3.4.5.6.7.8.9") == nil, "nine parts")
check(v("1.2.3.4.5.6.7.8.")?.components == [1, 2, 3, 4, 5, 6, 7, 8], "eight parts and a dot")
check(v("0") == .zero && v("0.0.0") == .zero && v("v0") == .zero, "zero")
check(v("٣.١") == nil, "Arabic-Indic digits are not ASCII")
check(v("1.٣")?.components == [1], "a non-ASCII digit ends the prefix")
check(v("１.2") == nil, "fullwidth digit")
check(v("0.3.0 (85)") == v("0.3.0") && v("0.3.0 (85)") != nil, "0.3.0 (85) is 0.3.0")
check(!(v("0.3.0 (85)")! > v("0.3.0")!), "0.3.0 (85) is not newer than 0.3.0")
check(v("nightly") == nil, "nightly")
check(v("v0.4.0-rc.1") == v("0.4"), "rc suffix ignored")
check(v("2026.09.25")?.components == [2026, 9, 25], "a date-like tag")
// Comparing.
check(v("0.10")! > v("0.9")!, "0.10 > 0.9")
check(v("1.0.1")! > v("1.0")!, "1.0.1 > 1.0")
check(v("v0.4.0")! == v("0.4")!, "v0.4.0 == 0.4")
check(v("0.4")! > v("0.3.9")!, "0.4 > 0.3.9")
check(v("1")! == v("1.0.0")!, "1 == 1.0.0")
check(v("1.0.0.1")! > v("1")!, "1.0.0.1 > 1")
check(!(v("1.2")! < v("1.2")!), "irreflexive")
check(v("v0.4.0")! > v("0.3.0")!, "tag with v against a bundle version")
check(v("0.4.0")! > v("v0.3.0")!, "bundle with v")
check(SillVersion.zero < v("0.0.1")!, "0 < 0.0.1")
// Showing.
check(v("0.4.0")!.description == "0.4", "0.4.0 shows 0.4")
check(v("1")!.description == "1.0", "1 shows 1.0")
check(v("1.0.1")!.description == "1.0.1", "1.0.1 shows 1.0.1")
check(SillVersion.zero.description == "0.0", "0 shows 0.0")
check(v("99")!.description == "99.0", "99 shows 99.0")
check(v("1.2.0.0")!.description == "1.2", "1.2.0.0 shows 1.2")
check(v("0.0.5")!.description == "0.0.5", "0.0.5 shows 0.0.5")
check(SillVersion(components: [1, 0, 0]).components == [1], "trailing zeros dropped")
check(v("1.2")!.hashValue == v("1.2.0")!.hashValue, "equal versions hash alike")

// 1,000 random pairs against a reference: padded lexicographic comparison of the generated parts,
// written with or without "v", with trailing ".0"s, leading zeros and a suffix.
var rng = SystemRandomNumberGenerator()
func reference(_ a: [Int], _ b: [Int]) -> Int {
    for i in 0..<max(a.count, b.count) {
        let x = i < a.count ? a[i] : 0, y = i < b.count ? b[i] : 0
        if x != y { return x < y ? -1 : 1 }
    }
    return 0
}
func write(_ parts: [Int]) -> String {
    var p = parts.isEmpty ? [0] : parts
    for _ in 0..<Int.random(in: 0...2, using: &rng) where p.count < 8 { p.append(0) }
    var s = p.map { n in Bool.random(using: &rng) && n < 10 ? "0\(n)" : "\(n)" }.joined(separator: ".")
    if Bool.random(using: &rng) { s = (Bool.random(using: &rng) ? "v" : "V") + s }
    if Int.random(in: 0...3, using: &rng) == 0 { s += ["-beta.1", " (85)", "+build.7", "rc1"].randomElement(using: &rng)! }
    if Int.random(in: 0...5, using: &rng) == 0 { s = "  " + s + "\n" }
    return s
}
var randomFailures = 0
for _ in 0..<1000 {
    let a = (0..<Int.random(in: 0...5, using: &rng)).map { _ in Int.random(in: 0...12, using: &rng) }
    let b = Bool.random(using: &rng) ? a : (0..<Int.random(in: 0...5, using: &rng)).map { _ in Int.random(in: 0...12, using: &rng) }
    let sa = write(a), sb = write(b)
    guard let va = v(sa), let vb = v(sb) else { randomFailures += 1; print("no parse: \(sa.debugDescription) \(sb.debugDescription)"); continue }
    let want = reference(a, b)
    let got = va < vb ? -1 : (vb < va ? 1 : 0)
    if want != got || (want == 0) != (va == vb) { randomFailures += 1; print("order: \(sa.debugDescription) vs \(sb.debugDescription): want \(want), got \(got)") }
    // The description round-trips.
    if v(va.description) != va { randomFailures += 1; print("round trip: \(sa.debugDescription) → \(va.description)") }
}
check(randomFailures == 0, "1,000 random pairs: \(randomFailures) wrong")

// The payloads.
let sorted = JSONEncoder(); sorted.outputFormatting = .sortedKeys
func json<T: Encodable>(_ x: T) -> String { String(decoding: try! sorted.encode(x), as: UTF8.self) }
let hello = Hello(appVersion: "1.0", build: "42", protocol: 1, device: "iPad (iPad14,1)")
check(json(hello) == #"{"appVersion":"1.0","build":"42","device":"iPad (iPad14,1)","protocol":1}"#, "Hello's keys: \(json(hello))")
check(json(Hello()) == "{}", "an empty hello is {}")
check(Wire.decode(Hello.self, from: Data("{}".utf8)) == Hello(), "{} decodes")
check(Wire.decode(Hello.self, from: Data(#"{"appVersion":"1.2","protocol":1,"extra":[1,2]}"#.utf8)) == Hello(appVersion: "1.2", protocol: 1),
      "unknown keys are skipped")
check(Wire.decode(Hello.self, from: Data(#"{"appVersion":12}"#.utf8)) == nil, "a number as the version does not decode")
check(Wire.decode(Hello.self, from: Data("[]".utf8)) == nil, "not an object")
// The five goodbyes this branch sends, byte for byte, through the host's own encoder (Wire).
for reason in [Goodbye.quit, Goodbye.removed, Goodbye.remoteOff, Goodbye.internetOff, Goodbye.busy] {
    let bytes = String(decoding: Wire.encode(Goodbye(reason: reason)), as: UTF8.self)
    check(bytes == "{\"reason\":\"\(reason)\"}", "goodbye \(reason): \(bytes)")
}
let update = Goodbye(reason: Goodbye.update, message: "Update Sill on your iPad to keep using Mac mini. It needs version 1.2 or later.",
                     minimumVersion: "1.2", reconnect: false)
check(json(update) == #"{"message":"Update Sill on your iPad to keep using Mac mini. It needs version 1.2 or later.","minimumVersion":"1.2","reason":"update","reconnect":false}"#,
      "the update goodbye: \(json(update))")
check(Wire.decode(Goodbye.self, from: Data(#"{"reason":"quit"}"#.utf8)) == Goodbye(reason: "quit"), "an old goodbye reads with nil fields")
check(Wire.decode(Goodbye.self, from: Data(#"{"message":"x"}"#.utf8)) == nil, "no reason: no goodbye")
// A reason from a later host ("pairingRequired", this example until pairing at home made it a reason
// the device knows, is Goodbye.pairingRequired now).
let later = #"{"reason":"pairAgain","message":"Pair this iPad with Mac mini again: choose Pair iPhone or iPad… on the Mac.","reconnect":false}"#
check(Wire.decode(Goodbye.self, from: Data(later.utf8))?.reason == "pairAgain", "a later reason decodes")
check(Goodbye.pairingRequired == "pairingRequired" && Goodbye.update == "update", "pairing at home's reason and the update notice's, as their devices read them")
// The window list with and without the new keys.
let list = WindowList(macName: "Mac mini", windows: [], active: .desktop, launchID: "L", hostVersion: "0.4.0", protocol: SillProtocol.current)
let listJSON = json(list)
check(listJSON.contains(#""hostVersion":"0.4.0""#) && listJSON.contains(#""protocol":1"#), "the list carries both keys: \(listJSON)")
let bare = json(WindowList(macName: "Mac mini", windows: [], active: .none, launchID: "L"))
check(!bare.contains("hostVersion") && !bare.contains("protocol"), "nil keys are left out: \(bare)")
let oldList = #"{"macName":"Mac mini","windows":[],"active":{"desktop":{}},"launchID":"L"}"#
let decodedOld = Wire.decode(WindowList.self, from: Data(oldList.utf8))
check(decodedOld != nil && decodedOld?.hostVersion == nil && decodedOld?.protocol == nil, "an older host's list decodes, both nil")
check(StreamMessageKind.hello.rawValue == 23 && StreamMessageKind(rawValue: 23) == .hello, "kind 23 is hello")
let helloMessage = StreamMessage(kind: .hello, timestamp: 1, isKeyframe: false, payload: Wire.encode(hello)).serialized()
check(StreamMessage.parseHeader(helloMessage)?.kind == .hello, "the hello's header parses")
check(SillProtocol.current == 1, "protocol 1")

// Kind 28, the trackpad gesture (docs/trackpad-gestures-plan.md §4), and the window list's
// `gestures`: additive both ways.
check(TrackpadGesture.names == ["swipeUp", "swipeDown", "swipeLeft", "swipeRight", "pinch", "spread"], "the six names, in order: \(TrackpadGesture.names)")
check(Set(TrackpadGesture.names).count == 6, "the six names are distinct")
check(TrackpadGesture.generation == 1, "gestures 1: the six")
let gesture = TrackpadGesture(gesture: TrackpadGesture.swipeUp, fingers: 3)
check(json(gesture) == #"{"fingers":3,"gesture":"swipeUp"}"#, "a gesture's keys: \(json(gesture))")
check(json(TrackpadGesture(gesture: TrackpadGesture.pinch)) == #"{"gesture":"pinch"}"#, "no finger count: left out")
check(Wire.decode(TrackpadGesture.self, from: Data(#"{"gesture":"spread","fingers":4,"phase":"began"}"#.utf8)) == TrackpadGesture(gesture: "spread", fingers: 4),
      "unknown keys are skipped (a later generation's fields)")
check(Wire.decode(TrackpadGesture.self, from: Data(#"{"gesture":"rotate"}"#.utf8))?.gesture == "rotate", "a later name decodes as a string")
check(Wire.decode(TrackpadGesture.self, from: Data(#"{"fingers":3}"#.utf8)) == nil, "no name: no gesture")
check(Wire.decode(TrackpadGesture.self, from: Data(#"{"gesture":3}"#.utf8)) == nil, "a number as the name does not decode")
check(Wire.decode(TrackpadGesture.self, from: Data(#"{"gesture":"swipeUp","fingers":"3"}"#.utf8)) == nil, "a string as the count does not decode")
let takes = WindowList(macName: "Mac mini", windows: [], active: .desktop, launchID: "L", hostVersion: "0.5", protocol: 1, gestures: TrackpadGesture.generation)
check(json(takes).contains(#""gestures":1"#), "a list from a host that takes them says gestures 1: \(json(takes))")
check(!json(list).contains("gestures"), "a list without them leaves the key out: \(json(list))")
check(decodedOld != nil && decodedOld?.gestures == nil, "an older host's list decodes, gestures nil")
check(Wire.decode(WindowList.self, from: Wire.encode(takes))?.gestures == 1, "gestures round-trips")
check(StreamMessageKind.gesture.rawValue == 28 && StreamMessageKind(rawValue: 28) == .gesture, "kind 28 is gesture")
check(StreamMessageKind(rawValue: 27) == .fetchMenu && StreamMessageKind(rawValue: 43) == .audio, "27 is the menus' fetch, 43 the Mac's sound")
// Kind 50, CursorKind: whether the cursor of the kind 14 after it is a standard one (Viewport.swift). 50, not the 46 it
// was written with: 46 is held for the camera, 48 for the microphone, 49 for files.
check(StreamMessageKind.cursorKind.rawValue == 50 && StreamMessageKind(rawValue: 50) == .cursorKind, "kind 50 is cursorKind")
check(String(decoding: Wire.encode(CursorKind(standard: false)), as: UTF8.self) == #"{"standard":false}"#, "an app's own cursor: {\"standard\":false}")
check(Wire.decode(CursorKind.self, from: Data(#"{"standard":true,"later":1}"#.utf8)) == CursorKind(standard: true), "a later field is skipped")
check(Wire.decode(CursorKind.self, from: Data("{}".utf8)) == CursorKind(standard: nil), "an empty one decodes, standard nil")
let gestureMessage = StreamMessage(kind: .gesture, timestamp: 1, isKeyframe: false, payload: Wire.encode(gesture)).serialized()
check(StreamMessage.parseHeader(gestureMessage)?.kind == .gesture, "the gesture's header parses")
check(gestureMessage.count == StreamMessage.headerLength + Wire.encode(gesture).count, "one header, then the JSON")
// The Mac's sound (docs/audio-plan.md §3.4, H3's wire cases): the hello's codecs, AudioFormat, Send
// Audio in kinds 16 and 17, the audio note and ClientStats' two fields, every one optional, and the
// older payloads decoding the newer JSON (each `Old…` below is the type as it was before the sound).
struct OldHello: Codable, Equatable { var appVersion: String?; var build: String?; var `protocol`: Int?; var device: String? }
struct OldStreamSettings: Codable, Equatable {
    var maxFPS: Int; var bitrate: Int; var captureScale: Double; var prioritizeSpeed: Bool; var virtualDisplay: Bool; var directWireless: Bool?
}
struct OldClientStats: Codable, Equatable {
    var fps: Int; var frameAgeMs: Int; var rttMs: Int; var device: String; var frameAgeMaxMs: Int?; var rttMaxMs: Int?
}
struct OldChange: Codable, Equatable {
    var token: Int?; var maxFPS: Int?; var bitrate: Int?; var captureScale: Double?; var prioritizeSpeed: Bool?; var virtualDisplay: Bool?; var directWireless: Bool?
}
let soundHello = Hello(appVersion: "0.6", build: "7", protocol: 1, device: "iPad (iPad14,1)", audio: AudioCodec.devicePlays)
check(json(soundHello) == #"{"appVersion":"0.6","audio":["aac-eld"],"build":"7","device":"iPad (iPad14,1)","protocol":1}"#,
      "the hello lists its codecs under \"audio\": \(json(soundHello))")
check(Wire.decode(Hello.self, from: Wire.encode(soundHello)) == soundHello, "a hello with codecs round-trips")
check(json(Hello(appVersion: "1.0")) == #"{"appVersion":"1.0"}"#, "a hello without codecs has no audio key (a device that plays no sound)")
check(Wire.decode(Hello.self, from: Data(#"{"audio":["opus","aac-eld"],"later":1}"#.utf8))?.audio == ["opus", "aac-eld"],
      "the codecs decode in the device's order, unknown keys skipped")
check(Wire.decode(Hello.self, from: Data(#"{"audio":"aac-eld"}"#.utf8)) == nil, "codecs as one string do not decode")
check(Wire.decode(OldHello.self, from: Wire.encode(soundHello)) == OldHello(appVersion: "0.6", build: "7", protocol: 1, device: "iPad (iPad14,1)"),
      "an older host reads the new hello and skips its codecs")
check(Wire.decode(Hello.self, from: Data(#"{"appVersion":"1.0","build":"42","protocol":1,"device":"iPad"}"#.utf8))?.audio == nil,
      "an older device's hello: no codecs")
// Stats for Nerds (kind 58, MacStats.swift, docs/stats-plan.md): the hello's and the window list's `stats`, the
// device's ask, the Mac's figures; each additive, left out when nil, skipped by the readers before it.
var statsHello = Hello(appVersion: "0.7.1", build: "4", protocol: 1, device: "iPhone (iPhone18,9)")
check(!json(statsHello).contains("stats") && statsHello.stats == nil, "a hello without it leaves the key out")
statsHello.stats = StatsWire.generation
check(json(statsHello).contains(#""stats":1"#), "a hello that takes the Mac's figures says stats 1: \(json(statsHello))")
check(Wire.decode(Hello.self, from: Wire.encode(statsHello))?.stats == 1, "the hello's stats round-trips")
check(Wire.decode(OldHello.self, from: Wire.encode(statsHello)) == OldHello(appVersion: "0.7.1", build: "4", protocol: 1, device: "iPhone (iPhone18,9)"),
      "a host before it reads the hello as before")
check(Wire.decode(Hello.self, from: Data(#"{"appVersion":"0.7.0"}"#.utf8)).map { $0.stats == nil } == true, "an older device's hello: stats nil")
check(StatsWire.deviceTakes(1) && StatsWire.deviceTakes(2) && !StatsWire.deviceTakes(nil) && !StatsWire.deviceTakes(0) && !StatsWire.deviceTakes(-1),
      "a host sends kind 58 only to a device whose hello says stats 1 or more")
var statsList = WindowList(macName: "Mac mini", windows: [], active: .desktop, launchID: "L", hostVersion: "0.7.1", protocol: 1)
check(!json(statsList).contains("stats") && statsList.stats == nil, "a list without it leaves the key out")
statsList.stats = StatsWire.generation
check(json(statsList).contains(#""stats":1"#), "a list from a host that sends its figures says stats 1")
check(Wire.decode(WindowList.self, from: Wire.encode(statsList))?.stats == 1, "the list's stats round-trips")
check(Wire.decode(ReaderBefore.self, from: Wire.encode(statsList)).map { $0.macName == "Mac mini" } == true, "a reader from before it skips stats")
check(Wire.decode(ListOf062.self, from: Wire.encode(statsList)).map { $0.macName == "Mac mini" } == true, "0.6.2's reader skips stats")
check(decodedOld?.stats == nil, "an older host's list: stats nil")
// Connection Test (kind 62, ConnectionTestWire.swift): said on both sides, skipped by a reader from before it.
var testHello = Hello(appVersion: "0.8.0"), testList = WindowList(macName: "Mac mini", windows: [], active: .desktop, launchID: "L", hostVersion: "0.8.0", protocol: 1)
check(!json(testHello).contains("connectionTest") && !json(testList).contains("connectionTest"), "without it the key is left out")
testHello.connectionTest = ConnectionTestWire.generation; testList.connectionTest = ConnectionTestWire.generation
check(json(testHello).contains(#""connectionTest":1"#) && json(testList).contains(#""connectionTest":1"#), "a hello and a list that take kind 62 say connectionTest 1")
check(Wire.decode(Hello.self, from: Wire.encode(testHello))?.connectionTest == 1 && Wire.decode(WindowList.self, from: Wire.encode(testList))?.connectionTest == 1, "both round-trip")
check(Wire.decode(ReaderBefore.self, from: Wire.encode(testList)).map { $0.macName == "Mac mini" } == true, "a reader from before it skips it")
check(StreamMessageKind(rawValue: 62) == .connectionTest, "kind 62 is the Connection Test's")
check(StatsWire.hostSends(1) && !StatsWire.hostSends(nil) && !StatsWire.hostSends(0), "a device asks only a host whose list says stats 1 or more")
// The ask, byte for byte, and what a host makes of any payload.
check(String(decoding: StatsWire.subscription, as: UTF8.self) == "{}", "the subscription is {}")
check(String(decoding: StatsWire.stopping, as: UTF8.self) == #"{"stop":true}"#, "the stop is {\"stop\":true}")
check(StatsWire.subscribes(Data("{}".utf8)) == true && StatsWire.subscribes(Data(#"{"stop":true}"#.utf8)) == false
      && StatsWire.subscribes(Data(#"{"stop":false}"#.utf8)) == true && StatsWire.subscribes(Data(#"{"later":3}"#.utf8)) == true,
      "a host reads {} as on, a stop as off, a later field as on")
check(StatsWire.subscribes(Data("not json".utf8)) == nil && StatsWire.subscribes(Data()) == nil
      && StatsWire.subscribes(Data(("{\"x\":\"" + String(repeating: "a", count: 5000) + "\"}").utf8)) == nil,
      "anything else, or past the cap, changes nothing")
check(StatsAsk(stop: false) == StatsAsk() && StatsAsk(stop: false).stop == nil, "a stop of false is no stop: the key left out")
// The figures: every field optional, a later field and a later encoder word read, past the cap dropped.
let figures = MacStats(macOS: "27.2.1", model: "Mac16,10", encoder: MacStats.hardware, captured: 118, encoded: 117, skipped: 1,
                       encodeMs: 4.14, encodeMaxMs: 9.26)
check(json(figures) == #"{"captured":118,"encodeMaxMs":9.3,"encodeMs":4.1,"encoded":117,"encoder":"hardware","macOS":"27.2.1","model":"Mac16,10","skipped":1}"#,
      "the figures' JSON: \(json(figures))")
check(Wire.decode(MacStats.self, from: Wire.encode(figures)) == figures, "the figures round-trip")
check(json(MacStats()) == "{}", "nothing known: {}, no zeros")
check(StatsWire.figures(Data("{}".utf8)) == MacStats(), "an empty figures message decodes")
check(StatsWire.figures(Data(#"{"encoder":"neural","later":[1,2],"encodeMs":2}"#.utf8)).map { $0.encoder == "neural" && $0.encodeMs == 2 } == true,
      "a later encoder word and a later field are read, not refused")
check(StatsWire.figures(Data(#"{"encodeMs":"fast"}"#.utf8)) == nil, "a retyped field is refused whole")
check(StatsWire.figures(Data(("{\"model\":\"" + String(repeating: "M", count: 5000) + "\"}").utf8)) == nil, "past 4 KB: dropped whole")
check(MacStats(captured: -3, encoded: -1, skipped: -2, encodeMs: -1, encodeMaxMs: .nan) == MacStats(captured: 0, encoded: 0, skipped: 0, encodeMs: 0),
      "never negative, never not a number")
check(MacStats.hardware == "hardware" && MacStats.software == "software", "the encoder's two words")
// What holds the rate, and a frame's age on the Mac (branch perf-120): optional, so a Mac before them says neither.
let heldFigures = MacStats(encoder: MacStats.hardware, captured: 57, encoded: 57, asked: 120, heldBy: MacStats.limit, displayHz: 60, ageMs: 9.34, ageMaxMs: 14.06)
check(Wire.decode(MacStats.self, from: Wire.encode(heldFigures)) == heldFigures && heldFigures.ageMs == 9.3 && heldFigures.ageMaxMs == 14.1,
      "the rate's hold and a frame's age round-trip, to a tenth")
check(json(MacStats(asked: 120, heldBy: "limit", displayHz: 60)) == #"{"asked":120,"displayHz":60,"heldBy":"limit"}"#,
      "their names on the wire: \(json(MacStats(asked: 120, heldBy: "limit", displayHz: 60)))")
check(MacStats.limit == "limit" && MacStats.display == "display", "what holds a rate, in the wire's words")
check(MacStats(asked: -1, displayHz: -60, ageMs: .infinity, ageMaxMs: -3) == MacStats(asked: 0, displayHz: 0, ageMaxMs: 0), "no nonsense in them either")
// The frames sent and kept back for the device it goes to, and its link (Noah, 2026-12-22: "Can this be added to stats for nerds as well?").
let linked = MacStats(encoder: MacStats.hardware, captured: 76, encoded: 31, skipped: 45, sent: 29, dropped: 2, link: MacStats.cable, linkMbps: 480, askedMbps: 300)
check(Wire.decode(MacStats.self, from: Wire.encode(linked)) == linked, "a device's own frames and link round-trip")
check(json(MacStats(sent: 29, dropped: 2, link: MacStats.cable, linkMbps: 480, askedMbps: 300)) == #"{"askedMbps":300,"dropped":2,"link":"cable","linkMbps":480,"sent":29}"#,
      "their names on the wire: \(json(MacStats(sent: 29, dropped: 2, link: MacStats.cable, linkMbps: 480, askedMbps: 300)))")
check([MacStats.cable, MacStats.ethernet, MacStats.wifi, MacStats.direct] == ["cable", "ethernet", "wifi", "direct"], "a link's kinds, in the wire's words")
check(MacStats(sent: -1, dropped: -2, linkMbps: -480, askedMbps: -3) == MacStats(sent: 0, dropped: 0, linkMbps: 0, askedMbps: 0), "never negative")
do {
    // An older device's reader of this second: the fields it does not know are skipped.
    struct Before: Codable, Equatable { var encoder: String?; var captured: Int?; var encodeMs: Double? }
    check(Wire.decode(Before.self, from: Wire.encode(heldFigures)) == Before(encoder: "hardware", captured: 57), "a device from before them reads the rest")
}
check(Wire.encode(figures).count < 400, "one small message")
check(StreamMessageKind(rawValue: 58) == .macStats && StreamMessageKind.macStats.rawValue == 58, "kind 58 is Stats for Nerds'")

// The host's pick: the first of the device's list (best first) that the host makes.
check(AudioCodec.choose(offered: nil) == nil, "choose: no list (an older device), no sound")
check(AudioCodec.choose(offered: []) == nil, "choose: an empty list, no sound")
check(AudioCodec.choose(offered: ["opus"]) == nil, "choose: nothing this host makes, no sound")
check(AudioCodec.choose(offered: ["aac-eld"]) == "aac-eld", "choose: aac-eld")
check(AudioCodec.choose(offered: ["opus", "aac-eld"]) == "aac-eld", "choose: past a codec this host does not make")
check(AudioCodec.choose(offered: ["AAC-ELD", "aac-eld "]) == nil, "choose: names are exact (no case folding, no trimming)")
check(AudioCodec.choose(offered: ["opus", "aac-eld"], makes: ["aac-eld", "opus"]) == "opus", "choose: the device's order wins over the host's")
check(AudioCodec.choose(offered: ["x", "aac-eld", "opus"], makes: ["opus", "aac-eld"]) == "aac-eld", "choose: the first the host makes, not the host's best")
check(AudioCodec.choose(offered: ["aac-eld"], makes: []) == nil, "choose: a host that makes nothing sends nothing")
check(AudioCodec.hostMakes == ["aac-eld"] && AudioCodec.devicePlays == ["aac-eld"] && AudioCodec.aacELD == "aac-eld", "the codec's name")
// AudioFormat: every field, none, and a later host's.
let format = AudioFormat(codec: "aac-eld", sampleRate: 48000, channels: 2, framesPerPacket: 480, primingFrames: 240, bitrate: 128_000,
                         epoch: 3, cookie: Data([0xF8, 0xF0, 0x21, 0x2C, 0x00]), source: AudioFormat.sourceApp, app: "Safari")
check(json(format) == #"{"app":"Safari","bitrate":128000,"channels":2,"codec":"aac-eld","cookie":"+PAhLAA=","epoch":3,"framesPerPacket":480,"primingFrames":240,"sampleRate":48000,"source":"app"}"#,
      "AudioFormat's keys, the cookie in base64: \(json(format))")
check(Wire.decode(AudioFormat.self, from: Wire.encode(format)) == format, "AudioFormat round-trips")
check(Wire.decode(AudioFormat.self, from: Data("{}".utf8)) == AudioFormat() && json(AudioFormat()) == "{}", "{} is an AudioFormat with nothing in it")
check(Wire.decode(AudioFormat.self, from: Data(#"{"codec":"opus","v":2,"channels":6}"#.utf8)) == AudioFormat(codec: "opus", channels: 6),
      "a later host's format: unknown keys skipped, an unknown codec kept as its string")
check(Wire.decode(AudioFormat.self, from: Data(#"{"cookie":"not base64!"}"#.utf8)) == nil, "a cookie that is not base64 does not decode")
check([AudioFormat.sourceApp, AudioFormat.sourceDesktop, AudioFormat.sourceTest] == ["app", "desktop", "test"], "the source's words")
// Send Audio (kind 16's settings, kind 17's change) and the audio note.
let withSound = StreamSettings(maxFPS: 120, bitrate: 15_000_000, captureScale: 2, prioritizeSpeed: false, virtualDisplay: false,
                               directWireless: false, sendAudio: true, virtualDesktop: nil, virtualDesktopApps: nil)
check(json(withSound).contains(#""sendAudio":true"#) && Wire.decode(StreamSettings.self, from: Wire.encode(withSound)) == withSound,
      "StreamSettings carries sendAudio and round-trips")
let noSound = StreamSettings(maxFPS: 120, bitrate: 15_000_000, captureScale: 2, prioritizeSpeed: false, virtualDisplay: false,
                             directWireless: false, sendAudio: nil, virtualDesktop: nil, virtualDesktopApps: nil)
check(!json(noSound).contains("sendAudio"), "a host without sound leaves sendAudio out")
check(Wire.decode(OldStreamSettings.self, from: Wire.encode(withSound))
      == OldStreamSettings(maxFPS: 120, bitrate: 15_000_000, captureScale: 2, prioritizeSpeed: false, virtualDisplay: false, directWireless: false),
      "an older device reads the new settings and skips sendAudio")
check(Wire.decode(StreamSettings.self, from: Data(#"{"maxFPS":60,"bitrate":8000000,"captureScale":1,"prioritizeSpeed":true,"virtualDisplay":false,"directWireless":true}"#.utf8))?.sendAudio == nil,
      "an older host's settings: sendAudio nil (no row)")
check(HostSettingsChange(sendAudio: true).isEmpty == false && HostSettingsChange(token: 3).isEmpty && HostSettingsChange(sendAudio: false).isEmpty == false,
      "a change with only sendAudio is not empty")
check(HostSettingsChange(sendAudio: true).applied(to: noSound).sendAudio == true
      && HostSettingsChange(sendAudio: false).applied(to: withSound).sendAudio == false
      && HostSettingsChange(maxFPS: 60).applied(to: withSound).sendAudio == true,
      "applied(to:) lays sendAudio over the settings and keeps it when the change has none")
check(json(HostSettingsChange(token: 4, sendAudio: true)) == #"{"sendAudio":true,"token":4}"#, "kind 17 with Send Audio: \(json(HostSettingsChange(token: 4, sendAudio: true)))")
check(Wire.decode(OldChange.self, from: Wire.encode(HostSettingsChange(token: 4, sendAudio: true))) == OldChange(token: 4),
      "an older host reads a Send Audio change as an empty one")
let noted = HostSettingsState(settings: withSound, persistent: true, virtualDisplayAvailable: true, softwareEncoder: false,
                              audioNote: "Couldn’t capture the sound of Safari: it did not start within 2 s.")
check(Wire.decode(HostSettingsState.self, from: Wire.encode(noted))?.audioNote == "Couldn’t capture the sound of Safari: it did not start within 2 s.",
      "kind 16's audio note round-trips")
check(!json(HostSettingsState(settings: withSound, persistent: true, virtualDisplayAvailable: true, softwareEncoder: false)).contains("audioNote"),
      "no note, no key")
// Kind 16's sessionPaired (2026-10-29, the security scan's finding 8): whether this session's key is on
// the Mac's trust list, the one kind of session a host takes Direct Wireless from. Optional both ways:
// an older host leaves it out (nil: the device's switch works as before), an older device skips it.
struct OldState: Codable, Equatable { var settings: OldStreamSettings; var persistent: Bool; var virtualDisplayAvailable: Bool; var softwareEncoder: Bool }
for paired in [false, true] {
    let state = HostSettingsState(settings: withSound, persistent: true, virtualDisplayAvailable: true, softwareEncoder: false,
                                  sessionPaired: paired)
    check(json(state).contains(#""sessionPaired":\#(paired)"#) && Wire.decode(HostSettingsState.self, from: Wire.encode(state)) == state,
          "kind 16 carries sessionPaired \(paired) and round-trips")
    check(Wire.decode(OldState.self, from: Wire.encode(state))
          == OldState(settings: OldStreamSettings(maxFPS: 120, bitrate: 15_000_000, captureScale: 2, prioritizeSpeed: false, virtualDisplay: false,
                                                  directWireless: false),
                      persistent: true, virtualDisplayAvailable: true, softwareEncoder: false),
          "an older device reads it and skips sessionPaired \(paired)")
}
check(!json(HostSettingsState(settings: withSound, persistent: true, virtualDisplayAvailable: true, softwareEncoder: false)).contains("sessionPaired"),
      "a state without it has no sessionPaired key")
check(Wire.decode(HostSettingsState.self, from: Data(#"{"settings":{"maxFPS":60,"bitrate":8000000,"captureScale":1,"prioritizeSpeed":true,"virtualDisplay":false,"directWireless":true},"persistent":true,"virtualDisplayAvailable":true,"softwareEncoder":false}"#.utf8))?.sessionPaired == nil,
      "an older host's state: sessionPaired nil")
// Kind 16's cameInOn (2026-12-22, Sill for Mac 0.7.1): which of the Mac's links this connection came in on. Optional both
// ways: an older host leaves it out, an older device skips it, and a word from a later host is still a string.
for word in [HostSettingsState.CameIn.cable, HostSettingsState.CameIn.ethernet, HostSettingsState.CameIn.wifi, HostSettingsState.CameIn.direct, "satellite"] {
    var state = HostSettingsState(settings: withSound, persistent: true, virtualDisplayAvailable: true, softwareEncoder: false)
    state.cameInOn = word
    check(json(state).contains(#""cameInOn":"\#(word)""#) && Wire.decode(HostSettingsState.self, from: Wire.encode(state)) == state,
          "kind 16 carries cameInOn \(word) and round-trips")
    check(Wire.decode(OldState.self, from: Wire.encode(state)) != nil, "an older device reads it and skips cameInOn \(word)")
}
check([HostSettingsState.CameIn.cable, HostSettingsState.CameIn.ethernet, HostSettingsState.CameIn.wifi, HostSettingsState.CameIn.direct]
      == ["cable", "ethernet", "wifi", "direct"], "cameInOn's words, which never change")
check(!json(HostSettingsState(settings: withSound, persistent: true, virtualDisplayAvailable: true, softwareEncoder: false)).contains("cameInOn"),
      "a state without it has no cameInOn key")
check(Wire.decode(HostSettingsState.self, from: Data(#"{"settings":{"maxFPS":60,"bitrate":8000000,"captureScale":1,"prioritizeSpeed":true,"virtualDisplay":false,"directWireless":true},"persistent":true,"virtualDisplayAvailable":true,"softwareEncoder":false}"#.utf8)).map { $0.cameInOn == nil } == true,
      "an older host's state: cameInOn nil")
// ClientStats' two fields.
let heard = ClientStats(fps: 60, frameAgeMs: 9, rttMs: 7, device: "iPad", frameAgeMaxMs: 20, rttMaxMs: 11, audioBehindMs: 42, audioLate: 3)
check(Wire.decode(ClientStats.self, from: Wire.encode(heard)) == heard && json(heard).contains(#""audioBehindMs":42"#) && json(heard).contains(#""audioLate":3"#),
      "ClientStats carries audioBehindMs and audioLate")
check(Wire.decode(OldClientStats.self, from: Wire.encode(heard))
      == OldClientStats(fps: 60, frameAgeMs: 9, rttMs: 7, device: "iPad", frameAgeMaxMs: 20, rttMaxMs: 11),
      "an older host reads the new stats and skips the sound's")
let quiet = ClientStats(fps: 60, frameAgeMs: 9, rttMs: 7, device: "iPad")
check(!json(quiet).contains("audio") && Wire.decode(ClientStats.self, from: Wire.encode(quiet))?.audioLate == nil,
      "a device that played no sound sends neither")
// Kind 43.
check(StreamMessageKind.audio.rawValue == 43 && StreamMessageKind(rawValue: 43) == .audio, "kind 43 is audio")
check(StreamMessageKind(rawValue: 29) == nil && StreamMessageKind(rawValue: 42) == nil && StreamMessageKind(rawValue: 44) == .keyframeRequest,
      "kinds 29 and 42 (#66's) are not this build's, and 44 is the keyframe request (32, #78's, is the clipboard: below)")

// Kind 32, the clipboard (docs/clipboard-plan.md), and the window list's `clipboard`: additive both
// ways. A host says it in its list, a device sends kind 32 only then, and an older peer skips the kind.
let shares = WindowList(macName: "Mac mini", windows: [], active: .desktop, launchID: "L", hostVersion: "0.6", protocol: 1,
                        gestures: TrackpadGesture.generation, clipboard: ClipboardPolicy.generation)
check(json(shares).contains(#""clipboard":2"#) && json(shares).contains(#""gestures":1"#), "a list from a host that shares the clipboard says clipboard 2 (images too): \(json(shares))")
check((shares.clipboard ?? 0) >= 1, "a device of generation 1 (its rule: clipboard 1 or more) still takes the text, and subscribes with {}, which the host answers with text alone")
check(!json(takes).contains("clipboard") && !json(list).contains("clipboard"), "a list without it leaves the key out")
check(decodedOld != nil && decodedOld?.clipboard == nil, "an older host's list decodes, clipboard nil")
check(Wire.decode(WindowList.self, from: Wire.encode(shares)).map { $0.clipboard == 2 && $0.gestures == 1 } == true, "clipboard round-trips beside gestures")
check(StreamMessageKind.clipboard.rawValue == 32 && StreamMessageKind(rawValue: 32) == .clipboard, "kind 32 is the clipboard")
check([29, 30, 31, 33].allSatisfy { StreamMessageKind(rawValue: $0) == nil }, "29, 30, 31 and 33 not this build's")
let clip = Clipboard(text: "Hello")
check(json(clip) == #"{"text":"Hello"}"# && json(Clipboard()) == "{}" && json(Clipboard(stop: true)) == #"{"stop":true}"#, "kind 32's keys: \(json(clip))")
check(Wire.decode(Clipboard.self, from: Data(#"{"text":"a","image":"AQID","later":1}"#.utf8)) == Clipboard(text: "a", image: Data([1, 2, 3])),
      "pull request #66's shape decodes here, unknown keys skipped")
let clipboardMessage = StreamMessage(kind: .clipboard, timestamp: 1, isKeyframe: false, payload: Wire.encode(clip)).serialized()
check(StreamMessage.parseHeader(clipboardMessage)?.kind == .clipboard && clipboardMessage.count == StreamMessage.headerLength + Wire.encode(clip).count,
      "the clipboard's header parses, then the JSON")
// Kind 45, the Apple Pencil as a pen (docs/pencil-pressure-plan.md §3), and the window list's
// `pencil`: additive both ways.
check(PenInput.phases == ["hover", "down", "move", "up", "cancel", "leave"], "the six phases, in order: \(PenInput.phases)")
check(Set(PenInput.phases).count == 6, "the six phases are distinct")
check(PenInput.generation == 1 && PenInput.maxSamples == 32, "pencil 1: the six; 32 samples a message")
let penSample = PenSample(x: 0.512344, y: 0.4, p: 0.42, alt: 1.05, az: 0.3, t: 4.2)
let penMove = PenInput(phase: PenInput.move, samples: [penSample, PenSample(x: 0.52, y: 0.4, p: 0.5)])
check(json(penMove) == #"{"phase":"move","samples":[{"alt":1.05,"az":0.3,"p":0.42,"t":4.2,"x":0.51234,"y":0.4},{"p":0.5,"x":0.52,"y":0.4}]}"#,
      "a move's keys, a position at 5 places, nil fields left out: \(json(penMove))")
check(json(PenInput(phase: PenInput.leave)) == #"{"phase":"leave"}"#, "a leave: its phase alone")
check(json(PenSample(x: 0.123456789, y: 0.987654321, p: 0.123456, alt: 1.234567, az: -2.345678, t: 4.16)) == #"{"alt":1.2346,"az":-2.3457,"p":0.1235,"t":4.2,"x":0.12346,"y":0.98765}"#,
      "rounded: a position to 5 places, pressure and angles to 4, a time to 1")
check(Wire.decode(PenInput.self, from: Wire.encode(penMove)) == penMove, "a move round-trips")
check(Wire.decode(PenInput.self, from: Data(#"{"phase":"move","samples":[{"x":0.5,"y":0.5,"p":0.3,"roll":1.2}],"pencil":"pro"}"#.utf8))
      == PenInput(phase: "move", samples: [PenSample(x: 0.5, y: 0.5, p: 0.3)]), "unknown keys are skipped (a later Pencil's fields)")
check(Wire.decode(PenInput.self, from: Data(#"{"phase":"squeeze"}"#.utf8))?.phase == "squeeze", "a later phase decodes as a string")
check(Wire.decode(PenInput.self, from: Data(#"{"samples":[]}"#.utf8)) == nil, "no phase: no message")
check(Wire.decode(PenInput.self, from: Data(#"{"phase":3}"#.utf8)) == nil, "a number as the phase does not decode")
check(Wire.decode(PenInput.self, from: Data(#"{"phase":"down","samples":[{"x":0.5}]}"#.utf8)) == nil, "a sample without y does not decode")
check(Wire.decode(PenInput.self, from: Data(#"{"phase":"down","samples":[{"x":0.5,"y":0.5,"p":"hard"}]}"#.utf8)) == nil, "a string as the pressure does not decode")
// What a host acts on (`checked`).
let one = [PenSample(x: 0.5, y: 0.5, p: 0.3)]
for phase in [PenInput.hover, PenInput.down, PenInput.up] {
    check(PenInput(phase: phase, samples: one).checked() == PenInput(phase: phase, samples: one), "\(phase) with one sample: taken")
    check(PenInput(phase: phase).checked() == nil && PenInput(phase: phase, samples: []).checked() == nil, "\(phase) without a sample: skipped")
    check(PenInput(phase: phase, samples: one + one).checked() == nil, "\(phase) with two samples: skipped")
}
check(PenInput(phase: PenInput.move, samples: one + one + one).checked()?.samples?.count == 3, "a move with three samples: taken")
check(PenInput(phase: PenInput.move).checked() == nil, "a move without samples: skipped")
check(PenInput(phase: PenInput.move, samples: Array(repeating: one[0], count: 32)).checked()?.samples?.count == 32, "32 samples: taken")
check(PenInput(phase: PenInput.move, samples: Array(repeating: one[0], count: 33)).checked() == nil, "33 samples: skipped")
check(PenInput(phase: PenInput.cancel).checked() == PenInput(phase: PenInput.cancel), "a cancel without a sample: taken")
check(PenInput(phase: PenInput.cancel, samples: one).checked() == PenInput(phase: PenInput.cancel, samples: one), "a cancel with one: taken")
check(PenInput(phase: PenInput.cancel, samples: one + one).checked() == nil, "a cancel with two: skipped")
check(PenInput(phase: PenInput.leave, samples: one).checked() == PenInput(phase: PenInput.leave), "a leave: taken, its samples dropped")
check(PenInput(phase: PenInput.leave, samples: Array(repeating: one[0], count: 33)).checked() == nil, "a leave with 33 samples: skipped")
check(PenInput(phase: "squeeze", samples: one).checked() == nil, "a phase this build does not know: skipped")
var wild = PenSample(x: 0.5, y: 0.5)
wild.p = 1.7; wild.alt = 3; wild.az = 9; wild.t = -4
check(wild.checked() == { var s = PenSample(x: 0.5, y: 0.5); s.p = 1; s.alt = .pi / 2; s.az = 9; s.t = 0; return s }(),
      "pressure clamped to 1, altitude to π/2, a negative time to 0, the azimuth left")
wild.p = -0.2; wild.alt = -1
check(wild.checked()?.p == 0 && wild.checked()?.alt == 0, "pressure and altitude clamped to 0")
check(PenSample(x: 1.4, y: -0.2).checked() == PenSample(x: 1.4, y: -0.2), "a position off the frame is passed on")
for bad in [Double.nan, .infinity, -.infinity] {
    var s = PenSample(x: 0.5, y: 0.5, p: 0.5)
    s.x = bad; check(s.checked() == nil, "x \(bad): no sample")
    s.x = 0.5; s.p = bad; check(s.checked() == nil, "pressure \(bad): no sample")
    s.p = 0.5; s.az = bad; check(s.checked() == nil, "azimuth \(bad): no sample")
    check(PenInput(phase: PenInput.move, samples: one + [s]).checked() == nil, "one bad sample: the message is skipped")
}
let withPencil = WindowList(macName: "Mac mini", windows: [], active: .desktop, launchID: "L", hostVersion: "0.6", protocol: 1,
                            gestures: TrackpadGesture.generation, pencil: PenInput.generation)
check(json(withPencil).contains(#""pencil":1"#), "a list from a host that takes the Pencil says pencil 1: \(json(withPencil))")
check(!json(list).contains("pencil") && !json(takes).contains("pencil"), "a list without it leaves the key out")
check(decodedOld != nil && decodedOld?.pencil == nil, "an older host's list decodes, pencil nil")
check(Wire.decode(WindowList.self, from: Wire.encode(withPencil))?.pencil == 1 && Wire.decode(WindowList.self, from: Wire.encode(withPencil))?.gestures == 1,
      "pencil round-trips, beside gestures")
check(StreamMessageKind.pen.rawValue == 45 && StreamMessageKind(rawValue: 45) == .pen, "kind 45 is pen")
check([52].allSatisfy { StreamMessageKind(rawValue: $0) == nil } && StreamMessageKind(rawValue: 46) == .camera,
      "52 not this build's; 46 is the camera's, 48 the microphone's, 49 files' (set-070-b)")
check(StreamMessageKind.unlockTyping.rawValue == 51 && StreamMessageKind(rawValue: 51) == .unlockTyping, "kind 51 is unlockTyping")
// The window list's `unlockTyping` (UnlockTyping): left out when nil, round-trips, and an older host's list
// decodes without it.
var unlockList = WindowList(macName: "M", windows: [], active: .none)
check(!json(unlockList).contains("unlockTyping") && Wire.decode(WindowList.self, from: Wire.encode(unlockList))?.unlockTyping == nil,
      "a list without unlockTyping leaves the key out")
unlockList.unlockTyping = 1
check(Wire.decode(WindowList.self, from: Wire.encode(unlockList))?.unlockTyping == 1, "unlockTyping round-trips")
check(Wire.decode(UnlockRequest.self, from: Wire.encode(UnlockRequest(password: "pässwörd ✓", token: 7))) == UnlockRequest(password: "pässwörd ✓", token: 7),
      "an UnlockRequest round-trips")
check(Wire.decode(UnlockAnswer.self, from: Data(#"{"token":3,"result":"someday"}"#.utf8))?.known == nil,
      "an answer this build does not know decodes, as no known result (refused, to a device)")
let penMessage = StreamMessage(kind: .pen, timestamp: 1, isKeyframe: false, payload: Wire.encode(penMove)).serialized()
check(StreamMessage.parseHeader(penMessage)?.kind == .pen, "the pen's header parses")
check(penMessage.first == 45 && penMessage.count == StreamMessage.headerLength + Wire.encode(penMove).count, "kind 45 first, one header, then the JSON")

// Kind 34, a part of a file (#66's FileChunk, kept from #189), and kind 49, the rest of a transfer (FileTransfer;
// Tests/checks/files has their rules): its layout packs and unpacks.
check(StreamMessageKind.fileChunk.rawValue == 34 && StreamMessageKind(rawValue: 34) == .fileChunk, "kind 34 is fileChunk")
check(StreamMessageKind.fileTransfer.rawValue == 49 && StreamMessageKind(rawValue: 49) == .fileTransfer, "kind 49 is fileTransfer")
check(StreamMessageKind(rawValue: 35) == nil, "kind 35 not this build's (#66's FileDrop); 48 is the microphone's")
var takesFiles = shares
takesFiles.files = FilePolicy.takes
check(json(takesFiles).contains(#""files":1"#) && !json(shares).contains(#""files""#), "the list's files: 1, left out when nil")
check(decodedOld != nil && decodedOld?.files == nil, "an older host's list decodes, files nil")
check(Hello(appVersion: "0.7.0", files: 1).files == 1 && !json(Hello(appVersion: "0.7.0")).contains("files"), "the hello's files: additive")
check(FileChunk.maxBytes == 512 * 1024, "FileChunk's cap: 512 KiB a part")
let packedChunk = FileChunk.pack(id: 7, name: "report.pdf", total: 10, offset: 4, bytes: Data([1, 2, 3, 4, 5, 6]))
if let u = FileChunk.unpack(packedChunk) {
    check(u.id == 7 && u.name == "report.pdf" && u.total == 10 && u.offset == 4 && u.bytes == Data([1, 2, 3, 4, 5, 6]),
          "FileChunk round-trips")
} else {
    check(false, "FileChunk unpack failed")
}
check(FileChunk.unpack(Data([1, 2, 3])) == nil, "short FileChunk returns nil")

// The window list's `keyRepeat` (#162's letters): a host that repeats a device's held key says 1 (set after
// the initializer, whose parameters stay as they were), and a device sends it a hardware keyboard's
// characters as keys only then. Additive: an older host's list decodes with it nil, and an older device's
// reader skips the key.
var repeats = shares
repeats.keyRepeat = 1
check(json(repeats).contains(#""keyRepeat":1"#), "a list from a host that repeats held keys says keyRepeat 1: \(json(repeats))")
check(!json(shares).contains("keyRepeat") && !json(list).contains("keyRepeat") && shares.keyRepeat == nil,
      "a list without it (the initializer's) leaves the key out")
check(decodedOld != nil && decodedOld?.keyRepeat == nil, "an older host's list decodes, keyRepeat nil")
check(Wire.decode(WindowList.self, from: Wire.encode(repeats)).map { $0.keyRepeat == 1 && $0.clipboard == 2 && $0.gestures == 1 } == true,
      "keyRepeat round-trips beside clipboard and gestures")
struct ReaderBefore: Decodable { var macName: String; var gestures: Int?; var clipboard: Int? }
check(Wire.decode(ReaderBefore.self, from: Wire.encode(repeats)).map { $0.macName == "Mac mini" && $0.clipboard == 2 } == true,
      "a reader from before it skips keyRepeat")

// The window list's `desktopDisplays` and `desktopDisplay` (#91's tapping method), and kind 47: a host with
// two displays or more says how many and which the Desktop streams, and a device sends kind 47 (empty) for
// the next only then. Additive: an older host's list decodes with both nil, an older reader skips the keys,
// and an older host skips the kind.
var displays = repeats
displays.desktopDisplays = 2
displays.desktopDisplay = 1
check(json(displays).contains(#""desktopDisplays":2"#) && json(displays).contains(#""desktopDisplay":1"#),
      "a list from a host with two displays says desktopDisplays 2 and desktopDisplay 1: \(json(displays))")
check(!json(repeats).contains("desktopDisplay") && repeats.desktopDisplays == nil && repeats.desktopDisplay == nil,
      "a list without them (the initializer's) leaves the keys out")
check(decodedOld != nil && decodedOld?.desktopDisplays == nil && decodedOld?.desktopDisplay == nil, "an older host's list decodes, both nil")
check(Wire.decode(WindowList.self, from: Wire.encode(displays)).map { $0.desktopDisplays == 2 && $0.desktopDisplay == 1 && $0.keyRepeat == 1 } == true,
      "desktopDisplays and desktopDisplay round-trip beside keyRepeat")
check(Wire.decode(ReaderBefore.self, from: Wire.encode(displays)).map { $0.macName == "Mac mini" && $0.clipboard == 2 } == true,
      "a reader from before them skips desktopDisplays and desktopDisplay")
// Their names (docs/virtual-desktop-plan.md phase 1, PR #296's field): VoiceOver's "Display 2 of 3, DELL
// U2723QE". Additive as the two: left out when nil, nil from an older host, skipped by an older reader.
var named = displays
named.desktopDisplayNames = ["Built-in Retina Display", "DELL U2723QE"]
check(json(named).contains(#""desktopDisplayNames":["Built-in Retina Display","DELL U2723QE"]"#),
      "a list with the stops' names says them in order: \(json(named))")
check(!json(displays).contains("desktopDisplayNames") && displays.desktopDisplayNames == nil, "a list without names leaves the key out")
check(decodedOld != nil && decodedOld?.desktopDisplayNames == nil, "an older host's list decodes, the names nil")
check(Wire.decode(WindowList.self, from: Wire.encode(named)).map {
          $0.desktopDisplayNames == ["Built-in Retina Display", "DELL U2723QE"] && $0.desktopDisplays == 2 && $0.desktopDisplay == 1
      } == true, "the names round-trip beside desktopDisplays and desktopDisplay")
struct ReaderOf173: Decodable { var macName: String; var desktopDisplays: Int?; var desktopDisplay: Int? }
check(Wire.decode(ReaderOf173.self, from: Wire.encode(named)).map { $0.desktopDisplays == 2 && $0.desktopDisplay == 1 } == true,
      "a reader of #173's two fields alone skips the names and reads the two")
check(Wire.decode(ReaderBefore.self, from: Wire.encode(named)).map { $0.macName == "Mac mini" && $0.clipboard == 2 } == true,
      "a reader from before them skips all three")
check(StreamMessageKind.nextDisplay.rawValue == 47 && StreamMessageKind(rawValue: 47) == .nextDisplay, "kind 47 is the next display")
check(StreamMessageKind(rawValue: 45) == .pen && StreamMessageKind(rawValue: 46) == .camera,
      "45 the Pencil's, 46 the camera's (held for it since #193)")
// Kind 48, the device's microphone (Microphone.swift, docs/microphone-plan.md §4): its number, the window list's
// `microphone` and kind 16's `microphone`, which an older reader skips. The rest of its wire is the microphone
// check's.
check(StreamMessageKind.microphone.rawValue == 48 && StreamMessageKind(rawValue: 48) == .microphone, "kind 48 is the microphone")
let micMessage = MicrophoneMessage.message(.end, now: 2)?.serialized() ?? Data()
check(StreamMessage.parseHeader(micMessage).map { $0.kind == .microphone && $0.payloadLength == 1 } == true
      && micMessage.first == 48 && micMessage.last == MicrophoneMessage.typeEnd, "a kind 48 end: its header and its one byte")
var micList = WindowList(macName: "Mac mini", windows: [], active: .desktop)
micList.microphone = MicrophoneCodec.generation
check(Wire.decode(ReaderBefore.self, from: Wire.encode(micList)).map { $0.macName == "Mac mini" } == true, "a reader from before skips the list's microphone")
check(Wire.decode(WindowList.self, from: Wire.encode(micList))?.microphone == 1, "the list's microphone round-trips")
let nextMessage = StreamMessage(kind: .nextDisplay, timestamp: 1, isKeyframe: false, payload: Data()).serialized()
check(StreamMessage.parseHeader(nextMessage).map { $0.kind == .nextDisplay && $0.payloadLength == 0 } == true
      && nextMessage[nextMessage.startIndex] == 47, "kind 47's header parses, its payload empty")
// Kind 46, the device's camera (Camera.swift, docs/camera-plan.md §5; #193's kind, field and names), and
// its flags: the window list's `camera`, the hello's `camera`, kind 16's `camera` and ClientStats' four,
// each additive both ways (left out when nil, nil from an older peer, skipped by an older reader). The
// layouts, caps and bounds are `camera-wire`'s.
check(StreamMessageKind.camera.rawValue == 46 && StreamMessageKind(rawValue: 46) == .camera, "kind 46 is the camera")
check(CameraCodec.hevc == "hevc" && CameraCodec.generation == 1, "generation 1 is HEVC")
check(CameraCodec.positionFront == "front" && CameraCodec.positionBack == "back", "#193's positions")
var withCam = named
withCam.camera = 1
check(json(withCam).contains(#""camera":1"#), "a list from a host that takes the camera says camera 1: \(json(withCam))")
var camOff = named
camOff.camera = 0
check(json(camOff).contains(#""camera":0"#), "a Mac whose switch is off says camera 0")
check(!json(named).contains("camera") && named.camera == nil && shares.camera == nil, "a list without it (the initializer's) leaves the key out")
check(decodedOld != nil && decodedOld?.camera == nil, "an older host's list decodes, camera nil")
check(Wire.decode(WindowList.self, from: Wire.encode(withCam)).map { $0.camera == 1 && $0.desktopDisplays == 2 && $0.keyRepeat == 1 } == true,
      "camera round-trips beside the Desktop's stops and keyRepeat")
check(Wire.decode(ReaderBefore.self, from: Wire.encode(withCam)).map { $0.macName == "Mac mini" && $0.clipboard == ClipboardPolicy.generation } == true,
      "a reader from before it skips camera")
var camHello = hello
camHello.camera = CameraCodec.generation
check(json(camHello).contains(#""camera":1"#) && Wire.decode(Hello.self, from: Wire.encode(camHello)) == camHello, "the hello's camera round-trips")
check(!json(hello).contains("camera") && hello.camera == nil, "a hello without it (the initializer's) leaves the key out")
check(Wire.decode(OldHello.self, from: Wire.encode(camHello)) == OldHello(appVersion: "1.0", build: "42", protocol: 1, device: "iPad (iPad14,1)"),
      "an older host reads the hello and skips camera")
check(Wire.decode(Hello.self, from: Data(#"{"appVersion":"0.6"}"#.utf8))?.camera == nil, "an older device's hello: camera nil")
for state in CameraState.states {
    var s = HostSettingsState(settings: withSound, persistent: true, virtualDisplayAvailable: true, softwareEncoder: false, sessionPaired: true)
    s.camera = CameraState(state: state, holder: state == CameraState.another ? "iPhone" : nil, app: state == CameraState.inUse ? "FaceTime" : nil)
    check(json(s).contains(#""camera":{"#) && Wire.decode(HostSettingsState.self, from: Wire.encode(s)) == s, "kind 16's camera \(state) round-trips")
    check(Wire.decode(OldState.self, from: Wire.encode(s))
          == OldState(settings: OldStreamSettings(maxFPS: 120, bitrate: 15_000_000, captureScale: 2, prioritizeSpeed: false, virtualDisplay: false,
                                                  directWireless: false),
                      persistent: true, virtualDisplayAvailable: true, softwareEncoder: false),
          "an older device reads kind 16 and skips camera \(state)")
}
check(!json(HostSettingsState(settings: withSound, persistent: true, virtualDisplayAvailable: true, softwareEncoder: false)).contains("camera"),
      "a state without it has no camera key")
check(Wire.decode(HostSettingsState.self, from: Data(#"{"settings":{"maxFPS":60,"bitrate":8000000,"captureScale":1,"prioritizeSpeed":true,"virtualDisplay":false},"persistent":true,"virtualDisplayAvailable":true,"softwareEncoder":false,"sessionPaired":true}"#.utf8)).map { $0.camera == nil && $0.sessionPaired == true } == true,
      "an older host's state: camera nil")
check(Wire.decode(CameraState.self, from: Data(#"{"state":"recording","later":1}"#.utf8)).map { $0.knownState == CameraState.off && !$0.wanted } == true,
      "a later state reads as off, its keys skipped")
var camStats = heard
camStats.cameraFps = 30; camStats.cameraKbps = 2400; camStats.cameraDropped = 2; camStats.cameraPause = CameraFormat.background
check(Wire.decode(ClientStats.self, from: Wire.encode(camStats)) == camStats && json(camStats).contains(#""cameraKbps":2400"#),
      "ClientStats carries the camera's four")
check(Wire.decode(OldClientStats.self, from: Wire.encode(camStats))
      == OldClientStats(fps: 60, frameAgeMs: 9, rttMs: 7, device: "iPad", frameAgeMaxMs: 20, rttMaxMs: 11),
      "an older host reads the stats and skips the camera's")
check(!json(heard).contains("camera"), "a device whose camera never ran sends none of them")
// The picture between arriving and the device's screen (docs/frame-pace-plan.md): ClientStats' five and the words the
// Mac's client line has for them.
var paceStats = heard
paceStats.shown = 117; paceStats.screenHz = 120; paceStats.overtaken = 2; paceStats.showMs = 8; paceStats.showMaxMs = 14
check(Wire.decode(ClientStats.self, from: Wire.encode(paceStats)) == paceStats
      && [#""shown":117"#, #""screenHz":120"#, #""overtaken":2"#, #""showMs":8"#, #""showMaxMs":14"#].allSatisfy { json(paceStats).contains($0) },
      "ClientStats carries the picture's five: \(json(paceStats))")
check(Wire.decode(OldClientStats.self, from: Wire.encode(paceStats))
      == OldClientStats(fps: 60, frameAgeMs: 9, rttMs: 7, device: "iPad", frameAgeMaxMs: 20, rttMaxMs: 11),
      "an older host reads the stats and skips the picture's")
check(!["shown", "screenHz", "overtaken", "showMs", "showMaxMs"].contains { json(heard).contains("\"\($0)\"") } && heard.paceWords == "",
      "a device that knows none of them sends none, and the line says nothing")
check(paceStats.paceWords == ", shown 117, screen 120 Hz, 2 overtaken, on screen in 8/14 ms", "the client line's words: \(paceStats.paceWords)")
// How evenly they filled its refreshes (docs/frame-pacing-plan.md): four more beside them.
var evenStats = paceStats
evenStats.repeats = 3; evenStats.macSkips = 1; evenStats.longestMs = 17; evenStats.held = 40
check(Wire.decode(ClientStats.self, from: Wire.encode(evenStats)) == evenStats
      && [#""repeats":3"#, #""macSkips":1"#, #""longestMs":17"#, #""held":40"#].allSatisfy { json(evenStats).contains($0) },
      "ClientStats carries the evenness's four: \(json(evenStats))")
check(Wire.decode(OldClientStats.self, from: Wire.encode(evenStats))
      == OldClientStats(fps: 60, frameAgeMs: 9, rttMs: 7, device: "iPad", frameAgeMaxMs: 20, rttMaxMs: 11),
      "an older host reads the stats and skips the evenness's")
check(!["repeats", "macSkips", "longestMs", "held"].contains { json(paceStats).contains("\"\($0)\"") }, "a device that does not know them sends none")
check(evenStats.paceWords == paceStats.paceWords + ", 3 repeated (1 this Mac skipped), longest 17 ms, 40 held", "the client line's words: \(evenStats.paceWords)")
evenStats.macSkips = 0; evenStats.held = 0
check(evenStats.paceWords == paceStats.paceWords + ", 3 repeated, longest 17 ms", "nothing said of none: \(evenStats.paceWords)")
var paceSome = heard
paceSome.screenHz = 60; paceSome.showMs = 11
check(paceSome.paceWords == ", screen 60 Hz, on screen in 11 ms", "only what is known: \(paceSome.paceWords)")
check(Wire.decode(ClientStats.self, from: Data(#"{"fps":60,"frameAgeMs":9,"rttMs":7,"device":"iPad"}"#.utf8)).map { $0.shown == nil && $0.screenHz == nil && $0.overtaken == nil && $0.showMs == nil && $0.showMaxMs == nil } == true,
      "an older device's stats decode, the picture's nil")
// The three types as whole messages: the header's kind, and a frame's capture time and keyframe flag.
let camFrameMessage = CameraMessage.frameMessage(CameraFrame(epoch: 5, seq: 19, data: Data([0, 0, 0, 2, 0x26, 0x01])),
                                                 captured: 1_800_000_000.25, keyframe: true)!.serialized()
check(StreamMessage.parseHeader(camFrameMessage).map { $0.kind == .camera && $0.isKeyframe && $0.timestamp == 1_800_000_000.25
                                                       && $0.payloadLength == CameraFrame.headerBytes + 6 } == true
      && camFrameMessage[camFrameMessage.startIndex + StreamMessage.headerLength] == CameraMessage.typeFrame,
      "a frame's header: kind 46, its capture time and keyframe flag, then type 2")
let camOffer = CameraMessage.message(.format(CameraFormat(position: CameraCodec.positionFront, claim: true)), now: 1)!.serialized()
check(StreamMessage.parseHeader(camOffer).map { $0.kind == .camera && !$0.isKeyframe } == true
      && camOffer[camOffer.startIndex + StreamMessage.headerLength] == CameraMessage.typeFormat, "an offer: kind 46, type 1")
let camDemand = CameraMessage.message(.demand(CameraDemand(width: 1280, height: 720, fps: 30, token: 1)), now: 1)!.serialized()
check(camDemand[camDemand.startIndex + StreamMessage.headerLength] == CameraMessage.typeDemand, "a demand: kind 46, type 3")

// Phase 2b of docs/virtual-desktop-plan.md (as revised 2026-11-18): the Virtual Desktop's fields, each optional and
// additive. The window list's `desktopVirtual` (its stop's number); kind 16's `settings.virtualDesktop` (the switch)
// and `virtualDesktopState` (the connection's view: available, note, shown, size, hz); kind 17's `virtualDesktop`;
// kind 9's `room`. Each left out when nil, nil from a peer before 2b, and skipped by 0.6.2's readers (the `…Of062`
// types: the fields as v0.6.2 shipped them).
var virtualStop = named
virtualStop.desktopDisplays = 3
virtualStop.desktopDisplay = 3
virtualStop.desktopDisplayNames = ["Built-in Retina Display", "DELL U2723QE", "Sill Desktop"]
virtualStop.desktopVirtual = 3
check(json(virtualStop).contains(#""desktopVirtual":3"#), "a list with the Virtual Desktop's stop says which: \(json(virtualStop))")
check(!json(named).contains("desktopVirtual") && named.desktopVirtual == nil, "a list without it (the initializer's) leaves the key out")
check(decodedOld != nil && decodedOld?.desktopVirtual == nil, "an older host's list decodes, desktopVirtual nil")
check(Wire.decode(WindowList.self, from: Wire.encode(virtualStop)).map { $0.desktopVirtual == 3 && $0.desktopDisplays == 3 && $0.desktopDisplay == 3 } == true,
      "desktopVirtual round-trips beside the stops")
struct ListOf062: Decodable { var macName: String; var desktopDisplays: Int?; var desktopDisplay: Int?; var desktopDisplayNames: [String]? }
check(Wire.decode(ListOf062.self, from: Wire.encode(virtualStop)).map {
          $0.desktopDisplays == 3 && $0.desktopDisplay == 3 && $0.desktopDisplayNames?.last == "Sill Desktop"
      } == true, "a 0.6.2 device skips desktopVirtual and reads the stop as Desktop 3, with its name")
let withVD = StreamSettings(maxFPS: 120, bitrate: 15_000_000, captureScale: 2, prioritizeSpeed: false, virtualDisplay: true,
                            directWireless: false, sendAudio: true, virtualDesktop: true, virtualDesktopApps: nil)
check(json(withVD).contains(#""virtualDesktop":true"#) && Wire.decode(StreamSettings.self, from: Wire.encode(withVD)) == withVD,
      "kind 16's settings carry virtualDesktop and round-trip")
check(!json(withSound).contains("virtualDesktop") && Wire.decode(StreamSettings.self, from: Wire.encode(withSound))?.virtualDesktop == nil,
      "a host without it leaves the key out, and a device reads nil (no row)")
check(Wire.decode(StreamSettings.self, from: Wire.encode(StreamSettings(maxFPS: 60, bitrate: 1, captureScale: 1, prioritizeSpeed: true,
                                                                          virtualDisplay: false, directWireless: nil, sendAudio: nil,
                                                                          virtualDesktop: false, virtualDesktopApps: nil)))?.virtualDesktop == false,
      "off is said, not left out")
struct SettingsOf062: Decodable, Equatable {
    var maxFPS: Int; var bitrate: Int; var captureScale: Double; var prioritizeSpeed: Bool; var virtualDisplay: Bool
    var directWireless: Bool?; var sendAudio: Bool?
}
check(Wire.decode(SettingsOf062.self, from: Wire.encode(withVD))
      == SettingsOf062(maxFPS: 120, bitrate: 15_000_000, captureScale: 2, prioritizeSpeed: false, virtualDisplay: true, directWireless: false, sendAudio: true),
      "a 0.6.2 device reads the settings and skips virtualDesktop")
var vdState = HostSettingsState(settings: withVD, persistent: true, virtualDisplayAvailable: true, softwareEncoder: false, sessionPaired: true)
vdState.virtualDesktopState = VirtualDesktopState(available: true, shown: true, size: VirtualDesktopState.size(widthPt: 1218, heightPt: 800, scale: 2), hz: 60)
check(json(vdState).contains(#""virtualDesktopState":{"available":true,"hz":60,"shown":true,"size":"1218x800@2"}"#),
      "kind 16 carries the connection's Virtual Desktop: \(json(vdState))")
check(Wire.decode(HostSettingsState.self, from: Wire.encode(vdState)) == vdState, "…and round-trips")
check(Wire.decode(OldState.self, from: Wire.encode(vdState))
      == OldState(settings: OldStreamSettings(maxFPS: 120, bitrate: 15_000_000, captureScale: 2, prioritizeSpeed: false, virtualDisplay: true,
                                              directWireless: false),
                  persistent: true, virtualDisplayAvailable: true, softwareEncoder: false),
      "an older device reads it and skips the Virtual Desktop's state and switch")
check(!json(HostSettingsState(settings: withSound, persistent: true, virtualDisplayAvailable: true, softwareEncoder: false)).contains("virtualDesktop"),
      "a host without it: neither key")
let unavailable = VirtualDesktopState(available: false, note: "Needs Screen Recording", shown: false)
check(json(unavailable) == #"{"available":false,"note":"Needs Screen Recording","shown":false}"#, "a state with a note, nothing else: \(json(unavailable))")
check(Wire.decode(VirtualDesktopState.self, from: Data(#"{"available":true,"shown":false,"sizes":["device"],"rates":[60],"later":1}"#.utf8))
      == VirtualDesktopState(available: true, shown: false), "a later host's state decodes, phase 3's sizes and rates skipped")
check(Wire.decode(VirtualDesktopState.self, from: Data(#"{"available":true}"#.utf8)) == nil
      && Wire.decode(VirtualDesktopState.self, from: Data(#"{"shown":true}"#.utf8)) == nil, "available and shown are said by every host that sends it")
// 2026-12-22: whose size it has (`matchesDevice`): said by Macs from 0.7.1 on, skipped by an older device; a Mac before says
// nothing, and a device takes that as the default, a device's (DuoPane.macFitsPicture).
struct VirtualDesktopStateOf070: Decodable, Equatable { var available: Bool; var note: String?; var shown: Bool; var size: String?; var hz: Int? }
var whoseState = VirtualDesktopState(available: true, shown: true, size: "979x612@2", hz: 120)
check(!json(whoseState).contains("matchesDevice"), "not said: no key")
whoseState.matchesDevice = false
check(json(whoseState) == #"{"available":true,"hz":120,"matchesDevice":false,"shown":true,"size":"979x612@2"}"#, "whose size: \(json(whoseState))")
check(Wire.decode(VirtualDesktopState.self, from: Wire.encode(whoseState)) == whoseState, "…and it round-trips")
check(Wire.decode(VirtualDesktopStateOf070.self, from: Wire.encode(whoseState)) == VirtualDesktopStateOf070(available: true, shown: true, size: "979x612@2", hz: 120),
      "a 0.7.0 device skips it")
check(VirtualDesktopState.size(widthPt: 1218, heightPt: 800, scale: 2) == "1218x800@2" && VirtualDesktopState.size(widthPt: 800, heightPt: 1218, scale: 1) == "800x1218@1",
      "a size's words: points, then the scale")
check(VirtualDesktopState.parse("1218x800@2").map { $0.widthPt == 1218 && $0.heightPt == 800 && $0.scale == 2 } == true
      && VirtualDesktopState.parse(VirtualDesktopState.size(widthPt: 3840, heightPt: 2160, scale: 1)).map { $0.widthPt == 3840 && $0.scale == 1 } == true,
      "a size read back")
check(["", "device", "main", "1218x800", "x800@2", "1218x@2", "1218x800@0", "1218x-800@2", "0x800@2", "1218×800@2", "1218x800@2@2", "1x2x3@2",
       "1218x800@", " 1218x800@2"].allSatisfy { VirtualDesktopState.parse($0) == nil }, "anything else is no size")
check(HostSettingsChange(virtualDesktop: true).isEmpty == false && HostSettingsChange(virtualDesktop: false).isEmpty == false,
      "a change with only virtualDesktop is not empty")
check(HostSettingsChange(virtualDesktop: true).applied(to: withSound).virtualDesktop == true
      && HostSettingsChange(virtualDesktop: false).applied(to: withVD).virtualDesktop == false
      && HostSettingsChange(maxFPS: 60).applied(to: withVD).virtualDesktop == true,
      "applied(to:) lays virtualDesktop over the settings and keeps it when the change has none")
check(json(HostSettingsChange(token: 5, virtualDesktop: true)) == #"{"token":5,"virtualDesktop":true}"#,
      "kind 17 with the Virtual Desktop: \(json(HostSettingsChange(token: 5, virtualDesktop: true)))")
check(Wire.decode(OldChange.self, from: Wire.encode(HostSettingsChange(token: 5, virtualDesktop: true))) == OldChange(token: 5),
      "an older host reads it as an empty change: a device sends it only to a host that reported the switch")
// The first-time setup's answer (SetupCarry, 2026-12-26): kind 16's `unchosen` and kind 17's `firstSetup`, optional both ways: a Mac from
// before says nothing and is sent nothing, an older device skips the key, and a mark alone is an empty change.
struct StateWithoutUnchosen: Decodable, Equatable { var persistent: Bool; var softwareEncoder: Bool; var sessionPaired: Bool? }
var nobody = HostSettingsState(settings: withVD, persistent: true, virtualDisplayAvailable: true, softwareEncoder: false, sessionPaired: true)
check(!json(nobody).contains("unchosen"), "a host that says none: no key")
nobody.unchosen = ["virtualDesktop"]
check(json(nobody).contains(#""unchosen":["virtualDesktop"]"#) && Wire.decode(HostSettingsState.self, from: Wire.encode(nobody)) == nobody, "what nobody chose, and it round-trips")
check(Wire.decode(StateWithoutUnchosen.self, from: Wire.encode(nobody)) == StateWithoutUnchosen(persistent: true, softwareEncoder: false, sessionPaired: true), "an older device skips it")
nobody.unchosen = []
check(json(nobody).contains(#""unchosen":[]"#), "all chosen is said too, which is not an older Mac's silence")
check(!json(HostSettingsChange(token: 5, virtualDesktop: true)).contains("firstSetup"), "a control's change carries no mark")
check(json(SetupCarry.change(own: false, token: 5)) == #"{"firstSetup":true,"token":5,"virtualDesktop":false}"#, "the setup's answer: \(json(SetupCarry.change(own: false, token: 5)))")
check(SetupCarry.change(own: false, token: 5).applied(to: withVD).virtualDesktop == false && { var c = HostSettingsChange(token: 5); c.firstSetup = true; return c.isEmpty && c.applied(to: withVD) == withVD }(), "the mark changes nothing by itself")
// Open Apps on the Virtual Desktop (2026-11-29): kind 16's ninth field and kind 17's, optional both ways as the Virtual
// Desktop's own switch: a host without it leaves it out (the device shows no row, never sends it, and its Apps list picks as
// before), an older device skips it, and an older host reads the change as an empty one.
let withApps = StreamSettings(maxFPS: 120, bitrate: 15_000_000, captureScale: 2, prioritizeSpeed: false, virtualDisplay: true,
                              directWireless: false, sendAudio: true, virtualDesktop: true, virtualDesktopApps: true)
check(json(withApps).contains(#""virtualDesktopApps":true"#) && Wire.decode(StreamSettings.self, from: Wire.encode(withApps)) == withApps,
      "kind 16's settings carry virtualDesktopApps and round-trip")
check(!json(withVD).contains("virtualDesktopApps") && Wire.decode(StreamSettings.self, from: Wire.encode(withVD))?.virtualDesktopApps == nil,
      "a host of the Virtual Desktop before it leaves the key out, and a device reads nil (no row)")
var appsOff = withApps
appsOff.virtualDesktopApps = false
check(json(appsOff).contains(#""virtualDesktopApps":false"#) && Wire.decode(StreamSettings.self, from: Wire.encode(appsOff))?.virtualDesktopApps == false,
      "off is said, not left out")
check(Wire.decode(SettingsOf062.self, from: Wire.encode(withApps))
      == SettingsOf062(maxFPS: 120, bitrate: 15_000_000, captureScale: 2, prioritizeSpeed: false, virtualDisplay: true, directWireless: false, sendAudio: true),
      "a 0.6.2 device reads the settings and skips both")
struct SettingsOfVD: Decodable, Equatable {
    var maxFPS: Int; var bitrate: Int; var captureScale: Double; var prioritizeSpeed: Bool; var virtualDisplay: Bool
    var directWireless: Bool?; var sendAudio: Bool?; var virtualDesktop: Bool?
}
check(Wire.decode(SettingsOfVD.self, from: Wire.encode(withApps))
      == SettingsOfVD(maxFPS: 120, bitrate: 15_000_000, captureScale: 2, prioritizeSpeed: false, virtualDisplay: true, directWireless: false,
                      sendAudio: true, virtualDesktop: true),
      "a device of the Virtual Desktop before it reads the settings and skips virtualDesktopApps")
check(HostSettingsChange(virtualDesktopApps: true).isEmpty == false && HostSettingsChange(virtualDesktopApps: false).isEmpty == false,
      "a change with only virtualDesktopApps is not empty")
check(HostSettingsChange(virtualDesktopApps: false).applied(to: withApps).virtualDesktopApps == false
      && HostSettingsChange(virtualDesktopApps: true).applied(to: withVD).virtualDesktopApps == true
      && HostSettingsChange(virtualDesktop: false).applied(to: withApps).virtualDesktopApps == true
      && HostSettingsChange(virtualDesktopApps: false).applied(to: withApps).virtualDesktop == true,
      "applied(to:) lays virtualDesktopApps over the settings, keeps it when the change has none, and leaves the Virtual Desktop's switch")
check(json(HostSettingsChange(token: 6, virtualDesktopApps: false)) == #"{"token":6,"virtualDesktopApps":false}"#,
      "kind 17 with Open Apps on the Virtual Desktop: \(json(HostSettingsChange(token: 6, virtualDesktopApps: false)))")
check(Wire.decode(OldChange.self, from: Wire.encode(HostSettingsChange(token: 6, virtualDesktopApps: false))) == OldChange(token: 6),
      "an older host reads it as an empty change: a device sends it only to a host that reported it")
struct ChangeOfVD: Decodable, Equatable { var token: Int?; var virtualDesktop: Bool? }
check(Wire.decode(ChangeOfVD.self, from: Wire.encode(HostSettingsChange(token: 7, virtualDesktopApps: true))) == ChangeOfVD(token: 7, virtualDesktop: nil),
      "a host of the Virtual Desktop before it reads it as an empty change too, never as the Virtual Desktop's switch")
var appsState = HostSettingsState(settings: withApps, persistent: true, virtualDisplayAvailable: true, softwareEncoder: false, sessionPaired: true)
appsState.virtualDesktopState = VirtualDesktopState(available: true, shown: true)
check(Wire.decode(HostSettingsState.self, from: Wire.encode(appsState)) == appsState, "kind 16 with it round-trips whole")
// 2026-12-15, #489: 30 fps. Kind 16's `frameRates`, the Frame Rate limits a Mac takes from a device, from Sill for Mac 0.7.1
// on; a device offers exactly those (`SettingsChoices.frameRates(offered:)`), and with none said, 60 and 120, so an older
// Mac, which refuses 30, is never asked for it. An older device skips the key; a 30 the Mac holds shows it no segment.
// 2026-12-27: 80 the same way, in the same key: a Mac that says 30, 60 and 120 is never asked for it either.
var ratesState = HostSettingsState(settings: withSound, persistent: true, virtualDisplayAvailable: true, softwareEncoder: false)
ratesState.frameRates = SettingsChoices.maxFPS
check(json(ratesState).contains(#""frameRates":[30,40,60,80,120]"#), "kind 16 says the Mac takes 30, 40, 60, 80 and 120: \(json(ratesState))")
check(Wire.decode(HostSettingsState.self, from: Wire.encode(ratesState)) == ratesState, "…and round-trips whole")
check(!json(HostSettingsState(settings: withSound, persistent: true, virtualDisplayAvailable: true, softwareEncoder: false)).contains("frameRates"),
      "a Mac that says nothing: no key (every Mac before 0.7.1)")
check(Wire.decode(OldState.self, from: Wire.encode(ratesState)) != nil, "an older device reads kind 16 and skips frameRates")
check(SettingsChoices.maxFPS == [30, 40, 60, 80, 120], "a device may pick 30, 40, 60, 80 and 120 of a Mac that takes them")
check(SettingsChoices.frameRates(offered: nil) == [60, 120], "a Mac that says nothing is offered 60 and 120 alone, never 30 or 80")
check(SettingsChoices.frameRates(offered: [30, 60, 120]) == [30, 60, 120], "a Mac that takes 30 and not 80 is offered 30 too, never 80")
check(SettingsChoices.frameRates(offered: [30, 40, 60, 80, 120]) == [30, 40, 60, 80, 120], "a Mac with 40 and 80 is offered all five")
// The device before 80, by its own rule (HostSettings.swift until then), sent such a Mac's list and its setting of 80.
func ratesOfDeviceBefore80(_ offered: [Int]?) -> [Int] { let takes = Set(offered ?? [60, 120]); return [30, 60, 120].filter(takes.contains) }
var eighty = ratesState; eighty.settings.maxFPS = 80
struct SettingsBefore80: Decodable, Equatable { var maxFPS: Int }
struct StateBefore80: Decodable, Equatable { var settings: SettingsBefore80; var frameRates: [Int]? }
let heard80 = Wire.decode(StateBefore80.self, from: Wire.encode(eighty))
check(heard80 == StateBefore80(settings: SettingsBefore80(maxFPS: 80), frameRates: [30, 40, 60, 80, 120]), "a device before 80 reads the list and a setting of 80 as plain numbers")
check(ratesOfDeviceBefore80(heard80?.frameRates) == [30, 60, 120] && !ratesOfDeviceBefore80(heard80?.frameRates).contains(heard80!.settings.maxFPS),
      "…and offers its own three, none of them chosen: never a wrong one")
check(Wire.decode(OldState.self, from: Wire.encode(eighty))?.settings.maxFPS == 80, "…the first public build's too")
check(SettingsChoices.frameRates(offered: [120, 24, 60, 80, 30, 240, 40]) == [30, 40, 60, 80, 120],
      "a later Mac's own choices: only those this device knows, ascending")
// 2026-12-27: 80 took 90's place before any release had it. A test build's Mac says 90 and one's device knows it: neither is ever sent the other's.
check(SettingsChoices.frameRates(offered: [30, 60, 90, 120]) == [30, 60, 120], "a test build's Mac with 90 is offered the three both know")
check([30, 60, 90, 120].filter(SettingsChoices.maxFPS.contains) == [30, 60, 120], "and its device offers a Mac with 80 those three")
check([90, 80, 30, 75, 120, 0].map(SettingsChoices.today) == [80, 80, 30, 75, 120, 0], "a 90 kept by a test build is 80; no other changes")
// What a device's own screen shows evenly.
check(SettingsChoices.even(SettingsChoices.maxFPS, screen: 120, phone: true) == [30, 40, 60, 80, 120] && SettingsChoices.even(SettingsChoices.maxFPS, screen: 120, phone: false) == [30, 40, 60, 120], "a ProMotion iPhone's row has 80, an iPad Pro's not")
check(SettingsChoices.even(SettingsChoices.maxFPS, screen: 60, phone: true) == [30, 60] && SettingsChoices.even(SettingsChoices.maxFPS, screen: 60, phone: false) == [30, 60], "an iPad mini's and a 60 Hz iPhone's 30 and 60")
check(SettingsChoices.even(SettingsChoices.maxFPS, screen: nil, phone: true) == [30, 40, 60, 80, 120] && SettingsChoices.even(SettingsChoices.maxFPS, screen: 100, phone: false) == [30, 60], "a screen not known counts as ProMotion's")
check(SettingsChoices.even(SettingsChoices.frameRates(offered: nil), screen: 120, phone: true) == [60, 120], "an older Mac's two")
check(SettingsChoices.frameRates(offered: []) == [], "a Mac that takes none from a device is offered none")
// 2026-12-28: Very Low. Kind 16's `qualities`, the bitrates a Mac takes from a device; a device offers those it knows of them, and with
// none said the seven every Mac took, so an older Mac, which refuses 1500000, is never asked for it.
var qualityState = ratesState
qualityState.qualities = SettingsChoices.bitrate
check(json(qualityState).contains(#""qualities":[1500000,4000000,8000000,15000000,25000000,40000000,80000000,150000000]"#), "kind 16 says the Mac takes Very Low: \(json(qualityState))")
check(Wire.decode(HostSettingsState.self, from: Wire.encode(qualityState)) == qualityState, "…and round-trips whole")
check(!json(ratesState).contains("qualities"), "a Mac that says nothing: no key (every Mac before)")
let beforeVeryLow = [4_000_000, 8_000_000, 15_000_000, 25_000_000, 40_000_000, 80_000_000, 150_000_000]
check(SettingsChoices.qualities(offered: nil).map(\.rawValue) == beforeVeryLow, "a Mac that says nothing is offered the seven, never Very Low")
check(SettingsChoices.qualities(offered: SettingsChoices.bitrate) == QualityPreset.allCases, "a Mac that takes it is offered all eight")
check(SettingsChoices.qualities(offered: [300_000, 15_000_000, 1_500_000, 4_000_000]) == [.veryLow, .low, .balanced], "a later Mac's own: only those this device knows, ascending")
check(SettingsChoices.qualities(offered: []) == [], "a Mac that takes none is offered none")
// An older device with a Mac at Very Low, chosen from another device: it reads the state, the running stream and the link's report as
// plain numbers, finds nothing suggested, and offers its own seven.
var veryLowState = qualityState
veryLowState.settings.bitrate = 1_500_000
veryLowState.stream = RunningStream(width: 1440, height: 900, fps: 30, mbps: 1, onVirtualDisplay: false)
veryLowState.stream?.kbps = 750
veryLowState.link = LinkReport(state: LinkReport.behind, withheldPerSecond: 20, bitrate: 4_000_000, carriedKbps: 900)
veryLowState.link?.belowLow = 1_500_000
let heardVeryLow = Wire.decode(OldState.self, from: Wire.encode(veryLowState))
check(heardVeryLow?.settings.bitrate == 1_500_000, "the first public build's device reads it")
struct LinkBefore: Decodable, Equatable { var state: String; var withheldPerSecond: Int; var bitrate: Int; var carriedKbps: Int?; var suggestedBitrate: Int?; var suggestedCaptureScale: Double? }
struct RunningBefore: Decodable, Equatable { var width: Int; var height: Int; var fps: Int; var mbps: Int; var onVirtualDisplay: Bool }
struct StateBeforeVeryLow: Decodable, Equatable { var link: LinkBefore?; var stream: RunningBefore? }
check(Wire.decode(StateBeforeVeryLow.self, from: Wire.encode(veryLowState))
      == StateBeforeVeryLow(link: LinkBefore(state: "behind", withheldPerSecond: 20, bitrate: 4_000_000, carriedKbps: 900, suggestedBitrate: nil, suggestedCaptureScale: nil),
                            stream: RunningBefore(width: 1440, height: 900, fps: 30, mbps: 1, onVirtualDisplay: false)),
      "a device before Very Low finds nothing suggested at Low, as ever, and a whole figure of megabits")
let roomy = Viewport(width: 1376, height: 950, scale: nil, fps: 120, room: ViewportRoom(width: 1376, height: 1032))
check(json(roomy) == #"{"fps":120,"height":950,"room":{"height":1032,"width":1376},"width":1376}"#, "kind 9 with the room: \(json(roomy))")
check(Wire.decode(Viewport.self, from: Wire.encode(roomy)) == roomy, "…round-trips")
check(!json(Viewport(width: 1376, height: 950, scale: nil, fps: 120)).contains("room"), "no room, no key (every device before 2b)")
struct ViewportOf062: Decodable, Equatable { var width: Double; var height: Double; var scale: Double?; var localCursor: Bool?; var fps: Int? }
check(Wire.decode(ViewportOf062.self, from: Wire.encode(roomy)) == ViewportOf062(width: 1376, height: 950, scale: nil, localCursor: nil, fps: 120),
      "a 0.6.2 host reads the viewport and skips the room")
check(Wire.decode(Viewport.self, from: Data(#"{"width":1133,"height":744,"fps":60}"#.utf8)).map { $0.room == nil && $0.width == 1133 } == true,
      "a 0.6.2 device's viewport: no room")
// 2026-11-25: kind 9's `screen` (the screen the picture is on: its pixels, its pixels a point, an iPhone's or not), so a
// Mac makes an iPhone's Virtual Desktop pixel for pixel. Left out when nil; skipped by a 0.6.2 host and by a host of
// this branch before it (the `…Run5` type: the viewport with its room, as 2026-11-24 read it).
let screened = Viewport(width: 393, height: 793, scale: nil, fps: 120, room: ViewportRoom(width: 393, height: 793),
                        screen: ViewportScreen(pixelWidth: 1179, pixelHeight: 2556, scale: 3, phone: true))
check(json(screened) == #"{"fps":120,"height":793,"room":{"height":793,"width":393},"screen":{"phone":true,"pixelHeight":2556,"pixelWidth":1179,"scale":3},"width":393}"#,
      "kind 9 with the screen: \(json(screened))")
check(Wire.decode(Viewport.self, from: Wire.encode(screened)) == screened, "…round-trips")
check(!json(roomy).contains("screen"), "no screen, no key (every device before 2026-11-25)")
struct ViewportRun5: Decodable, Equatable { var width: Double; var height: Double; var scale: Double?; var localCursor: Bool?; var fps: Int?; var room: ViewportRoom? }
check(Wire.decode(ViewportOf062.self, from: Wire.encode(screened)) == ViewportOf062(width: 393, height: 793, scale: nil, localCursor: nil, fps: 120),
      "a 0.6.2 host reads the viewport and skips the screen")
check(Wire.decode(ViewportRun5.self, from: Wire.encode(screened))
      == ViewportRun5(width: 393, height: 793, scale: nil, localCursor: nil, fps: 120, room: ViewportRoom(width: 393, height: 793)),
      "a host before it reads the viewport and its room, and skips the screen")
check(Wire.decode(Viewport.self, from: Data(#"{"width":1133,"height":744,"fps":60,"room":{"width":1133,"height":744}}"#.utf8))
        .map { $0.screen == nil && $0.room?.width == 1133 } == true, "a device before it: no screen")
check(Wire.decode(Viewport.self, from: Data(#"{"width":393,"height":793,"screen":{"pixelWidth":1179,"pixelHeight":2556,"scale":3}}"#.utf8))
        .map { $0.screen?.phone == nil && $0.screen?.pixelWidth == 1179 } == true, "a screen without `phone` decodes, phone nil (an iPad's)")
// 2026-12-23: the screen's own fastest rate (`hz`), beside the rate asked for (`fps`): a Mac makes the Virtual Desktop at it.
// Left out when nil; an older host's `screen` reads the rest and skips it; an older device's has none.
var fast = screened; fast.fps = 60; fast.screen = ViewportScreen(pixelWidth: 1179, pixelHeight: 2556, scale: 3, phone: true, hz: 120)
check(json(fast) == #"{"fps":60,"height":793,"room":{"height":793,"width":393},"screen":{"hz":120,"phone":true,"pixelHeight":2556,"pixelWidth":1179,"scale":3},"width":393}"#,
      "kind 9's screen with its own rate, a 120 Hz iPhone in Low Power Mode: \(json(fast))")
check(Wire.decode(Viewport.self, from: Wire.encode(fast)) == fast, "…round-trips")
struct ScreenOf080: Decodable, Equatable { var pixelWidth: Int; var pixelHeight: Int; var scale: Double; var phone: Bool? }
struct ViewportOf080: Decodable, Equatable { var width: Double; var fps: Int?; var screen: ScreenOf080? }
check(Wire.decode(ViewportOf080.self, from: Wire.encode(fast))
      == ViewportOf080(width: 393, fps: 60, screen: ScreenOf080(pixelWidth: 1179, pixelHeight: 2556, scale: 3, phone: true)),
      "a host before it reads the screen and skips its rate")
check(Wire.decode(Viewport.self, from: Wire.encode(screened))?.screen.map { $0.hz == nil && $0.phone == true } == true, "a device before it: no rate")

// Fill the Picture (issue #518): kind 16's tenth field and kind 17's, optional both ways and set after the initializers: a
// host without it leaves it out (the device shows no row and never sends it), an older device skips it, and an older host
// reads the change as an empty one.
var filling = withApps
check(filling.fillPicture == nil && !json(filling).contains("fillPicture"), "settings from a host before it carry no fillPicture")
filling.fillPicture = true
check(json(filling).contains(#""fillPicture":true"#) && Wire.decode(StreamSettings.self, from: Wire.encode(filling)) == filling,
      "kind 16's settings carry fillPicture and round-trip")
struct SettingsBeforeFill: Codable, Equatable { var maxFPS: Int; var virtualDisplay: Bool; var virtualDesktopApps: Bool? }
check(Wire.decode(SettingsBeforeFill.self, from: Wire.encode(filling)) == SettingsBeforeFill(maxFPS: 120, virtualDisplay: true, virtualDesktopApps: true),
      "a device from before it reads the settings and skips fillPicture")
var fillOff = HostSettingsChange(token: 7)
check(fillOff.isEmpty, "a change that names nothing is empty")
fillOff.fillPicture = false
check(!fillOff.isEmpty && json(fillOff) == #"{"fillPicture":false,"token":7}"#, "kind 17 with it alone is not empty: \(json(fillOff))")
check(fillOff.applied(to: filling).fillPicture == false && HostSettingsChange(maxFPS: 60).applied(to: filling).fillPicture == true
      && fillOff.applied(to: filling).virtualDisplay == true, "applied(to:) lays fillPicture over the settings, and keeps it when the change has none")
check(Wire.decode(OldChange.self, from: Wire.encode(fillOff)) == OldChange(token: 7), "an older host reads it as an empty change")

// HDR (HDR.swift): the hello's `hdr`, kind 16's `settings.hdr` and `hdr`, kind 17's `hdr`: optional all, left out by
// a side without them, skipped by an older one.
var light = filling
check(light.hdr == nil && !json(light).contains("hdr"), "settings from a Mac that can't stream HDR carry none")
light.hdr = "pq"
check(json(light).contains(#""hdr":"pq""#) && Wire.decode(StreamSettings.self, from: Wire.encode(light)) == light, "kind 16's settings carry hdr and round-trip")
check(Wire.decode(SettingsBeforeFill.self, from: Wire.encode(light)) == SettingsBeforeFill(maxFPS: 120, virtualDisplay: true, virtualDesktopApps: true),
      "a device from before it reads the settings and skips hdr")
var toHLG = HostSettingsChange(token: 8)
toHLG.hdr = "hlg"
check(toHLG.applied(to: light).hdr == "hlg" && HostSettingsChange(maxFPS: 60).applied(to: light).hdr == "pq", "applied(to:) lays hdr over the settings, and keeps it when the change has none")
check(!toHLG.isEmpty && json(toHLG) == #"{"hdr":"hlg","token":8}"#, "kind 17 with it alone is not empty: \(json(toHLG))")
check(Wire.decode(OldChange.self, from: Wire.encode(toHLG)) == OldChange(token: 8), "an older host reads it as an empty change")
check(json(HDRState(choices: ["off", "pq"])) == #"{"choices":["off","pq"]}"# && Wire.decode(HDRState.self, from: Data(#"{"running":"pq"}"#.utf8))?.choices == nil,
      "the choices a Mac offers, as words; none said by a test build of 2026-12-23")
check(json(HDRState(running: "pq")) == #"{"running":"pq"}"# && json(HDRState(running: "hlg", without: "iPad mini", keepsUpAt: 90)) == #"{"keepsUpAt":90,"running":"hlg","without":"iPad mini"}"#,
      "kind 16's hdr under its wire names")
check(HDRState(running: "later").runs == .off && HDRState(running: "hlg").runs == .hlg, "a curve this device does not know reads as none")
var plainHello = Hello(appVersion: "1.0")
check(!json(plainHello).contains("hdr") && !HDRWire.deviceTakes(plainHello.hdr), "a hello without it: no 10-bit picture")
plainHello.hdr = HDRWire.generation
check(json(plainHello).contains(#""hdr":1"#) && HDRWire.deviceTakes(Wire.decode(Hello.self, from: Wire.encode(plainHello))?.hdr) && HDRWire.deviceTakes(2) && !HDRWire.deviceTakes(0),
      "a hello with it, and a later generation: a 10-bit picture")

// A window in the Mac's own full screen (issues #422, #457): the window list says so of it, true or nothing, set after the
// initializer. Additive: an older host's window decodes with it nil and an older device's reader skips it. And what a
// device makes of it: the green light's words and picture, and VoiceOver's.
let ordinary = WindowInfo(id: 7, title: "Budget", appName: "Numbers", bundleID: "com.apple.iWork.Numbers", width: 1512, height: 949)
var inFullScreen = ordinary
inFullScreen.fullScreen = true
check(json(inFullScreen).contains(#""fullScreen":true"#) && Wire.decode(WindowInfo.self, from: Wire.encode(inFullScreen)) == inFullScreen,
      "a window in the Mac's full screen says so and round-trips: \(json(inFullScreen))")
check(ordinary.fullScreen == nil && !json(ordinary).contains("fullScreen") && ordinary != inFullScreen, "any other window's leaves the key out, and the two differ, so a list that changes only by it goes out")
struct WindowBefore: Codable, Equatable { var id: UInt32; var title: String; var appName: String; var bundleID: String; var width: Int; var height: Int }
let before = WindowBefore(id: 7, title: "Budget", appName: "Numbers", bundleID: "com.apple.iWork.Numbers", width: 1512, height: 949)
check(Wire.decode(WindowBefore.self, from: Wire.encode(inFullScreen)) == before, "a device from before it reads the window and skips it")
check(Wire.decode(WindowInfo.self, from: Wire.encode(before)) == ordinary, "an older Mac's window decodes, fullScreen nil")
check(FullScreenLight.label(ordinary) == "Full Screen" && FullScreenLight.label(inFullScreen) == "Exit Full Screen", "the green light's words, as macOS's")
check(FullScreenLight.symbol(ordinary) == "arrow.up.left.and.arrow.down.right" && FullScreenLight.symbol(inFullScreen) == "arrow.down.right.and.arrow.up.left",
      "its arrows out, and in")
check(FullScreenLight.action(ordinary) == "Full screen" && FullScreenLight.action(inFullScreen) == "Exit full screen", "VoiceOver's action")
check(FullScreenLight.spoken(ordinary, active: false) == "Numbers window: Budget" && FullScreenLight.spoken(ordinary, active: true) == "Numbers window: Budget, showing now"
      && FullScreenLight.spoken(inFullScreen, active: true) == "Numbers window: Budget, in full screen, showing now", "VoiceOver's words for the thumbnail")

// A window minimized to the Mac's Dock (Noah, 2026-12-23): listed still, `minimized` true or nothing, additive as
// `fullScreen`; and what a device makes of it: VoiceOver's words, the yellow light, the Apps list's row.
var inDock = ordinary
inDock.minimized = true
check(json(inDock).contains(#""minimized":true"#) && Wire.decode(WindowInfo.self, from: Wire.encode(inDock)) == inDock, "a minimized window says so and round-trips: \(json(inDock))")
check(ordinary.minimized == nil && !json(ordinary).contains("minimized") && ordinary != inDock, "any other window's leaves the key out, and the two differ, so a list that changes only by it goes out")
check(Wire.decode(WindowBefore.self, from: Wire.encode(inDock)) == before && Wire.decode(WindowInfo.self, from: Wire.encode(before))?.minimized == nil,
      "a device from before it reads the window and skips it; an older Mac's window decodes, minimized nil")
check(FullScreenLight.spoken(inDock, active: false) == "Numbers window: Budget, minimized", "VoiceOver says that it is minimized")
check(MinimizedWindow.light(ordinary) == ("Minimize", "minus", "Minimize window") && MinimizedWindow.light(inDock) == ("Bring Back", "plus", "Bring back from the Dock")
      && MinimizedWindow.symbol == "dock.arrow.down.rectangle", "the yellow light minimizes, and brings one in the Dock back")
func windowsOf(_ minimized: [Bool]) -> [WindowInfo] {
    minimized.enumerated().map { i, m in var w = WindowInfo(id: UInt32(i + 1), title: "", appName: "Notes", bundleID: "n", width: 800, height: 600); if m { w.minimized = true }; return w }
}
check([[false], [false, false], [true, false], [true], [true, true]].map { MinimizedWindow.count(windowsOf($0)) } == ["1 window", "2 windows", "2 windows", "Minimized", "2 minimized"]
      && MinimizedWindow.count([]) == "0 windows", "the Apps list's words beside an open app")
func nextOf(_ minimized: [Bool], _ streaming: UInt32?) -> UInt32? { MinimizedWindow.next(of: windowsOf(minimized), streaming: streaming)?.id }
check(nextOf([false, false, false], nil) == 1 && nextOf([false, false, false], 1) == 2 && nextOf([false, false, false], 3) == 1 && nextOf([false], 1) == 1 && nextOf([false, false], 9) == 1,
      "an app's row shows its first window, then each in turn, as before")
check(nextOf([true, false, true, false], nil) == 2 && nextOf([true, false, true, false], 2) == 4 && nextOf([true, false, true, false], 4) == 2 && nextOf([true, false], 2) == 2,
      "never one in the Dock while another is not")
check(nextOf([true, true], nil) == 1 && nextOf([true, true], 1) == 2 && nextOf([], nil) == nil, "with none but those: the first of them, and the next")

// The Desktop button goes back from an app in the Mac's full screen (Noah, 2026-12-23): `desktopReturns`, true or nothing.
var returning = named
returning.desktopReturns = true
check(json(returning).contains(#""desktopReturns":true"#) && Wire.decode(WindowList.self, from: Wire.encode(returning))?.desktopReturns == true, "a list says that the button goes back, and it round-trips")
check(named.desktopReturns == nil && !json(named).contains("desktopReturns") && decodedOld != nil && decodedOld?.desktopReturns == nil, "left out otherwise, and nil from an older host")
check(Wire.decode(ReaderOf173.self, from: Wire.encode(returning)).map { $0.desktopDisplays == 2 && $0.desktopDisplay == 1 } == true, "an older device skips it and reads the stops")

// Recording the stream (#284, docs/recording-plan.md): a device's stats say `recording` true while it records,
// and a host that shows it says `recordings` 1 in its window list. Display only, and additive both ways: a
// device that is not recording leaves the key out (never false), a host before it skips the key, a device
// before it sends none, and a reader from before the list's field skips it. No new kind.
let recordingStats = ClientStats(fps: 60, frameAgeMs: 9, rttMs: 7, device: "iPad", frameAgeMaxMs: 20, rttMaxMs: 11,
                                 audioBehindMs: 42, audioLate: 3, recording: true)
check(json(recordingStats).contains(#""recording":true"#) && Wire.decode(ClientStats.self, from: Wire.encode(recordingStats)) == recordingStats,
      "ClientStats carries recording true and round-trips: \(json(recordingStats))")
check(heard.recording == nil && quiet.recording == nil && !json(heard).contains("recording") && !json(quiet).contains("recording"),
      "stats without it (the initializer's) leave the key out")
check(Wire.decode(OldClientStats.self, from: Wire.encode(recordingStats))
      == OldClientStats(fps: 60, frameAgeMs: 9, rttMs: 7, device: "iPad", frameAgeMaxMs: 20, rttMaxMs: 11),
      "a host from before the sound reads the stats and skips recording")
struct StatsBefore: Decodable, Equatable { var fps: Int; var device: String; var audioBehindMs: Int?; var audioLate: Int? }
check(Wire.decode(StatsBefore.self, from: Wire.encode(recordingStats)) == StatsBefore(fps: 60, device: "iPad", audioBehindMs: 42, audioLate: 3),
      "a host from before recording (with the sound's fields) reads them and skips recording")
check(Wire.decode(ClientStats.self, from: Data(#"{"fps":60,"frameAgeMs":9,"rttMs":7,"device":"iPad","audioLate":0}"#.utf8)).map { $0.recording == nil } == true,
      "an older device's stats decode, recording nil")
check(ClientStats(fps: 1, frameAgeMs: 1, rttMs: 1, device: "d", recording: true).recording == true
      && ClientStats(fps: 1, frameAgeMs: 1, rttMs: 1, device: "d", recording: nil).recording == nil,
      "the initializer keeps what it is given")
var records = named
records.recordings = 1
check(json(records).contains(#""recordings":1"#), "a list from a host that shows a device's recording says recordings 1: \(json(records))")
check(!json(named).contains("recordings") && named.recordings == nil && !json(list).contains("recordings") && list.recordings == nil,
      "a list without it (the initializer's) leaves the key out")
check(decodedOld != nil && decodedOld?.recordings == nil, "an older host's list decodes, recordings nil")
check(Wire.decode(WindowList.self, from: Wire.encode(records)).map {
          $0.recordings == 1 && $0.keyRepeat == 1 && $0.desktopDisplays == 2 && $0.clipboard == 2
      } == true, "recordings round-trips beside keyRepeat, the Desktop's stops and the clipboard (generation 2 since #300)")
check(Wire.decode(ReaderBefore.self, from: Wire.encode(records)).map { $0.macName == "Mac mini" && $0.clipboard == 2 } == true,
      "a reader from before it skips recordings")
check(Wire.decode(ReaderOf173.self, from: Wire.encode(records)).map { $0.desktopDisplays == 2 && $0.desktopDisplay == 1 } == true,
      "a reader of 0.6.2's list skips recordings")

// Bring Windows to the Desktop (DesktopPick, 2026-12-15): kind 54 (BringToDesktop), the window list's `desktopPick` and the
// hello's. Additive: an older host's list decodes with it nil (a device then sends no kind 54), an older reader skips the
// key, an older host maps kind 54 to `.unknown` and skips it, and an older host reads the hello without it.
check(StreamMessageKind.bringToDesktop.rawValue == 54 && StreamMessageKind(rawValue: 54) == .bringToDesktop, "kind 54 is bringToDesktop")
check([52, 53].allSatisfy { StreamMessageKind(rawValue: $0) == nil }, "52 and 53 (#486's claims) not this build's (51 is the unlock's, 55 the game controllers')")
var brings = records
brings.desktopPick = DesktopPick.generation
check(DesktopPick.generation == 1 && json(brings).contains(#""desktopPick":1"#) && !json(records).contains("desktopPick"),
      "the list's desktopPick: 1, left out when nil: \(json(brings))")
check(decodedOld != nil && decodedOld?.desktopPick == nil, "an older host's list decodes, desktopPick nil")
check(Wire.decode(WindowList.self, from: Wire.encode(brings)).map { $0.desktopPick == 1 && $0.recordings == 1 && $0.desktopDisplays == 2 } == true,
      "desktopPick round-trips beside recordings and the Desktop's stops")
check(Wire.decode(ReaderBefore.self, from: Wire.encode(brings)).map { $0.macName == "Mac mini" && $0.clipboard == 2 } == true,
      "a reader from before it skips desktopPick")
var picksHello = Hello(appVersion: "0.7.1", files: 1)
picksHello.desktopPick = DesktopPick.generation
check(json(picksHello).contains(#""desktopPick":1"#) && !json(Hello(appVersion: "0.7.1")).contains("desktopPick"), "the hello's desktopPick: additive")
struct HelloBefore: Decodable { var appVersion: String?; var files: Int? }
check(Wire.decode(HelloBefore.self, from: Wire.encode(picksHello)).map { $0.appVersion == "0.7.1" && $0.files == 1 } == true,
      "an older host reads the hello, desktopPick skipped")
check(Wire.decode(Hello.self, from: Data(#"{"appVersion":"0.7.0","files":1}"#.utf8)).map { $0.desktopPick == nil } == true,
      "a 0.7.0 device's hello: desktopPick nil (the host keeps Open Apps on the Virtual Desktop for it)")
// Start on the Virtual Desktop (DesktopDisplays, 2026-12-22): the hello's `desktopStart` (the device's switch, on) and the
// window list's (the host takes it). Additive: each left out when nil, skipped by a reader before it.
var starts = brings
starts.desktopStart = DesktopDisplays.startGeneration
check(DesktopDisplays.startGeneration == 1 && json(starts).contains(#""desktopStart":1"#) && !json(brings).contains("desktopStart"),
      "the list's desktopStart: 1, left out when nil: \(json(starts))")
check(decodedOld != nil && decodedOld?.desktopStart == nil, "an older host's list decodes, desktopStart nil: the switch dimmed, the order as before")
check(Wire.decode(WindowList.self, from: Wire.encode(starts)).map { $0.desktopStart == 1 && $0.desktopPick == 1 && $0.desktopDisplays == 2 } == true,
      "desktopStart round-trips beside desktopPick and the Desktop's stops")
check(Wire.decode(ReaderBefore.self, from: Wire.encode(starts)).map { $0.macName == "Mac mini" && $0.clipboard == 2 } == true,
      "a reader from before it skips desktopStart")
var startsHello = picksHello
startsHello.desktopStart = DesktopDisplays.startGeneration
check(json(startsHello).contains(#""desktopStart":1"#) && !json(picksHello).contains("desktopStart"), "the hello's desktopStart: only with the switch on")
check(Wire.decode(HelloBefore.self, from: Wire.encode(startsHello)).map { $0.appVersion == "0.7.1" && $0.files == 1 } == true,
      "an older host reads the hello, desktopStart skipped (the device starts on the main display)")
check(Wire.decode(Hello.self, from: Wire.encode(startsHello)).map { $0.desktopStart == 1 && $0.desktopPick == 1 } == true
      && Wire.decode(Hello.self, from: Data(#"{"appVersion":"0.7.0"}"#.utf8)).map { $0.desktopStart == nil } == true,
      "the hello's desktopStart round-trips; nil from a device before it")
// The Virtual Desktop by name (DesktopDisplays.ask, 2026-12-27): the window list's `desktopByName` and kind 47 with a payload.
var byName = starts
byName.desktopByName = DesktopDisplays.byNameGeneration
check(json(byName).contains(#""desktopByName":1"#) && !json(starts).contains("desktopByName"), "the list's desktopByName: 1, left out when nil")
check(decodedOld?.desktopByName == nil && Wire.decode(WindowList.self, from: Wire.encode(byName)).map { $0.desktopByName == 1 && $0.desktopStart == 1 } == true,
      "nil from an older host, which is sent no name; it round-trips")
check(Wire.decode(ReaderBefore.self, from: Wire.encode(byName)).map { $0.macName == "Mac mini" } == true, "a reader from before it skips desktopByName")
check(DesktopDisplays.ask(Data()) == .next, "every device so far sends kind 47 empty: the next stop")
let bringWindow = BringToDesktop(window: 812, fill: true), bringApp = BringToDesktop(app: "com.apple.Notes")
check(json(bringWindow) == #"{"fill":true,"window":812}"# && json(bringApp) == #"{"app":"com.apple.Notes"}"#, "kind 54's JSON: \(json(bringWindow)) \(json(bringApp))")
check(Wire.decode(BringToDesktop.self, from: Data(#"{"window":812,"fill":true,"later":2}"#.utf8))?.checked() == bringWindow,
      "kind 54 read with a field from later skipped")
check(BringToDesktop().checked() == nil && BringToDesktop(window: 1, app: "a").checked() == nil && BringToDesktop(app: "").checked() == nil
      && BringToDesktop(app: String(repeating: "a", count: 256)).checked() == nil && BringToDesktop(app: String(repeating: "a", count: 255)).checked() != nil,
      "kind 54 with neither, both, an empty or an over-long app: dropped")
let bringMessage = StreamMessage(kind: .bringToDesktop, timestamp: 1, isKeyframe: false, payload: Wire.encode(bringWindow)).serialized()
check(StreamMessage.parseHeader(bringMessage)?.kind == .bringToDesktop && bringMessage.first == 54, "kind 54's header parses")
var olderHeader = bringMessage
olderHeader[olderHeader.startIndex] = 59     // what an older build sees: a kind it does not know (59 is free)
check(StreamMessage.parseHeader(olderHeader)?.kind == .unknown, "a kind a reader does not know parses as unknown, so it is skipped")

// Text focus is additive; this is Hello immediately before the opt-in field was added.
struct BeforeTextFocusHello: Codable, Equatable {
    var appVersion: String?
    var build: String?
    var `protocol`: Int?
    var device: String?
    var audio: [String]?
    var offConsoleView: Int?
    var files: Int?
}
let beforeFocus = BeforeTextFocusHello(appVersion: "0.7.0", build: "42", protocol: 1,
                                      device: "device", audio: ["aac-eld"], offConsoleView: 1, files: 1)
let withFocus = Hello(appVersion: "0.7.0", build: "42", protocol: 1, device: "device",
                      audio: ["aac-eld"], offConsoleView: 1, files: 1, textFocus: 1)
check(try! JSONDecoder().decode(Hello.self, from: Wire.encode(withFocus)) == withFocus && Wire.decode(Hello.self, from: Wire.encode(withFocus))?.textFocus == 1
      && json(withFocus).contains(#""textFocus":1"#), "Hello.textFocus round trip")
check(try! JSONDecoder().decode(BeforeTextFocusHello.self, from: Wire.encode(withFocus)) == beforeFocus,
      "older Hello skips textFocus, keeps every older field")
check(try! JSONDecoder().decode(Hello.self, from: Wire.encode(beforeFocus)).textFocus == nil, "older hello has nil textFocus")
check(try! JSONDecoder().decode(Hello.self, from: Data("{}".utf8)).textFocus == nil, "thin hello has nil textFocus")
let nilFocusJSON = try! JSONSerialization.jsonObject(with: Wire.encode(Hello())) as! [String: Any]
check(nilFocusJSON["textFocus"] == nil, "nil textFocus omitted")
check(TextFocus.generation == 1 && StreamMessageKind.textFocus.rawValue == 64, "text focus generation 1, kind 64")
for editable in [false, true] { for secure in [false, true] {
    let focus = TextFocus(editable: editable, secure: secure)
    let bytes = Wire.encode(focus)
    let json = try! JSONSerialization.jsonObject(with: bytes) as! [String: Bool]
    check(json == ["editable": editable, "secure": editable && secure], "both focus keys always written, secure implies editable")
    check(try! JSONDecoder().decode(TextFocus.self, from: bytes) == focus, "TextFocus round trip")
} }
check(try! JSONDecoder().decode(TextFocus.self, from: Data(#"{"editable":true}"#.utf8)) == TextFocus(editable: true),
      "missing secure defaults false")
check(try! JSONDecoder().decode(TextFocus.self, from: Data(#"{"editable":false,"secure":true}"#.utf8)) == TextFocus(editable: false),
      "secure without editable normalizes false on read")
// The device's own tap in a field (`tap`, 2026-12-21): additive on #500's two keys.
let tapped = TextFocus(editable: true, secure: true, tap: true)
check(json(tapped) == #"{"editable":true,"secure":true,"tap":true}"# && json(tapped.state) == #"{"editable":true,"secure":true}"#,
      "a tap: its key beside the state's, left out of the state: \(json(tapped)) \(json(tapped.state))")
check(TextFocus(editable: true).tapped == TextFocus(editable: true, tap: true) && TextFocus(editable: true, secure: true).tapped == tapped
      && tapped.state != tapped, "the tap of a state, and the state of a tap")
check(TextFocus(editable: false, tap: true) == TextFocus(editable: false) && json(TextFocus(editable: false, tap: true)) == json(TextFocus(editable: false)),
      "no tap without a field")
check(Wire.decode(TextFocus.self, from: Wire.encode(tapped)) == tapped, "a tap round-trips")
check(Wire.decode(TextFocus.self, from: Data(#"{"editable":true,"secure":false,"tap":false,"later":1}"#.utf8)) == TextFocus(editable: true),
      "a tap said false is none, a later key skipped")
struct FocusOf500: Codable, Equatable { let editable: Bool; let secure: Bool }
check(Wire.decode(FocusOf500.self, from: Wire.encode(tapped)) == FocusOf500(editable: true, secure: true), "a device of pull request #500's own reads a tap as the state")
// The device's switch (TextFocusAsk), as Stats for Nerds' ask: `{}` on, `{"stop":true}` off.
check(json(TextFocusAsk()) == "{}" && json(TextFocusAsk(stop: true)) == #"{"stop":true}"# && json(TextFocusAsk(stop: false)) == "{}", "the ask's two forms")
check(TextFocusAsk.wants(Data("{}".utf8)) == true && TextFocusAsk.wants(Wire.encode(TextFocusAsk(stop: true))) == false, "and what each says")
check(TextFocusAsk.wants(Data(#"{"later":3}"#.utf8)) == true && TextFocusAsk.wants(Data("no".utf8)) == nil && TextFocusAsk.wants(Data()) == nil
      && TextFocusAsk.wants(Data(repeating: 0x20, count: TextFocusAsk.maxPayload + 1)) == nil, "a later key reads as on; what is no ask changes nothing")
func ask(weighing bytes: Int) -> Data { Data("{}".utf8) + Data(repeating: 0x20, count: bytes - 2) }
check(TextFocusAsk.wants(ask(weighing: TextFocusAsk.maxPayload)) == true && TextFocusAsk.wants(ask(weighing: TextFocusAsk.maxPayload + 1)) == nil,
      "an ask of its most is read, a larger one dropped whole")
// The kind of place (`place`, `empty`, 2026-12-27): only to a connection whose ask says `places`.
let placed = TextFocus(editable: true, tap: true, place: TextPlace.text, empty: true)
check(json(placed) == #"{"editable":true,"empty":true,"place":"text","secure":false,"tap":true}"# && Wire.decode(TextFocus.self, from: Wire.encode(placed)) == placed, "the kind's keys: \(json(placed))")
check(json(placed.withoutPlace) == #"{"editable":true,"secure":false,"tap":true}"# && json(placed.state.withoutPlace) == json(TextFocus(editable: true)), "and nothing of them to a connection that did not ask")
check(TextFocus(editable: true, secure: true, place: "text", empty: true) == TextFocus(editable: true, secure: true) && TextFocus(editable: false, place: "code") == TextFocus(editable: false)
      && TextFocus(editable: true, place: "code", empty: true).empty == nil && TextFocus(editable: true, empty: true).empty == nil, "a password field has no kind, nor has no field; only writing is said to be empty")
check(placed.state == TextFocus(editable: true, place: "text", empty: true) && placed.state.tapped == placed, "the state of a tap keeps them")
check([TextPlace.text, TextPlace.search, TextPlace.code, TextPlace.closed] == ["text", "search", "code", "closed"], "the four words, for good")
check(Wire.decode(TextFocus.self, from: Data(#"{"editable":true,"place":"poem","later":1}"#.utf8))?.place == "poem", "a later word is read as it is")
check(Wire.decode(FocusOf500.self, from: Wire.encode(placed)) == FocusOf500(editable: true, secure: false), "a device from before reads the state")
check(json(TextFocusAsk(places: true)) == #"{"places":true}"# && json(TextFocusAsk(places: false)) == "{}" && TextFocusAsk.wants(Wire.encode(TextFocusAsk(places: true))) == true, "the ask for it, which a host from before reads as on")
check(TextFocusAsk.wantsPlaces(Data(#"{"places":true}"#.utf8)) && !TextFocusAsk.wantsPlaces(Data("{}".utf8)) && !TextFocusAsk.wantsPlaces(Data(#"{"stop":true,"places":true}"#.utf8))
      && !TextFocusAsk.wantsPlaces(Data("no".utf8)) && !TextFocusAsk.wantsPlaces(Data(#"{"places":true}"#.utf8) + Data(repeating: 0x20, count: TextFocusAsk.maxPayload)), "asked for by that alone, never with a stop")
check(TextFocus.placesGeneration == 2 && TextFocus.hostSaysPlaces(2) && TextFocus.hostSaysPlaces(3) && !TextFocus.hostSaysPlaces(1) && !TextFocus.hostSaysPlaces(nil) && TextFocus.hostSays(TextFocus.placesGeneration), "a host that says it says 2, which a device from before reads as 1")
// The window list's `textFocus`: a device sends kind 64, and offers its switch, only where a host says it.
var says = WindowList(macName: "Mac mini", windows: [], active: .none)
check(!json(says).contains("textFocus") && !TextFocus.hostSays(says.textFocus), "a list without it says nothing")
says.textFocus = TextFocus.generation
check(json(says).contains(#""textFocus":1"#) && Wire.decode(WindowList.self, from: Wire.encode(says))?.textFocus == 1 && TextFocus.hostSays(1) && TextFocus.hostSays(2)
      && !TextFocus.hostSays(0) && !TextFocus.hostSays(nil), "the list's textFocus: 1, round-tripped, a later one too")
check(decodedOld != nil && decodedOld?.textFocus == nil, "an older host's list has none")
check(Wire.decode(ReaderBefore.self, from: Wire.encode(says))?.macName == "Mac mini", "an older reader skips it")

// The apps' dates (kind 63, AppDates; the Apps list's sorts by date): additive, only where a host's list says it.
check(StreamMessageKind(rawValue: 63) == .appDates && StreamMessageKind.appDates.rawValue == 63, "kind 63 is the apps' dates")
var dated = WindowList(macName: "Mac mini", windows: [], active: .none)
check(!json(dated).contains("appDates") && !AppDates.hostTakes(dated.appDates), "a list without it says nothing")
dated.appDates = AppDates.generation
check(json(dated).contains(#""appDates":1"#) && Wire.decode(WindowList.self, from: Wire.encode(dated))?.appDates == 1, "the list's appDates: 1, round-tripped")
check(decodedOld != nil && decodedOld?.appDates == nil && Wire.decode(ReaderBefore.self, from: Wire.encode(dated))?.macName == "Mac mini",
      "an older host's list has none, an older reader skips it")
check(json(AppDatesAsk(of: "used")) == #"{"of":"used"}"# && json(AppDates(of: "updated", dates: ["a": 5], system: ["b"])) == #"{"dates":{"a":5},"of":"updated","system":["b"]}"#
      && json(AppDates(of: "used", dates: [:])) == #"{"dates":{},"of":"used"}"#, "the ask's and the answer's keys")
// The post-quantum identity (kind 66, QuantumIdentity.swift): said in the hello and the list, sent only to a side that says 1.
check(StreamMessageKind.identityProof.rawValue == 66 && QuantumIdentity.generation == 1, "the identity's proof: kind 66, generation 1")
check(!QuantumIdentity.takes(nil) && !QuantumIdentity.takes(0) && QuantumIdentity.takes(1) && QuantumIdentity.takes(2), "none from before, 0 from a system without ML-DSA, 1 and later take it")
var proves = Hello(appVersion: "0.8.0")
check(!json(proves).contains("pqIdentity"), "a hello without it says nothing")
proves.pqIdentity = 0
check(json(proves).contains(#""pqIdentity":0"#), "an older system says 0")
proves.pqIdentity = QuantumIdentity.generation
check(json(proves).contains(#""pqIdentity":1"#) && Wire.decode(Hello.self, from: Wire.encode(proves))?.pqIdentity == 1, "the hello's pqIdentity: 1, round-tripped")
check(Wire.decode(Hello.self, from: Data(#"{"appVersion":"1.0"}"#.utf8))?.pqIdentity == nil, "an older device's hello has none")
var provingList = WindowList(macName: "Mac mini", windows: [], active: .none)
check(!json(provingList).contains("pqIdentity"), "a list without it says nothing")
provingList.pqIdentity = 1
check(json(provingList).contains(#""pqIdentity":1"#) && Wire.decode(WindowList.self, from: Wire.encode(provingList))?.pqIdentity == 1
      && Wire.decode(ReaderBefore.self, from: Wire.encode(provingList))?.macName == "Mac mini", "the list's: round-tripped, and an older reader skips it")
check(json(IdentityProof(v: 1, alg: "ML-DSA-65", key: "K", sig: "S")) == #"{"alg":"ML-DSA-65","key":"K","sig":"S","v":1}"#, "the proof's keys")
check(QuantumIdentity.exporterLabel == "EXPORTER-sill-pq-identity-v1" && QuantumIdentity.exporterBytes == 32
      && QuantumIdentity.message(role: .mac, exporter: Data(repeating: 1, count: 32), own: Data(repeating: 2, count: 32), peer: Data(repeating: 3, count: 32))?.count == 118,
      "what is signed never changes: the label, the lengths")
// What a device takes of the stream (kind 65, DeviceTakes): whole each time, `{}` everything.
check(DeviceTakes.generation == 1 && StreamMessageKind.deviceTakes.rawValue == 65, "device takes generation 1, kind 65")
check(json(DeviceTakes()) == "{}" && json(DeviceTakes(sound: false)) == #"{"sound":false}"# && json(DeviceTakes(picture: false)) == #"{"picture":false}"#
      && json(DeviceTakes(picture: false, sound: false)) == #"{"picture":false,"sound":false}"#, "its four forms: \(json(DeviceTakes(sound: false)))")
for picture in [false, true] { for sound in [false, true] {
    let takes = DeviceTakes(picture: picture, sound: sound)
    check(DeviceTakes.read(Wire.encode(takes)) == takes && takes.takesPicture == picture && takes.takesSound == sound, "round trip, picture \(picture), sound \(sound)")
} }
check(DeviceTakes.read(Data(#"{"picture":true,"later":2}"#.utf8)) == .everything, "true and a later key read as everything")
check(DeviceTakes.read(Data("no".utf8)) == nil && DeviceTakes.read(Data()) == nil && DeviceTakes.read(Data(#"{"sound":"no"}"#.utf8)) == nil, "what is none changes nothing")
check(DeviceTakes.read(ask(weighing: DeviceTakes.maxPayload)) == .everything && DeviceTakes.read(ask(weighing: DeviceTakes.maxPayload + 1)) == nil,
      "one of its most is read, a larger one dropped whole")
// The keys the Mac does itself (kind 67, MacKeys; tests/checks/mac-keys has the rest): additive, only where a host's list names them.
check(StreamMessageKind(rawValue: 67) == .macKey && StreamMessageKind.macKey.rawValue == 67, "kind 67 is the keys the Mac does itself")
var keyed = WindowList(macName: "Mac mini", windows: [], active: .none)
check(!json(keyed).contains("macKeys") && !MacKey.allCases.contains { $0.offered(by: keyed.macKeys) }, "a list without them says nothing")
keyed.macKeys = ["shortcut"]
check(json(keyed).contains(#""macKeys":["shortcut"]"#) && Wire.decode(WindowList.self, from: Wire.encode(keyed))?.macKeys == ["shortcut"], "the list's macKeys, round-tripped")
check(decodedOld != nil && decodedOld?.macKeys == nil && Wire.decode(ReaderBefore.self, from: Wire.encode(keyed))?.macName == "Mac mini",
      "an older host's list names none, an older reader skips them")
var reads = WindowList(macName: "Mac mini", windows: [], active: .none)
check(!json(reads).contains("deviceTakes") && !DeviceTakes.hostSays(reads.deviceTakes), "a list without it says nothing")
reads.deviceTakes = DeviceTakes.generation
check(json(reads).contains(#""deviceTakes":1"#) && Wire.decode(WindowList.self, from: Wire.encode(reads))?.deviceTakes == 1, "the list's deviceTakes round trip")
check(decodedOld != nil && decodedOld?.deviceTakes == nil && Wire.decode(ReaderBefore.self, from: Wire.encode(reads))?.macName == "Mac mini", "none in an older list; an older reader skips it")
let quietOne = DeviceTakes(sound: false)
check(DeviceTakes.next(hostSays: 1, said: .everything, now: quietOne) == quietOne && DeviceTakes.next(hostSays: 2, said: quietOne, now: .everything) == .everything,
      "a change is told, to a later host too")
check(DeviceTakes.next(hostSays: 1, said: quietOne, now: quietOne) == nil && DeviceTakes.next(hostSays: nil, said: .everything, now: quietOne) == nil
      && DeviceTakes.next(hostSays: 0, said: .everything, now: quietOne) == nil, "the same is not said again, and nothing to an older host")
check(DeviceTakes.now(muted: false, recording: false, left: false) == .everything && DeviceTakes.now(muted: true, recording: false, left: false) == quietOne
      && DeviceTakes.now(muted: true, recording: true, left: false) == .everything && DeviceTakes.now(muted: false, recording: true, left: false) == .everything,
      "a muted device takes no sound, unless it records")
check([false, true].allSatisfy { m in [false, true].allSatisfy { DeviceTakes.now(muted: m, recording: $0, left: true) == DeviceTakes(picture: false, sound: false) } },
      "once its person has left Sill it takes nothing")
check([false, true].allSatisfy { r in DeviceTakes.now(muted: false, recording: r, left: true, inCall: true) == DeviceTakes(picture: false, sound: true)
          && DeviceTakes.now(muted: true, recording: r, left: true, inCall: true) == DeviceTakes(picture: false, sound: false) },
      "but in a call that goes on through its microphone the sound, not muted, and no picture")
check(DeviceTakes.now(muted: false, recording: false, left: false, inCall: true) == .everything && DeviceTakes.now(muted: true, recording: false, left: false, inCall: true) == quietOne
      && DeviceTakes.now(muted: true, recording: true, left: false, inCall: true) == .everything, "in front a call changes nothing")
// A sound that wakes a device's output (AudioRest): the hello's `soundRests`.
var rests = Hello(appVersion: "0.7.1")
check(!json(rests).contains("soundRests") && AudioRest.generation == 1, "a hello without it says nothing")
rests.soundRests = AudioRest.generation
check(json(rests).contains(#""soundRests":1"#) && Wire.decode(Hello.self, from: Wire.encode(rests))?.soundRests == 1, "the hello's soundRests round trip")
check(Wire.decode(BeforeTextFocusHello.self, from: Wire.encode(rests))?.appVersion == "0.7.1" && Wire.decode(Hello.self, from: Wire.encode(beforeFocus))?.soundRests == nil,
      "an older host skips it, an older device says none")

// The app icon a device shows (issue #495): `appIcon` in its hello, and again in each second's stats. A string, so a later
// icon's name reads; additive both ways: a device before it says none, a host before it skips the key.
var iconHello = Hello(appVersion: "0.7.1", device: "iPad (iPad14,1)", files: 1)
check(!json(iconHello).contains("appIcon"), "a hello without an icon carries no key")
iconHello.appIcon = "retroSunshine"
check(json(iconHello).contains(#""appIcon":"retroSunshine""#) && Wire.decode(Hello.self, from: Wire.encode(iconHello)) == iconHello,
      "the hello carries appIcon and round-trips: \(json(iconHello))")
check(Wire.decode(Hello.self, from: Data(#"{"appVersion":"0.7.0","files":1}"#.utf8)).map { $0.appIcon == nil } == true,
      "an older device's hello decodes, appIcon nil")
struct HelloBeforeIcon: Codable, Equatable { var appVersion: String?; var device: String?; var files: Int? }
check(Wire.decode(HelloBeforeIcon.self, from: Wire.encode(iconHello)) == HelloBeforeIcon(appVersion: "0.7.1", device: "iPad (iPad14,1)", files: 1),
      "a host from before it reads the hello and skips appIcon")
var iconStats = ClientStats(fps: 60, frameAgeMs: 9, rttMs: 7, device: "iPad")
check(!json(iconStats).contains("appIcon"), "stats without an icon carry no key")
iconStats.appIcon = "original"
check(json(iconStats).contains(#""appIcon":"original""#) && Wire.decode(ClientStats.self, from: Wire.encode(iconStats)) == iconStats,
      "the stats carry appIcon and round-trip: \(json(iconStats))")
check(Wire.decode(OldClientStats.self, from: Wire.encode(iconStats)) != nil
      && Wire.decode(StatsBefore.self, from: Wire.encode(iconStats)) == StatsBefore(fps: 60, device: "iPad", audioBehindMs: nil, audioLate: nil),
      "hosts from before it read the stats and skip appIcon")

// Larger icons for a device's widgets (2026-12-25): `sharpIcons` in a second's stats, left out in every other.
var sharpStats = ClientStats(fps: 60, frameAgeMs: 9, rttMs: 7, device: "iPhone")
check(!json(sharpStats).contains("sharpIcons"), "stats that ask for no icon carry no key")
sharpStats.sharpIcons = ["com.apple.Safari"]
check(json(sharpStats).contains(#""sharpIcons":["com.apple.Safari"]"#) && Wire.decode(ClientStats.self, from: Wire.encode(sharpStats)) == sharpStats, "the stats' sharpIcons round trip")
check(Wire.decode(StatsBefore.self, from: Wire.encode(sharpStats)) != nil, "a host from before it skips the key")

// For H4: what cb0ec55's StreamProtocol must read.
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : nil
if let out {
    let payloads: [String: String] = [
        "goodbyeUpdate": String(decoding: Wire.encode(update), as: UTF8.self),
        "goodbyeLater": later,
        "windowList": String(decoding: Wire.encode(list), as: UTF8.self),
        "helloMessage": helloMessage.base64EncodedString(),
        "gestureMessage": gestureMessage.base64EncodedString(),
        "windowListGestures": String(decoding: Wire.encode(takes), as: UTF8.self),
        "windowListClipboard": String(decoding: Wire.encode(shares), as: UTF8.self),
        "windowListKeyRepeat": String(decoding: Wire.encode(repeats), as: UTF8.self),
        "clipboardMessage": clipboardMessage.base64EncodedString(),
        "penMessage": penMessage.base64EncodedString(),
        "windowListPencil": String(decoding: Wire.encode(withPencil), as: UTF8.self),
        "windowListDesktopStops": String(decoding: Wire.encode(named), as: UTF8.self),
        "nextDisplayMessage": nextMessage.base64EncodedString(),
        "windowListCamera": String(decoding: Wire.encode(withCam), as: UTF8.self),
        "cameraFrameMessage": camFrameMessage.base64EncodedString(),
        "windowListRecordings": String(decoding: Wire.encode(records), as: UTF8.self),
        "clientStatsRecording": String(decoding: Wire.encode(recordingStats), as: UTF8.self),
    ]
    try! JSONSerialization.data(withJSONObject: payloads, options: [.sortedKeys, .prettyPrinted]).write(to: URL(fileURLWithPath: out))
}
print("\(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
