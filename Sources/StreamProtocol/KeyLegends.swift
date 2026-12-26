import Foundation

// What stands on the caps of a keyboard a device draws itself (issue #403, the iPhone Duo's laptop pose). Its keys go to the
// Mac as keys, by their places, so the Mac's own layout types them; on a Mac with another layout than a US one a cap that said
// "q" would type "a" (French), or "й" (Russian). So a Mac whose layout differs says what each key types, and the device draws
// that. A Mac with a US layout says nothing: the device draws a US keyboard by itself, as for every Mac before this.
//
// Pure: Foundation only.
public struct KeyLegends: Codable, Hashable, Sendable {
    /// The keys that type a character, by USB HID usage, in the order both arrays have: A to Z, 1 to 0, - = [ ] \ and
    /// ; ' ` , . / (a US keyboard's names for their places).
    public static let order: [UInt16] = Array(0x04...0x27) + Array(0x2D...0x31) + Array(0x33...0x38)

    /// What each of `order` types on its own, and with shift. A dead key's accent stands for it; empty for a key that types
    /// nothing.
    public var bare: [String]
    public var shifted: [String]

    public init(bare: [String], shifted: [String]) { self.bare = bare; self.shifted = shifted }

    /// A US keyboard's, by usage.
    public static let us: [UInt16: (bare: String, shifted: String)] = {
        let bare = Array("abcdefghijklmnopqrstuvwxyz1234567890-=[]\\;'`,./")
        let shifted = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ!@#$%^&*()_+{}|:\"~<>?")
        return Dictionary(uniqueKeysWithValues: order.enumerated().map { ($0.element, (String(bare[$0.offset]), String(shifted[$0.offset]))) })
    }()

    /// A layout's legends from what it types with each key, or nil when they are a US keyboard's, or when it could not be
    /// read (`types` nil for more than a few keys).
    public static func read(_ types: (_ usage: UInt16, _ shift: Bool) -> String?) -> KeyLegends? {
        var legends = KeyLegends(bare: [], shifted: []), unread = 0
        for usage in order {
            let bare = legend(types(usage, false)), shifted = legend(types(usage, true))
            if bare == nil { unread += 1 }
            legends.bare.append(bare ?? "")
            legends.shifted.append(shifted ?? "")
        }
        guard unread <= 6 else { return nil }
        let same = order.enumerated().allSatisfy { legends.bare[$0.offset] == us[$0.element]?.bare && legends.shifted[$0.offset] == us[$0.element]?.shifted }
        return same ? nil : legends
    }

    /// The longest legend, in characters: what a cap 40 points wide holds.
    public static let longest = 2

    /// One key's text as it may stand on a cap: printable, `longest` characters at most; nil for nothing.
    public static func legend(_ text: String?) -> String? {
        guard let text, !text.isEmpty, text.count <= longest,
              text.unicodeScalars.allSatisfy({ $0.value > 0x20 && $0.value != 0x7F && !(0x80...0xA0).contains($0.value) }) else { return nil }
        return text
    }

    /// What the key `usage` types, by a Mac's word taken with care: nil for a key it does not have, or says nothing fit for a
    /// cap of (then the device draws the US one).
    public func pair(_ usage: UInt16) -> (bare: String, shifted: String)? {
        guard let i = Self.order.firstIndex(of: usage), bare.indices.contains(i), shifted.indices.contains(i),
              let one = Self.legend(bare[i]) else { return nil }
        return (one, Self.legend(shifted[i]) ?? one)
    }
}
