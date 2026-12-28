// The Macs in the menu of Sill's Home Screen icon (IconMenu, SavedMacs.used): Tests/checks/icon-menu/README.md.
import Foundation

var failed = 0, passed = 0
func check(_ name: String, _ ok: Bool) {
    if ok { passed += 1 } else { failed += 1; print("FAIL " + name) }
}
func day(_ n: Double) -> Date { Date(timeIntervalSince1970: 1_790_000_000 + n * 86400) }
func mac(_ letter: String, paired: Double, used: Double? = nil, kind: String? = nil) -> SavedMac {
    var mac = SavedMac(macID: String(repeating: letter, count: 16), fingerprint: "f", name: "Mac " + letter, recognitionKey: "r", remotePort: 1,
                       addresses: [], typedAddresses: nil, infoIssuedAt: 0, bonjourName: nil, lastWorked: nil, pairedAt: day(paired),
                       method: "qr", lastConnectedAt: used.map(day), lastRoute: nil)
    mac.kind = kind
    return mac
}
func id(_ letter: String) -> String { String(repeating: letter, count: 16) }
func order(_ list: [SavedMac]) -> String { IconMenu.rows(list) { $0 }.map { String($0.macID.prefix(1)) }.joined() }

// MARK: Which, in which order

check("no Mac, no row", order([]) == "")
check("the one used last first", order([mac("A", paired: 1, used: 5), mac("B", paired: 2, used: 9), mac("C", paired: 3, used: 7)]) == "BCA")
check("one never connected to counts from its pairing", order([mac("A", paired: 1, used: 5), mac("B", paired: 6), mac("C", paired: 4)]) == "BAC")
check("used later goes before paired later", order([mac("A", paired: 1, used: 9), mac("B", paired: 8)]) == "AB")
check("a tie the same way whatever the list's order", order([mac("B", paired: 1), mac("A", paired: 1)]) == "AB" && order([mac("A", paired: 1), mac("B", paired: 1)]) == "AB")
let six = ["A", "B", "C", "D", "E", "F"].enumerated().map { mac($1, paired: 0, used: Double($0)) }
check("four at most, the four used last", order(six) == "FEDC")
check("four are four", order(Array(six.prefix(4))) == "DCBA")

// MARK: What a row says

let named = IconMenu.rows([mac("A", paired: 1, kind: "macmini"), mac("B", paired: 3), mac("C", paired: 2, kind: "macbookpro")]) {
    [id("A"): "Studio", id("B"): " Den\nupstairs ", id("C"): "\n"][$0]!
}
check("the names this device calls them, each its own", named.map(\.name) == ["Den upstairs", "Mac", "Studio"])
check("each its own kind, one not known no particular Mac", named.map(\.symbol) == ["menubar.dock.rectangle", "macbook.gen2", "macmini.gen3"])
check("each its own ID", named.map(\.macID) == [id("B"), id("C"), id("A")])
check("a row differs by its name, its kind and its Mac", named[0] != named[1] && {
    var other = named[0]; other.name = "x"; var kind = named[0]; kind.symbol = "x"; var mac = named[0]; mac.macID = "x"
    return other != named[0] && kind != named[0] && mac != named[0]
}())

// MARK: A tap

check("the type and the key, as iOS keeps them in rows made before", IconMenu.type == "me.saffer.sill.mac" && IconMenu.key == "mac")
check("a row of ours names its Mac", IconMenu.macID(type: IconMenu.type, mac: id("A")) == id("A"))
check("bridged, as iOS hands it back", IconMenu.macID(type: IconMenu.type, mac: id("A") as NSString) == id("A"))
check("another type is none of ours", IconMenu.macID(type: "me.saffer.sill.other", mac: id("A")) == nil)
check("nothing in it, no Mac", IconMenu.macID(type: IconMenu.type, mac: nil) == nil)
check("a number is no Mac", IconMenu.macID(type: IconMenu.type, mac: 7) == nil)
check("an address is no Mac", IconMenu.macID(type: IconMenu.type, mac: "100.64.0.1") == nil)
let desktop = QuickOpen.Request(macID: id("A"), target: .desktop)
check("not connected: its Desktop", IconMenu.request(id("A"), connected: false, session: nil) == desktop)
check("connected to another Mac: its Desktop", IconMenu.request(id("A"), connected: true, session: id("B")) == desktop)
check("connected to one not saved: its Desktop", IconMenu.request(id("A"), connected: true, session: nil) == desktop)
check("streaming from it already: nothing", IconMenu.request(id("A"), connected: true, session: id("A")) == nil)
check("only dialling it: asked for", IconMenu.request(id("A"), connected: false, session: id("A")) == desktop)

// MARK: A Mac used

let two = [mac("A", paired: 1, used: 5, kind: "imac"), mac("B", paired: 2, used: 3)]
let used = SavedMacs.used(id("B"), at: day(6), in: two)
check("a session makes it the one used last", used.map(order) == "BA" && order(two) == "AB")
check("nothing else of it changes", used?[0] == two[0] && { var b = two[1]; b.lastConnectedAt = day(6); return used?[1] == b }())
check("one not saved changes nothing", SavedMacs.used(id("C"), at: day(6), in: two) == nil)

print("icon menu: \(passed) passed, \(failed) failed")
exit(failed == 0 ? 0 : 1)
