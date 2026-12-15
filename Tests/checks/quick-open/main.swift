import Foundation

// Sill's widgets and control: QuickOpen (the link, the shared list), ConnectionLink's `open`, QuickOpenPolicy.
var passes = 0, fails = 0
func check(_ name: String, _ ok: Bool) { if ok { passes += 1; print("ok   \(name)") } else { fails += 1; print("FAIL \(name)") } }

func key(_ seed: UInt8) -> Data { Data((0..<32).map { UInt8(truncatingIfNeeded: Int($0) &* 7 &+ Int(seed)) }) }
func savedMac(_ seed: UInt8, name: String = "Mac mini") -> SavedMac {
    let fp = key(seed)
    return SavedMac(macID: MacID.make(fingerprint: fp), fingerprint: Base64URL.encode(fp), name: name,
                    recognitionKey: Base64URL.encode(key(seed &+ 100)), remotePort: 7455,
                    addresses: [MacAddress(host: "100.64.0.9", port: nil, kind: "vpn", via: "Tailscale")], typedAddresses: nil,
                    infoIssuedAt: 50, bonjourName: nil, lastWorked: nil, pairedAt: Date(timeIntervalSince1970: 1000),
                    method: "qr", lastConnectedAt: nil, lastRoute: nil)
}
let mac = savedMac(1), other = savedMac(2, name: "Studio")
let id = mac.macID

// MARK: - The link

check("a Mac ID has the shape MacID makes", QuickOpen.isMacID(id) && MacID.isWellFormed(id))
check("the Desktop's link is #431's connection link, without open",
      QuickOpen.url(macID: id, open: .desktop)?.absoluteString == "sill://connect?mac=\(id)"
      && QuickOpen.url(macID: id, open: .desktop) == ConnectionLink.url(for: id))
check("the Virtual Desktop's and the last window's links say so",
      QuickOpen.url(macID: id, open: .virtualDesktop)?.absoluteString == "sill://connect?mac=\(id)&open=virtual"
      && QuickOpen.url(macID: id, open: .lastWindow)?.absoluteString == "sill://connect?mac=\(id)&open=last")
check("no link for anything that is not a Mac ID",
      QuickOpen.url(macID: id.lowercased(), open: .desktop) == nil && QuickOpen.url(macID: "", open: .lastWindow) == nil
      && QuickOpen.url(macID: String(id.dropLast()), open: .desktop) == nil && QuickOpen.url(macID: id + "0", open: .desktop) == nil
      && QuickOpen.url(macID: "OOOOOOOOOOOOOOOO", open: .desktop) == nil && QuickOpen.url(macID: "0123456789ABCDE&", open: .desktop) == nil)
check("open: none or unknown is the Desktop, case ignored",
      QuickOpen.Choice.from(nil) == .desktop && QuickOpen.Choice.from("") == .desktop && QuickOpen.Choice.from("window") == .desktop
      && QuickOpen.Choice.from("virtual") == .virtualDesktop && QuickOpen.Choice.from("LAST") == .lastWindow
      && QuickOpen.Choice.from("desktop") == .desktop)
check("each choice's words", QuickOpen.Choice.allCases.map(\.title) == ["Desktop", "Virtual Desktop", "Last Window"])
for choice in QuickOpen.Choice.allCases {
    let parsed = QuickOpen.url(macID: id, open: choice).flatMap(ConnectionLink.parseOpening)
    check("the app reads the widget's \(choice.rawValue) link back", parsed?.link == .macID(id) && parsed?.open == choice
          && QuickOpen.url(macID: id, open: choice).flatMap(ConnectionLink.parse) == .macID(id))
}
func opening(_ suffix: String) -> (link: ConnectionLink, open: QuickOpen.Choice)? {
    URL(string: "sill://connect" + suffix).flatMap(ConnectionLink.parseOpening)
}
check("open may come first", opening("?open=last&mac=\(id)")?.open == .lastWindow && opening("?open=last&mac=\(id)")?.link == .macID(id))
check("open with an address", opening("?address=100.64.0.9&open=virtual")?.open == .virtualDesktop)
check("an unknown open opens the Mac as usual", opening("?mac=\(id)&open=sideways")?.open == .desktop
      && opening("?mac=\(id)&open")?.open == .desktop)
for suffix in ["?open=last", "?mac=\(id)&open=last&open=virtual", "?mac=\(id)&address=100.64.0.9&open=last",
               "?mac=\(id)&mac=\(id)", "?mac=\(id)&other=1", "?mac=\(id)&open=last#x", ""] {
    check("refuse \(suffix.isEmpty ? "no query" : suffix)", opening(suffix) == nil)
}
check("#431's refusals stand", opening("?mac=\(id)&address=mac.example.net") == nil && opening("?mac=123") == nil
      && ConnectionLink.parse(URL(string: "sill://pair?mac=\(id)&open=last")!) == nil)
check("a widget's link selects its saved Mac", ConnectionLink.parseOpening(QuickOpen.url(macID: id, open: .lastWindow)!)?.link.target(in: [other, mac]) == .success(mac))

// MARK: - The shared list: IDs and names only

let shelf = QuickOpen.shelf([(id: mac.macID, name: "Noah’s MacBook Pro"), (id: other.macID, name: "Studio")])
check("the shared list holds each Mac's ID and name, in order", shelf == [QuickOpen.Mac(id: mac.macID, name: "Noah’s MacBook Pro"), QuickOpen.Mac(id: other.macID, name: "Studio")])
let json = QuickOpen.encode(shelf)
let keys = (try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [[String: Any]])?.flatMap { $0.keys } ?? []
check("nothing but id and name is written for the extension", Set(keys) == ["id", "name"] && keys.count == 4)
check("nothing of the pin, the addresses or the recognition key is in it",
      !json.contains(mac.fingerprint) && !json.contains(mac.recognitionKey) && !json.contains("100.64.0.9"))
check("the list reads back", QuickOpen.decode(json) == shelf)
check("unreadable is no Macs", QuickOpen.decode(nil) == [] && QuickOpen.decode("{") == [] && QuickOpen.decode("[{\"id\":1}]") == [])
check("a record whose ID is not a Mac ID is dropped when read",
      QuickOpen.decode("[{\"id\":\"x\",\"name\":\"A\"},{\"id\":\"\(id)\",\"name\":\"B\"}]") == [QuickOpen.Mac(id: id, name: "B")])
check("once each, the first kept", QuickOpen.shelf([(id: id, name: "A"), (id: id, name: "B")]) == [QuickOpen.Mac(id: id, name: "A")])
let many = (0..<40).map { savedMac(UInt8($0)) }
check("at most 16", QuickOpen.shelf(many.map { (id: $0.macID, name: $0.name) }).count == 16 && QuickOpen.cap == 16)
check("names: control characters flattened, trimmed, empty is Mac, cut at 64",
      QuickOpen.cleanName(" Mac\nmini\t ") == "Mac mini" && QuickOpen.cleanName("  ") == "Mac"
      && QuickOpen.cleanName(String(repeating: "x", count: 100)).count == 64 && QuickOpen.cleanName(String(repeating: "x", count: 64)).count == 64)
check("the App Group", QuickOpen.appGroup == "group.me.saffer.sill" && QuickOpen.macsKey == "Sill.widgetMacs")

// MARK: - The rule (QuickOpenPolicy)

func w(_ id: UInt32, _ app: String, _ title: String) -> WindowInfo { WindowInfo(id: id, title: title, appName: app, bundleID: "com.\(app)", width: 800, height: 600) }
let windows = [w(1, "safari", "Apple"), w(2, "xcode", "Sill — StreamClient.swift"), w(3, "xcode", "Sill — QuickOpen.swift"), w(4, "notes", "List")]
typealias P = QuickOpenPolicy
func pending(_ c: QuickOpen.Choice, since: Double = 0) -> P.Pending { P.Pending(macID: id, choice: c, since: since) }
func list(_ active: StreamSource, _ ws: [WindowInfo] = windows, displays: Int? = nil, shown: Int? = nil, virtual: Int? = nil) -> P.List {
    P.List(active: active, windows: ws, displays: displays, shown: shown, virtual: virtual)
}
let lastXcode = P.LastWindow(bundleID: "com.xcode", title: "Sill — QuickOpen.swift")

// Desktop
check("Desktop on a first list where nothing streams: the auto Desktop's, done", P.decide(pending(.desktop), list: list(.none), last: nil, now: 5) == (.none, nil))
check("Desktop where a window streams: asked for, done", P.decide(pending(.desktop), list: list(.window(1)), last: nil, now: 5) == (.select(.desktop), nil))
check("Desktop where it streams: nothing, done", P.decide(pending(.desktop), list: list(.desktop), last: nil, now: 5) == (.none, nil))
// Last Window
check("Last Window: the same app and title", P.decide(pending(.lastWindow), list: list(.none), last: lastXcode, now: 5) == (.select(.window(3)), nil))
check("Last Window already streaming: nothing", P.decide(pending(.lastWindow), list: list(.window(3)), last: lastXcode, now: 5) == (.none, nil))
check("Last Window whose title changed: that app's first window",
      P.decide(pending(.lastWindow), list: list(.desktop), last: P.LastWindow(bundleID: "com.xcode", title: "Sill — edited"), now: 5) == (.select(.window(2)), nil))
check("Last Window whose app has none: the Desktop's rule",
      P.decide(pending(.lastWindow), list: list(.none), last: P.LastWindow(bundleID: "com.mail", title: "Inbox"), now: 5) == (.none, nil)
      && P.decide(pending(.lastWindow), list: list(.window(1)), last: P.LastWindow(bundleID: "com.mail", title: "Inbox"), now: 5) == (.select(.desktop), nil))
check("Last Window never kept: the Desktop's rule", P.decide(pending(.lastWindow), list: list(.window(4)), last: nil, now: 5) == (.select(.desktop), nil))
check("a title alone never picks another app's window",
      P.window(P.LastWindow(bundleID: "com.other", title: "Apple"), in: windows) == nil && P.window(P.LastWindow(bundleID: "", title: "Apple"), in: windows) == nil)
// Virtual Desktop
check("Virtual Desktop on a Mac without its stop: the Desktop's rule, done",
      P.decide(pending(.virtualDesktop), list: list(.window(1), displays: 2, shown: 1, virtual: nil), last: nil, now: 5) == (.select(.desktop), nil)
      && P.decide(pending(.virtualDesktop), list: list(.none), last: nil, now: 5) == (.none, nil)
      && P.decide(pending(.virtualDesktop), list: list(.desktop, displays: 1, shown: 1, virtual: 1), last: nil, now: 5) == (.none, nil)
      && P.decide(pending(.virtualDesktop), list: list(.desktop, displays: 2, shown: 1, virtual: 3), last: nil, now: 5) == (.none, nil)
      && P.decide(pending(.virtualDesktop), list: list(.desktop, displays: 2, shown: 1, virtual: 0), last: nil, now: 5) == (.none, nil))
var p = pending(.virtualDesktop)
var r = P.decide(p, list: list(.none, displays: 3, shown: 1, virtual: 3), last: nil, now: 5)
check("Virtual Desktop, nothing streaming: waits for the auto Desktop", r.action == .none && r.next?.firstListAt == 5 && r.next?.stepsSent == 0)
r = P.decide(r.next!, list: list(.window(2), displays: 3, shown: 1, virtual: 3), last: nil, now: 6)
check("Virtual Desktop, a window streaming: the Desktop first, still pending", r.action == .select(.desktop) && r.next != nil)
r = P.decide(r.next!, list: list(.desktop, displays: 3, shown: 1, virtual: 3), last: nil, now: 7)
check("on the Desktop's first stop: a step", r.action == .stepDesktop && r.next?.stepsSent == 1 && r.next?.stepFrom == 1)
r = P.decide(r.next!, list: list(.desktop, displays: 3, shown: 1, virtual: 3), last: nil, now: 7.5)
check("the step not landed yet: no second step", r.action == .none && r.next?.stepsSent == 1)
r = P.decide(r.next!, list: list(.desktop, displays: 3, shown: nil, virtual: 3), last: nil, now: 7.6)
check("a list that shows no stop: waits", r.action == .none && r.next?.stepsSent == 1)
r = P.decide(r.next!, list: list(.desktop, displays: 3, shown: 2, virtual: 3), last: nil, now: 8)
check("landed on the second: the next step", r.action == .stepDesktop && r.next?.stepsSent == 2 && r.next?.stepFrom == 2)
r = P.decide(r.next!, list: list(.desktop, displays: 3, shown: 3, virtual: 3), last: nil, now: 9)
check("on the Virtual Desktop: done", r.action == .none && r.next == nil)
var tired = pending(.virtualDesktop); tired.firstListAt = 0; tired.stepsSent = 3; tired.stepFrom = 2
check("no more steps than stops", P.decide(tired, list: list(.desktop, displays: 3, shown: 1, virtual: 3), last: nil, now: 5) == (.none, nil))
var late = pending(.virtualDesktop); late.firstListAt = 0
check("no step after 15 s", P.decide(late, list: list(.desktop, displays: 3, shown: 1, virtual: 3), last: nil, now: 15.5) == (.none, nil)
      && P.decide(late, list: list(.desktop, displays: 3, shown: 1, virtual: 3), last: nil, now: 15).action == .stepDesktop)
check("a link whose session listed after 120 s: dropped", P.decide(pending(.lastWindow, since: 0), list: list(.none), last: lastXcode, now: 120.5) == (.none, nil)
      && P.decide(pending(.lastWindow, since: 0), list: list(.none), last: lastXcode, now: 120) == (.select(.window(3)), nil))
var started = pending(.virtualDesktop, since: 0); started.firstListAt = 200
check("the 120 s count only to the first list", P.decide(started, list: list(.desktop, displays: 2, shown: 1, virtual: 2), last: nil, now: 205).action == .stepDesktop)

// A Mac's stops as a model: each step goes one on, wrapping; from every start, every count and with lists that
// repeat the old stop before showing the new, the rule lands on the Virtual Desktop and sends one step per move.
var modelOK = true
var rng = SystemRandomNumberGenerator()
for count in 2...6 {
    for start in 1...count {
        var shown = start, steps = 0, inFlight = false
        var pend: P.Pending? = pending(.virtualDesktop)
        var now = 1.0
        for _ in 0..<200 {
            guard let cur = pend else { break }
            if inFlight, Int.random(in: 0..<3, using: &rng) == 0 { shown = shown % count + 1; inFlight = false }
            let d = P.decide(cur, list: list(.desktop, displays: count, shown: shown, virtual: count), last: nil, now: now)
            if d.action == .stepDesktop { if inFlight { modelOK = false }; inFlight = true; steps += 1 }
            pend = d.next
            now += 0.05
        }
        if pend != nil || shown != count || steps != (count - start) { modelOK = false; print("  model: \(count) stops from \(start): shown \(shown), \(steps) steps") }
    }
}
check("the model: one step per stop, never two in flight, always landing on the Virtual Desktop", modelOK)

// MARK: - The last window, kept per Mac

let saved: Set<String> = [mac.macID, other.macID]
var map = P.remembering([:], macID: mac.macID, window: windows[2], saved: saved)
check("the window watched is kept as its Mac's last", map == [mac.macID: lastXcode])
map = P.remembering(map, macID: other.macID, window: windows[0], saved: saved)
check("each Mac its own", map.count == 2 && map[other.macID] == P.LastWindow(bundleID: "com.safari", title: "Apple"))
check("a Mac no longer saved goes", P.remembering(map, macID: mac.macID, window: windows[3], saved: [mac.macID]) == [mac.macID: P.LastWindow(bundleID: "com.notes", title: "List")])
check("a Mac not saved is never kept", P.remembering([:], macID: "0123456789ABCDEF", window: windows[0], saved: saved) == [:])
check("a window without an app is never kept", P.remembering([:], macID: mac.macID, window: WindowInfo(id: 9, title: "x", appName: "", bundleID: "", width: 1, height: 1), saved: saved) == [:])
check("the map reads back", P.decodeLastWindows(P.encodeLastWindows(map)) == map && P.decodeLastWindows(nil) == [:] && P.decodeLastWindows("[") == [:])
check("kept in the app's own defaults, never the App Group's", P.lastWindowsKey == "Sill.lastWindows" && P.lastWindowsKey != QuickOpen.macsKey)

print("\(passes) passed, \(fails) failed")
exit(fails == 0 ? 0 : 1)
