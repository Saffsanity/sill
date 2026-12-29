// The keys the Mac does itself (kind 67): see README.md.
import CoreGraphics
import Foundation

var checks = 0
var failures = 0
func check(_ ok: Bool, _ what: @autoclosure () -> String, line: Int = #line) {
    checks += 1
    if !ok { failures += 1; print("FAIL (line \(line)): \(what())") }
}
typealias P = MacKeyPolicy
typealias Why = MacKeyAnswer.Why
func json<T: Encodable>(_ v: T) -> String {
    let e = JSONEncoder(); e.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
    return String(decoding: (try? e.encode(v)) ?? Data(), as: UTF8.self)
}
func data(_ s: String) -> Data { Data(s.utf8) }

// MARK: - The wire

check(MacKey.allCases.map(\.rawValue) == ["shortcut", "soundOutput", "muteMic", "switchApp", "leftHalf", "rightHalf", "fill", "nextDisplay",
                                          "open", "stayAwake", "ejectDisks", "pickColor", "sleep", "stageManager",
                                          "quickNote", "notificationCenter", "controlCenter", "forceQuit", "gameOverlay", "askSiri", "darkMode"], "the names, which never change")
check(Why.allCases.map(\.rawValue) == ["unknown", "notPaired", "locked", "off", "busy", "noAccess", "notThat", "gone", "nothing", "stays", "dark",
                                       "noKeys", "cancelled", "failed", "waiting"], "the reasons, which never change")
check(MacKey.allCases.filter(\.isToggle) == [.muteMic, .stayAwake], "the two toggles")
check(StreamMessageKind.macKey.rawValue == 67 && StreamMessageKind(rawValue: 67) == .macKey, "kind 67")
check(json(MacKeyAsk(key: "fill", n: 3)) == #"{"key":"fill","n":3}"#, "a press is its key and its number")
check(json(MacKeyAsk(key: "stayAwake", n: 4, look: true, with: "x", on: false)) == #"{"key":"stayAwake","look":true,"n":4,"on":false,"with":"x"}"#, "the ask's keys")
check(json(MacKeyAnswer(key: "fill", n: 3, done: true)) == #"{"done":true,"key":"fill","n":3}"#, "an answer leaves out what it does not say")
check(json(MacKeyAnswer(key: "shortcut", n: 1, done: false, on: true, why: .busy, say: "s", items: [.init(id: "i", name: "n")], more: true))
      == #"{"done":false,"items":[{"id":"i","name":"n"}],"key":"shortcut","more":true,"n":1,"on":true,"say":"s","why":"busy"}"#, "the answer's keys")
check(MacKeyAsk.read(data(#"{"key":"fill","n":1,"later":{"a":1}}"#)) == MacKeyAsk(key: "fill", n: 1), "a later field is skipped")
check(MacKeyAsk.read(data(#"{"key":"fold","n":1}"#))?.key == "fold", "a key this build does not know is read, to be answered")
for bad in ["", "no", "{}", #"{"key":"","n":1}"#, #"{"key":"fill"}"#, #"{"n":1}"#, "{\"key\":\"\(String(repeating: "k", count: 65))\",\"n\":1}",
            "{\"key\":\"open\",\"n\":1,\"with\":\"\(String(repeating: "w", count: 2049))\"}"] {
    check(MacKeyAsk.read(data(bad)) == nil, "no ask: \(bad.prefix(40))")
}
check(MacKeyAsk.read(data(#"{"key":"fill","n":1}"#) + Data(repeating: 0x20, count: 8192)) == nil, "nor one past its most")
check(MacKeyAsk.read(data("{\"key\":\"open\",\"n\":1,\"with\":\"\(String(repeating: "w", count: 2048))\"}")) != nil, "the longest address is read")
let heard = MacKeyAnswer.read(data("{\"key\":\"shortcut\",\"n\":1,\"why\":\"tooWarm\",\"say\":\" A\\nB \",\"items\":[{\"id\":\"1\",\"name\":\"x\\ny\"},{\"id\":\"\",\"name\":\"z\"},{\"id\":\"2\",\"name\":\" \"}]}"))
check(heard?.why == "tooWarm" && heard?.say == "A B" && heard?.items == [.init(id: "1", name: "x y")], "a later reason is kept, words are cleaned, items without a name or an identifier left out")
check(MacKeyAnswer.read(data(#"{"key":"open","say":"  "}"#))?.say == nil && MacKeyAnswer.read(data("{}")) == nil && MacKeyAnswer.read(data(#"{"key":""}"#)) == nil, "no words, and no answer")
check(MacKeyAnswer.read(data(#"{"key":"open"}"#) + Data(repeating: 0x20, count: MacKeyAnswer.maxPayload)) == nil, "an answer past its most is dropped")
let many = (0..<600).map { MacKeyAnswer.Item(id: "\($0)", name: String(repeating: "é", count: 90)) }
let cut = MacKeyAnswer.clean(many)
check(cut.items.count == 500 && cut.more && cut.items[0].name.count == 80 && cut.items[0].id == "0", "five hundred items, eighty letters each")
check(!MacKeyAnswer.clean(Array(many.prefix(500))).more, "exactly five hundred: no more")
check(Wire.encode(MacKeyAnswer(key: "shortcut", n: 1, items: cut.items, more: true)).count < MacKeyAnswer.maxPayload, "the longest list is within what a device reads")

// Open: a folder or a web address, and nothing else.
for (text, want) in [("~/Downloads", MacPlace.folder("~/Downloads")), (" /Applications ", .folder("/Applications")), ("~", .folder("~")), ("/", .folder("/")),
                     ("getsill.app", .web(URL(string: "https://getsill.app")!)), ("http://example.com/a?b=c#d", .web(URL(string: "http://example.com/a?b=c#d")!)),
                     ("HTTPS://Example.com", .web(URL(string: "HTTPS://Example.com")!)), ("localhost:3000", .web(URL(string: "https://localhost:3000")!)),
                     ("example.com:8080/x", .web(URL(string: "https://example.com:8080/x")!)), ("/with a space", .folder("/with a space"))] {
    check(MacPlace.read(text) == want, "\(text) is \(want), got \(String(describing: MacPlace.read(text)))")
}
for text in [nil, "", "  ", "hello", "file:///etc/passwd", "ssh://example.com", "shortcuts://run-shortcut?name=x", "mailto:someone@example.com", "tel:123",
             "javascript:alert(1)", "x-apple.systempreferences:com.apple.preference", "https://", "https://user@example.com", "https://user:pw@example.com", "two words.com",
             "exa\u{0}mple.com", "example.com\nrm", "/Users/a\nb", "~/a\u{7F}", "ftp://example.com", ".com", "example.", "https://nodots", String(repeating: "a", count: 2045) + ".com"] {
    check(MacPlace.read(text) == nil, "\(text?.prefix(40) ?? "nothing") is no place, got \(String(describing: MacPlace.read(text)))")
}

// MARK: - A peer from before the keys

/// The kinds as they were on 2026-12-27 before this one, read as every build reads a header: the kind, then the length, and a kind
/// it does not know is skipped by it.
let before: Set<UInt8> = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 32, 34, 43, 44, 45, 46, 47,
                          48, 49, 50, 51, 54, 55, 56, 57, 58, 62, 63, 64, 65, 255]
func readBefore(_ stream: Data) -> [(kind: UInt8, payload: Data)] {
    var out: [(UInt8, Data)] = [], at = 0
    let bytes = [UInt8](stream)
    while at + 14 <= bytes.count {
        let length = bytes[(at + 10)..<(at + 14)].reduce(0) { $0 << 8 | Int($1) }
        guard at + 14 + length <= bytes.count else { break }
        if before.contains(bytes[at]) { out.append((bytes[at], Data(bytes[(at + 14)..<(at + 14 + length)]))) }
        at += 14 + length
    }
    return out
}
/// The window list as a build from before read it: every key it knew, the new one unknown to it.
struct ListBefore: Codable { var macName: String; var windows: [WindowInfo]; var active: StreamSource; var gestures: Int?; var appDates: Int? }
var list = WindowList(macName: "Mac mini", windows: [], active: .desktop, gestures: 1)
check(!json(list).contains("macKeys"), "a host that offers none says nothing")
let silent = json(list)
list.macKeys = ["fill", "aKeyOfLater"]
check(json(list).contains(#""macKeys":["fill","aKeyOfLater"]"#), "the list names them")
check(json(list).replacingOccurrences(of: #""macKeys":["fill","aKeyOfLater"],"#, with: "") == silent, "and is otherwise byte for byte what it was")
func message(_ kind: StreamMessageKind, _ payload: Data) -> Data { StreamMessage(kind: kind, timestamp: 1, isKeyframe: false, payload: payload).serialized() }
let toOld = readBefore(message(.windowList, Wire.encode(list)) + message(.macKey, Wire.encode(MacKeyAnswer(key: "fill", n: 1, done: true))) + message(.pong, Data(count: 8)))
check(toOld.map(\.kind) == [2, 11], "a device from before skips kind 67 and reads what follows: \(toOld.map(\.kind))")
check(Wire.decode(ListBefore.self, from: toOld[0].payload)?.gestures == 1, "and reads the list, the names in it skipped")
let toOldMac = readBefore(message(.macKey, Wire.encode(MacKeyAsk(key: "fill", n: 1))) + message(.ping, Data(count: 8)))
check(toOldMac.map(\.kind) == [10], "a Mac from before skips one that came anyway")
check(Wire.decode(WindowList.self, from: data(silent))?.macKeys == nil, "an older Mac's list offers none")
check(!MacKey.fill.offered(by: nil) && !MacKey.fill.offered(by: []) && MacKey.fill.offered(by: ["fill"]) && !MacKey.leftHalf.offered(by: ["fill"]), "offered by name alone")

// MARK: - Whose press counts

let all = MacKey.allCases.map(\.rawValue)
check(P.offered(identity: true, appKit: true, shortcuts: true, macOS: 27, darkMode: true) == all, "Sill for Mac offers all of them")
check(P.offered(identity: true, appKit: true, shortcuts: false, macOS: 27, darkMode: true) == all.filter { $0 != "shortcut" }, "all but Shortcut with its switch off")
check(P.offered(identity: true, appKit: false, shortcuts: true, macOS: 27, darkMode: true) == all.filter { !["pickColor", "stageManager", "quickNote", "notificationCenter", "controlCenter", "forceQuit", "gameOverlay", "askSiri", "darkMode"].contains($0) }, "nine need the app")
check(P.offered(identity: true, appKit: true, shortcuts: true, macOS: 28, darkMode: false) == all.filter { $0 != "darkMode" }, "no Dark Mode on a macOS without the call for it")
check([26, 25].map { v in all.filter { !P.offered(identity: true, appKit: true, shortcuts: true, macOS: v, darkMode: true)!.contains($0) } } == [["askSiri"], ["gameOverlay", "askSiri"]], "no Ask Siri before macOS 27, no Game Overlay before 26")
check(P.offered(identity: false, appKit: true, shortcuts: true, macOS: 27, darkMode: true) == nil, "none where no device can pair")
func refusal(_ ask: MacKeyAsk, offered: [String]? = all, paired: Bool = true, locked: Bool = false, shortcuts: Bool = true, recent: Int = 0, dark: Bool = false,
             silenced: Bool = false) -> Why? {
    P.refusal(ask, offered: offered, paired: paired, locked: locked, shortcuts: shortcuts, recent: recent, dark: dark, silenced: silenced)
}
for key in MacKey.allCases { for look in [nil, true, false] as [Bool?] {
    let ask = MacKeyAsk(key: key.rawValue, n: 1, look: look)
    check(refusal(ask) == nil, "\(key): taken from a paired device on an unlocked Mac")
    check(refusal(ask, paired: false) == .notPaired && refusal(ask, paired: false, locked: true) == .notPaired, "\(key): never from an unpaired one")
    check(refusal(ask, locked: true) == .locked, "\(key): never while locked, though the device is paired")
    check(refusal(ask, recent: 9) == nil && refusal(ask, recent: 10) == .busy, "\(key): ten a second")
    check(refusal(ask, offered: nil) == .unknown && refusal(ask, offered: all.filter { $0 != key.rawValue }) == .unknown, "\(key): only what is offered")
    check(refusal(ask, dark: true) == (key == .pickColor && look != true ? .dark : nil), "\(key), the screen dark")
    check(refusal(ask, dark: true, silenced: true) == ([.pickColor, .soundOutput].contains(key) && look != true ? .dark : nil), "\(key), the speakers silenced too")
} }
check(refusal(MacKeyAsk(key: "fold", n: 1)) == .unknown, "a key of later is not known")
check(refusal(MacKeyAsk(key: "shortcut", n: 1), offered: P.offered(identity: true, appKit: true, shortcuts: false, macOS: 27, darkMode: true), shortcuts: false) == .off, "the switch off is said as that")
check(P.turned(MacKeyAsk(key: "muteMic", n: 1), from: false) && !P.turned(MacKeyAsk(key: "muteMic", n: 1), from: true)
      && P.turned(MacKeyAsk(key: "muteMic", n: 1, on: true), from: true) && !P.turned(MacKeyAsk(key: "muteMic", n: 1, on: false), from: false), "a toggle: as said, else the other way")

// MARK: - Windows

func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: x, y: y, width: w, height: h) }
let left = rect(0, 33, 1513, 900), right = rect(1513, 0, 2560, 1400), tall = rect(-1080, 0, 1080, 1890)
func goes(_ key: MacKey, _ w: CGRect, _ areas: [CGRect]) -> CGRect? { try? P.Windows.target(key, window: w, areas: areas).get() }
func why(_ key: MacKey, _ w: CGRect, _ areas: [CGRect]) -> Why? { if case .failure(let no) = P.Windows.target(key, window: w, areas: areas) { return no.why }; return nil }
let w = rect(100, 100, 600, 400)
check(goes(.leftHalf, w, [left, right]) == rect(0, 33, 756, 900), "the left half, whole points")
check(goes(.rightHalf, w, [left, right]) == rect(756, 33, 757, 900), "the right half takes the odd point: no gap, no overlap")
check(goes(.fill, w, [left, right]) == left, "the whole")
check(goes(.fill, rect(1400, 100, 600, 400), [left, right]) == right, "on the display that holds most of it")
check(goes(.fill, rect(9000, 9000, 10, 10), [left, right]) == left, "one on none goes to the first")
check(goes(.nextDisplay, left, [left, right]) == right && goes(.nextDisplay, right, [left, right]) == left, "filled here, filled there, and round again")
check(goes(.nextDisplay, rect(2, 34, 754, 899), [left, right]) == rect(1513, 0, 1280, 1400), "a left half is one there too")
check(goes(.nextDisplay, rect(756, 33, 757, 900), [left, right]) == rect(2793, 0, 1280, 1400), "a right half too")
check(goes(.nextDisplay, rect(1513 - 600, 33, 600, 400), [left, right]) == rect(1513 + 2560 - 600, 0, 600, 400), "top right stays top right, its size kept")
check(goes(.nextDisplay, rect(1600, 100, 2000, 1200), [right, tall]) == rect(-1080, 100, 1080, 1200).offsetBy(dx: 0, dy: (690 * 0.5).rounded() - 100), "too wide: held to the display, its share down it kept")
check(goes(.nextDisplay, w, [left, right, tall]).map { P.Windows.home(of: $0, in: [left, right, tall]) } == 1, "the next in order")
check(why(.nextDisplay, w, [left]) == .nothing && why(.fill, w, []) == .nothing && why(.open, w, [left]) == .unknown, "one display, none, and a key that moves nothing")
var random = SystemRandomNumberGenerator()
for _ in 0..<4000 {
    let areas = [left, right, tall].shuffled(using: &random)
    let a = rect(.random(in: -1500...4000), .random(in: -200...1800), .random(in: 50...3000), .random(in: 50...2000))
    for key in [MacKey.leftHalf, .rightHalf, .fill, .nextDisplay] {
        guard let to = goes(key, a, areas), let at = P.Windows.home(of: to, in: areas) else { check(false, "\(key) of \(a) goes nowhere"); continue }
        check(areas[at].insetBy(dx: -1, dy: -1).contains(to), "\(key) of \(a) is all on one display: \(to)")
        if key == .nextDisplay { check(at == ((P.Windows.home(of: a, in: areas) ?? 0) + 1) % 3, "and it is the next") }
    }
}
let half = rect(756, 33, 757, 900)
check(P.Windows.corner(after: half, area: left) == nil, "taken as asked: left alone")
check(P.Windows.corner(after: rect(756, 33, 1000, 900), area: left) == CGPoint(x: 513, y: 33), "wider than a half: against the right edge")
check(P.Windows.corner(after: rect(0, 33, 1000, 900), area: left) == nil, "a left half wider: it is at its edge already")
check(P.Windows.corner(after: rect(756, 33, 2000, 900), area: left) == CGPoint(x: 0, y: 33), "wider than the display: its title bar's left end shows")
check(P.Windows.corner(after: rect(0, 200, 756, 900), area: left) == CGPoint(x: 0, y: 33), "off the bottom: back up")
check(P.Windows.corner(after: rect(100, 100, 1200, 700), area: left) == nil, "smaller than the whole: where the app put it")
check(P.Windows.went(from: w, to: half, asked: half) && !P.Windows.went(from: w, to: w, asked: half) && P.Windows.went(from: half, to: half, asked: half)
      && P.Windows.went(from: w, to: rect(513, 33, 1000, 900), asked: half), "went: there, not stood still, there already, as far as the app lets it")

// MARK: - Sound and microphones

func port(_ uid: String, plays: Bool = true, hidden: Bool = false) -> P.Sound.Port { P.Sound.Port(uid: uid, name: uid.uppercased(), plays: plays, hidden: hidden) }
let ports = [port("mic", plays: false), port("a"), port("me.saffer.sill.speakers.X"), port("b"), port("c", hidden: true), port("me.saffer.sill.microphone"), port("d"), port("")]
check(P.Sound.choices(ports).map(\.uid) == ["a", "b", "d"], "what can play, and never Sill's own")
check(P.Sound.next(ports, now: "a")?.uid == "b" && P.Sound.next(ports, now: "b")?.uid == "d" && P.Sound.next(ports, now: "d")?.uid == "a", "one after the other, and round")
check(P.Sound.next(ports, now: nil)?.uid == "a" && P.Sound.next(ports, now: "gone")?.uid == "a", "from one that is no choice: the first")
check(P.Sound.next([port("a")], now: "a") == nil && P.Sound.next([], now: nil) == nil, "no other: none")

func mic(_ uid: String, muted: Bool? = nil, level: Double? = nil) -> P.Mics.Mic { P.Mics.Mic(uid: uid, name: uid.uppercased(), muted: muted, level: level) }
func done(_ mics: [P.Mics.Mic], _ steps: [P.Mics.Step]) -> [P.Mics.Mic] {
    var mics = mics
    for s in steps {
        switch s {
        case .mute(let uid, let on): mics[mics.firstIndex { $0.uid == uid }!].muted = on
        case .level(let uid, let level): mics[mics.firstIndex { $0.uid == uid }!].level = level
        }
    }
    return mics
}
let mics = [mic("built", muted: false, level: 0.7), mic("usb", level: 0.4), mic("off", muted: true), mic("raw"), mic("me.saffer.sill.microphone", muted: false)]
check(P.Mics.muted(mics) == false && P.Mics.muted([mic("raw")]) == nil && P.Mics.muted([]) == nil && P.Mics.muted([mic("me.saffer.sill.microphone", muted: false)]) == nil, "how it stands; nil with none that can be silenced")
check(P.Mics.unmutable(mics) == ["RAW"], "the one it cannot silence is named")
let quiet = P.Mics.plan(mics, mute: true, kept: [:])
check(quiet.steps == [.mute("built", true), .level("usb", 0)] && quiet.kept == ["built": -1, "usb": 0.4], "muted, or its level to 0 and kept; silent ones and Sill's own left alone")
let muted = done(mics, quiet.steps)
check(P.Mics.muted(muted) == true, "then it stands muted")
check(P.Mics.plan(muted, mute: true, kept: quiet.kept).steps.isEmpty && P.Mics.plan(muted, mute: true, kept: quiet.kept).kept == quiet.kept, "muted again: nothing to do, the level still known")
let loud = P.Mics.plan(muted, mute: false, kept: quiet.kept)
check(done(muted, loud.steps) == mics && loud.kept.isEmpty, "and back exactly as it was, the one muted at the Mac still muted")
var turnedUp = muted; turnedUp[1].level = 0.9
check(P.Mics.plan(turnedUp, mute: false, kept: quiet.kept).steps == [.mute("built", false)], "one turned up at the Mac meanwhile keeps that")
check(P.Mics.plan([mic("usb", level: 0)], mute: false, kept: [:]).steps == [.level("usb", 0.5)] && P.Mics.plan([mic("m", muted: true)], mute: false, kept: [:]).steps == [.mute("m", false)],
      "silenced at the Mac, turned on from the device")
check(P.Mics.plan([mic("usb", level: 0)], mute: false, kept: ["usb": 7]).steps == [.level("usb", 1)] && P.Mics.plan([mic("usb", level: 0)], mute: false, kept: ["usb": 0]).steps == [.level("usb", 0.01)], "a level kept is held to what a level is")
check(P.Mics.plan([mic("built", muted: true)], mute: false, kept: ["gone": 0.3, "built": -1]).kept == ["gone": 0.3], "an unplugged microphone's level waits for it")

// MARK: - Disks, apps, shortcuts, colors

func disk(_ path: String, local: Bool = true, _ inside: Bool? = nil, eject: Bool = false, remove: Bool = false) -> P.Disks.Disk {
    P.Disks.Disk(path: path, name: path, local: local, internal: inside, ejectable: eject, removable: remove)
}
let disks = [disk("/", false, eject: true), disk("/System/Volumes/Data", true), disk("/Volumes/USB", false), disk("/Volumes/Image", eject: true), disk("/Volumes/Card", true, remove: true),
             disk("/Volumes/Server", local: false, false, eject: true), disk("/Volumes/Second", true), disk("/Volumes/Unknown")]
check(P.Disks.toEject(disks).map(\.path) == ["/Volumes/USB", "/Volumes/Image", "/Volumes/Card"], "what a person could unplug: never the Mac's own, never a server")
check(P.ejected(["A"], busy: []) == "You can unplug “A” now." && P.ejected(["A", "B"], busy: ["C"]) == "You can unplug “A” and “B” now. “C” is still in use."
      && P.ejected([], busy: ["C", "D"]) == "“C” and “D” are still in use." && P.ejected([], busy: []) == "", "which went and which did not")

var apps = P.RecentApps()
check(apps.before(1, running: [1, 2], front: [1, 2]) == 2 && apps.before(1, running: [1], front: [1, 2]) == nil, "nobody seen yet: the first behind it on screen")
for pid in [3, 2, 1] as [Int32] { apps.used(pid) }
check(apps.order == [1, 2, 3] && apps.before(1, running: [1, 2, 3], front: [1, 3]) == 2, "the one used last")
check(apps.before(2, running: [1, 2, 3], front: []) == 1 && apps.before(nil, running: [3], front: []) == 3 && apps.before(1, running: [1, 3], front: []) == 3, "not itself, and only one that runs")
apps.used(3); apps.quit(1)
check(apps.order == [3, 2], "moved to the front, not twice; one that quit is forgotten")
for pid in 10..<90 as Range<Int32> { apps.used(pid) }
check(apps.order.count == 50 && apps.order.first == 89, "fifty at most")

let id = "6D0F6C1E-0B6E-4C5B-9F7C-2D9F0C1A7E11"
let printed = "My Day (\(id))\nLights (All) (11111111-2222-3333-4444-555555555555)\n\nNo identifier\nBad (nope)\n (22222222-2222-3333-4444-555555555555)\r\nÉté (33333333-2222-3333-4444-555555555555)\n"
check(P.Shortcuts.read(printed) == [.init(id: id, name: "My Day"), .init(id: "11111111-2222-3333-4444-555555555555", name: "Lights (All)"),
                                    .init(id: "33333333-2222-3333-4444-555555555555", name: "Été")], "a name with brackets of its own; a line without a name or an identifier left out: \(P.Shortcuts.read(printed))")
check(P.Shortcuts.identifier(id) == id && P.Shortcuts.identifier(id.lowercased()) == id, "an identifier, as the list has it")
for bad in [nil, "", "My Day", "--help", "-", "--input-path", id + " ", id + "\n", "{\(id)}", String(id.dropLast())] {
    check(P.Shortcuts.identifier(bad) == nil, "never given to the command: \(bad ?? "nothing")")
}
check(P.Shortcuts.command == "/usr/bin/shortcuts" && P.Shortcuts.list == ["list", "--show-identifiers"] && P.Shortcuts.run(id) == ["run", id], "Apple's own command, as its manual has it")
check(P.code(red: 0.2, green: 0.4, blue: 1) == "#3366FF" && P.code(red: -1, green: 2, blue: .nan) == "#00FF00" && P.code(red: 0, green: 0, blue: 0) == "#000000", "a color's code")

// MARK: - The keys that are a shortcut of macOS's own

let fn: UInt64 = 0x80_0000
func hot(_ keyCode: UInt16, _ modifiers: UInt64 = 0x80_0000, on: Bool = true) -> HotKey { HotKey(enabled: on, keyCode: keyCode, modifiers: modifiers) }
check(MacKey.allCases.filter { !P.HotKeys.ids($0).isEmpty }.map(\.rawValue) == ["stageManager", "quickNote", "notificationCenter", "controlCenter", "gameOverlay", "askSiri"], "the six of them: Force Quit has none, for macOS drops a posted one")
check(P.HotKeys.pick(.gameOverlay, from: nil) == hot(53, 0x10_0000) && P.HotKeys.pick(.askSiri, from: nil) == hot(22, 0x12_0000), "⌘esc and ⇧⌘6")
check(P.HotKeys.pick(.askSiri, from: [260: hot(1), 261: hot(2)]) == hot(2) && P.HotKeys.pick(.gameOverlay, from: [260: hot(1), 261: hot(2)]) == hot(1), "each its own, as set on this Mac")
let shipped: [Int: HotKey] = [222: hot(65535, 0, on: true), 190: hot(12), 163: hot(65535, 0, on: false), 211: hot(8), 212: hot(45)]
check(P.HotKeys.pick(.quickNote, from: shipped) == hot(12) && P.HotKeys.pick(.controlCenter, from: shipped) == hot(8) && P.HotKeys.pick(.notificationCenter, from: shipped) == hot(45), "fn Q, fn C and fn N, as macOS comes")
check(P.HotKeys.pick(.stageManager, from: shipped) == nil, "Stage Manager has none until one is set")
check(P.HotKeys.pick(.stageManager, from: [222: hot(1, 0x14_0000)]) == hot(1, 0x14_0000), "and then that one")
check(P.HotKeys.pick(.notificationCenter, from: [163: hot(3, 0x4_0000), 212: hot(45)]) == hot(3, 0x4_0000), "the person's own before macOS's")
check(P.HotKeys.pick(.quickNote, from: [190: hot(12, on: false)]) == nil, "one that is off is not pressed")
check(P.HotKeys.pick(.quickNote, from: [190: hot(40, 0x10_0000)]) == hot(40, 0x10_0000), "one set otherwise is")
check(P.HotKeys.pick(.quickNote, from: [:]) == nil, "nor one macOS does not know")
check(P.HotKeys.pick(.quickNote, from: nil) == hot(12) && P.HotKeys.pick(.controlCenter, from: nil) == hot(8) && P.HotKeys.pick(.notificationCenter, from: nil) == hot(45)
      && P.HotKeys.pick(.stageManager, from: nil) == nil, "a Mac that does not say: what macOS comes with")
check(P.HotKeys.pick(.fill, from: shipped) == nil, "no other key has one")
let noKeys = [MacKey.stageManager, .quickNote, .notificationCenter, .controlCenter, .gameOverlay, .askSiri].map { P.words(.noKeys, $0)! }
check(Set(noKeys).count == 6 && zip(["Stage Manager", "Quick Note", "Notification Center", "Control Center", "Game Overlay", "Siri"], noKeys).allSatisfy { $1.contains($0) }, "each says which it is: \(noKeys)")

// MARK: - What macOS shows for a key, by its windows

typealias W = MacPanel.Window
let beside = CGRect(x: -1920, y: 176, width: 1920, height: 1080), main = CGRect(x: 0, y: 0, width: 2560, height: 1440), sills = CGRect(x: -979, y: -436, width: 979, height: 612)
let screens = [main, beside, sills]
func win(_ id: UInt32, _ owner: String, _ frame: CGRect = CGRect(x: 100, y: 100, width: 400, height: 500), level: Int = 101) -> W { W(id: id, owner: owner, layer: level, frame: frame) }
// As macOS 27.3 had them on Noah's Mac: widgets on the desktop, Notification Center as big as its display.
let widget = win(69, "NotificationCenter", CGRect(x: 2192, y: 218, width: 360, height: 360), level: -2_147_483_601), alert = win(80, "NotificationCenter", CGRect(x: 2200, y: 40, width: 360, height: 90), level: 23)
let center = win(47, "NotificationCenter", main, level: 23), menuBar = win(5, "", CGRect(x: 0, y: 0, width: 2560, height: 30), level: 24), desk = [widget, menuBar]
func end(_ key: MacKey, _ before: [W], _ now: [W], over: Bool = false) -> MacPanel.End? { MacPanel.end(key, before: before, now: now, displays: screens, over: over) }
check(MacPanel.keys.allSatisfy { MacPanel.owner($0) != nil } && MacKey.allCases.filter { MacPanel.owner($0) != nil }.count == 5, "five open something of macOS's")
let volume = win(8, "ControlCenter", CGRect(x: 2200, y: 40, width: 300, height: 80))
check(end(.controlCenter, desk, desk + [volume], over: true) == .nothing && end(.controlCenter, desk + [volume, win(9, "ControlCenter")], desk + [volume]) == .closed(win(9, "ControlCenter")), "a volume's picture is not Control Center")
let owners: [MacKey: String] = [.forceQuit: "loginwindow", .controlCenter: "ControlCenter", .gameOverlay: "GameOverlayUI", .askSiri: "screencapture"]
for (key, owner) in owners {
    let own = win(9, owner)
    check(end(key, desk, desk + [own]) == .opened(own), "\(key): its window came")
    check(end(key, desk, desk + [win(9, "Sill")]) == nil && end(key, desk, desk + [win(9, "")]) == nil, "\(key): another program's window is none")
    check(end(key, desk, desk) == nil && end(key, desk, desk, over: true) == .nothing, "\(key): nothing came, said only at the end")
    check(end(key, desk + [own], desk) == .closed(own) && end(key, desk + [own, win(12, owner)], desk + [win(12, owner)]) == .closed(own), "\(key): the press closed it, whatever else of that program stays")
    check(end(key, desk + [own], desk + [win(10, owner)]) == .opened(win(10, owner)), "\(key): one in place of another")
    check(end(key, desk + [own], desk + [own], over: true) == .opened(own), "\(key): there all along is open")
    check(end(key, desk + [own], desk + [own]) == (key == .forceQuit ? .opened(own) : nil), "\(key): still there, so its closing is waited for, but for Force Quit's")
}
check(end(.notificationCenter, desk, desk + [center]) == .opened(center) && end(.notificationCenter, desk + [center], desk) == .closed(center), "Notification Center came, and went")
check(end(.notificationCenter, desk, desk + [alert], over: true) == .nothing, "a notification is not Notification Center")
check(end(.notificationCenter, [], [win(70, "NotificationCenter", main, level: -5)], over: true) == .nothing, "nor is anything under the windows")
let notice = win(30, "SystemUIServer")
check(end(.askSiri, desk, desk + [notice]) == .refused(notice), "macOS says Siri is unavailable")
check(end(.askSiri, desk + [notice], desk + [notice]) == nil && end(.askSiri, desk + [notice], desk + [win(31, "SystemUIServer")]) == .refused(win(31, "SystemUIServer")), "a notice from before is not this press's")
check(end(.askSiri, desk, desk + [notice, win(9, "screencapture")]) == .opened(win(9, "screencapture")), "a selection that came is one")
check(end(.gameOverlay, desk, desk + [notice], over: true) == .nothing, "that notice is Siri's alone")

// Control Center on 2026-12-27 at 20:44:06, a margin around it that hangs over the display beside: on Sill's display, not on the main one.
let hanging = CGRect(x: -480, y: -436, width: 656, height: 934)
check(MacPanel.on(sills, hanging, displays: screens) && !MacPanel.on(main, hanging, displays: screens) && !MacPanel.on(beside, hanging, displays: screens), "where most of it is")
check(MacPanel.on(main, CGRect(x: -1920, y: 0, width: 4480, height: 1440), displays: [beside, main]), "one that covers every display is on each")
// The same window on the display that is NOT where most of it lies: only "it covers it" can say yes there (a mutant that took
// that rule out was missed, 2026-12-28). And one whose home is the main display but that covers half of the one beside: no.
check(MacPanel.on(beside, CGRect(x: -1920, y: 0, width: 4480, height: 1440), displays: [beside, main]), "one that covers every display is on the smaller one too")
check(!MacPanel.on(beside, CGRect(x: -960, y: 0, width: 3520, height: 1440), displays: [beside, main]), "one that covers half of a display that is not its home is not on it")
check(!MacPanel.on(main, CGRect(x: 9000, y: 0, width: 10, height: 10), displays: screens), "one on no display is on none")

func said(_ key: MacKey, _ e: MacPanel.End, _ p: MacPanel.Place) -> String? {
    switch MacPanel.answer(key, e, p) {
    case .success(let words): return words
    case .failure(let no): return "no: " + (no.say ?? P.words(no.why, key) ?? "")
    }
}
for key in MacPanel.keys {
    let name = MacPanel.said(key), w = win(1, "x")
    check(said(key, .opened(w), .inPicture) == nil && said(key, .closed(w), .inPicture) == nil, "\(key): what is in the picture needs no words")
    let places = [MacPanel.Place.followed, .elsewhere, .oneWindow].map { said(key, .opened(w), $0) ?? "" }
    check(Set(places).count == 3 && places.allSatisfy { $0.hasPrefix(name) && $0.count <= MacKeyAnswer.maxSay && $0.hasSuffix(".") && !$0.contains("'") }, "\(key): where it is: \(places)")
    check(said(key, .closed(w), .elsewhere) == "\(name) is closed now." && said(key, .closed(w), .oneWindow) == "\(name) is closed now.", "\(key): closed where nobody sees it")
    let not = said(key, .nothing, .inPicture) ?? ""
    check(not.hasPrefix("no: ") && not.contains(key == .askSiri ? "Siri" : P.name(key)), "\(key): not seen is not done: \(not)")
}
check(Set(MacPanel.keys.map { said($0, .nothing, .inPicture) }).count == 5, "each says it of itself")
check(said(.gameOverlay, .nothing, .inPicture)?.contains("playing a game") == true, "Game Overlay says when it opens")
check(said(.askSiri, .refused(notice), .inPicture)?.contains("isn’t available") == true, "macOS's own no is passed on")

// Force Quit's item, by the shortcut beside it.
func item(_ modifiers: Int?, key: Int? = 53, glyph: Int? = nil, char: String? = nil, on: Bool? = true) -> Bool { MacPanel.isForceQuit(RawMenuItem(enabled: on, char: char, modifiers: modifiers, virtualKey: key, glyph: glyph)) }
check(item(2) && item(2, key: nil, glyph: 27) && item(2, key: nil, char: "\u{1b}") && item(2, on: nil), "⌥⌘esc, however the app says esc")
check(!item(3) && !item(3, glyph: 27), "never the one with Shift, which quits the app in front at once")
check(![nil, 0, 1, 4, 6, 8, 10].contains { item($0) }, "nor any other")
check(!item(2, key: 12, char: "Q") && !item(2, key: nil) && !item(2, on: false), "nor another key's, nor one that is grey")

// The log's line.
let openedLine = MacPanel.line(.controlCenter, pressed: "macOS's shortcut (key 8, fn)", .init(end: .opened(win(23755, "ControlCenter", hanging)), after: 0.2), watched: "the device looks at LEN P24q-20", .followed, device: "iPhone")
check(openedLine == "Key from iPhone: Control Center, pressed macOS's shortcut (key 8, fn); opened, ControlCenter window 23755 level 101 at -480,-436 656×934, after 0.2 s; the device looks at LEN P24q-20, the picture went there.", openedLine)
let nothingLine = MacPanel.line(.gameOverlay, pressed: "x", .init(end: .nothing, after: 2.5, came: [notice]), watched: "y", .inPicture, device: "iPhone")
check(nothingLine.contains("nothing of GameOverlayUI seen; new meanwhile: SystemUIServer window 30 level 101 at 100,100 400×500, after 2.5 s"), nothingLine)

// The looks around a press, with a made-up Mac.
final class Screen: @unchecked Sendable {
    var looks = 0, pressedAt: Int?, paused = 0.0
    /// The windows at the n-th look after the press.
    var after: (Int) -> [W] = { _ in desk }
    var before = desk
    func now() -> [W] { looks += 1; return pressedAt.map { after(looks - $0) } ?? before }
}
@MainActor func watched(_ key: MacKey, before: [W] = desk, no: MacKeyPolicy.No? = nil, _ after: @escaping (Int) -> [W]) async -> (Result<MacPanelWatch.Seen, MacKeyPolicy.No>, Screen) {
    let s = Screen(); s.after = after; s.before = before
    let watch = MacPanelWatch(look: { (s.now(), screens) }, pause: { s.paused += $0 })
    return (await watch.run(key) { s.pressedAt = s.looks; return no }, s)
}
/// A made-up Mac's look: it turns `after` so many looks from the call, or never.
@MainActor final class Look { var dark: Bool, turnsAfter: Int?, looks = 0, askedFor: [Bool] = []; init(_ dark: Bool, _ after: Int?) { self.dark = dark; turnsAfter = after }
    func now() -> Bool { looks += 1; if let n = turnsAfter, let to = askedFor.last, looks > n + 1 { dark = to }; return dark }
    func asked(_ dark: Bool) { askedFor.append(dark) } }
@MainActor func appearanceChecks() async {
    for dark in [true, false] {
        let mac = Look(dark, 3)
        let end = await MacAppearance(isDark: { mac.now() }, set: { await mac.asked($0) }, pause: { _ in }).flip()
        check(end.no == nil && mac.askedFor == [!dark] && mac.dark == !dark && mac.looks == 5, "asked for the other look once, and waited until the Mac has it")
        check(end.line == "Dark Mode: SLSSetAppearanceThemeLegacy asked for \(dark ? "light" : "dark"), and the Mac is \(dark ? "light" : "dark") after 0.3 s.", end.line)
        let deaf = Look(dark, nil)
        var paused = 0.0
        let not = await MacAppearance(isDark: { deaf.now() }, set: { await deaf.asked($0) }, pause: { s in await MainActor.run { paused += s } }).flip()
        check(not.no?.why == .failed && deaf.askedFor == [!dark] && paused > 2 && paused + 1 < P.within(.darkMode), "a Mac that stays as it is: not done, in time")
        check(not.line.contains("still \(dark ? "dark" : "light")") && not.line.contains(MacAppearance.name) && not.line.contains("docs/PRIVATE-CALLS.md"), not.line)
    }
    check(MacAppearance.missing(macOS: "28.0") == "Dark Mode: macOS 28.0 has no SLSSetAppearanceThemeLegacy, so no device is offered the Dark Mode key. It needs a new way (docs/PRIVATE-CALLS.md).", "a macOS without it")
}
@MainActor func panelChecks() async {
    let mine = win(9, "ControlCenter")
    var (got, s) = await watched(.controlCenter) { $0 < 3 ? desk : desk + [mine] }
    check((try? got.get()).map { $0.end == .opened(mine) && abs($0.after - 0.3) < 0.001 && $0.came == [mine] } == true && s.looks == 4, "looked before, then until it came")
    (got, s) = await watched(.controlCenter, before: desk + [mine]) { $0 < 5 ? desk + [mine] : desk }
    check((try? got.get())?.end == .closed(mine), "looked until it went")
    (got, s) = await watched(.gameOverlay) { _ in desk + [win(4, ""), notice] }
    check((try? got.get()).map { $0.end == .nothing && $0.came == [notice] } == true && s.looks == MacPanelWatch.looks + 1, "nothing: looked to the end, and what else of macOS's came is told, no other app's")
    check(s.paused >= 2 && s.paused <= 3 && s.paused + 6 < P.within(.gameOverlay) + 1, "about two and a half seconds, well inside the key's time")
    (got, s) = await watched(.forceQuit, no: MacKeyPolicy.No(.failed)) { _ in desk }
    check(got == .failure(MacKeyPolicy.No(.failed)) && s.looks == 1, "not pressed: nothing to look for")
}

// MARK: - Words

for key in [nil] + MacKey.allCases.map({ $0 as MacKey? }) { for why in Why.allCases {
    let words = P.words(why, key)
    check((words == nil) == (why == .cancelled), "\(why) for \(key?.rawValue ?? "an unknown key"): words, but none for a no of the person's own")
    check(words.map { $0.count <= MacKeyAnswer.maxSay && $0.hasSuffix(".") && !$0.contains("'") && !$0.contains("—") && SafeText.label($0, limit: 200) == $0 } ?? true, "they fit, and read well: \(words ?? "")")
} }
for key in MacKey.allCases {
    // The device stops waiting by itself (MacKeyLink.patience): the Mac's words come before that, whatever the Mac waits for.
    check(P.within(key) >= 3 && MacKeyLink.patience(key).map { P.within(key) + 1 < $0 } ?? true, "\(key): said to be waited for in time, \(P.within(key)) s")
}
check(P.within(.open) == 5, "Open: a few seconds")
check(P.words(.waiting, .open)?.contains("take a look at its screen") == true && P.words(.busy, .open)?.contains("take a look at its screen") == true, "a question on the Mac's screen is pointed to")
check(P.taken(.open, device: "iPad") == "Key from iPad: Open, taken.", "a press as it begins")
check(P.late(.open, nil, after: 41.6, device: "iPad") == "Key from iPad: Open, done in the end, 42 s after it was taken."
      && P.late(.open, .failed, after: 7, device: "iPad") == "Key from iPad: Open, not done (failed) in the end, 7 s after it was taken.", "and as it ends after its device was told")
check(P.stillHears([]) == nil && P.stillHears(["Podcast Mic"])?.contains("“Podcast Mic”") == true, "a microphone that cannot be muted is said")
let secret = MacKeyAsk(key: "open", n: 1, with: "https://example.com/secret")
check(P.line(secret, MacKeyAnswer(key: "open", n: 1, done: true, say: "secret"), device: "iPhone") == "Key from iPhone: Open, done.", "the log names the key and never what it was given")
check(P.line(MacKeyAsk(key: "my secret\n", n: 1), MacKeyAnswer(key: "x", done: false, why: .unknown), device: "iPad") == "Key from iPad: a key this Sill doesn't know, not done (unknown).", "nor a device's own word")
check(P.line(MacKeyAsk(key: "shortcut", n: 1, look: true), MacKeyAnswer(key: "shortcut", items: [.init(id: "1", name: "secret")]), device: "iPad") == "Key from iPad: Shortcut looked at, 1 listed.", "a list by its number")
check(P.line(MacKeyAsk(key: "muteMic", n: 1), MacKeyAnswer(key: "muteMic", done: true, on: false), device: "iPad") == "Key from iPad: Mute Mac Mic, off.", "a toggle by how it stands")
check(P.line(MacKeyAsk(key: "shortcut", n: 1, look: true), MacKeyAnswer(key: "shortcut", why: .off), device: "iPad") == "Key from iPad: Shortcut, not done (off).", "a look refused")
check(Set(MacKey.allCases.map(P.name)).count == MacKey.allCases.count, "every key has its own name")

// MARK: - The hub, with a stand-in Mac

@MainActor final class Standin: MacKeyDoing {
    var did: [String] = []
    var playing = 0, mutedNow = false, runEnds: No? = nil, sleeps = true, awakeWorks = true, pick: Result<String, No> = .success("#010203")
    var disks: (gone: [String], busy: [String]) = (["A"], [])
    /// The keys that never come back, until `answer`.
    var never: Set<String> = []
    private var held: [(String, CheckedContinuation<Void, Never>)] = []
    var holds: Int { held.count }
    func hold(_ what: String) async { if never.contains(what) { await withCheckedContinuation { held.append((what, $0)) } } }
    func answer(_ what: String) { let mine = held.filter { $0.0 == what }; held.removeAll { $0.0 == what }; never.remove(what); mine.forEach { $0.1.resume() } }
    var opens: Result<Int32?, No> = .success(42)
    let folders = MacFolderMemory()
    func shortcuts() async -> Result<[MacKeyAnswer.Item], No> { did.append("list"); await hold("list"); return .success(many) }
    func run(shortcut id: String) async -> No? { did.append("run \(id.prefix(4))"); await hold("run"); return runEnds }
    func output() async -> Result<String, No> { .success("out \(playing)") }
    func nextOutput() async -> Result<String, No> { await hold("out"); playing += 1; did.append("out"); return .success("out \(playing)") }
    func microphones() async -> Result<MacMics, No> { .success(MacMics(muted: mutedNow, unmutable: ["Raw"])) }
    func mute(_ on: Bool) async -> Result<MacMics, No> { mutedNow = on; did.append("mute \(on)"); return .success(MacMics(muted: on, unmutable: ["Raw"])) }
    func stayAwake(_ on: Bool) async -> Bool { did.append("awake \(on)"); await hold("awake"); return awakeWorks }
    func eject() async -> Result<(gone: [String], busy: [String]), No> { did.append("eject"); await hold("eject"); return .success(disks) }
    func pickColor() async -> Result<String, No> { did.append("pick"); await hold("pick"); return pick }
    func canSleep() async -> Bool { sleeps }
    var switchesAppearance = true, appearance: No?
    func switchAppearance() async -> No? { did.append("appearance"); await hold("appearance"); return appearance }
    func sleep() { did.append("sleep") }
    func open(_ place: MacPlace) async -> Result<Int32?, No> { did.append("open \(place)"); await hold("open"); return opens }
    func quit() { did.append("quit") }
}

@MainActor final class Rig {
    let mac = Standin()
    let hub: MacKeyHub
    final class Phone {}
    let phone = Phone(), pad = Phone()
    var a: ObjectIdentifier { ObjectIdentifier(phone) }
    var b: ObjectIdentifier { ObjectIdentifier(pad) }
    var standing: [ObjectIdentifier: MacKeyHub.Standing] = [:]
    var sent: [(to: ObjectIdentifier, answer: MacKeyAnswer)] = []
    var log: [String] = []
    var awake: [String?] = []
    var panels: [MacKey: Result<String?, MacKeyPolicy.No>] = [:]
    var opened: [Int32?] = []
    var folderOut: [Bool] = []
    /// As an answer goes, before the hub does anything more: what has to be so by then waits for no look at `sent`.
    var asSent: () -> Void = {}
    var n = 0
    /// Every rig stays until the end: what one started may still be on its way.
    static var kept: [Rig] = []
    init() {
        hub = MacKeyHub(doer: mac)
        defer { Self.kept.append(self) }
        let s = MacKeyHub.Standing(offered: all, paired: true, locked: false, shortcuts: true)
        standing = [ObjectIdentifier(phone): s, ObjectIdentifier(pad): s]
        hub.standing = { [unowned self] in standing[$0] }
        hub.send = { [unowned self] in sent.append((to: $1, answer: $0)); asSent() }
        hub.say = { [unowned self] in log.append($0) }
        hub.moveWindow = { [unowned self] in mac.did.append("move \($0.rawValue)"); await mac.hold("move"); return $0 == .nextDisplay ? MacKeyPolicy.No(.nothing) : nil }
        hub.switchApp = { [unowned self] _ in mac.did.append("switch"); return nil }
        hub.pressHotKey = { [unowned self] key in mac.did.append("press \(key.rawValue)"); return key == .stageManager ? MacKeyPolicy.No(.noKeys) : nil }
        hub.openPanel = { [unowned self] key, device in mac.did.append("open \(key.rawValue) for \(device)"); await mac.hold("panel"); return panels[key] ?? .success(nil) }
        hub.opened = { [unowned self] pid, _ in opened.append(pid) }
        hub.onFolderOut = { [unowned self] in folderOut.append($0) }
        hub.onStayAwake = { [unowned self] in awake.append($0) }
        hub.sleepsAfter = 0.05
        hub.shortcutAnswersAfter = 0.2
    }
    @discardableResult
    func ask(_ key: String, look: Bool? = nil, with: String? = nil, on: Bool? = nil, from id: ObjectIdentifier? = nil, at now: Double? = nil) -> Int {
        n += 1
        hub.asked(MacKeyAsk(key: key, n: n, look: look, with: with, on: on), by: id ?? a, name: (id ?? a) == a ? "iPhone" : "iPad", at: now ?? Double(n))
        return n
    }
    func settle(_ seconds: Double = 0.03) async { try? await Task.sleep(for: .seconds(seconds)) }
    /// Until `done`, two seconds at most: a busy Mac takes its time.
    func until(_ done: () -> Bool) async { for _ in 0..<400 { if done() { return }; await settle(0.005) } }
    func answer(_ n: Int) async -> MacKeyAnswer? { await until { sent.contains { $0.answer.n == n } }; return sent.last { $0.answer.n == n }?.answer }
}

// MARK: What macOS does not answer (2026-12-27: Open stood on the main thread behind a question nobody saw)

@MainActor func waitingChecks() async {
    // Open, never answered: the device hears so within the limit, a second press begins nothing, everything else goes on.
    // Its time does not end while the others are asked for, however long this Mac takes over them (2026-12-29).
    var r = Rig()
    r.hub.within = { _ in 60 }
    r.mac.never = ["open"]
    var began: ContinuousClock.Instant
    let held = r.ask("open", with: "~/Documents")
    await r.until { r.mac.holds == 1 }
    check(r.log == ["Key from iPhone: Open, taken."], "the log names the key before the Mac has answered: \(r.log)")
    var x = await r.answer(r.ask("open", with: "~/Desktop", from: r.b))
    check(x?.why == "busy" && x?.say == P.words(.busy, .open) && r.mac.did.count == 1, "a second folder while the first waits, from another device too: said, not begun")
    r.mac.never = []
    x = await r.answer(r.ask("open", with: "getsill.app")); check(x?.done == true && r.opened == [42], "an address is opened all the same")
    x = await r.answer(r.ask("leftHalf")); check(x?.done == true && !r.sent.contains { $0.answer.n == held }, "and no other key waits for it")
    r.mac.answer("open"); x = await r.answer(held)
    check(x?.done == true && r.opened == [42, 42] && r.hub.out.isEmpty, "answered within its time: opened")
    r.hub.within = { _ in 0.3 }
    r.mac.never = ["open"]
    let first = r.ask("open", with: "~/Documents")
    x = await r.answer(first)
    check(x?.why == "waiting" && x?.done == false && x?.say == P.words(.waiting, .open), "not answered in time: the device hears it, and where to look")
    check(r.hub.out == ["open a folder"], "it is still out")
    let count = r.mac.did.count
    x = await r.answer(r.ask("open", with: "~/Documents")); check(x?.why == "busy" && r.mac.did.count == count, "pressed again after that: still not begun twice")
    let (sent, opened, lines) = (r.sent.count, r.opened, r.log.count)
    r.mac.answer("open"); await r.until { r.hub.out.isEmpty }; await r.settle()
    check(r.hub.out.isEmpty && r.sent.count == sent && r.opened == opened, "answered in the end: the device hears nothing twice, and its picture stays where it is")
    check(r.log.count == lines + 1 && r.log.last?.hasPrefix("Key from iPhone: Open, done in the end, ") == true, "one line says so: \(r.log.last ?? "")")
    x = await r.answer(r.ask("open", with: "~/Documents")); check(x?.done == true && r.mac.did.count == count + 1, "and the key opens again")
    await r.settle(0.4)
    check(r.sent.filter { $0.answer.n == x?.n }.count == 1 && !r.log.contains { $0.contains("in the end") && $0.contains("(") } && r.log.filter { $0.contains("in the end") }.count == 1, "one answered in time is not said late")
    r.mac.never = ["open"]; r.mac.opens = .failure(MacKeyPolicy.No(.failed))
    x = await r.answer(r.ask("open", with: "~/Documents")); check(x?.why == "waiting", "waits again")
    r.mac.answer("open"); await r.until { r.log.last?.contains("in the end") == true }
    check(r.log.last?.hasPrefix("Key from iPhone: Open, not done (failed) in the end, ") == true, "the person said no: the log says it")
    x = await r.answer(r.ask("open", with: "~/Documents")); check(x?.why == "failed", "one that fails at once says so at once")

    // A window's app that hangs: the keys behind it have their turn after the limit.
    r = Rig()
    r.hub.within = { _ in 0.2 }
    r.mac.never = ["move"]
    let stuck = r.ask("leftHalf"), next = r.ask("rightHalf"), sound = r.ask("soundOutput")
    x = await r.answer(sound); check(x?.done == true, "a key behind one that waits is done")
    let (p, q) = (await r.answer(stuck), await r.answer(next))
    check(p?.why == "waiting" && p?.say == P.words(.waiting, .leftHalf) && q?.why == "busy" && r.mac.did.filter { $0.hasPrefix("move") } == ["move leftHalf"], "one window key at a time")
    r.mac.answer("move"); await r.until { r.hub.out.isEmpty }; check(r.hub.out.isEmpty, "and none left out")

    // Stay Awake turned on later than its time: it is on, and everyone who asked about it hears so, its own device too.
    r = Rig()
    r.hub.within = { _ in 0.2 }
    r.mac.never = ["awake"]
    r.ask("stayAwake", look: true, from: r.b)
    let on = r.ask("stayAwake")
    x = await r.answer(on); check(x?.why == "waiting" && r.hub.awakeBy == nil, "not on before the Mac says so")
    r.mac.answer("awake"); await r.until { r.hub.awakeBy != nil }
    check(r.hub.awakeBy == "iPhone" && r.awake == ["iPhone"] && Set(r.sent.filter { $0.answer == MacKeyAnswer(key: "stayAwake", on: true) }.map(\.to)) == [r.a, r.b], "on in the end, and both hear of it")

    // One of macOS's own things at a time, whatever the key; a second press while it is looked for is answered at once.
    r = Rig()
    r.hub.within = { _ in 60 }
    r.mac.never = ["panel"]
    let panel = r.ask("controlCenter")
    await r.until { r.mac.holds == 1 }
    x = await r.answer(r.ask("notificationCenter")); check(x?.why == "busy" && r.mac.did == ["open controlCenter for iPhone"], "a second one while the first is looked for")
    x = await r.answer(r.ask("leftHalf")); check(x?.done == true && !r.sent.contains { $0.answer.n == panel }, "no other key waits for it")
    r.mac.answer("panel"); x = await r.answer(panel); check(x?.done == true, "found within its time")
    r.hub.within = { _ in 0.3 }
    r.mac.never = ["panel"]
    x = await r.answer(r.ask("controlCenter")); check(x?.why == "waiting", "and its wait has an end")
    r.mac.answer("panel"); await r.until { r.hub.out.isEmpty }; check(r.hub.out.isEmpty, "none left out")

    // The disks.
    r = Rig()
    r.hub.within = { _ in 0.2 }
    r.mac.never = ["eject"]
    x = await r.answer(r.ask("ejectDisks")); check(x?.why == "waiting" && x?.say?.contains("Don’t unplug") == true, "a disk still writing: not to be unplugged")
    x = await r.answer(r.ask("ejectDisks", from: r.b)); check(x?.why == "busy" && r.mac.did == ["eject"], "and not ejected twice")
    r.hub.quit(); let quiet = r.log.count
    r.mac.answer("eject"); await r.settle(); check(r.log.count == quiet && r.hub.out.isEmpty, "Sill quits: nothing more is said")

    // MARK: Open's own steps, with calls that hold their thread as macOS's do
    final class Calls: @unchecked Sendable {
        private let lock = NSLock()
        private var mine: [String] = []
        /// Made on the main thread, or on one of the few that all of Swift's tasks share.
        var shared = 0
        let gate = DispatchSemaphore(value: 0)
        func did(_ what: String) { lock.lock(); mine.append(what); if Thread.isMainThread || String(cString: __dispatch_queue_get_label(nil)).contains("cooperative") { shared += 1 }; lock.unlock() }
        var all: [String] { lock.lock(); defer { lock.unlock() }; return mine }
    }
    func opening(_ calls: Calls, holds: String = "", folder: Bool = true, package: Bool = false, end: CommandRun.End = .exited(0)) -> MacOpening {
        let step: @Sendable (String) -> Void = { calls.did($0); if holds == $0 { calls.gate.wait() } }
        return MacOpening(isFolder: { step("folder"); calls.did($0); return folder }, isPackage: { _ in step("package"); return package },
                          command: { arguments, seconds in await MacKeyAway.run { step("command"); calls.did(arguments.joined(separator: " ") + " in \(Int(seconds))"); return end } },
                          shower: { _ in step("shower"); return 7 })
    }
    func why(_ end: Result<Int32?, MacKeyPolicy.No>) -> MacKeyPolicy.No? { if case .failure(let no) = end { return no } else { return nil } }
    var calls = Calls()
    var end = await opening(calls).open(.folder("/tmp/../usr/lib/"))
    check((try? end.get()) == 7 && calls.all == ["folder", "/usr/lib", "package", "command", "-b com.apple.finder /usr/lib in 120", "shower"] && calls.shared == 0,
          "a folder: looked at, opened in Finder by its whole path, each step on a thread of its own (\(calls.shared) not): \(calls.all)")
    calls = Calls(); end = await opening(calls).open(.web(URL(string: "https://getsill.app/a")!))
    check((try? end.get()) == 7 && calls.all == ["command", "https://getsill.app/a in 120", "shower"], "an address: \(calls.all)")
    calls = Calls(); end = await opening(calls, folder: false).open(.folder("/gone")); check(why(end)?.why == .gone && !calls.all.contains("command"), "no such folder")
    calls = Calls(); end = await opening(calls, package: true).open(.folder("/An.app")); check(why(end)?.why == .notThat && !calls.all.contains("command"), "an app is not opened")
    calls = Calls(); end = await opening(calls, end: .exited(1)).open(.folder("/usr")); check(why(end) == MacKeyPolicy.No(.failed, P.folderNotOpened) && !calls.all.contains("shower"), "Finder was not let have it: said, with where to allow it")
    calls = Calls(); end = await opening(calls, end: .stopped).open(.web(URL(string: "https://a.b")!)); check(why(end) == MacKeyPolicy.No(.failed), "an address that was not opened")
    check(MacOpening.path == "/usr/bin/open" && MacOpening.full("~") == NSHomeDirectory() && MacOpening.full("~/Documents").hasSuffix("/Documents") && MacOpening.full("~/-R").hasPrefix("/"),
          "Apple's own command, and always a whole path")
    check(MacOpening.errand(.folder("/")) != MacOpening.errand(.web(URL(string: "https://a.b")!)), "a folder and an address do not wait for each other")
    check(P.folderNotOpened.count <= MacKeyAnswer.maxSay && P.folderNotOpened.hasSuffix(".") && !P.folderNotOpened.contains("'"), "its words fit")

    // How it ended, told for a folder alone, by its whole path, and only once the command has.
    var saw: [String] = []
    for (place, folder, package, ended) in [(MacPlace.folder("~/Desktop/"), true, false, CommandRun.End.exited(0)), (.folder("/usr"), true, false, .exited(1)), (.folder("/usr"), true, false, .stopped),
                                            (.folder("/gone"), false, false, .exited(0)), (.folder("/An.app"), true, true, .exited(0)), (.web(URL(string: "https://a.b")!), true, false, .exited(0))] {
        _ = await opening(Calls(), folder: folder, package: package, end: ended).open(place) { path, end in saw.append("\(path) \(end)") }
    }
    check(saw == ["\(NSHomeDirectory())/Desktop exited(0)", "/usr exited(1)", "/usr stopped"], "what became of a folder: \(saw)")

    // Whichever step macOS holds, for good: the main actor goes on, and the errand is answered in its time.
    for held in ["folder", "package", "command", "shower"] {
        calls = Calls()
        let errands = MacKeyErrands(), o = opening(calls, holds: held)
        var late: [Double] = [], beats = 0, longest = 0.0, last = ContinuousClock.now
        let heart = Task { @MainActor in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(5))
                longest = max(longest, (ContinuousClock.now - last) / .seconds(1)); last = .now; beats += 1
            }
        }
        began = .now
        let end = await errands.run("open", within: 0.3, { await o.open(.folder("/usr")) }, late: { late.append($1); _ = $0 })
        let took = (ContinuousClock.now - began) / .seconds(1)
        guard case .waiting = end else { check(false, "\(held) held: answered as waiting"); heart.cancel(); calls.gate.signal(); continue }
        check(took >= 0.29 && took < 3 && beats >= 3 && longest < 1, "\(held) held: answered after \(took) s, the main actor never away longer than \(longest) s")
        if case .out = await errands.run("open", within: 0.3, { await o.open(.folder("/usr")) }, late: { _, _ in late.append(-1) }) {} else { check(false, "\(held) held: not begun twice") }
        check(calls.all.filter { $0 == "folder" }.count == 1 && errands.out == ["open"] && late.isEmpty, "\(held) held: one is out, and nothing is said of its end yet")
        calls.gate.signal()
        for _ in 0..<400 where !errands.out.isEmpty { await r.settle(0.005) }
        await r.settle()
        check(errands.out.isEmpty && late.count == 1 && (late.first ?? 0) >= 0.29, "\(held) let go: its end is told once: \(late)")
        heart.cancel()
    }
    // Side by side, and more than this Mac has cores: none of Swift's own threads is taken.
    calls = Calls()
    let many = calls, errands = MacKeyErrands()
    let waiting = (0..<40).map { i in Task { @MainActor in if case .waiting = await errands.run("\(i)", within: 0.3, { await MacKeyAway.run { many.gate.wait() } }, late: { _, _ in }) { return true } else { return false } } }
    for _ in 0..<400 where errands.out.count < 40 { await r.settle(0.005) }
    let through = await Task.detached { 1 }.value
    check(through == 1 && errands.out.count == 40, "forty that never come back hold up nothing else")
    var told = 0
    for t in waiting where await t.value { told += 1 }
    check(told == 40, "each is answered in its time")
    for _ in 0..<40 { calls.gate.signal() }
    for _ in 0..<400 where !errands.out.isEmpty { await r.settle(0.005) }
    check(errands.out.isEmpty, "and none is left")
}

// MARK: Documents, Desktop and Downloads: what Sill saw last, for Settings › Permissions (MacFolders)

@MainActor func folderChecks() async {
    typealias F = MacFolders
    let home = "/Users/a"
    // Which of the three a path is, by the path alone.
    let paths: [(String, F.Folder?)] = [("/Users/a/Documents", .documents), ("/Users/a/Documents/Taxes/2026", .documents), ("/Users/a/Desktop", .desktop), ("/Users/a/Downloads/x", .downloads),
                                        ("/users/a/documents", .documents), ("/Users/a/Documents Old", nil), ("/Users/a/Pictures/Documents", nil), ("/Users/a", nil), ("/Users/b/Documents", nil),
                                        ("/Volumes/Stick/Users/a/Desktop", nil), ("/", nil)]
    for (path, folder) in paths { check(F.folder(of: path, home: home) == folder, "\(path) is \(String(describing: folder))") }
    for folder in F.Folder.allCases {
        guard case .folder(let typed) = folder.place else { check(false, "a folder's place"); continue }
        check(F.folder(of: MacOpening.full(typed)) == folder && MacOpening.errand(folder.place) == MacOpening.folderErrand, "\(folder.name): the button opens the folder of its own line, as the key does")
    }
    // What moves each, and only it: an open that worked, one that did not, and nothing else.
    for folder in F.Folder.allCases {
        let path = "\(home)/\(folder.name)/In It"
        for before in [nil, F.Seen.opened, .failed] {
            var start = F()
            if let before { start.saw(path, .exited(before == .opened ? 0 : 1), home: home) }
            check(start.last == (before.map { [folder: $0] } ?? [:]), "\(folder) \(String(describing: before))")
            for (end, after) in [(CommandRun.End.exited(0), F.Seen.opened), (.exited(1), .failed), (.exited(-15), .failed), (.stopped, before), (.noStart, before)] as [(CommandRun.End, F.Seen?)] {
                var f = start; f.saw(path, end, home: home)
                check(f.last == (after.map { [folder: $0] } ?? [:]), "\(folder), \(String(describing: before)) before, \(end): \(f.last)")
                check(F(kept: f.kept) == f, "kept as it was")
            }
            var f = start; f.saw("/usr", .exited(1), home: home); check(f == start, "another folder says nothing of the three")
        }
    }
    check(F(kept: nil) == F() && F(kept: "x") == F() && F(kept: ["documents": "opened", "movies": "opened", "desktop": "asked", "downloads": 1]).kept == ["documents": "opened"], "what is not known is left out")

    // The words of each.
    let f = F(kept: ["documents": "opened", "desktop": "failed"])
    check(f.line(.documents) == F.Line(words: "Opened last time", mark: .good, button: nil), "one that opened")
    check(f.line(.desktop) == F.Line(words: "Didn’t open last time", mark: .warning, button: "Try Again"), "one that did not")
    check(f.line(.downloads) == F.Line(words: "Not opened yet", mark: .none, button: "Allow…"), "one that nobody opened")
    check(f.explanation.hasSuffix(" If one didn’t open, check that it’s on for Sill in Privacy & Security › Files & Folders.") && !F().explanation.contains("didn’t") && F().explanation.hasSuffix("."), "where to look, once one did not open")
    check(P.folderNotOpened.contains("System Settings › \(F.place).") && F.openSettings == "Open System Settings…", "the device's words and the row's button name one place")
    check(F.title == "Documents, Desktop, and Downloads" && !(F.title + f.explanation).contains("'"), "its title")

    // Kept across launches, written only when something changed, and nothing opened by looking.
    var written: [[String: String]] = [], told: [F] = []
    let memory = MacFolderMemory(kept: ["downloads": "opened"]) { written.append($0) }
    memory.changed = { told.append($0) }
    check(memory.now.line(.downloads).mark == .good && written.isEmpty && told.isEmpty, "as the last launch left it, and nothing written for a look")
    let desktop = MacOpening.full("~/Desktop")
    memory.saw(desktop, .exited(0)); memory.saw(desktop, .exited(0)); memory.saw(desktop, .stopped); memory.saw("/usr", .exited(1))
    check(written == [["downloads": "opened", "desktop": "opened"]] && told == [memory.now], "written and told once: \(written)")
    check(MacFolderMemory(kept: written.last).now == memory.now, "the next launch reads it")

    // The row's buttons: the key's own way of opening, away from the main thread and with its end.
    let r = Rig()
    check(r.mac.did.isEmpty && r.hub.folders === r.mac.folders, "a hub that starts opens nothing")
    await r.hub.openHere(.desktop)
    check(r.mac.did == ["open \(MacPlace.folder("~/Desktop"))"] && r.folderOut == [true, false] && r.sent.isEmpty && r.opened.isEmpty, "Allow… opens that folder at the Mac, and no device hears of it: \(r.mac.did)")
    check(r.log == ["Key from this Mac's Settings: Open, taken.", "Key from this Mac's Settings: Open, done."], "two lines: \(r.log)")
    _ = await r.answer(r.ask("open", with: "getsill.app"))
    check(r.folderOut == [true, false], "an address by itself is no folder")
    r.hub.within = { _ in 0.1 }
    r.mac.never = ["open"]
    await r.hub.openHere(.documents)
    check(r.folderOut == [true, false, true] && r.log.last == "Key from this Mac's Settings: Open, not done (waiting).", "while macOS asks, no other is begun: \(r.log.last ?? "")")
    await r.hub.openHere(.downloads)
    let x = await r.answer(r.ask("open", with: "~/Downloads"))
    check(r.mac.did.count == 3 && x?.why == "busy" && r.log.contains("Key from this Mac's Settings: Open, not done (busy)."), "neither from Settings nor from a device")
    _ = await r.answer(r.ask("open", with: "getsill.app"))
    check(r.folderOut == [true, false, true], "an address is no folder")
    r.mac.answer("open"); await r.until { r.folderOut.count == 4 }; await r.settle()
    check(r.folderOut == [true, false, true, false] && r.log.contains { $0.hasPrefix("Key from this Mac's Settings: Open, done in the end, ") }, "answered: the others can be begun again")
    r.mac.opens = .failure(MacKeyPolicy.No(.failed, P.folderNotOpened)); await r.hub.openHere(.documents)
    check(r.log.last == "Key from this Mac's Settings: Open, not done (failed).", "one that did not open")
    r.hub.quit(); let did = r.mac.did.count; await r.hub.openHere(.documents); check(r.mac.did.count == did, "Sill quits: nothing is begun")
}

@MainActor func hubChecks() async {
    await folderChecks()
    var r = Rig()
    var x = await r.answer(r.ask("soundOutput"))
    check(x?.done == true && x?.say == "out 1" && r.mac.did == ["out"] && r.sent.count == 1 && r.sent[0].to == r.a, "a press is done once and answered to that device alone")
    x = await r.answer(r.ask("soundOutput", look: true))
    check(x?.done == nil && x?.say == "out 1" && r.mac.did == ["out"], "a look does nothing")
    x = await r.answer(r.ask("leftHalf")); check(x?.done == true && r.mac.did.last == "move leftHalf", "a window key goes to the coordinator")
    x = await r.answer(r.ask("nextDisplay")); check(x?.done == false && x?.why == "nothing" && x?.say == P.words(.nothing, .nextDisplay), "one that could not be done says why, in words")
    x = await r.answer(r.ask("switchApp")); check(x?.done == true && r.mac.did.last == "switch", "Switch App")
    x = await r.answer(r.ask("stageManager")); check(x?.why == "noKeys" && r.mac.did.last == "press stageManager", "Stage Manager without a shortcut")
    x = await r.answer(r.ask("quickNote")); check(x?.done == true && x?.say == nil && r.mac.did.last == "press quickNote", "Quick Note by its shortcut")
    r.panels = [.controlCenter: .success("It is over there."), .gameOverlay: .failure(MacKeyPolicy.No(.nothing)), .askSiri: .failure(MacKeyPolicy.No(.failed, "Not now."))]
    for key in MacPanel.keys {
        x = await r.answer(r.ask(key.rawValue))
        let not = key == .gameOverlay || key == .askSiri
        check(x?.done == !not && r.mac.did.last == "open \(key.rawValue) for iPhone", "\(key): done only where the Mac showed it")
        check(x?.say == [.controlCenter: "It is over there.", .gameOverlay: P.words(.nothing, .gameOverlay)!, .askSiri: "Not now."][key], "\(key): what there is to say of it")
    }
    x = await r.answer(r.ask("fill", look: true)); check(x?.why == nil && x?.done == nil && r.mac.did.last == "open askSiri for iPhone", "a look at a key with nothing to say")
    x = await r.answer(r.ask("fold")); check(x?.why == "unknown" && x?.key == "fold", "a key of later is answered")

    x = await r.answer(r.ask("darkMode")); check(x?.done == true && x?.say == nil && r.mac.did.last == "appearance" && r.hub.switchesAppearance, "Dark Mode, done once the Mac looks so")
    r.mac.appearance = MacKeyPolicy.No(.failed)
    x = await r.answer(r.ask("darkMode")); check(x?.done == false && x?.say?.contains("light and dark") == true, "a macOS that no longer does it: said")
    // Open: only a place, and the device follows it.
    x = await r.answer(r.ask("open", with: "getsill.app")); check(x?.done == true && r.mac.did.last?.contains("https://getsill.app") == true && r.opened == [42], "an address opened, and followed")
    let opened = r.mac.did.count
    for bad in [nil, "file:///etc/passwd", "ssh://x.y", "Notes"] { x = await r.answer(r.ask("open", with: bad)); check(x?.why == "notThat", "not opened: \(bad ?? "nothing")") }
    check(r.mac.did.count == opened, "and the Mac was not asked")

    // Toggles: as said, told to every device that asked about them.
    r = Rig()
    x = await r.answer(r.ask("stayAwake", look: true, from: r.b)); check(x?.on == false, "off to begin with")
    x = await r.answer(r.ask("stayAwake")); check(x?.on == true && x?.done == true && r.hub.awakeBy == "iPhone" && r.awake == ["iPhone"], "on, and by whom")
    check(r.sent.last?.answer == MacKeyAnswer(key: "stayAwake", n: x?.n, done: true, on: true) && r.sent.contains { $0.to == r.b && $0.answer == MacKeyAnswer(key: "stayAwake", on: true) }, "the other device hears of it, without a number")
    check(r.sent.filter { $0.to == r.a }.count == 1, "the one that pressed hears once")
    x = await r.answer(r.ask("stayAwake", on: true)); check(x?.on == true && r.mac.did == ["awake true"], "on again: nothing to do")
    r.hub.endStayAwake(); await r.until { r.hub.awakeBy == nil }
    check(r.hub.awakeBy == nil && r.awake == ["iPhone", nil] && r.mac.did.last == "awake false" && r.sent.suffix(2).allSatisfy { $0.answer == MacKeyAnswer(key: "stayAwake", on: false) } && Set(r.sent.suffix(2).map(\.to)) == [r.a, r.b],
          "off at the Mac: both hear of it")
    r.hub.endStayAwake(); await r.settle(); check(r.mac.did.count == 2, "off already: nothing")
    r.mac.awakeWorks = false
    x = await r.answer(r.ask("stayAwake")); check(x?.done == false && x?.why == "failed" && r.hub.awakeBy == nil, "macOS said no: not on")
    x = await r.answer(r.ask("muteMic")); check(x?.on == true && x?.say == P.stillHears(["Raw"]) && r.mac.did.last == "mute true", "muted, the one that cannot be named")
    x = await r.answer(r.ask("muteMic", on: false)); check(x?.on == false && x?.say == nil && r.mac.did.last == "mute false", "and back")
    r.ask("muteMic", look: true, from: r.b); await r.settle()
    x = await r.answer(r.ask("muteMic", on: true)); check(r.sent.contains { $0.to == r.b && $0.answer == MacKeyAnswer(key: "muteMic", on: true) }, "one that looked hears of a press")
    r.standing[r.b]?.locked = true; let heardB = r.sent.filter { $0.to == r.b }.count
    r.hub.left(r.b); r.standing[r.b]?.locked = false
    x = await r.answer(r.ask("muteMic")); check(r.sent.filter { $0.to == r.b }.count == heardB, "a device that left hears nothing more")

    // Whose press counts, and when.
    r = Rig()
    r.standing[r.a]?.paired = false
    x = await r.answer(r.ask("sleep")); check(x?.why == "notPaired" && r.mac.did.isEmpty, "an unpaired device presses nothing")
    r.standing[r.a]?.paired = true; r.standing[r.a]?.locked = true
    x = await r.answer(r.ask("shortcut", look: true)); check(x?.why == "locked" && x?.items == nil && x?.done == nil && r.mac.did.isEmpty, "a locked Mac lists nothing")
    r.standing[r.a] = nil
    r.ask("sleep"); await r.settle(); check(r.mac.did.isEmpty && r.sent.count == 2, "a device that left is not answered")
    r = Rig()
    for _ in 0..<15 { r.ask("switchApp", at: 100) }
    await r.until { r.sent.count == 15 }
    check(r.mac.did.count == 10 && r.sent.filter { $0.answer.why == "busy" }.count == 5, "ten in a second, the rest refused: \(r.mac.did.count)")
    check(r.log.filter { $0.hasPrefix("Keys refused") }.count == 1, "and one line for them")
    x = await r.answer(r.ask("switchApp", at: 101.5)); check(x?.done == true, "a second later it goes again")

    // Judged again when its turn comes; what was read before a lock does not go out after it.
    r = Rig()
    r.mac.never = ["out"]
    r.ask("soundOutput"); let second = r.ask("leftHalf")
    await r.until { r.mac.holds == 1 }; r.standing[r.a]?.locked = true; r.mac.answer("out")
    x = await r.answer(second); check(x?.why == "locked" && !r.mac.did.contains("move leftHalf"), "locked before its turn: not done")
    r = Rig()
    r.mac.never = ["list"]
    let listing = r.ask("shortcut", look: true)
    await r.until { r.mac.holds == 1 }; r.standing[r.a]?.locked = true; r.mac.answer("list")
    x = await r.answer(listing); check(x?.why == "locked" && x?.items == nil, "locked while the Mac read the list: no name goes out")

    // Shortcuts.
    r = Rig()
    x = await r.answer(r.ask("shortcut", look: true)); check(x?.items?.count == 500 && x?.more == true, "the list, cut")
    r.mac.never = ["list"]
    let one = r.ask("shortcut", look: true), two = r.ask("shortcut", look: true, from: r.b)
    await r.until { r.mac.holds == 1 }; r.mac.answer("list")
    let (p, q) = (await r.answer(one), await r.answer(two))
    check(p?.items?.count == 500 && q?.items?.count == 500 && r.mac.did == ["list", "list"], "two who ask at once: the list is read once for both")
    r.mac.did = ["list"]
    for bad in [nil, "My Day", "--help", ""] { x = await r.answer(r.ask("shortcut", with: bad)); check(x?.why == "notThat", "not run: \(bad ?? "nothing")") }
    check(r.mac.did == ["list"], "only the list was read")
    x = await r.answer(r.ask("shortcut", with: id)); check(x?.done == true && r.mac.did.last == "run 6D0F", "run by its identifier")
    r.mac.runEnds = MacKeyPolicy.No(.gone)
    x = await r.answer(r.ask("shortcut", with: id)); check(x?.done == false && x?.why == "gone", "one deleted since")
    r.mac.runEnds = MacKeyPolicy.No(.failed); r.mac.never = ["run"]
    let long = r.ask("shortcut", with: id), again = r.ask("shortcut", with: id.lowercased())
    x = await r.answer(again); check(x?.why == "busy", "the same one twice at once: not run twice")
    x = await r.answer(long); check(x?.done == true && r.mac.holds == 1, "a long one is answered while it runs")
    r.mac.answer("run")
    await r.until { r.log.contains { $0.contains("stopped before it was done") } }
    check(r.sent.filter { $0.answer.n == long }.count == 1 && r.log.contains { $0.contains("stopped before it was done") }, "answered once; what became of it is in the log")
    r.mac.never = ["run"]
    let more = ["1", "2", "3", "4", "5"].map { r.ask("shortcut", with: "\($0)" + id.dropFirst()) }
    x = await r.answer(more[4]); check(x?.why == "busy" && x?.say?.contains("4") == true, "four at once")
    r.mac.answer("run")
    r.standing[r.a]?.shortcuts = false; r.standing[r.a]?.offered = P.offered(identity: true, appKit: true, shortcuts: false, macOS: 27, darkMode: true)
    x = await r.answer(r.ask("shortcut", look: true)); check(x?.why == "off" && x?.items == nil, "the switch off: no list")
    x = await r.answer(r.ask("shortcut", with: id)); check(x?.why == "off", "and none run")
    check(!r.log.contains { $0.contains(id) || $0.contains("é") }, "no shortcut in the log")

    // Disks, colors, sleep.
    r = Rig()
    x = await r.answer(r.ask("ejectDisks")); check(x?.done == true && x?.say == "You can unplug “A” now.", "ejected")
    r.mac.disks = (["A"], ["B"]); x = await r.answer(r.ask("ejectDisks")); check(x?.done == false && x?.say == "You can unplug “A” now. “B” is still in use.", "one in use")
    r.mac.disks = ([], []); x = await r.answer(r.ask("ejectDisks")); check(x?.why == "nothing" && x?.say == P.words(.nothing, .ejectDisks), "none")
    r.mac.never = ["pick"]
    let first = r.ask("pickColor"); x = await r.answer(r.ask("pickColor", from: r.b)); check(x?.why == "busy", "one picker at a time")
    x = await r.answer(r.ask("leftHalf")); check(x?.done == true && !r.sent.contains { $0.answer.n == first }, "nothing waits for the person to pick")
    r.mac.answer("pick"); x = await r.answer(first); check(x?.say == "#010203", "the color's code")
    r.mac.pick = .failure(MacKeyPolicy.No(.cancelled)); x = await r.answer(r.ask("pickColor")); check(x?.why == "cancelled" && x?.say == nil, "none picked: nothing to say")
    r = Rig()
    var asItWent: [String]?
    r.asSent = { [unowned r] in asItWent = r.mac.did }
    x = await r.answer(r.ask("sleep")); check(x?.done == true && asItWent == [], "answered before it sleeps")
    await r.until { r.mac.did == ["sleep"] }; check(r.mac.did == ["sleep"], "then it sleeps")
    // Removed as its answer goes, not once this check has seen it: on a busy Mac that was after the sleep (2026-12-29). The other
    // device's key has its turn when the sleep before it is over, one way or the other, so no wait says how long that is.
    r.asSent = { [unowned r] in r.standing[r.a]?.paired = false }
    r.ask("sleep"); x = await r.answer(r.ask("leftHalf", from: r.b)); r.asSent = {}
    check(x?.done == true && r.mac.did == ["sleep", "move leftHalf"], "not for a device removed meanwhile")
    r.standing[r.a]?.paired = true; r.mac.sleeps = false; x = await r.answer(r.ask("sleep")); check(x?.why == "failed", "a Mac that cannot sleep says so")
    r.hub.quit(); r.ask("leftHalf"); r.ask("shortcut", with: id); await r.settle(); check(r.mac.did == ["sleep", "move leftHalf", "quit"], "Sill quits: nothing more")

    await waitingChecks()

    // MARK: The device's side, joined to the hub by the bytes that go between them.
    r = Rig()
    let link = MacKeyLink()
    var late: [(Double, () -> Void)] = [], wire: [Data] = []
    link.after = { late.append(($0, $1)) }
    link.send = { [unowned r] ask in let bytes = Wire.encode(ask); wire.append(bytes); r.hub.asked(MacKeyAsk.read(bytes)!, by: r.a, name: "iPhone", at: Double(wire.count)) }
    r.hub.send = { answer, to in if to == ObjectIdentifier(r.phone) { link.received(MacKeyAnswer.read(Wire.encode(answer))!) } }
    var got: [MacKeyAnswer?] = []
    link.press(.fill) { got.append($0) }
    check(got == [nil] && wire.isEmpty, "a Mac from before the keys, or a locked one, is sent nothing")
    link.listed(["fill", "stayAwake", "muteMic", "pickColor", "ejectDisks", "shortcut"])
    check(link.offers(.fill) && !link.offers(.sleep), "what the Mac offers")
    link.press(.sleep) { got.append($0) }; check(got.count == 2 && got[1] == nil && wire.isEmpty, "and nothing it does not")
    link.press(.fill) { got.append($0) }; await r.until { got.count == 3 }
    check(got.last??.done == true && r.mac.did == ["move fill"], "a press, there and back")
    check(late.map(\.0) == [12], "with an end to the wait"); late[0].1(); check(got.count == 3, "which does nothing once it is answered")
    link.look(.stayAwake); await r.until { link.on[.stayAwake] != nil }
    check(link.on == [.stayAwake: false], "a toggle as the Mac says it")
    link.press(.stayAwake); await r.until { link.on[.stayAwake] == true }
    check(link.on == [.stayAwake: true] && String(decoding: wire.last!, as: UTF8.self).contains(#""on":true"#), "pressed: the other way from how it stood here, said and not flipped")
    r.hub.endStayAwake(); await r.until { link.on == [.stayAwake: false] }; check(link.on == [.stayAwake: false], "turned off at the Mac")
    r.mac.never = ["eject", "pick"]
    link.press(.ejectDisks) { got.append($0) }
    check(late.last?.0 == 180, "a disk may take its time"); late.last?.1(); check(got.count == 4 && got[3] == nil, "no answer in time: said as none")
    await r.until { r.mac.holds == 1 }; r.mac.answer("eject"); await r.until { r.hub.out.isEmpty }; await r.settle(); check(got.count == 4, "one that comes later is nobody's")
    let waits = late.count
    link.press(.pickColor) { got.append($0) }; check(late.count == waits, "a color takes as long as it takes")
    link.ended()
    check(got.count == 5 && got[4] == nil && link.offered == nil && link.on.isEmpty, "the session ended: nobody waits, nothing of that Mac stays")
    await r.until { r.mac.holds == 1 }; r.mac.answer("pick"); await r.settle(); check(got.count == 5, "and its answer is nobody's")
    check(MacKeyLink.patience(.shortcut) == 20 && P.Shortcuts.listWithin < 20 && P.Shortcuts.answersAfter < 20, "the Mac's own ends come first")
    link.listed(["muteMic"]); link.received(MacKeyAnswer(key: "fill", n: wire.count + 1, on: true)); check(link.on.isEmpty, "a key that is no toggle has no state")

    // MARK: The command's runner, with commands of no consequence
    let runner = CommandRun()
    var out = await runner.run("/bin/echo", ["My Day (\(id))"], within: 10)
    check(out.end == .exited(0) && P.Shortcuts.read(String(decoding: out.output, as: UTF8.self)).first?.name == "My Day", "what it printed")
    out = await runner.run("/bin/sh", ["-c", "echo no >&2; exit 3"], within: 10); check(out == .init(end: .exited(3), output: Data()), "how it ended, and nothing of its errors")
    out = await runner.run("/bin/cat", [], within: 10); check(out.end == .exited(0), "it gets no input to wait for")
    out = await runner.run("/usr/bin/head", ["-c", "300000", "/dev/zero"], within: 10, most: 1000); check(out.end == .exited(0) && out.output.count == 1000, "a long print is read to its end and cut")
    out = await runner.run("/nowhere/shortcuts", [], within: 10); check(out.end == .noStart, "no such command")
    var began = Date(); out = await runner.run("/bin/sleep", ["30"], within: 0.2); check(out.end == .stopped && Date().timeIntervalSince(began) < 10, "ended at its time")
    began = Date(); out = await runner.run("/bin/sh", ["-c", "trap '' TERM; while :; do /bin/sleep 0.2; done"], within: 0.2)
    check(out.end == .stopped && Date().timeIntervalSince(began) < 15, "one that will not end is ended")
    async let a = runner.run("/bin/sleep", ["30"], within: 60)
    async let b = runner.run("/bin/sleep", ["30"], within: 60)
    for _ in 0..<400 where runner.count < 2 { await r.settle(0.005) }
    check(runner.count == 2, "two at once")
    began = Date(); runner.stopAll()
    let ends = await [a.end, b.end]
    check(ends == [.stopped, .stopped] && runner.count == 0 && Date().timeIntervalSince(began) < 10, "Sill quits: none is left")
    out = await runner.run("/bin/echo", ["x"], within: 10); check(out.end == .noStart, "and none starts")
}

Task { @MainActor in
    await appearanceChecks()
    await panelChecks()
    await hubChecks()
    print("\(checks) checks, \(failures) failed")
    exit(failures == 0 ? 0 : 1)
}
RunLoop.main.run()
