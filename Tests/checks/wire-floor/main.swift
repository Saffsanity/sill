import Foundation

// What the first public build (floor.swift: Sill 0.3.0's own readers) does with everything this build can say, and what this
// build does with what that one says. The samples come from the wire's registry (Tests/checks/wire-registry/check.py
// --samples, run by run.sh): each message 0.3.0 had, once with EVERY registered field set and once with 0.3.0's alone. So a
// field added tomorrow is in tomorrow's sample without a line here, and a field that an older peer cannot skip, a required
// one, a retyped one or a case it cannot decode fails here by itself.
//   swiftc -O Sources/StreamProtocol/*.swift Tests/checks/wire-floor/floor.swift Tests/checks/wire-floor/main.swift -o check
var failures = 0
var checks = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String) {
    checks += 1
    if !ok { failures += 1; print("FAIL: \(what())") }
}

guard let path = CommandLine.arguments.dropFirst().first, let file = FileManager.default.contents(atPath: path),
      let root = try? JSONSerialization.jsonObject(with: file) as? [String: Any],
      let types = root["types"] as? [String: [String: Any]], let cases = root["cases"] as? [String: [String: [String: String]]] else {
    print("wire-floor: no samples (run.sh makes them with Tests/checks/wire-registry/check.py --samples)")
    exit(2)
}
func bytes(_ any: Any) -> Data { (try? JSONSerialization.data(withJSONObject: any, options: [.sortedKeys])) ?? Data() }
func same(_ a: Data, _ b: Any) -> Bool {
    guard let x = try? JSONSerialization.jsonObject(with: a) as? NSDictionary, let y = b as? NSDictionary else { return false }
    return x.isEqual(y)
}

/// The optional stored properties of `value` that are nil, by their paths, at any depth; `only`: the names to look at in
/// the value itself (the registry's fields of it, so a property that is no part of the wire is not asked for).
func unset(_ value: Any, _ path: String, only: Set<String>? = nil) -> [String] {
    let m = Mirror(reflecting: value)
    switch m.displayStyle {
    case .optional: return m.children.first.map { unset($0.value, path) } ?? [path]
    case .struct: return m.children.flatMap { c in only.map { !$0.contains(c.label ?? "") } ?? false ? [] : unset(c.value, path + "." + (c.label ?? "?")) }
    case .collection: return m.children.first.map { unset($0.value, path + "[0]") } ?? []
    default: return []
    }
}

/// One message 0.3.0 had: `New` is this build's type, `Old` the first public build's.
func message<New: Codable, Old: Codable & Equatable>(_ name: String, _ new: New.Type, _ old: Old.Type) {
    guard let t = types[name], let full = t["full"], let floor = t["floor"] else {
        check(false, "\(name): the registry has no line of it, so there is no sample"); return
    }
    // 1. Everything registered, set at once, read by this build: the registry's types are the source's, and nothing is unset.
    guard let whole = try? JSONDecoder().decode(New.self, from: bytes(full)) else {
        check(false, "\(name): this build does not read a \(name) with every registered field set: a registered type is not the decoder's"); return
    }
    let missing = unset(whole, name, only: Set((t["fields"] as? [String]) ?? []))
    check(missing.isEmpty, "\(name): with every registered field set, \(missing.joined(separator: ", ")) stayed unset: the sample maker does not reach it (wire-registry/check.py)")
    // 2. …written by this build and read by the first public build: exactly what it reads of a message of its own time.
    let sent = (try? JSONEncoder().encode(whole)) ?? Data()
    let own = try? JSONDecoder().decode(Old.self, from: bytes(floor))
    let read = try? JSONDecoder().decode(Old.self, from: sent)
    check(own != nil, "\(name): the first public build's reader does not read a \(name) of its own time: floor.swift, or the registry's 0.3.0 lines, are off")
    check(read != nil, "\(name): the first public build cannot read this build's \(name) with every field set, and drops the whole message")
    check(read == own, "\(name): the first public build reads something else in this build's \(name) than in one of its own time: a field of 0.3.0 changed its type or its meaning")
    // 3. A message of the first public build, read by this build: every later field left out, and written back as it came.
    guard let early = try? JSONDecoder().decode(New.self, from: bytes(floor)) else {
        check(false, "\(name): this build cannot read the first public build's \(name): a later field is required"); return
    }
    check(same((try? JSONEncoder().encode(early)) ?? Data(), floor), "\(name): this build writes the first public build's \(name) back with something added: a later field has a value where the peer said none")
}

message("Hello", Hello.self, Floor.Hello.self)
message("WindowList", WindowList.self, Floor.WindowList.self)
message("AppInfo", AppInfo.self, Floor.AppInfo.self)
message("LaunchApp", LaunchApp.self, Floor.LaunchApp.self)
message("WindowCommand", WindowCommand.self, Floor.WindowCommand.self)
message("Viewport", Viewport.self, Floor.Viewport.self)
message("ClientStats", ClientStats.self, Floor.ClientStats.self)
message("HostSettingsState", HostSettingsState.self, Floor.HostSettingsState.self)
message("HostSettingsChange", HostSettingsChange.self, Floor.HostSettingsChange.self)
message("MacInfo", MacInfo.self, Floor.MacInfo.self)
message("SignedMacInfo", SignedMacInfo.self, Floor.SignedMacInfo.self)
message("PairRequest", PairRequest.self, Floor.PairRequest.self)
message("PairResult", PairResult.self, Floor.PairResult.self)
message("Goodbye", Goodbye.self, Floor.Goodbye.self)

// The enums 0.3.0 decoded. A case it has must still read there as it did; a later one cannot, so its line in the registry
// names the field a peer says before it is sent one ("gated: "), or the older reader skips it and the line says so.
func registered(_ enumName: String) -> [String: [String: String]] { cases[enumName] ?? [:] }
func gated(_ enumName: String, _ c: String) -> Bool { registered(enumName)[c]?["older"]?.hasPrefix("gated: ") ?? false }

let events: [String: InputEvent] = [
    "pointer": .pointer(.move, x: 1, y: 2), "scroll": .scroll(x: 1, y: 2, dx: 3, dy: 4), "text": .text("a"),
    "scrollGesture": .scrollGesture(.began, x: 1, y: 2, reversed: true), "key": .key(hidUsage: 4, down: true, modifiers: 0),
    "magnify": .magnify(.began, x: 1, y: 2, amount: 0.5), "rotate": .rotate(.began, x: 1, y: 2, degrees: 3),
    "inputSource": .inputSource(language: "de"), "specialKey": .specialKey(name: "missionControl", modifiers: 0),
]
check(!registered("InputEvent").isEmpty, "InputEvent: the registry lists its cases")
for (c, line) in registered("InputEvent").sorted(by: { $0.key < $1.key }) {
    guard let event = events[c] else {
        check(line["since"] == "claimed", "InputEvent.\(c) is registered and has no sample here: add one to `events` in Tests/checks/wire-floor/main.swift")
        continue
    }
    let read = try? JSONDecoder().decode(Floor.InputEvent.self, from: (try? JSONEncoder().encode(event)) ?? Data())
    if line["since"] == "0.3.0" {
        check(read != nil, "InputEvent.\(c): the first public build no longer reads a case it has")
    } else {
        check(read != nil || gated("InputEvent", c), "InputEvent.\(c): the first public build cannot decode it, and its line in the registry names no gate")
    }
}
check(events.keys.allSatisfy { registered("InputEvent")[$0] != nil }, "every sample here is a registered case of InputEvent")
// The first public build's own input, read by this build.
let early: [Floor.InputEvent] = [.pointer(.leftDown, x: 1, y: 2), .scroll(x: 1, y: 2, dx: 3, dy: 4), .text("a"), .scrollGesture(.momentumEnded, x: 1, y: 2),
                                 .key(hidUsage: 4, down: false, modifiers: 1 << 20)]
for e in early {
    let now = try? JSONDecoder().decode(InputEvent.self, from: (try? JSONEncoder().encode(e)) ?? Data())
    check(now != nil, "this build no longer reads the first public build's input \(e)")
}
// Raw-valued enums: every case this build can send is one the first public build knows, or its line names its gate.
for (c, _) in registered("PointerAction") { check(Floor.PointerAction(rawValue: c) != nil || gated("PointerAction", c), "PointerAction.\(c): unknown to the first public build, and no gate") }
for (c, _) in registered("ScrollPhase") { check(Floor.ScrollPhase(rawValue: c) != nil || gated("ScrollPhase", c), "ScrollPhase.\(c): unknown to the first public build, and no gate") }
for (c, _) in registered("WindowCommand.Action") { check(Floor.WindowCommand.Action(rawValue: c) != nil || gated("WindowCommand.Action", c), "WindowCommand.Action.\(c): unknown to the first public build, and no gate") }
for c in ["move", "leftDown", "leftUp", "rightDown", "rightUp"] { check(PointerAction(rawValue: c) != nil, "PointerAction.\(c) is gone") }
for c in ["began", "ended", "momentumBegan", "momentumEnded"] { check(ScrollPhase(rawValue: c) != nil, "ScrollPhase.\(c) is gone") }
// What streams: three cases for good (a window list with a fourth would not decode on any older device).
let sources: [String: StreamSource] = ["none": .none, "window": .window(7), "desktop": .desktop]
for (c, line) in registered("StreamSource") {
    guard let s = sources[c] else { check(line["since"] == "claimed", "StreamSource.\(c) is registered and has no sample here"); continue }
    check((try? JSONDecoder().decode(Floor.StreamSource.self, from: (try? JSONEncoder().encode(s)) ?? Data())) != nil || gated("StreamSource", c),
          "StreamSource.\(c): the first public build cannot decode it: every window list that says it is dropped whole")
}
check(registered("StreamSource").count == 3 || registered("StreamSource").values.allSatisfy { $0["since"] == "0.3.0" || ($0["older"] ?? "").hasPrefix("gated: ") },
      "StreamSource keeps its three cases, or a later one is gated")

print("wire-floor: \(checks) checks, \(failures) failed")
exit(failures == 0 ? 0 : 1)
