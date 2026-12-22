import Foundation
import CryptoKit

/// Where the Mac's own Ethernet answers, in its Bonjour TXT record, `e` (Sill for Mac 0.7.1; Noah, 2026-12-22: "Sill should
/// prefer Ethernet by itself"). A Mac on Ethernet and Wi-Fi at once is one row on a device, and the name in it resolves to
/// both, so a device's dial took either: the Mac's radio as often as its cable. A Mac says `e` only while both are on one
/// network (EthernetOffer), and a device that reads it dials that address first (DiscoveryPolicy.firstDial).
///
/// Sealed for the devices paired with this Mac: the record goes to everyone on the network, and to everyone near by with
/// Direct Wireless on, so the address is encrypted and signed with the recognition key only they have, under the record's
/// own fresh tag (`r`, RecognitionTag: 6 random bytes at every registration, then their code) as its nonce. A stranger
/// learns that there is one, and cannot make one up. A device that cannot open it dials the row as it is listed.
///
/// Additive: a device from before reads `r`, `p` and `v` and skips it, a Mac from before says none.
///
/// Pure: Foundation and CryptoKit, checked in Tests/checks/mac-ethernet.
public enum EthernetTXT {
    /// The TXT key.
    public static let key = "e"
    static let label = "sill-ethernet-v1"

    /// Where the Ethernet answers: its address on the network, 4 or 16 bytes, by which a device tells whether it is on that
    /// network too; the home door's port; and its link-local IPv6 address, which is what is dialled when it has one: the kind
    /// nearly every session at home has run on (300 of 307 in one Mac's log), reached on that link alone, answered over it, and
    /// taken by no VPN.
    public struct Place: Hashable, Sendable {
        public var address: [UInt8]
        public var port: UInt16
        /// "fe80::" and the interface's own 8 bytes, as 16.
        public var link: [UInt8]?
        public init(address: [UInt8], port: UInt16, link: [UInt8]? = nil) { self.address = address; self.port = port; self.link = link }

        /// One a device could dial: an IPv4 or IPv6 address, never loopback's or link-local (which no network vouches for),
        /// and a port; the other address link-local or none. A test host's 127.0.0.1 only with `loopback`.
        public func usable(loopback: Bool = false) -> Bool {
            guard port > 0, link.map({ $0.count == 16 && Array($0.prefix(8)) == EthernetTXT.linkPrefix }) ?? true else { return false }
            if address.count == 4 {
                if address[0] == 127 { return loopback }
                return address[0] != 0 && address[0] < 224 && !(address[0] == 169 && address[1] == 254)
            }
            guard address.count == 16, address.contains(where: { $0 != 0 }), address[0] != 0xFF else { return false }
            if address.dropLast().allSatisfy({ $0 == 0 }) { return loopback && address[15] == 1 }
            return !(address[0] == 0xFE && address[1] & 0xC0 == 0x80)
        }
    }

    /// fe80::/64, where every link-local address of Apple's is.
    static let linkPrefix: [UInt8] = [0xFE, 0x80, 0, 0, 0, 0, 0, 0]

    /// The value of `e` beside the tag `r` of the same record, for `recognitionKey` (32 bytes): the port, the address and the
    /// link-local one's last 8 bytes, told apart by their length; nil for a tag that is none, or no address.
    public static func seal(_ place: Place, recognitionKey: Data, tag: String) -> String? {
        guard place.address.count == 4 || place.address.count == 16, let nonce = nonce(tag) else { return nil }
        let link = place.link.flatMap { $0.count == 16 && Array($0.prefix(8)) == linkPrefix ? Array($0.suffix(8)) : nil } ?? []
        guard let box = try? ChaChaPoly.seal(Data([UInt8(place.port >> 8), UInt8(place.port & 0xFF)] + place.address + link),
                                             using: sealingKey(recognitionKey), nonce: nonce) else { return nil }
        return Base64URL.encode(box.ciphertext + box.tag)
    }

    /// The place `value` says, when it was sealed with `recognitionKey` beside the tag `tag`; nil for anything else: none, a
    /// stranger's, another record's.
    public static func open(_ value: String?, recognitionKey: Data, tag: String?) -> Place? {
        guard let value, value.count <= 64, let tag, let nonce = nonce(tag), let bytes = Base64URL.decode(value),
              [22, 30, 34, 42].contains(bytes.count),
              let box = try? ChaChaPoly.SealedBox(nonce: nonce, ciphertext: bytes.dropLast(16), tag: bytes.suffix(16)),
              let plain = try? ChaChaPoly.open(box, using: sealingKey(recognitionKey)) else { return nil }
        let b = [UInt8](plain), long = b.count >= 18, rest = Array(b.dropFirst(long ? 18 : 6))
        return Place(address: Array(b[2..<(long ? 18 : 6)]), port: UInt16(b[0]) << 8 | UInt16(b[1]), link: rest.isEmpty ? nil : linkPrefix + rest)
    }

    /// The tag's 12 bytes: its 6 random ones make every registration's nonce another.
    private static func nonce(_ tag: String) -> ChaChaPoly.Nonce? {
        guard let bytes = Base64URL.decode(tag), bytes.count == 12 else { return nil }
        return try? ChaChaPoly.Nonce(data: bytes)
    }

    private static func sealingKey(_ recognitionKey: Data) -> SymmetricKey {
        SymmetricKey(data: Data(HMAC<SHA256>.authenticationCode(for: Data(label.utf8), using: SymmetricKey(data: recognitionKey))))
    }
}
