import Foundation

/// The rules every name goes through, on both ends, as it is typed and as it arrives (docs/names-plan.md,
/// "NameRules"): the Mac's own name for Sill, a device's own name, the Mac's name for a device and a device's
/// name for a Mac. A name is a person's text and only ever displayed: no rule anywhere recognises a Mac or a
/// device by it. Pure (Foundation only): Tests/checks/names.
public enum NameRules {
    /// The longest name kept, in characters (grapheme clusters): SafeText's label limit.
    public static let limit = SafeText.labelLimit
    /// A Bonjour instance name is at most 63 bytes of UTF-8 (RFC 6763 §4.1.1, §7.2): the Mac's own name never
    /// passes it, so the network, kinds 2, 18 and 20 and the pairing link all carry one value.
    public static let bonjourBytes = 63
    /// The words a device's name is when nobody gave it one (iOS 16 and later hands every app these).
    public static let deviceWords = ["iPad", "iPhone", "iPod touch", "Apple Vision Pro"]

    /// One clean line: SafeText.label (whitespace to one space, control and format characters gone, the
    /// bidirectional overrides and isolates among them, ends trimmed, at most `limit` characters), then
    /// Unicode's canonical composition (NFC), so the same name typed two ways is one name. Empty when nothing
    /// printable is left.
    public static func clean(_ text: String) -> String {
        let label = SafeText.label(text)
        let composed = label.precomposedStringWithCanonicalMapping
        return composed.count > limit ? String(composed.prefix(limit)) : composed
    }

    /// The Mac's own name as it goes everywhere: `clean`, then cut by whole characters to `bonjourBytes` of
    /// UTF-8, so an emoji or an accented letter is never split. Empty when nothing printable is left.
    public static func macName(_ text: String) -> String {
        var name = clean(text)
        while name.utf8.count > bonjourBytes { name.removeLast() }
        while name.last == " " { name.removeLast() }
        return name
    }

    /// The name a side gave itself, or nil: a name empty after cleaning, or only a device's own word ("iPad",
    /// "iphone"), is none, and what stood before stands (the model description, as before names).
    public static func own(_ text: String?) -> String? {
        guard let text else { return nil }
        let name = clean(text)
        guard !name.isEmpty else { return nil }
        if deviceWords.contains(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) { return nil }
        return name
    }
}
