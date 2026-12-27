import Foundation

/// Text a device supplies about itself (its name and model in ClientStats and in a PairRequest)
/// before it reaches a log line, the Mac's status, its menu or its Settings. A device is free to
/// send anything: newlines that forge log lines, bidirectional overrides that make "iPad" read as
/// something else, or a megabyte of name. Shared, so the host and the device clean it the same way.
public enum SafeText {
    /// The longest label kept, in characters (grapheme clusters).
    public static let labelLimit = 64

    /// `text` as a one-line label: whitespace of every kind (tabs, newlines, line and paragraph
    /// separators, no-break and ideographic spaces) becomes one space, other control and format
    /// characters are removed (the bidirectional overrides and isolates U+202A–202E and
    /// U+2066–2069 among them, and zero-width characters), runs of spaces collapse to one, the ends
    /// are trimmed, and at most `limit` characters are kept. An emoji made of joined parts stays whole (`EmojiJoins`: the
    /// one place a format character is kept). Empty when nothing printable was sent:
    /// the caller then shows something of its own (the device's address).
    public static func label(_ text: String, limit: Int = labelLimit) -> String {
        var scalars = String.UnicodeScalarView()
        var pendingSpace = false
        let all = Array(text.unicodeScalars)
        var joins = EmojiJoins()
        for (i, s) in all.enumerated() {
            if joins.keeps(all, at: i), !pendingSpace, !scalars.isEmpty {
                scalars.append(s)
                continue
            }
            if s.properties.isWhitespace || s.properties.generalCategory == .lineSeparator
                || s.properties.generalCategory == .paragraphSeparator {
                pendingSpace = !scalars.isEmpty
                continue
            }
            switch s.properties.generalCategory {
            case .control, .format, .surrogate, .privateUse, .unassigned:
                continue
            default:
                break
            }
            if pendingSpace { scalars.append(" "); pendingSpace = false }
            scalars.append(s)
        }
        var out = String(scalars)
        if out.count > limit {
            // By characters, so a letter and its combining marks or an emoji stay whole.
            out = String(out.prefix(limit))
            while out.last == " " { out.removeLast() }
        }
        return out
    }

    /// The invisible characters an emoji of several parts is made with, and only there: the zero-width joiner between two
    /// emoji (a woman, a joiner, a laptop: one technologist), at most `most` in one emoji as in the longest there are (a
    /// family of four), and the tags after a black flag that make it England's, Scotland's or Wales's. Anywhere else both
    /// are removed, so neither hides anything in a name.
    struct EmojiJoins {
        static let most = 3
        private static let flag: UInt32 = 0x1F3F4, joiner: UInt32 = 0x200D
        /// The three flags' tags: "gbeng", "gbsct", "gbwls", each letter in the tag block, and the tag that ends them.
        private static let flags: [[UInt32]] = ["gbeng", "gbsct", "gbwls"].map { $0.unicodeScalars.map { 0xE0000 + $0.value } + [0xE007F] }
        private var inRow = 0
        private var tagsUntil = 0

        /// Whether the scalar at `i` of `all` is one of them. Asked once for each, in order.
        mutating func keeps(_ all: [Unicode.Scalar], at i: Int) -> Bool {
            if i < tagsUntil { return true }
            let s = all[i]
            if s.value == Self.flag, let tags = Self.flags.first(where: { all[(i + 1)...].prefix($0.count).map(\.value) == $0 }) {
                // The flag itself is an ordinary character: the tags after it are kept.
                tagsUntil = i + 1 + tags.count
                return false
            }
            guard s.value == Self.joiner else {
                if !Self.part(s), !Self.modifies(s) { inRow = 0 }
                else if Self.part(s), i > 0, all[i - 1].value != Self.joiner { inRow = 0 }   // the next emoji begins
                return false
            }
            var before = i - 1
            while before >= 0, Self.modifies(all[before]) { before -= 1 }
            guard before >= 0, Self.part(all[before]), i + 1 < all.count, Self.part(all[i + 1]), inRow < Self.most else { return false }
            inRow += 1
            return true
        }

        /// An emoji by itself: not the digits, # and *, nor © and ®, which Unicode counts as emoji too, nor a skin tone.
        private static func part(_ s: Unicode.Scalar) -> Bool { s.value >= 0x203C && s.properties.isEmoji && !s.properties.isEmojiModifier }
        /// What an emoji may carry before a joiner: a skin tone, or the mark that asks for its picture (U+FE0F).
        private static func modifies(_ s: Unicode.Scalar) -> Bool { s.properties.isEmojiModifier || s.value == 0xFE0F }
    }
}
