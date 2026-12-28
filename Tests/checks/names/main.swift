// Names for Macs and devices, given from either side (docs/names-plan.md). NameRules (StreamProtocol/NameRules.swift),
// DeviceNames and MacNameWords (SillHost/DeviceNames.swift), PairedDevice's two new fields (HostIdentity.swift),
// CustomDeviceName and MacTitles (iOSClient/Names.swift; #199's cases moved here from home-device), Hello.name and
// ClientStats.name; then 20,000 seeded random histories held to the plan's invariants. Compiled with StreamProtocol's
// sources as one module, `-package-name sill`.
import Foundation
var fails = 0, passes = 0
func check(_ name: String, _ ok: Bool) { if ok { passes += 1; print("ok   \(name)") } else { fails += 1; print("FAIL \(name)") }; fflush(stdout) }
func json<T: Encodable>(_ v: T) -> String {
    let e = JSONEncoder(); e.outputFormatting = [.sortedKeys]
    return String(data: try! e.encode(v), encoding: .utf8)!
}

// MARK: NameRules

typealias N = NameRules
check("clean: whitespace of every kind to one space, ends trimmed", N.clean("  Kitchen\t\n iPad\u{2028} ") == "Kitchen iPad")
check("clean: bidirectional overrides, isolates and zero-width characters removed",
      N.clean("Stu\u{202E}dio\u{2066}\u{200B}") == "Studio")
// Swift's == already treats canonically equivalent strings as equal: the scalars show the composition.
check("clean: NFC, so one name typed two ways is one, scalar for scalar",
      Array(N.clean("Cafe\u{0301}").unicodeScalars) == Array("Caf\u{00E9}".unicodeScalars)
      && Array(N.clean("Cafe\u{0301}").unicodeScalars) == Array(N.clean("Caf\u{00E9}").unicodeScalars))
check("clean: at most 64 characters, an emoji or an accented letter kept whole",
      N.clean(String(repeating: "🇫🇷", count: 70)) == String(repeating: "🇫🇷", count: 64)
      && N.clean(String(repeating: "e\u{0301}", count: 70)) == String(repeating: "\u{00E9}", count: 64))
// An emoji made of joined parts stays one (SafeText.EmojiJoins): scalar for scalar, and one character.
for (what, e) in [("a technologist", "👩‍💻"), ("with a skin tone", "👩🏽‍🚀"), ("a family of four", "👨‍👩‍👧‍👦"), ("the rainbow flag", "🏳️‍🌈"),
                  ("a kiss with two skin tones", "👩🏻‍❤️‍💋‍👨🏿"), ("a pirate flag", "🏴‍☠️"), ("a runner facing right", "🏃🏾‍♀️‍➡️"),
                  ("Scotland's flag", "🏴\u{E0067}\u{E0062}\u{E0073}\u{E0063}\u{E0074}\u{E007F}")] {
    let name = "Noah \(e) Mac"
    check("clean: \(what) stays whole", Array(N.clean(name).unicodeScalars) == Array(name.unicodeScalars) && N.clean(e).count == 1)
}
check("clean: two joined emoji beside each other stay two", N.clean("👨‍👩‍👧‍👦👨‍👩‍👧‍👦") == "👨‍👩‍👧‍👦👨‍👩‍👧‍👦" && N.clean("👨‍👩‍👧‍👦👨‍👩‍👧‍👦").count == 2)
// Anywhere else the joiner and the tags are hidden characters, and go.
let j = "\u{200D}"
check("clean: a joiner between letters, digits or at an end goes",
      N.clean("Stu\(j)dio") == "Studio" && N.clean("1\(j)2") == "12" && N.clean("\(j)👩\(j)") == "👩" && N.clean("👩\(j) 💻") == "👩 💻"
      && N.clean("👩\(j)a") == "👩a" && N.clean("a\(j)👩") == "a👩" && N.clean("👩\(j)\(j)💻") == "👩💻" && N.clean("©\(j)®") == "©®")
check("clean: a joiner that joins only a skin tone goes", Array(N.clean("👩\(j)🏽").unicodeScalars).count == 2)
check("clean: other hidden characters inside an emoji go still", N.clean("👩\u{200B}💻") == "👩💻" && N.clean("👩\u{202E}\(j)💻") == "👩💻")
check("clean: at most three joins in a row, so one character holds no endless name",
      N.clean(Array(repeating: "👩", count: 500).joined(separator: j)).unicodeScalars.filter { $0.value == 0x200D }.count == 3)
check("clean: tags that make no flag there is go", N.clean("🏴\u{E0068}\u{E0069}\u{E007F}") == "🏴" && N.clean("Mac\u{E0067}\u{E0062}\u{E0065}\u{E006E}\u{E0067}\u{E007F}") == "Mac"
      && N.clean("🏴\u{E0067}\u{E0062}\u{E0073}\u{E0063}\u{E0074}") == "🏴")
check("macName: a joined emoji never cut in its parts", N.macName(String(repeating: "a", count: 55) + "👩‍💻") == String(repeating: "a", count: 55)
      && N.macName(String(repeating: "a", count: 52) + "👩‍💻").count == 53)
check("clean: nothing printable is empty", N.clean("\u{202E}\u{200B}\n ") == "")
check("macName: at most 63 bytes of UTF-8", N.macName(String(repeating: "a", count: 70)).utf8.count == 63)
check("macName: cut by whole characters (emoji, accents, CJK)",
      N.macName(String(repeating: "😀", count: 20)) == String(repeating: "😀", count: 15)
      && N.macName(String(repeating: "\u{00E9}", count: 40)) == String(repeating: "\u{00E9}", count: 31)
      && N.macName(String(repeating: "書", count: 30)) == String(repeating: "書", count: 21))
check("macName: a short name unchanged, cleaned", N.macName("  Studio ") == "Studio")
check("macName: no trailing space after a cut", !N.macName(String(repeating: "a", count: 62) + " bc").hasSuffix(" "))
check("own: nil for none, empty or only the device word, any case",
      N.own(nil) == nil && N.own("  ") == nil && N.own("iPad") == nil && N.own("iphone") == nil && N.own("IPAD ") == nil)
check("own: a name of its own, cleaned", N.own(" Kitchen\niPad ") == "Kitchen iPad" && N.own("iPad Pro") == "iPad Pro")

// MARK: The wire

check("Hello: no name, no key (an older host's JSON unchanged)", !json(Hello(appVersion: "0.7.1")).contains("name"))
check("Hello: the name rides beside `device`", json(Hello(device: "iPad (iPad15,7)", name: "Kitchen iPad"))
      == #"{"device":"iPad (iPad15,7)","name":"Kitchen iPad"}"#)
check("Hello: {} still decodes, name nil", (try? JSONDecoder().decode(Hello.self, from: Data("{}".utf8)))?.name == nil)
struct OldHello: Codable, Equatable { var appVersion: String?; var device: String? }
check("Hello: an older host reads a hello with a name",
      (try? JSONDecoder().decode(OldHello.self, from: Data(json(Hello(appVersion: "0.7.1", device: "iPad", name: "K")).utf8)))
      == OldHello(appVersion: "0.7.1", device: "iPad"))
check("ClientStats: no name, no key", !json(ClientStats(fps: 1, frameAgeMs: 1, rttMs: 1, device: "iPad")).contains("name"))
check("ClientStats: the name rides beside `device`",
      json(ClientStats(fps: 1, frameAgeMs: 1, rttMs: 1, device: "iPad (iPad15,7)", name: "Kitchen iPad")).contains(#""name":"Kitchen iPad""#))
struct OldStats: Codable, Equatable { var fps: Int; var frameAgeMs: Int; var rttMs: Int; var device: String }
check("ClientStats: an older host reads stats with a name",
      (try? JSONDecoder().decode(OldStats.self, from: Data(json(ClientStats(fps: 2, frameAgeMs: 3, rttMs: 4, device: "iPad", name: "K")).utf8)))
      == OldStats(fps: 2, frameAgeMs: 3, rttMs: 4, device: "iPad"))

// MARK: PairedDevice's new fields

let fpA = Base64URL.encode(Data(repeating: 0xA1, count: 32)), fpB = Base64URL.encode(Data(repeating: 0xB2, count: 32))
let plain = PairedDevice(fingerprint: fpA, name: "iPad", model: "iPad15,7", pairedAt: 1, method: "qr")
check("PairedDevice: nil renamed and ownName left out of the JSON", !json(plain).contains("renamed") && !json(plain).contains("ownName"))
check("PairedDevice: a record from before decodes with both nil",
      (try? JSONDecoder().decode(PairedDevice.self, from: Data(#"{"fingerprint":"x","method":"qr","name":"iPad","pairedAt":1}"#.utf8)))
      .map { $0.renamed == nil && $0.ownName == nil } == true)
struct OldPaired: Codable, Equatable { var fingerprint: String; var name: String; var model: String?; var pairedAt: Double; var method: String }
var named = plain; named.renamed = true; named.ownName = "Kitchen"
check("PairedDevice: an older reader reads a record with both",
      (try? JSONDecoder().decode(OldPaired.self, from: Data(json(named).utf8))) == OldPaired(fingerprint: fpA, name: "iPad", model: "iPad15,7", pairedAt: 1, method: "qr"))

// MARK: DeviceNames

typealias D = DeviceNames
let old062 = PairedDevice(fingerprint: fpB, name: "Noah’s iPad", model: nil, pairedAt: 1, method: "code")   // 0.6.x's rename
check("isRenamed: a record from before reads renamed exactly when its model is gone",
      D.isRenamed(old062) && !D.isRenamed(plain))
check("isRenamed: an explicit value wins", { var d = old062; d.renamed = false; return !D.isRenamed(d) }())
check("shown: no name of its own: the model description, as before", D.shown(plain) == "iPad (iPad15,7)")
check("shown: its own name", { var d = plain; d.ownName = "Kitchen iPad"; return D.shown(d) == "Kitchen iPad" }())
check("shown: the Mac's name wins while renamed", { var d = plain; d.ownName = "Kitchen iPad"; d.name = "Den"; d.renamed = true; return D.shown(d) == "Den" }())
check("shown: an older renamed record keeps its name", D.shown(old062) == "Noah’s iPad")
check("heard: only from a paired key", D.heard("Kitchen", paired: false) == .silent && D.heard("Kitchen", paired: true) == .named("Kitchen"))
check("heard: no key is silent; \"\" and the device word are none",
      D.heard(nil, paired: true) == .silent && D.heard("", paired: true) == .named(nil) && D.heard("iPad", paired: true) == .named(nil))
check("heard: cleaned", D.heard("Kit\u{202E}chen\n", paired: true) == .named("Kitchen"))
check("word: from the identifier", D.word(model: "iPad15,7") == "iPad" && D.word(model: "iPhone16,1") == "iPhone" && D.word(model: nil) == "Device")
let heardK = D.hearing(plain, own: "Kitchen iPad", modelID: "iPad15,7")
check("hearing: not renamed: ownName and name follow", heardK.ownName == "Kitchen iPad" && heardK.name == "Kitchen iPad" && heardK.renamed == false)
check("hearing: none again: back to the device's word", { let d = D.hearing(heardK, own: nil, modelID: nil); return d.ownName == nil && d.name == "iPad" && D.shown(d) == "iPad (iPad15,7)" }())
let heardOld = D.hearing(old062, own: "Kitchen iPad", modelID: "iPad15,7")
check("hearing: a 0.6.x renamed record keeps the Mac's name, learns its model and own name",
      heardOld.name == "Noah’s iPad" && heardOld.renamed == true && heardOld.model == "iPad15,7" && heardOld.ownName == "Kitchen iPad")
check("hearing: a model is only filled in, never replaced", D.hearing(plain, own: nil, modelID: "iPad99,9").model == "iPad15,7")
let renamedK = D.renaming(heardK, to: "  Den ")!
check("renaming: sets the name and renamed, keeps the model", renamedK.name == "Den" && renamedK.renamed == true && renamedK.model == "iPad15,7")
check("renaming: an empty name refused", D.renaming(heardK, to: "\u{200B} ") == nil)
check("renaming: the name it shows by itself, unchanged: no rename, so it goes on following the device",
      D.renaming(heardK, to: D.shown(heardK)) == nil && D.renaming(plain, to: " \(D.shown(plain)) ") == nil
      && D.shown(D.hearing(heardK, own: "Studio iPad", modelID: nil)) == "Studio iPad")
check("renaming: the Mac's own name for it once more is one still", D.renaming(renamedK, to: "Den") == renamedK && D.renaming(old062, to: old062.name)?.name == old062.name)
check("short: a model description cut, any chosen name whole",
      ["iPad (iPad14,1)", "iPhone (iPhone17,1)", "iPad (iPad16,6 simulator)"].map(D.short) == ["iPad", "iPhone", "iPad"]
      && ["iPad (Noah)", "iPad (work)", "iPad", "Den (iPad14,1)", "iPad (iPad)", "iPad (iPad of Noah)", "iPad (room14)", "Noah (work)", "(iPad14,1)", " (iPad14,1)", "iPad (iPad14,1", "192.168.1.3:50000", "",
          "iPad \u{00B7} iPad15,7"].allSatisfy { D.short($0) == $0 })
check("renaming: then the device's own name changes nothing shown", D.shown(D.hearing(renamedK, own: "Studio iPad", modelID: nil)) == "Den")
check("usingOwn: its own name again", { let d = D.usingOwn(renamedK); return d.renamed == false && D.shown(d) == "Kitchen iPad" }())
check("usingOwn: none of its own: its word, and the model description shown", { let d = D.usingOwn(D.renaming(plain, to: "X")!); return d.name == "iPad" && D.shown(d) == "iPad (iPad15,7)" }())
let fresh = PairedDevice(fingerprint: fpA, name: "Kitchen iPad", model: "iPad15,7", pairedAt: 9, method: "qr")
check("repaired: a first pairing: its request's name is its own", { let d = D.repaired(old: nil, new: fresh); return d.ownName == "Kitchen iPad" && d.renamed == false && D.shown(d) == "Kitchen iPad" }())
check("repaired: the same key keeps the Mac's name for it and its cable", {
    var old = renamedK; old.cableDevice = "CABLE1"
    let d = D.repaired(old: old, new: fresh)
    return d.name == "Den" && d.renamed == true && d.ownName == "Kitchen iPad" && d.cableDevice == "CABLE1" && d.pairedAt == 9
}())
check("repaired: a request named only \"iPad\" gives no own name", D.repaired(old: nil, new: plain).ownName == nil)
check("callsItself: only while renamed and the device's own name differs",
      D.callsItself(renamedK) == "Calls itself “Kitchen iPad”" && D.callsItself(heardK) == nil
      && D.callsItself({ var d = renamedK; d.name = "Kitchen iPad"; return d }()) == nil)
check("useOwnTitle: the device's own name, or its words for none; nil while not renamed",
      D.useOwnTitle(renamedK) == "Use “Kitchen iPad”" && D.useOwnTitle(D.renaming(plain, to: "X")!) == "Use the Device’s Name"
      && D.useOwnTitle(heardK) == nil)
let alike = D.distinct([.init(id: "a", title: "iPad (iPad15,7)", model: "iPad15,7", key: "5KD2Q7"),
                        .init(id: "b", title: "iPad (iPad15,7)", model: "iPad15,7", key: "9ZX1AB"),
                        .init(id: "c", title: "Studio", model: "iPad14,1", key: "AAAAAA"),
                        .init(id: "d", title: "Studio", model: "iPhone16,1", key: "BBBBBB"),
                        .init(id: "e", title: "Kitchen", model: "iPad15,7", key: "CCCCCC")])
check("distinct (#118): two alike of one model get their key", alike["a"] == "iPad (iPad15,7) · 5KD2Q7" && alike["b"] == "iPad (iPad15,7) · 9ZX1AB")
check("distinct: two alike of two models get their model", alike["c"] == "Studio · iPad14,1" && alike["d"] == "Studio · iPhone16,1")
check("distinct: a name alone stays as it is", alike["e"] == "Kitchen")
check("card: a paired key's shown name, else the model description, else nil",
      D.card(paired: renamedK, model: "iPad (iPad15,7)") == "Den" && D.card(paired: nil, model: "iPad (iPad15,7)") == "iPad (iPad15,7)"
      && D.card(paired: nil, model: "\u{202E}") == nil && D.card(paired: nil, model: nil) == nil)
check("short: the model description cut, a chosen name whole",
      D.short("iPad (iPad14,1)", model: "iPad (iPad14,1)") == "iPad" && D.short("Noah (work)", model: "iPad (iPad14,1)") == "Noah (work)")
check("symbol: from the model, never the name",
      D.symbol(model: "iPhone (iPhone16,1)", name: "Kitchen iPad") == "iphone.gen3" && D.symbol(model: "iPad (iPad15,7)", name: "My iPhone") == "ipad.gen2"
      && D.symbol(model: nil, name: "iPhone (iPhone16,1)") == "iphone.gen3" && D.symbol(model: "iPhone", name: "iPad16,2") == "iphone")
// Every model that runs iOS 17 or later, by the front Xcode's Simulator and Apple's pages give it (Noah, 2026-12-27).
let fronts: [(String, DeviceSymbol.Front, [String])] = [
    ("iphone.gen1", .homeButton, ["iPhone12,8", "iPhone14,6"]),
    ("iphone.gen2", .notch, ["iPhone11,2", "iPhone11,4", "iPhone11,8", "iPhone12,1", "iPhone12,3", "iPhone12,5", "iPhone13,1", "iPhone13,2", "iPhone13,3", "iPhone13,4",
                             "iPhone14,2", "iPhone14,3", "iPhone14,4", "iPhone14,5", "iPhone14,7", "iPhone14,8", "iPhone17,5", "iPhone18,5"]),
    ("iphone.gen3", .island, ["iPhone15,2", "iPhone15,3", "iPhone15,4", "iPhone15,5", "iPhone16,1", "iPhone16,2", "iPhone17,1", "iPhone17,2", "iPhone17,3", "iPhone17,4",
                              "iPhone18,1", "iPhone18,2", "iPhone18,3", "iPhone18,4", "iPhone19,2", "iPhone19,3"]),
    ("ipad.gen1", .padHomeButton, ["iPad7,1", "iPad7,3", "iPad7,6", "iPad7,12", "iPad11,1", "iPad11,3", "iPad11,7", "iPad12,2"]),
    ("ipad.gen2", .pad, ["iPad8,1", "iPad8,12", "iPad13,2", "iPad13,18", "iPad14,1", "iPad14,3", "iPad14,9", "iPad15,3", "iPad15,7", "iPad16,2", "iPad16,6", "iPad17,2", "iPad17,4"])]
for (symbol, front, models) in fronts {
    check("\(symbol): each model with that front", models.allSatisfy { DeviceSymbol.front($0) == front && DeviceSymbol.name(model: $0, word: "x") == symbol && DeviceSymbol.name(model: "iPhone (\($0))", word: "x") == symbol
          && DeviceSymbol.name(model: "\($0) simulator", word: "x") == symbol })
}
let duoSymbol: Bool = { if #available(macOS 27.2, *) { return true }; return false }()
check("the iPhone Duo is one, where the system has its symbol", DeviceSymbol.front("iPhone (iPhone19,4)") == .duo && DeviceSymbol.name(model: "iPhone19,4", word: "iPhone") == (duoSymbol ? "iphone.duo" : "iphone")
      && DeviceSymbol.name(model: "iPhone19,4", word: "iPhone", open: true) == (duoSymbol ? "iphone.duo.open.portrait" : "iphone") && DeviceSymbol.name(model: "iPhone18,3", word: "iPhone", open: true) == "iphone.gen3")
check("a model of later years, or none: the plain one", DeviceSymbol.name(model: "iPhone31,1", word: "iPhone") == "iphone" && DeviceSymbol.name(model: "iPad31,1", word: "iPad") == "ipad"
      && DeviceSymbol.name(model: nil, word: "iPad") == "ipad" && DeviceSymbol.name(model: nil, word: "iPhone") == "iphone" && DeviceSymbol.front("Mac16,10") == nil && DeviceSymbol.front(nil) == nil)
check("a change of name counts once in ten seconds, and at once after a clock set back",
      D.hearEvery == 10 && D.hearsChange(last: nil, now: 100) && !D.hearsChange(last: 100, now: 100) && !D.hearsChange(last: 100, now: 109.9)
      && D.hearsChange(last: 100, now: 110) && D.hearsChange(last: 100, now: 50))
check("writeDelay: now for a first write, then the rest of the minute, never below 0",
      D.writeDelay(lastWrite: nil, now: 100) == 0 && D.writeDelay(lastWrite: 100, now: 130) == 30 && D.writeDelay(lastWrite: 100, now: 500) == 0)

// MARK: MacNameWords

check("footnote names the computer name", MacNameWords.footnote(computer: "Noah’s MacBook Pro").hasSuffix("use this Mac’s name, “Noah’s MacBook Pro”."))
check("clash: only when the network registered another name",
      MacNameWords.clash(wanted: "Studio", registered: "Studio (2)") == "Another device on your network uses “Studio”, so this Mac shows as “Studio (2)”."
      && MacNameWords.clash(wanted: "Studio", registered: "Studio") == nil && MacNameWords.clash(wanted: "Studio", registered: nil) == nil)
check("clash: not for the moment a rename takes to reach the network",
      ["Noah\u{2019}s MacBook Pro", "Den (2)", "Den", "Stu (2)", "Studio Mac (2)", "Studio (B)", "Studio ()", "Studio(2)"].allSatisfy { MacNameWords.clash(wanted: "Studio", registered: $0) == nil }
      && MacNameWords.clash(wanted: "Studio", registered: "Studio (11)") != nil && MacNameWords.clash(wanted: "Den (work)", registered: "Den (work) (2)") != nil)
check("clash: a long name cut to make room for its number", {
    let long = String(repeating: "a", count: 63)
    return MacNameWords.clash(wanted: long, registered: String(repeating: "a", count: 59) + " (2)") != nil
        && MacNameWords.clash(wanted: String(repeating: "a", count: 59) + " (2)", registered: String(repeating: "a", count: 59) + " (2)") == nil
        && MacNameWords.clash(wanted: String(repeating: "a", count: 50), registered: String(repeating: "a", count: 40) + " (2)") == nil
}())

// MARK: CustomDeviceName (the device's own name; #199's key)

typealias C = CustomDeviceName
check("key: #199's", C.key == "Sill.customDeviceName")
check("own: cleaned; none for empty or the word", C.own(stored: " Work iPad\n ") == "Work iPad" && C.own(stored: "  ") == nil && C.own(stored: nil) == nil)
check("pairingName: its own, else iOS's", C.pairingName(stored: "Kitchen", system: "iPad") == "Kitchen" && C.pairingName(stored: nil, system: "iPhone") == "iPhone")
check("sent: only on a pinned session; \"\" there for none",
      C.sent(stored: "Kitchen", pinned: true) == "Kitchen" && C.sent(stored: "Kitchen", pinned: false) == nil
      && C.sent(stored: nil, pinned: true) == "" && C.sent(stored: nil, pinned: false) == nil)
check("modelDescription: the word and the identifier, never a name",
      C.modelDescription(word: "iPad", identifier: "iPad15,7") == "iPad (iPad15,7)" && C.modelDescription(word: "iPad", identifier: "") == "iPad")
check("committed: the cleaned name, or nil for the default", C.committed(" Kitchen ") == "Kitchen" && C.committed(" \u{200B}") == nil)
check("Copy: the row and the footnotes", C.Copy.rowTitle == "Name" && C.Copy.footnote(device: "iPad").hasPrefix("Macs you paired list this iPad")
      && C.Copy.notPaired(mac: "Studio", device: "iPad") == "Studio isn’t paired with this iPad, so it doesn’t get this name.")

// MARK: MacTitles (the device's names for Macs)

typealias T = MacTitles
let nick = ["MAC1": "Studio"]
let titleOf: (String) -> String? = { id in nick[id].map { _ in "Studio" } }
check("row: a proven row takes the saved Mac's title", T.row(listed: "Mac mini", macID: "MAC1", saved: titleOf) == "Studio")
check("row: a row not proven (taken by name alone, or another Mac) keeps its listed name, cleaned",
      T.row(listed: "Mac mini", macID: nil, saved: titleOf) == "Mac mini" && T.row(listed: "Mac\u{202E} mini", macID: nil, saved: titleOf) == "Mac mini")
check("row: a proven row without a nickname keeps its listed name", T.row(listed: "Mac mini", macID: "MAC2", saved: titleOf) == "Mac mini")
check("session: the nickname only while pinned to that Mac",
      T.session(listed: "Mac mini", pinnedMacID: "MAC1", nicknames: nick) == "Studio"
      && T.session(listed: "Mac mini", pinnedMacID: nil, nicknames: nick) == "Mac mini"
      && T.session(listed: "Mac mini", pinnedMacID: "MAC2", nicknames: nick) == "Mac mini")
check("session: the listed name cleaned", T.session(listed: "Mac\u{2066} mini\n", pinnedMacID: nil, nicknames: [:]) == "Mac mini")
let t0 = Date(timeIntervalSince1970: 0), t1 = Date(timeIntervalSince1970: 1), t2 = Date(timeIntervalSince1970: 2)
let titled = T.titles([("A", "Mac mini", t0), ("B", "Mac mini", t1), ("C", "MacBook", t2)], nicknames: ["C": "Mac mini"])
check("titles: by title, \"(2)\" in pairing order, a nickname counted as a title",
      titled["A"] == "Mac mini" && titled["B"] == "Mac mini (2)" && titled["C"] == "Mac mini (3)")
check("titles: distinct nicknames end the \"(2)\" (several accounts on one Mac)",
      T.titles([("A", "Mac mini", t0), ("B", "Mac mini", t1)], nicknames: ["A": "Noah", "B": "Guest"]) == ["A": "Noah", "B": "Guest"])
check("setting: a name set, cleaned; empty removes it",
      T.setting(" Studio\n", for: "A", in: [:]) == ["A": "Studio"] && T.setting("  ", for: "A", in: ["A": "Studio"]) == [:]
      && T.setting(nil, for: "A", in: ["A": "Studio", "B": "X"]) == ["B": "X"])
check("carrying: to the newer record, unless it has its own",
      T.carrying(from: "A", to: "B", in: ["A": "Studio"]) == ["B": "Studio"]
      && T.carrying(from: "A", to: "B", in: ["A": "Studio", "B": "Den"]) == ["B": "Den"]
      && T.carrying(from: "A", to: "A", in: ["A": "Studio"]) == ["A": "Studio"]
      && T.carrying(from: "Z", to: "B", in: ["A": "Studio"]) == ["A": "Studio"])
check("pruned: only saved Macs keep one (Forget)", T.pruned(["A": "x", "B": "y"], saved: ["B"]) == ["B": "y"])
check("decode/encode: round trip, sorted, cleaned on the way in",
      T.decode(T.encode(["B": "y", "A": "x"])) == ["A": "x", "B": "y"] && T.encode(["B": "y", "A": "x"]) == #"{"A":"x","B":"y"}"#
      && T.decode(#"{"A":" x\n","B":"​"}"#) == ["A": "x"] && T.decode("nonsense") == [:] && T.decode(nil) == [:])
check("Copy: the alert's words", T.Copy.alertMessage(own: "Mac mini", device: "iPad") == "Only this iPad uses this name. Leave it empty to use “Mac mini”."
      && T.Copy.spoken(title: "Studio", own: "Mac mini") == "Studio, Mac mini" && T.Copy.spoken(title: "Mac mini", own: "Mac mini") == "Mac mini")

// MARK: 20,000 random histories

// A paired device's record on the Mac and one device's nicknames, through random renames on both sides,
// re-pairings, removals, forgets, paired and unpaired sessions, and records from before, held to the plan's
// invariants: no name reaches the record from an unpaired session; the Mac's name for a device survives every
// re-pairing of its key; the Mac's own name is at most 63 bytes; every name shown is clean; a nickname never
// titles an unproven row.
struct Rng { var s: UInt64; mutating func next(_ n: Int) -> Int { s = s &* 6364136223846793005 &+ 1442695040888963407; return Int((s >> 33) % UInt64(n)) } }
var rng = Rng(s: 0x5111_0a3e)
let pool = ["Kitchen iPad", "iPad", "", " \u{202E}Den", "Studio\n2", String(repeating: "😀", count: 40), "Noah (work)",
            "Ca\u{0301}fe\u{0301}", "iphone", String(repeating: "x", count: 90), "書斎のiPad", "\u{200B}"]
var violations = 0
for _ in 0..<20_000 {
    var record: PairedDevice? = rng.next(3) == 0
        ? PairedDevice(fingerprint: fpA, name: "Old name", model: nil, pairedAt: 0, method: "code")   // 0.6.x
        : PairedDevice(fingerprint: fpA, name: "iPad", model: "iPad15,7", pairedAt: 0, method: "qr")
    var macChose: String? = record.flatMap { D.isRenamed($0) ? $0.name : nil }
    var nicknames: [String: String] = [:]
    for _ in 0..<12 {
        let name = pool[rng.next(pool.count)]
        switch rng.next(8) {
        case 0:   // a session's hello or stats
            let paired = record != nil && rng.next(4) != 0
            let before = record
            if let r = record, case .named(let own) = D.heard(rng.next(5) == 0 ? nil : name, paired: paired) {
                record = D.hearing(r, own: own, modelID: "iPad15,7")
            }
            if !paired && before != record { violations += 1; print("an unpaired session changed the record") }
        case 1:   // the Mac renames it
            if let r = record, let next = D.renaming(r, to: name) { record = next; macChose = next.name }
        case 2:   // Use “‹own›”
            if let r = record, D.isRenamed(r) { record = D.usingOwn(r); macChose = nil }
        case 3:   // a re-pairing of the same key
            let made = PairedDevice(fingerprint: fpA, name: SafeText.label(name), model: "iPad15,7", pairedAt: 5, method: "qr")
            record = D.repaired(old: record, new: made)
            if record?.renamed != true { macChose = nil }
        case 4:   // Remove, then later a new pairing
            record = nil; macChose = nil
        case 5:   // a nickname for MAC1, or none
            nicknames = T.setting(rng.next(3) == 0 ? nil : name, for: "MAC1", in: nicknames)
        case 6:   // Forget
            nicknames = T.pruned(nicknames, saved: [])
        default:  // the Mac's own name
            let m = N.macName(name)
            if m.utf8.count > 63 || m != N.clean(m) { violations += 1; print("the Mac's name broke its bound: \(m)") }
        }
        if let chose = macChose, let r = record, D.shown(r) != chose { violations += 1; print("the Mac's name for the device was lost") }
        if let r = record, D.shown(r) != SafeText.label(D.shown(r)) || D.shown(r).isEmpty { violations += 1; print("a shown name is not clean: \(D.shown(r))") }
        let unproven = T.row(listed: "Mac mini", macID: nil, saved: { id in nicknames[id] })
        if unproven != "Mac mini" { violations += 1; print("a nickname titled an unproven row") }
        if let n = nicknames["MAC1"], n != N.clean(n) || n.isEmpty { violations += 1; print("a nickname is not clean") }
    }
}
check("20,000 random histories hold every invariant", violations == 0)

// A pairing ask in Sill's menu: the device's own name in quotes, its model's word bare.
check("an ask from a named device: its name in quotes", D.asker(own: "Den", model: "iPhone17,1") == "\u{201C}Den\u{201D}")
check("an ask from one that gives only its word: bare", D.asker(own: "iPad", model: "iPad14,1") == "iPad" && D.asker(own: "", model: "iPhone16,1") == "iPhone")
check("an ask with no model and no name of its own: the name as it came", D.asker(own: "iPad", model: nil) == "iPad"
      && D.asker(own: "", model: nil) == "Device")
check("the ask's title", D.askTitle(D.asker(own: "Den", model: "iPhone17,1")) == "\u{201C}Den\u{201D} Wants to Pair"
      && D.askTitle("iPad") == "iPad Wants to Pair")
check("the ask's line while locked: a name without \"the\", a word with it",
      D.askLockedLine("\u{201C}Den\u{201D}") == "Unlock this Mac, then tap it on \u{201C}Den\u{201D} again."
      && D.askLockedLine("iPad") == "Unlock this Mac, then tap it on the iPad again.")

// The window order: under the saved Mac's ID, so the Mac's new name keeps it; a nickname never moves it.
// The Mac renamed while a device streams: the session's moves look for its row under the new name.
do {
    typealias R = SessionRow
    func found(_ r: (name: String, proven: Bool)?) -> String { r.map { "\($0.name)\($0.proven ? "!" : "")" } ?? "none" }
    check("row: not renamed, the same row", found(R.find([("Mac mini", "M1"), ("Den", "M2")], pinned: "M1", known: "Mac mini", said: "Mac mini")) == "Mac mini!")
    check("row: renamed, the row its tag proves, whatever the list says yet",
          found(R.find([("Den", "M2"), ("Studio", "M1")], pinned: "M1", known: "Mac mini", said: "Mac mini")) == "Studio!")
    check("row: both names listed for a moment: the one it goes by", found(R.find([("Studio", "M1"), ("Mac mini", "M1")], pinned: "M1", known: "Mac mini", said: "Studio")) == "Mac mini!")
    check("row: two new rows of it: the one it calls itself", found(R.find([("Old", "M1"), ("Studio", "M1")], pinned: "M1", known: "Mac mini", said: "Studio")) == "Studio!")
    check("row: its new name taken by another Mac, itself listed with a number",
          found(R.find([("Studio", "M2"), ("Studio (2)", "M1")], pinned: "M1", known: "Mac mini", said: "Studio")) == "Studio (2)!")
    check("row: a known name another Mac's now: the proven row", found(R.find([("Mac mini", "M2"), ("Studio", "M1")], pinned: "M1", known: "Mac mini", said: "Studio")) == "Studio!")
    check("row: pinned, its tag not read yet: by the name it gives itself", found(R.find([("Studio", nil)], pinned: "M1", known: "Mac mini", said: "Studio")) == "Studio")
    check("row: pinned, never a row proven another's", found(R.find([("Studio", "M2"), ("Mac mini", "M2")], pinned: "M1", known: "Mac mini", said: "Studio")) == "none")
    check("row: a Mac not saved: its name while listed", found(R.find([("Mac mini", nil), ("Studio", nil)], pinned: nil, known: "Mac mini", said: "Studio")) == "Mac mini")
    check("row: a Mac not saved, renamed: the name it gives itself", found(R.find([("Studio", nil), ("Den", "M2")], pinned: nil, known: "Mac mini", said: "Studio")) == "Studio")
    check("row: a Mac not saved, that name a saved Mac's: none", found(R.find([("Studio", "M2")], pinned: nil, known: "Mac mini", said: "Studio")) == "none")
    check("row: a session with no saved key keeps its row, whoever's tag it has", found(R.find([("Mac mini", "M2")], pinned: nil, known: "Mac mini", said: "")) == "Mac mini")
    check("row: gone from the network, or a list that says no name", found(R.find([("Den", nil), ("", nil)], pinned: nil, known: "Mac mini", said: "")) == "none"
          && found(R.find([], pinned: "M1", known: "Mac mini", said: "Studio")) == "none")
}
check("the order of a pinned session: by its Mac ID", WindowOrderKeys.key(macID: "M1", listed: "Studio") == WindowOrderKeys.key(macID: "M1", listed: "Mac mini"))
check("…read from its ID, then the name builds before kept it under",
      WindowOrderKeys.reads(macID: "M1", listed: "Studio") == ["Sill.windowOrder.id.M1", "Sill.windowOrder.Studio"])
check("an unpinned session: by the listed name, as before", WindowOrderKeys.key(macID: nil, listed: "Studio") == "Sill.windowOrder.Studio"
      && WindowOrderKeys.reads(macID: nil, listed: "Studio") == ["Sill.windowOrder.Studio"] && WindowOrderKeys.key(macID: "", listed: "S") == "Sill.windowOrder.S")
check("a session's first list loads its order; the Mac renamed while connected keeps it",
      WindowOrderKeys.loads(was: "", now: "Studio") && !WindowOrderKeys.loads(was: "Studio", now: "Den") && !WindowOrderKeys.loads(was: "", now: ""))

print("\(passes) passed, \(fails) failed")
exit(fails == 0 ? 0 : 1)
