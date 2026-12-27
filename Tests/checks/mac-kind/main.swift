// What kind of Mac a Mac is (MacKind, ThisMac, MacIcon, SavedMacs): Tests/checks/mac-kind/README.md.
import AppKit
import Foundation

/// The one thing ThisMac asks of the host's coordinator.
enum StreamCoordinator { static let macModel: String? = "Macmini8,1" }

var failed = 0, passed = 0
func check(_ name: String, _ ok: Bool) {
    print((ok ? "ok   " : "FAIL ") + name)
    if ok { passed += 1 } else { failed += 1 }
}
func family(_ kind: String) -> (String) -> Bool { { $0 == "com.apple." + kind } }
let none: (String) -> Bool = { _ in false }
func said(_ product: String?, _ model: String?) -> String? { MacKind.said(conforms: none, productName: product, model: model) }

// MARK: What a Mac says of itself

let words = ["macbookair", "macbookpro", "macbookneo", "macbook", "macmini", "imac", "macstudio", "macpro"]
check("the words on the wire, never renamed", [MacKind.macBookAir, MacKind.macBookPro, MacKind.macBookNeo, MacKind.macBook, MacKind.macMini,
                                               MacKind.iMac, MacKind.macStudio, MacKind.macPro] == words)
check("each family is known by macOS's type for it", words.allSatisfy { MacKind.said(conforms: family($0), productName: nil, model: nil) == $0 })
check("macOS's table goes before the name and the identifier",
      MacKind.said(conforms: family("macstudio"), productName: "Mac mini (2024)", model: "MacBookPro16,1") == "macstudio")
let older = [MacKind.macBookAirNoNotch, MacKind.macBookProNoNotch, MacKind.macMiniWide]
check("and those of the earlier shapes", older == ["macbookairgen1", "macbookprogen1", "macminigen2"])
for (name, kind) in [("MacBook Air (13-inch, M4, 2025)", "macbookair"), ("MacBook Pro (14-inch, 2023)", "macbookpro"), ("MacBook Neo (2026)", "macbookneo"),
                     ("MacBook (Retina, 12-inch, 2017)", "macbook"), ("MacBook", "macbook"), ("Mac mini (2024)", "macmini"), ("iMac (24-inch, 2024)", "imac"),
                     ("Mac Studio (2023)", "macstudio"), ("Mac Pro (2023)", "macpro")] {
    check("the product's name: \(name)", said(name, "Mac14,9") == kind)
}
check("a name goes before the identifier", said("Mac mini (2024)", "iMac20,1") == "macmini")
check("a name that only begins like one is none", said("Mac Professional", nil) == nil && said("iMacs", nil) == nil && said("Mac mini2", nil) == nil)
check("a name that is not Apple's for a Mac says nothing", said("Apple Virtual Machine 1", "VirtualMac2,1") == nil && said("my Mac mini", nil) == nil)
for (model, kind) in [("MacBookAir9,1", "macbookairgen1"), ("MacBookPro16,1", "macbookprogen1"), ("MacBook10,1", "macbook"), ("Macmini8,1", "macminigen2"),
                      ("iMac20,1", "imac"), ("iMacPro1,1", "imac"), ("MacPro7,1", "macpro")] {
    check("an Intel Mac's identifier: \(model)", said(nil, model) == kind)
}
check("Apple silicon's identifier says no kind: never a guess", said(nil, "Mac14,9") == nil && said("", "Mac16,10") == nil)
check("nothing known, nothing said", said(nil, nil) == nil && said(nil, "") == nil && said(nil, "iPad14,1") == nil)

// This Mac's own table (macOS's, not Sill's), with models it has known for years.
check("macOS's own table, asked for real: Apple silicon by its number alone",
      ThisMac.kind(model: "Mac16,10", productName: nil) == "macmini" && ThisMac.kind(model: "Mac14,13", productName: nil) == "macstudio"
      && ThisMac.kind(model: "Mac14,8", productName: nil) == "macpro" && ThisMac.kind(model: "Mac14,2", productName: nil) == "macbookair"
      && ThisMac.kind(model: "Mac14,9", productName: nil) == "macbookpro" && ThisMac.kind(model: "Mac15,4", productName: nil) == "imac")
check("a MacBook without a notch, and with one", ["MacBookAir10,1"].allSatisfy { ThisMac.kind(model: $0, productName: nil) == "macbookairgen1" }
      && ["MacBookPro17,1", "MacBookPro16,1", "MacBookPro9,2", "Mac14,7"].allSatisfy { ThisMac.kind(model: $0, productName: nil) == "macbookprogen1" }
      && ["Mac14,2", "Mac14,15", "Mac15,12"].allSatisfy { ThisMac.kind(model: $0, productName: nil) == "macbookair" }
      && ["MacBookPro18,1", "MacBookPro18,3", "Mac14,9", "Mac15,3", "Mac16,1"].allSatisfy { ThisMac.kind(model: $0, productName: nil) == "macbookpro" })
check("the wide Mac mini up to 2023, the small one since", ["Macmini9,1", "Mac14,3", "Mac14,12"].allSatisfy { ThisMac.kind(model: $0, productName: nil) == "macminigen2" }
      && ["Mac16,10", "Mac16,11"].allSatisfy { ThisMac.kind(model: $0, productName: nil) == "macmini" })
check("a later one no table has is of the later shape", said("Mac mini (2031)", "Mac31,2") == "macmini" && said("MacBook Pro (2031)", "Mac31,3") == "macbookpro" && said("MacBook Air (2031)", nil) == "macbookair")
check("a model no table has: its name, else nothing",
      ThisMac.kind(model: "Mac99,1", productName: "Mac Studio (2031)") == "macstudio" && ThisMac.kind(model: "Mac99,1", productName: nil) == nil
      && ThisMac.kind(model: nil, productName: nil) == nil)
check("another device of Apple's is no Mac", ThisMac.kind(model: "iPad14,1", productName: nil) == nil)
check("this Mac's own word is one a device keeps", MacKind.clean(ThisMac.kind) == ThisMac.kind && ThisMac.kind == "macminigen2")

// MARK: Kind 18

struct OldMacInfo: Codable, Equatable {        // MacInfo as it was before 2026-12-25
    var v: Int, macID: String, name: String, issuedAt: Double, remoteAccess: Bool, remotePort: Int, internet: Bool, addresses: [MacAddress]
}
let fp = Data((0..<32).map { UInt8($0) }), otherFP = Data((0..<32).map { UInt8(200 - $0) })
let id = MacID.make(fingerprint: fp)
let oldInfo = OldMacInfo(v: 1, macID: id, name: "Mac mini", issuedAt: 5, remoteAccess: false, remotePort: 7455, internet: false, addresses: [])
func info(_ kind: String?, at: Double, macID: String = id) -> MacInfo {
    MacInfo(macID: macID, name: "Mac mini", issuedAt: at, remoteAccess: false, remotePort: 7455, internet: false, addresses: [], kind: kind)
}
check("an older Mac's kind 18 decodes, its kind nil", Wire.decode(MacInfo.self, from: Wire.encode(oldInfo)).map { $0.kind == nil && $0 == info(nil, at: 5) } ?? false)
check("an older device reads a newer Mac's", Wire.decode(OldMacInfo.self, from: Wire.encode(info("macmini", at: 5))) == oldInfo)
check("a Mac that cannot tell sends no such field", !String(decoding: Wire.encode(info(nil, at: 5)), as: UTF8.self).contains("kind"))
check("the field's name on the wire", String(decoding: Wire.encode(info("macmini", at: 5)), as: UTF8.self).contains("\"kind\":\"macmini\""))

// MARK: What a device keeps

for word in words + older { check("kept: \(word)", MacKind.clean(word) == word) }
check("a kind of later years is kept, known here or not", MacKind.clean("macbookultra2") == "macbookultra2" && MacKind.clean("a") == "a"
      && MacKind.clean(String(repeating: "a", count: 24)) != nil)
check("anything else is no word", [nil, "", "Mac mini", "MACMINI", "mac-mini", "mac.mini", "macmini\n", "m\u{202E}ac", "mäc", "`{", "/:", String(repeating: "a", count: 25)]
    .allSatisfy { MacKind.clean($0) == nil })

func saved(_ kind: String?, fp: Data = fp, at: Double = 1) -> SavedMac {
    SavedMac(macID: MacID.make(fingerprint: fp), fingerprint: Base64URL.encode(fp), name: "Mac mini", recognitionKey: "", remotePort: 7455, addresses: [],
             infoIssuedAt: at, pairedAt: Date(timeIntervalSince1970: 1), method: "qr", kind: kind)
}
func refreshed(_ mac: SavedMac, _ i: MacInfo, by key: Data = fp) -> SavedMac? {
    SavedMacs.refreshed(mac, info: i, fingerprint: key, allowLoopback: false, now: 10)
}
check("the Mac's word is kept with it", refreshed(saved(nil), info("macmini", at: 2))?.kind == "macmini")
check("its next word replaces it", refreshed(saved("macbook"), info("macmini", at: 2))?.kind == "macmini")
check("a Mac that says nothing is still the Mac it was", refreshed(saved("macmini"), info(nil, at: 2))?.kind == "macmini")
check("a word that is none changes nothing", refreshed(saved("macmini"), info("Mac mini!", at: 2))?.kind == "macmini"
      && refreshed(saved(nil), info("Mac mini!", at: 2)).map { $0.kind == nil } ?? false)
check("another key's word is never taken", refreshed(saved(nil), info("macpro", at: 2), by: otherFP) == nil)
check("nor an older one", refreshed(saved("macmini", at: 3), info("macpro", at: 2)) == nil)
let list = SavedMacs.decode(SavedMacs.encode([saved("macstudio")]))
check("written and read again", list.first?.kind == "macstudio" && list == [saved("macstudio")])
check("a record from before reads, and is written as it was", SavedMacs.decode(SavedMacs.encode([saved(nil)])) == [saved(nil)]
      && !SavedMacs.encode([saved(nil)]).contains("\"kind\""))
check("paired again: still that kind until it says", SavedMacs.adding(saved(nil), to: [saved("macmini")]).map(\.kind) == ["macmini"])
check("paired again with a word: the new one", SavedMacs.adding(saved("macpro"), to: [saved("macmini")]).map(\.kind) == ["macpro"])
check("another Mac's kind is not taken", SavedMacs.adding(saved(nil), to: [saved("macmini", fp: otherFP)]).last.map { $0.kind == nil } ?? false)

// MARK: The shape drawn

let minis: Bool = { if #available(macOS 15.4, *) { return true }; return false }()
let shapes = ["macbookair": "macbook.gen2", "macbookpro": "macbook.gen2", "macbookairgen1": "macbook.gen1", "macbookprogen1": "macbook.gen1", "macbookneo": "macbook.gen1", "macbook": "macbook.gen1",
              "macmini": minis ? "macmini.gen3" : "macmini", "macminigen2": minis ? "macmini.gen2" : "macmini", "imac": "desktopcomputer", "macstudio": "macstudio", "macpro": "macpro.gen3"]
check("every kind has its shape", shapes.count == words.count + older.count && (words + older).allSatisfy { MacIcon.symbol($0) == shapes[$0] })
check("a Mac that has not said, or says a kind this build does not know, is no particular Mac",
      [nil, "", "macbookultra2", "Mac mini"].allSatisfy { MacIcon.symbol($0) == MacIcon.unknown } && !shapes.values.contains(MacIcon.unknown))
check("every name is a symbol", (shapes.values + [MacIcon.unknown]).allSatisfy { NSImage(systemSymbolName: $0, accessibilityDescription: nil) != nil })

print("mac-kind: \(passed) passed, \(failed) failed")
exit(failed == 0 ? 0 : 1)
