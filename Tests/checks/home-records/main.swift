// H3 (step 1): the new record fields. PairedDevice (the Mac's trust list, HostIdentity.swift):
// `cableDevice` and "cable"; SavedMac (the device's saved Macs, SavedMacs.swift): `homeTLS` and
// `revoked`. Records without them decode, lists without them encode byte for byte as before, and
// an older reader (a mirror of each type as it was at 1f3072a) reads the new records. Compiled with
// StreamProtocol's sources as one module, `-package-name sill`.
import Foundation
var fails = 0, passes = 0
func check(_ name: String, _ ok: Bool) { if ok { passes += 1; print("ok   \(name)") } else { fails += 1; print("FAIL \(name)") }; fflush(stdout) }

// The types as they were at 1f3072a (HostIdentity.swift, SavedMacs.swift), field for field.
struct OldPairedDevice: Codable, Equatable {
    var fingerprint: String; var name: String; var model: String?; var pairedAt: Double; var method: String
}
struct OldSavedMac: Codable, Equatable {
    var macID: String; var fingerprint: String; var name: String; var recognitionKey: String; var remotePort: Int
    var addresses: [MacAddress]; var typedAddresses: [MacAddress]?; var infoIssuedAt: Double; var bonjourName: String?
    var lastWorked: String?; var pairedAt: Date; var method: String; var lastConnectedAt: Date?; var lastRoute: String?
}
func sorted<T: Encodable>(_ v: T, pretty: Bool = false) -> String {
    let e = JSONEncoder(); e.outputFormatting = pretty ? [.prettyPrinted, .sortedKeys] : [.sortedKeys]
    return String(data: try! e.encode(v), encoding: .utf8)!
}

// MARK: PairedDevice

let fpA = Base64URL.encode(Data(repeating: 0xA1, count: 32)), fpB = Base64URL.encode(Data(repeating: 0xB2, count: 32))
let oldList = [OldPairedDevice(fingerprint: fpA, name: "iPad", model: "iPad14,1", pairedAt: 1_790_000_000, method: "qr"),
               OldPairedDevice(fingerprint: fpB, name: "iPhone", model: nil, pairedAt: 1_790_000_100.5, method: "code")]
let oldJSON = sorted(oldList)
let decoded = try? JSONDecoder().decode([PairedDevice].self, from: Data(oldJSON.utf8))
check("trust list: a list from before cableDevice decodes", decoded?.count == 2 && decoded?.allSatisfy { $0.cableDevice == nil } == true
      && decoded?[0].method == "qr" && decoded?[1].model == nil)
check("trust list: re-encoded as the keychain store does (sorted keys), byte for byte the same", decoded.map { sorted($0) } == oldJSON)
check("trust list: re-encoded as the test directory does (pretty, sorted), byte for byte the same", decoded.map { sorted($0, pretty: true) } == sorted(oldList, pretty: true))
let cableID = CableLink.deviceID(serial: "00008110001A2B3C4D5E6F70")
let viaCable = PairedDevice(fingerprint: fpA, name: "iPad", model: "iPad14,1", pairedAt: 1_790_000_200, method: PairResult.cable, cableDevice: cableID)
let viaCableJSON = sorted([viaCable])
check("trust list: a key paired over the cable keeps method \"cable\" and its cableDevice (never the serial)",
      viaCableJSON.contains("\"cableDevice\":\"\(cableID)\"") && viaCableJSON.contains("\"method\":\"cable\"") && !viaCableJSON.contains("00008110001A2B3C4D5E6F70"))
check("trust list: round trip", (try? JSONDecoder().decode([PairedDevice].self, from: Data(viaCableJSON.utf8))) == [viaCable])
let olderReads = try? JSONDecoder().decode([OldPairedDevice].self, from: Data(viaCableJSON.utf8))
check("trust list: an older Sill.app reads the new list (the unknown key ignored, not \"damaged\")",
      olderReads == [OldPairedDevice(fingerprint: fpA, name: "iPad", model: "iPad14,1", pairedAt: 1_790_000_200, method: "cable")])
let plain = PairedDevice(fingerprint: fpB, name: "iPhone", model: nil, pairedAt: 1, method: PairRequest.code)
check("trust list: the old init still makes a record without cableDevice", plain.cableDevice == nil && !sorted(plain).contains("cableDevice"))
check("displayMethod: with the QR code, with a code, over the USB cable",
      PairedDevice(fingerprint: fpA, name: "", model: nil, pairedAt: 0, method: "qr").displayMethod == "with the QR code"
      && plain.displayMethod == "with a code" && viaCable.displayMethod == "over the USB cable")
check("displayMethod: a method this build does not know names none", PairedDevice(fingerprint: fpA, name: "", model: nil, pairedAt: 0, method: "icloud").displayMethod == nil)
check("the method strings: qr, code, cable", PairRequest.qr == "qr" && PairRequest.code == "code" && PairResult.cable == "cable")

// The post-quantum pin (docs/post-quantum-plan.md, step 3): left out until there is one, dropped by an older Sill, gone with a new pairing.
let quantumPin = Base64URL.encode(Data(repeating: 0x51, count: 32))
var pinned = viaCable; pinned.quantumPin = quantumPin
check("trust list: a device that proved no post-quantum key encodes without the key", !viaCableJSON.contains("quantumPin"))
check("trust list: the post-quantum pin, round trip", sorted([pinned]).contains("\"quantumPin\":\"\(quantumPin)\"")
      && (try? JSONDecoder().decode([PairedDevice].self, from: Data(sorted([pinned]).utf8))) == [pinned])
check("trust list: an older Sill.app reads a list with it", (try? JSONDecoder().decode([OldPairedDevice].self, from: Data(sorted([pinned]).utf8)))?.first?.fingerprint == fpA)

// MARK: SavedMac

let fp = Data((0..<32).map { UInt8($0) })
let macID = MacID.make(fingerprint: fp)
let rk = Base64URL.encode(Data(repeating: 0x11, count: 32))
let old = OldSavedMac(macID: macID, fingerprint: Base64URL.encode(fp), name: "Mac mini", recognitionKey: rk, remotePort: 7455,
                      addresses: [MacAddress(host: "100.101.102.103", kind: MacAddress.vpn, via: "Tailscale")], typedAddresses: nil,
                      infoIssuedAt: 1_790_000_000, bonjourName: "Mac mini", lastWorked: "100.101.102.103|7455",
                      pairedAt: Date(timeIntervalSince1970: 1_790_000_000), method: "qr",
                      lastConnectedAt: Date(timeIntervalSince1970: 1_790_000_500), lastRoute: "Tailscale")
let enc = JSONEncoder(); enc.dateEncodingStrategy = .secondsSince1970; enc.outputFormatting = [.sortedKeys]
let oldText = String(data: try! enc.encode([old]), encoding: .utf8)!
let macs = SavedMacs.decode(oldText)
check("saved Macs: a record from before homeTLS and revoked decodes", macs.count == 1 && macs[0].homeTLS == nil && macs[0].revoked == nil && macs[0].name == "Mac mini")
check("saved Macs: re-encoded, byte for byte the same (nil fields left out)", SavedMacs.encode(macs) == oldText)
var seen = macs[0]
seen.homeTLS = true
seen.revoked = true
let newText = SavedMacs.encode([seen])
check("saved Macs: homeTLS and revoked round-trip", SavedMacs.decode(newText).first?.homeTLS == true && SavedMacs.decode(newText).first?.revoked == true
      && newText.contains("\"homeTLS\":true") && newText.contains("\"revoked\":true"))
let dec = JSONDecoder(); dec.dateDecodingStrategy = .secondsSince1970
check("saved Macs: an older build reads the new record", (try? dec.decode([OldSavedMac].self, from: Data(newText.utf8))) == [old])

// A new pairing replaces the record: homeTLS stays (no downgrade), revoked goes.
var fresh = macs[0]
fresh.pairedAt = Date(timeIntervalSince1970: 1_790_100_000)
fresh.method = "code"
let afterRemoved = SavedMacs.adding(fresh, to: [seen])
check("adding: a new pairing with a Mac seen over TLS keeps homeTLS", afterRemoved.count == 1 && afterRemoved[0].homeTLS == true)
check("adding: a new pairing clears revoked", afterRemoved[0].revoked == nil && afterRemoved[0].method == "code")
check("the first-time setup's answer: a record from before decodes, and it round-trips", macs[0].setupSettled == nil && { var m = macs[0]; m.setupSettled = true; return SavedMacs.decode(SavedMacs.encode([m])).first?.setupSettled == true }())
check("adding: a new pairing with a Mac that answered it keeps that", { var m = macs[0]; m.setupSettled = true; return SavedMacs.adding(fresh, to: [m]).first?.setupSettled == true && SavedMacs.adding(fresh, to: [macs[0]]).first?.setupSettled == nil }())
var freshTLS = fresh; freshTLS.homeTLS = true
check("adding: a new record's own homeTLS stays", SavedMacs.adding(freshTLS, to: [macs[0]])[0].homeTLS == true)
check("adding: nothing seen, nothing kept", SavedMacs.adding(fresh, to: [macs[0]])[0].homeTLS == nil)
var notTLS = seen; notTLS.homeTLS = false
check("adding: homeTLS false stays as the new record has it", SavedMacs.adding(fresh, to: [notTLS])[0].homeTLS == nil)
let otherFP = Data((0..<32).map { UInt8(255 - $0) })
var other = macs[0]
other.macID = MacID.make(fingerprint: otherFP); other.fingerprint = Base64URL.encode(otherFP); other.homeTLS = true
let two = SavedMacs.adding(fresh, to: [other])
check("adding: another Mac's homeTLS is not carried over", two.count == 2 && two.first { $0.macID == macID }?.homeTLS == nil
      && two.first { $0.macID == other.macID }?.homeTLS == true)


// MARK: Step 4: what the device learns of a saved Mac at home (§7.3, §7.6, §7.9)

let listTwo = [macs[0], other]          // macs[0]: homeTLS nil; other: homeTLS true
let marked = SavedMacs.seenOverTLS([macID], in: listTwo)
check("seenOverTLS: marks the Mac seen with p, and only it", marked?.count == 2 && marked?.first { $0.macID == macID }?.homeTLS == true
      && marked?.first { $0.macID == other.macID } == other)
let thirdFP = Data((0..<32).map { UInt8(($0 * 7) & 0xFF) })
var third = macs[0]
third.macID = MacID.make(fingerprint: thirdFP); third.fingerprint = Base64URL.encode(thirdFP)
check("seenOverTLS: a third Mac never seen with p stays unmarked", SavedMacs.seenOverTLS([macID], in: [macs[0], third])?.first { $0.macID == third.macID }?.homeTLS == nil)
check("seenOverTLS: nil when nothing changes (a Mac already marked; one not saved; none)",
      SavedMacs.seenOverTLS([other.macID], in: listTwo) == nil && SavedMacs.seenOverTLS(["NOTSAVED00000000"], in: listTwo) == nil
      && SavedMacs.seenOverTLS([], in: listTwo) == nil)
// A record's JSON without its homeTLS, to compare every other field without assigning the field.
func sansTLS(_ m: SavedMac) -> String { SavedMacs.encode([m]).replacingOccurrences(of: "\"homeTLS\":true,", with: "") }
check("seenOverTLS: keeps every other field and the order", marked.map { $0.map(\.macID) } == listTwo.map(\.macID)
      && sansTLS(marked![0]) == SavedMacs.encode([macs[0]]))
var falseTLS = macs[0]; falseTLS.homeTLS = false
check("seenOverTLS: a false homeTLS counts as not seen", SavedMacs.seenOverTLS([macID], in: [falseTLS])?.first?.homeTLS == true)
let revokedList = SavedMacs.revoking(macID, in: listTwo)
check("revoking: marks that Mac revoked, and only it", revokedList?.first { $0.macID == macID }?.revoked == true
      && revokedList?.first { $0.macID == other.macID }?.revoked == nil && revokedList?.count == 2)
check("revoking: nil for a Mac not saved or already revoked", SavedMacs.revoking("NOTSAVED00000000", in: listTwo) == nil
      && SavedMacs.revoking(macID, in: revokedList!) == nil)
check("revoking: a revoked record survives encoding, and the next pairing clears it",
      SavedMacs.decode(SavedMacs.encode(revokedList!)).first { $0.macID == macID }?.revoked == true
      && SavedMacs.adding(fresh, to: revokedList!).first { $0.macID == macID }?.revoked == nil)
let forgotten = SavedMacs.forgettingHomeTLS(SavedMacs.seenOverTLS([macID], in: listTwo)!)
check("forgettingHomeTLS (-SillForgetHomeTLS 1): every homeTLS cleared, nothing else", forgotten.allSatisfy { $0.homeTLS == nil }
      && forgotten.count == 2 && SavedMacs.encode([forgotten[1]]) == sansTLS(other) && forgotten[0] == macs[0])
check("forgettingHomeTLS: the record encodes as from before homeTLS", SavedMacs.encode([forgotten[0]]) == oldText)

// MARK: Require pairing's stored record (the security review, 2026-09-27)

// Off only with this Mac's own signature: a record another process of this user wrote first (the
// keychain item did not exist, and it listed Sill as allowed to read it) cannot turn pairing off.
if let keyM = RemoteKey.generate(), let mac = HostIdentity(privateKey: keyM, recognitionKey: Data(repeating: 7, count: 32)),
   let keyX = RemoteKey.generate(), let other = HostIdentity(privateKey: keyX, recognitionKey: Data(repeating: 8, count: 32)) {
    func read(_ record: Data?, as m: HostIdentity = mac) -> Bool {
        guard let record else { return true }
        return RequirePairingValue.decode(record, macID: m.macID, verify: { m.verifyRecord($0, signature: $1) })
    }
    let off = RequirePairingValue.encode(false, macID: mac.macID, sign: { mac.signRecord($0) })
    let onRecord = RequirePairingValue.encode(true, macID: mac.macID, sign: { mac.signRecord($0) })
    check("require pairing: on is \"1\" and reads on; nothing saved reads on", onRecord == Data("1".utf8) && read(onRecord) && read(nil))
    check("require pairing: off, signed by this Mac's key, reads off (and is \"0.\" and the signature)",
          off.map { String(decoding: $0, as: UTF8.self).hasPrefix("0.") } == true && !read(off))
    check("require pairing: a plain \"0\" (as written before the review, or by another app) reads on", read(Data("0".utf8)))
    let otherOff = RequirePairingValue.encode(false, macID: mac.macID, sign: { other.signRecord($0) })
    check("require pairing: off signed by another key reads on", otherOff != nil && read(otherOff))
    check("require pairing: this Mac's off record read as another Mac's reads on", read(off, as: other))
    check("require pairing: another Mac's own off record reads on here",
          read(RequirePairingValue.encode(false, macID: other.macID, sign: { other.signRecord($0) })))
    let garbled = ["", "0.", "0.!!!!", "0 ", "off", "0.AAAA", "1.xyz", "\u{0}"].map { Data($0.utf8) }
    check("require pairing: anything else reads on", garbled.allSatisfy { read($0) })
    check("require pairing: a key that cannot sign saves nothing", RequirePairingValue.encode(false, macID: mac.macID, sign: { _ in nil }) == nil
          && RequirePairingValue.encode(false, macID: mac.macID, sign: { _ in Data() }) == nil)
    check("require pairing: the signed message names the purpose and the Mac",
          String(decoding: RequirePairingValue.offMessage(macID: mac.macID), as: UTF8.self) == "sill-require-pairing-off-v1\n\(mac.macID)")
} else {
    check("require pairing: two P-256 keys and their identities", false)
}

// MARK: #140: a record paired at the home door keeps the scanned code's addresses and port until a kind 18

// As savePairedAtHome makes it: no addresses, the default port, no kind 18 taken yet.
var homeOnly = macs[0]
homeOnly.addresses = []
homeOnly.remotePort = 7455
homeOnly.infoIssuedAt = 0
let linkAddrs = [MacAddress(host: "100.64.1.2", kind: MacAddress.vpn, via: "Tailscale"),
                 MacAddress(host: "169.254.1.1", kind: MacAddress.lan, via: "en0")]
let withLink = SavedMacs.applyingLink(linkAddrs, port: 8455, to: homeOnly, allowLoopback: false)
check("applyingLink: a record paired at home takes the link's addresses, link-local ones left out, and its port (#140)",
      withLink.addresses == [MacAddress(host: "100.64.1.2", kind: MacAddress.vpn, via: "Tailscale")]
      && withLink.remotePort == 8455)
check("applyingLink: everything else on the record is as it was", { var w = withLink; w.addresses = []; w.remotePort = 7455; return w == homeOnly }())
let portOnly = SavedMacs.applyingLink([MacAddress(host: "fe80::1", kind: MacAddress.lan, via: "en0")], port: 8455, to: homeOnly, allowLoopback: false)
check("applyingLink: a link whose addresses are all left out still gives its port (a window a device's ask opened lists none)",
      portOnly.addresses.isEmpty && portOnly.remotePort == 8455)
var keptHome = homeOnly
keptHome.addresses = [MacAddress(host: "192.168.1.20", kind: MacAddress.lan, via: "Wi-Fi")]
check("applyingLink: a link with no address worth keeping leaves the record's own", SavedMacs.applyingLink(
      [MacAddress(host: "fe80::1", kind: MacAddress.lan, via: "en0")], port: 8455, to: keptHome, allowLoopback: false).addresses == keptHome.addresses)
check("applyingLink: a port out of range is not taken",
      SavedMacs.applyingLink(linkAddrs, port: 0, to: homeOnly, allowLoopback: false).remotePort == 7455
      && SavedMacs.applyingLink(linkAddrs, port: 65536, to: homeOnly, allowLoopback: false).remotePort == 7455)
let keptKind18 = SavedMacs.applyingLink(linkAddrs, port: 8455, to: macs[0], allowLoopback: false)
check("applyingLink: a record a verified kind 18 refreshed keeps the Mac's addresses and port (#140)",
      keptKind18 == macs[0] && macs[0].remotePort != 8455)
var refreshedEmpty = macs[0]
refreshedEmpty.addresses = []
check("applyingLink: also when that kind 18 listed no addresses (Remote Access off): the Mac's word stands",
      SavedMacs.applyingLink(linkAddrs, port: 8455, to: refreshedEmpty, allowLoopback: false) == refreshedEmpty)

// The Mac's post-quantum pin: taken once, kept by a kind 18, gone with a new pairing.
let quantumKeyFP = Data(repeating: 0x61, count: 32)
let pinnedMacs = SavedMacs.pinningQuantum(quantumKeyFP, on: macs[0].macID, in: [macs[0]])
check("pinningQuantum: the first proof's key is pinned", pinnedMacs?.first?.quantumPin == Base64URL.encode(quantumKeyFP))
check("pinningQuantum: never over a pin", SavedMacs.pinningQuantum(Data(repeating: 0x62, count: 32), on: macs[0].macID, in: pinnedMacs!) == nil)
check("pinningQuantum: not for a Mac that is not saved, nor a short one", SavedMacs.pinningQuantum(quantumKeyFP, on: "NOBODY", in: [macs[0]]) == nil
      && SavedMacs.pinningQuantum(quantumKeyFP.dropLast(), on: macs[0].macID, in: [macs[0]]) == nil)
check("pinningQuantum: a record that proved none encodes without the key", !SavedMacs.encode([macs[0]]).contains("quantumPin"))
check("pinningQuantum: round trip", SavedMacs.decode(SavedMacs.encode(pinnedMacs!)) == pinnedMacs)
check("adding: a new pairing takes the Mac's post-quantum key afresh", SavedMacs.adding(fresh, to: SavedMacs.pinningQuantum(quantumKeyFP, on: fresh.macID, in: [fresh])!)
      .first { $0.macID == fresh.macID }?.quantumPin == nil)

let wakeMAC = "02:1A:2B:3C:4D:5E"
check("wake: canonical unicast MAC address",
      WakeOnLAN.hardwareAddress("02-1a-2b-3c-4d-5e") == wakeMAC
      && WakeOnLAN.hardwareAddress("021a2b3c4d5e") == wakeMAC
      && WakeOnLAN.hardwareAddress("ff:ff:ff:ff:ff:ff") == nil
      && WakeOnLAN.hardwareAddress("00:00:00:00:00:00") == nil)
let magicBytes = Array(WakeOnLAN.packet(for: wakeMAC) ?? Data())
check("wake: magic packet copies the address 16 times behind six sync bytes",
      magicBytes == Array(repeating: 255, count: 6) + Array(repeating: [2, 26, 43, 60, 77, 94], count: 16).flatMap { $0 })
check("wake: only numeric, non-multicast LAN addresses are considered",
      WakeOnLAN.ipAddress("192.168.1.20") == "192.168.1.20"
      && WakeOnLAN.ipAddress("fe80::1234%en0") != nil
      && WakeOnLAN.ipAddress("fe80::1234%awdl0") == nil
      && WakeOnLAN.ipAddress("224.0.0.1") == nil
      && WakeOnLAN.ipAddress("mac.local") == nil)
let localIP: [UInt8] = [192, 168, 1, 10], subnetMask: [UInt8] = [255, 255, 255, 0]
check("wake: send only to an on-link unicast peer",
      WakeOnLAN.isPeer([192, 168, 1, 20], local: localIP, mask: subnetMask)
      && !WakeOnLAN.isPeer([192, 168, 2, 20], local: localIP, mask: subnetMask)
      && !WakeOnLAN.isPeer([192, 168, 1, 255], local: localIP, mask: subnetMask)
      && !WakeOnLAN.isPeer(localIP, local: localIP, mask: subnetMask))
var wake = SavedWakeOnLAN(manualMAC: "02:00:00:00:00:02")
wake.learn(wakeMAC, host: "192.168.1.20", port: 59000)
check("wake: an old MAC-only override cannot mix with the detected IP", wake.target == nil)
wake.manualHost = "192.168.1.24"
var withWake = macs[0]
withWake.wakeOnLAN = wake
let reloaded = SavedMacs.decode(SavedMacs.encode(SavedMacs.adding(macs[0], to: [withWake])))
check("wake: same-key re-pair and reload preserve manual priority", reloaded[0].wakeOnLAN == wake
      && wake.target == .init(hardware: "02:00:00:00:00:02", host: "192.168.1.24") && wake.learnedPort == 59000)
wake.manualMAC = nil
check("wake: an IP-only override cannot mix with the detected MAC", wake.target == nil)
wake.manualHost = nil
check("wake: clearing the manual pair restores the detected pair", wake.target == .init(hardware: wakeMAC, host: "192.168.1.20"))
wake.learn("02:00:00:00:00:03", host: nil)
check("wake: a different detected adapter clears a stale IP and port", wake.target == nil && wake.learnedPort == nil)

print(fails == 0 ? "ALL PASS (\(passes))" : "\(fails) FAIL, \(passes) pass")
if fails > 0 { exit(1) }
