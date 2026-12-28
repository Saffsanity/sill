// The lists this device keeps, with several of Sill's windows open (StoredList). A window here is what a StreamClient does
// with them: its own copies, changed by the app's own rules, the whole list stored. `mainsWay` is how main stored them until
// 2026-12-26 (each window writes its own copy over what is stored, and hears of nothing).
import Foundation

var fails = 0, passes = 0
func check(_ name: String, _ ok: Bool) { if ok { passes += 1; print("ok   \(name)") } else { fails += 1; print("FAIL \(name)") } }

/// What UserDefaults holds: the app's keys, each with what the app puts there.
final class Defaults { var values: [String: Any] = [:] }
let directKey = "Sill.directWirelessMacs"

/// SavedLists (StreamClient+Remote.swift), over `Defaults`; the text rules below hold the app's to the same.
struct Lists {
    let macs: StoredList<[SavedMac]>, groups: StoredList<[String: String]>, names: StoredList<[String: String]>
    let favorites: StoredList<[String: [String]]>, direct: StoredList<[String]>
    init(_ d: Defaults) {
        macs = StoredList(read: { SavedMacs.decode(d.values[SavedMacs.defaultsKey] as? String) },
                          write: { d.values[SavedMacs.defaultsKey] = SavedMacs.encode($0) })
        groups = StoredList(read: { ConnectionList.decodeGroups(d.values[ConnectionList.groupsKey] as? String) },
                            write: { d.values[ConnectionList.groupsKey] = ConnectionList.encodeGroups($0) })
        names = StoredList(read: { MacTitles.decode(d.values[MacTitles.nicknamesKey] as? String) },
                           write: { d.values[MacTitles.nicknamesKey] = MacTitles.encode($0) })
        favorites = StoredList(read: { FavoriteApps.decode(d.values[FavoriteApps.key]) }, write: { d.values[FavoriteApps.key] = $0 })
        direct = StoredList(read: { d.values[directKey] as? [String] ?? [] }, write: { d.values[directKey] = $0 })
    }
}

/// Everything the five lists hold, and the changes the app makes to them.
struct Copies: Equatable {
    var macs: [SavedMac] = [], groups: [String: String] = [:], names: [String: String] = [:]
    var favorites: [String: [String]] = [:], direct: [String] = []
}

enum Change {
    case pair(SavedMac), forget(String), connected(String, String, Date), kind18(MacInfo, Data, Double), tls(String), revoke(String)
    case newKey(String), typed(String, String, Double), untyped(String, String), group(String, String?), name(String, String?), favorite(String, String), direct(String, Bool)

    /// What the app does with its copies (StreamClient+Remote, +Home, AppsSortButton), and the lists it then stores.
    func made(to c: inout Copies) {
        func prune() {
            let kept = Set(c.macs.map(\.macID))
            for id in c.groups.keys where !kept.contains(id) { c.groups = ConnectionList.settingGroup(nil, for: id, in: c.groups) }
            c.names = MacTitles.pruned(c.names, saved: kept)
        }
        switch self {
        case .pair(let mac): c.macs = SavedMacs.adding(mac, to: c.macs); prune()
        case .forget(let id):
            c.macs.removeAll { $0.macID == id }
            c.favorites = FavoriteApps.moving(from: id, to: nil, in: c.favorites)
            prune()
        case .connected(let id, let key, let at):
            guard let i = c.macs.firstIndex(where: { $0.macID == id }) else { return }
            c.macs[i].lastWorked = key; c.macs[i].lastConnectedAt = at; c.macs[i].lastRoute = "Tailscale"
        case .kind18(let info, let key, let now):
            guard let i = c.macs.firstIndex(where: { $0.macID == info.macID }) else { return }
            c.macs[i] = SavedMacs.refreshed(c.macs[i], info: info, fingerprint: key, allowLoopback: false, now: now) ?? c.macs[i]
        case .tls(let id): c.macs = SavedMacs.seenOverTLS([id], in: c.macs) ?? c.macs
        case .revoke(let id): c.macs = SavedMacs.revoking(id, in: c.macs) ?? c.macs
        case .newKey(let id): c.macs = SavedMacs.markingNewKey(id, in: c.macs) ?? c.macs
        case .typed(let host, let id, let now):
            if case .added(let list) = SavedMacs.addingTyped(MacAddress(host: host, kind: MacAddress.internet, via: ""), to: id, in: c.macs,
                                                             allowLoopback: false, now: now) { c.macs = list }
        case .untyped(let host, let id): c.macs = SavedMacs.removingTyped(MacAddress(host: host, kind: MacAddress.internet, via: ""), from: id, in: c.macs)
        case .group(let id, let g): if c.macs.contains(where: { $0.macID == id }) { c.groups = ConnectionList.settingGroup(g, for: id, in: c.groups) }
        case .name(let id, let n): if c.macs.contains(where: { $0.macID == id }) { c.names = MacTitles.setting(n, for: id, in: c.names) }
        case .favorite(let id, let app):
            c.favorites = FavoriteApps.setting(FavoriteApps.toggled(app, in: FavoriteApps.list(c.favorites, id: id, name: "")), in: c.favorites, id: id, name: "")
        case .direct(let mac, let on): c.direct = DiscoveryPolicy.remember(c.direct, mac: mac, directWireless: on)
        }
    }
}

final class Window {
    var c = Copies()
    let lists: Lists, defaults: Defaults, mainsWay: Bool
    init(_ lists: Lists, _ defaults: Defaults, mainsWay: Bool = false) {
        self.lists = lists; self.defaults = defaults; self.mainsWay = mainsWay
        c.macs = lists.macs.join(self) { [weak self] in if !mainsWay { self?.c.macs = $0 } }
        c.groups = lists.groups.join(self) { [weak self] in if !mainsWay { self?.c.groups = $0 } }
        c.names = lists.names.join(self) { [weak self] in if !mainsWay { self?.c.names = $0 } }
        c.favorites = lists.favorites.join(self) { [weak self] in if !mainsWay { self?.c.favorites = $0 } }
        c.direct = lists.direct.join(self) { [weak self] in if !mainsWay { self?.c.direct = $0 } }
    }
    func make(_ change: Change) {
        let was = c
        change.made(to: &c)
        let now = c
        if now.macs != was.macs { lists.macs.store(now.macs, from: self) }
        if now.groups != was.groups { lists.groups.store(now.groups, from: self) }
        if now.names != was.names { lists.names.store(now.names, from: self) }
        if now.favorites != was.favorites { lists.favorites.store(now.favorites, from: self) }
        if now.direct != was.direct { lists.direct.store(now.direct, from: self) }
    }
    /// The Macs this window would keep a picture and a password of (pruneSavedPreviews, UnlockPasswordStore.keepOnly).
    var keeps: Set<String> { Set(c.macs.map(\.macID)) }
}

/// What a build from before this one reads of the stored lists.
func stored(_ d: Defaults) -> Copies {
    Copies(macs: SavedMacs.decode(d.values[SavedMacs.defaultsKey] as? String), groups: ConnectionList.decodeGroups(d.values[ConnectionList.groupsKey] as? String),
           names: MacTitles.decode(d.values[MacTitles.nicknamesKey] as? String), favorites: FavoriteApps.decode(d.values[FavoriteApps.key]),
           direct: d.values[directKey] as? [String] ?? [])
}

func key(_ n: UInt8) -> Data { Data((0..<32).map { UInt8($0) &+ n &* 7 }) }
let t0 = 1_798_000_000.0
func mac(_ n: UInt8, at: Double = 0) -> SavedMac {
    SavedMac(macID: MacID.make(fingerprint: key(n)), fingerprint: Base64URL.encode(key(n)), name: "Mac \(n)", recognitionKey: Base64URL.encode(key(n &+ 100)),
             remotePort: 7455, addresses: [MacAddress(host: "192.0.2.\(n)", kind: MacAddress.lan, via: "")], typedAddresses: nil, infoIssuedAt: 0, bonjourName: nil,
             lastWorked: nil, pairedAt: Date(timeIntervalSince1970: t0 + at), method: "qr", lastConnectedAt: nil, lastRoute: nil)
}
func info(_ n: UInt8, _ issued: Double, _ host: String) -> MacInfo {
    MacInfo(macID: MacID.make(fingerprint: key(n)), name: "Mac \(n)", issuedAt: issued, remoteAccess: true, remotePort: 7455, internet: false,
            addresses: [MacAddress(host: host, kind: MacAddress.vpn, via: "Tailscale")])
}
let one = mac(1), two = mac(2), three = mac(3)

/// Two windows open on an iPad with one saved Mac; the first pairs another.
func twoWindows(mainsWay: Bool = false) -> (Defaults, Lists, Window, Window) {
    let d = Defaults()
    d.values[SavedMacs.defaultsKey] = SavedMacs.encode([one])
    let l = Lists(d), a = Window(l, d, mainsWay: mainsWay), b = Window(l, d, mainsWay: mainsWay)
    a.make(.pair(two))
    return (d, l, a, b)
}

// MARK: The fault, as main had it
do {
    let (d, _, _, b) = twoWindows(mainsWay: true)
    check("main's way: the Mac just paired is stored", stored(d).macs.map(\.macID) == [one.macID, two.macID])
    b.make(.connected(one.macID, "192.0.2.1|7455", Date(timeIntervalSince1970: t0 + 60)))
    check("main's way: the other window connects to its own Mac, and the one just paired is gone (the fault this is for)",
          stored(d).macs.map(\.macID) == [one.macID])
}

// MARK: Two windows, one pairs, the other writes
let writes: [(String, Change)] = [
    ("connects", .connected(one.macID, "192.0.2.1|7455", Date(timeIntervalSince1970: t0 + 60))),
    ("takes its Mac's addresses", .kind18(info(1, t0 + 60, "studio.tail1.ts.net"), key(1), t0 + 60)),
    ("sees its Mac's door speak TLS", .tls(one.macID)),
    ("hears it was removed", .revoke(one.macID)),
    ("meets another key", .newKey(one.macID)),
    ("adds an address", .typed("203.0.113.9", one.macID, t0 + 60)),
    ("forgets its own Mac", .forget(one.macID)),
    ("pairs a third", .pair(three)),
]
for (what, change) in writes {
    let (d, _, a, b) = twoWindows()
    b.make(change)
    var alone = Copies(macs: [one])
    Change.pair(two).made(to: &alone)
    change.made(to: &alone)
    check("one window pairs a Mac, the other \(what): the Mac stays, and the change too",
          stored(d).macs.contains(two) && stored(d) == alone && a.c == b.c && a.c == alone)
}
do {
    let (d, _, a, b) = twoWindows()
    check("the other window has the Mac at once, before it does anything", b.c.macs == [one, two])
    check("its picture and its password are kept by the other window too", b.keeps.contains(two.macID))
    a.make(.name(two.macID, "Studio")); a.make(.group(two.macID, "Work")); a.make(.favorite(two.macID, "com.apple.TextEdit"))
    b.make(.connected(one.macID, "192.0.2.1|7455", Date(timeIntervalSince1970: t0 + 60)))
    b.make(.name(one.macID, "Den")); b.make(.group(one.macID, "Home")); b.make(.favorite(one.macID, "com.apple.Safari"))
    check("two windows name their Macs: both names", stored(d).names == [one.macID: "Den", two.macID: "Studio"])
    check("two windows group their Macs: both groups", stored(d).groups == [one.macID: "Home", two.macID: "Work"])
    check("two windows add a favorite, each of its Mac: both", FavoriteApps.list(stored(d).favorites, id: one.macID, name: "") == ["com.apple.Safari"]
          && FavoriteApps.list(stored(d).favorites, id: two.macID, name: "") == ["com.apple.TextEdit"])
    b.make(.favorite(two.macID, "com.apple.Notes"))
    check("two windows add a favorite of one Mac: both, in order", FavoriteApps.list(stored(d).favorites, id: two.macID, name: "") == ["com.apple.TextEdit", "com.apple.Notes"])
    a.make(.direct("Mac 1", true)); b.make(.direct("Mac 2", true))
    check("two windows learn of Direct Wireless: both Macs", stored(d).direct == ["Mac 2", "Mac 1"])
    a.make(.forget(two.macID)); b.make(.connected(one.macID, "x", Date(timeIntervalSince1970: t0 + 90)))
    check("a Mac forgotten in one window is not brought back by the other", stored(d).macs.map(\.macID) == [one.macID] && stored(d).names == [one.macID: "Den"]
          && stored(d).groups == [one.macID: "Home"] && FavoriteApps.list(stored(d).favorites, id: two.macID, name: "").isEmpty)
}
do {
    let (d, _, a, b) = twoWindows()
    a.make(.kind18(info(1, t0 + 60, "studio.tail1.ts.net"), key(1), t0 + 60))
    b.make(.connected(one.macID, "studio.tail1.ts.net|7455", Date(timeIntervalSince1970: t0 + 61)))
    let kept = stored(d).macs.first { $0.macID == one.macID }
    check("two windows learn something of one Mac: both kept in its record",
          kept?.addresses.map(\.host) == ["studio.tail1.ts.net"] && kept?.lastWorked == "studio.tail1.ts.net|7455" && kept?.infoIssuedAt == t0 + 60)
}

// MARK: Windows that come and go
do {
    let (d, l, a, b) = twoWindows()
    let late = Window(l, d)
    check("a window opened later has what is stored", late.c.macs == [one, two])
    late.make(.pair(three))
    check("and what it stores the first two have", a.c.macs == [one, two, three] && b.c.macs == [one, two, three])
}
do {
    let d = Defaults(), list = StoredList<Int>(read: { d.values["n"] as? Int ?? 0 }, write: { d.values["n"] = $0 })
    final class Owner {}
    let a = Owner(), b = Owner()
    var heardA: [Int] = [], heardB: [Int] = [], heardGone: [Int] = [], order: [String] = []
    var gone: Owner? = Owner()
    _ = list.join(a) { heardA.append($0) }
    _ = list.join(gone!) { heardGone.append($0) }
    _ = list.join(b) { order.append("told, stored \(d.values["n"] ?? "nothing")"); heardB.append($0) }
    gone = nil
    list.store(1, from: a); order.append("back")
    check("the window that stores is not told, the other is, once, stored first and before the store returns",
          heardA.isEmpty && heardB == [1] && order == ["told, stored 1", "back"])
    check("a window that is gone is told nothing", heardGone.isEmpty)
    _ = list.join(b) { heardB.append($0 * 10) }
    list.store(2, from: a)
    check("a window that joins again is told once", heardB == [1, 20])
    d.values["n"] = 7
    check("a window opened reads the store itself", list.join(Owner()) { _ in } == 7)
}
do {
    // The second of four stores something of its own as it takes the first's.
    var n = 0
    let list = StoredList<Int>(read: { n }, write: { n = $0 })
    final class Owner { var has = 0 }
    let w = (0..<4).map { _ in Owner() }
    for (i, o) in w.enumerated() {
        _ = list.join(o) { [unowned o] v in
            o.has = v
            if i == 1, v == 1 { o.has = 2; list.store(2, from: o) }
        }
    }
    w[0].has = 1
    list.store(1, from: w[0])
    check("a store made while taking another's: every window ends with the newest", n == 2 && w.map(\.has) == [2, 2, 2, 2])
}

// MARK: Random lives of up to four windows, against one plain list that every change is made to in turn
struct Seeded: RandomNumberGenerator {
    var s: UInt64
    mutating func next() -> UInt64 { s &+= 0x9E3779B97F4A7C15; var z = s; z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9; z = (z ^ (z >> 27)) &* 0x94D049BB133111EB; return z ^ (z >> 31) }
}
var lost = 0, apart = 0, mainLost = 0, changes = 0
for life in 0..<2_000 {
    var g = Seeded(s: UInt64(life) &+ 20_261_226)
    let d = Defaults(), l = Lists(d), dMain = Defaults(), lMain = Lists(dMain)
    var plain = Copies()
    var windows = [Window(l, d)], mains = [Window(lMain, dMain, mainsWay: true)]
    var ok = true, same = true, mainOK = true
    for step in 0..<30 {
        let at = Double(step) * 60, n = UInt8.random(in: 1...6, using: &g), id = MacID.make(fingerprint: key(n))
        let change: Change
        switch Int.random(in: 0..<16, using: &g) {
        case 0 where windows.count < 4: windows.append(Window(l, d)); mains.append(Window(lMain, dMain, mainsWay: true)); continue
        case 1 where windows.count > 1: let i = Int.random(in: 0..<windows.count, using: &g); windows.remove(at: i); mains.remove(at: i); continue
        case 2, 3, 4: change = .pair(mac(n, at: at))
        case 5: change = .forget(id)
        case 6, 7: change = .connected(id, "h\(step)|7455", Date(timeIntervalSince1970: t0 + at))
        case 8: change = .kind18(info(n, t0 + at, "m\(step).tail1.ts.net"), key(n), t0 + at)
        case 9: change = .tls(id)
        case 10: change = Bool.random(using: &g) ? .revoke(id) : .newKey(id)
        case 11: change = Bool.random(using: &g) ? .typed("203.0.113.\(n)", id, t0 + at) : .untyped("203.0.113.\(n)", id)
        case 12: change = .group(id, ["Home", "Work", nil].randomElement(using: &g)!)
        case 13: change = .name(id, ["Den", "Studio", nil].randomElement(using: &g)!)
        case 14: change = .favorite(id, ["a", "b", "c"].randomElement(using: &g)!)
        default: change = .direct("Mac \(n)", Bool.random(using: &g))
        }
        let i = Int.random(in: 0..<windows.count, using: &g)
        windows[i].make(change); mains[i].make(change); change.made(to: &plain); changes += 1
        if stored(d) != plain { ok = false }
        if windows.contains(where: { $0.c != plain }) { same = false }
        if stored(dMain) != plain { mainOK = false }
    }
    if !ok { lost += 1 }
    if !same { apart += 1 }
    if !mainOK { mainLost += 1 }
}
check("2,000 random lives (\(changes) changes): what is stored is every window's changes, in the order made (\(lost) lost something)", lost == 0)
check("and every window shows it (\(apart) with a window behind)", apart == 0)
check("the same lives stored main's way lose something (\(mainLost) of 2,000)", mainLost > 1_000)

// MARK: What is stored keeps its keys and its forms
check("the keys are the ones of before", SavedMacs.defaultsKey == "Sill.savedMacs" && ConnectionList.groupsKey == "Sill.macGroups"
      && MacTitles.nicknamesKey == "Sill.macNicknames" && FavoriteApps.key == "Sill.favoriteApps")

// MARK: The app's own use, read as text (`STORED_LIST_SOURCES`: a mutant's folder; else the repository's iOSClient)
let folder = ProcessInfo.processInfo.environment["STORED_LIST_SOURCES"] ?? "iOSClient"
var text: [String: String] = [:]
for file in (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? [] where file.hasSuffix(".swift") {
    // Comments out: what is said of a rule is not the rule.
    text[file] = (try? String(contentsOfFile: folder + "/" + file, encoding: .utf8))?.split(separator: "\n", omittingEmptySubsequences: false)
        .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }.joined(separator: "\n")
}
let remote = text["StreamClient+Remote.swift"] ?? "", client = text["StreamClient.swift"] ?? "", all = text.values.joined(separator: "\n")
func count(_ s: String, in t: String) -> Int { t.components(separatedBy: s).count - 1 }
func body(_ from: String, in t: String) -> String {      // a function's lines, to the next line that closes it at its own depth
    guard let r = t.range(of: from) else { return "" }
    let start = t[..<r.lowerBound].lastIndex(of: "\n").map(t.index(after:)) ?? t.startIndex
    let indent = String(t[start...].prefix { $0 == " " })
    let rest = t[start...]
    return rest.range(of: "\n\(indent)}\n").map { String(rest[..<$0.upperBound]) } ?? String(rest)
}
let shared = body("enum SavedLists {", in: remote)
for (list, stores, storedKey) in [("macs", "SavedMacs.encode($0)", "SavedMacs.defaultsKey"), ("groups", "ConnectionList.encodeGroups($0)", "ConnectionList.groupsKey"),
                                  ("nicknames", "MacTitles.encode($0)", "MacTitles.nicknamesKey"), ("favorites", "$0", "FavoriteApps.key"),
                                  ("directWireless", "$0", "StreamClient.directWirelessMacsKey")] {
    let write = "write: { UserDefaults.standard.set(\(stores), forKey: \(storedKey)) }"
    let bare = storedKey.split(separator: ".").last!
    let setters = all.split(separator: "\n").filter { $0.contains("UserDefaults.standard.set(") && ($0.contains("forKey: \(storedKey))") || $0.contains("forKey: Self.\(bare))") && bare == "directWirelessMacsKey") }
    check("app: \(list) is written in SavedLists alone, as it always was", count(write, in: shared) == 1 && setters.count == 1)
    check("app: \(list) is joined once by each window, and stored through it", count("SavedLists.\(list).join(self) { [weak self] in", in: body("func joinSavedLists() {", in: remote)) == 1
          && count("SavedLists.\(list).store(", in: all) == 1 && count("SavedLists.\(list).", in: all) == 2)
}
let start = body("    init() {", in: client)
check("app: a window joins as it opens, after a run's seeds are read", count("joinSavedLists()", in: all) == 2 && start.contains("        #endif\n        joinSavedLists()\n")
      && (start.range(of: "macNicknamesSeeded = true")?.lowerBound ?? start.endIndex) < (start.range(of: "        joinSavedLists()")?.lowerBound ?? start.startIndex))
for (seeded, list, value) in [("savedMacsSeeded", "macs", "savedMacs"), ("macGroupsSeeded", "groups", "next"), ("macNicknamesSeeded", "nicknames", "next")] {
    check("app: a run seeded with its own \(list) stores nothing and takes nothing", count("if !\(seeded) { SavedLists.\(list).store(\(value), from: self) }", in: remote) == 1
          && body("func joinSavedLists() {", in: remote).contains("if !\(seeded) {"))
}
let takes = body("private func takeSavedMacs(", in: remote)
check("app: the saved Macs taken from another window are this window's copy at once, and never stored again for it",
      takes.contains("        savedMacs = list\n") && !takes.contains("storeSavedMacs") && !takes.contains("persistSavedMacs"))
check("app: a Mac forgotten in another window is not reconnected to", takes.contains("if let id = reconnect?.macID, had.contains(id), !kept.contains(id) {\n            reconnect = nil\n"))
check("app: the rows are read again after the other window is done", takes.contains("DispatchQueue.main.async { [weak self] in\n            guard let self, self.browsing else { return }\n            self.recomputeMacs()"))
let order = body("func persistWindowOrder() {", in: client)
check("app: a Mac's window order goes to the other windows with that Mac, and to no other",
      order.contains("for other in SharedSwitches.others(than: self)\n        where WindowOrderKeys.key(macID: other.sessionPinnedMacID, listed: other.listedMacName) == key") && order.contains("other.windowOrder = windowOrder\n"))
let tour = body("func save(_ m: TourMemory) {", in: text["TourOverlay.swift"] ?? "")
check("app: the tour's memory is stored joined with what is stored", tour.contains("memory = m.joining(TourMemory(names: d.stringArray(forKey: Self.seenKey)") && tour.contains("d.set(memory.names, forKey: Self.seenKey)")
      && tour.contains("d.set(memory.skipped, forKey: Self.skippedKey)"))

print("\(passes) passed, \(fails) failed")
exit(fails == 0 ? 0 : 1)
