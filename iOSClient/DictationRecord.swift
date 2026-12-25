#if DEBUG
import Foundation

// DEBUG ONLY, the whole file: a Release build has none of it (Tests/checks/dictation-record holds that).
//
// Dictated Line Breaks' record of what the text system sends (`SoftNewlines`; Noah, 2026-12-15: Apple's
// dictation is untested, and how it sends "new line" decides how well this works). While the switch is on,
// each call the text system makes into the stream's input view, and what went to the Mac for it, is kept
// here by its SHAPE alone: the call, how many characters, how many line breaks and whether it was a Return on
// its own, the milliseconds since the call before, the input mode's language (the keyboard's, or
// "dictation"), whether iOS said it expects dictation (`UITextInputContext.isDictationInputExpected`), and
// what was sent. Never a character of the text. Settings › This ‹device› › Keys copies it ("Copy Dictation
// Record"), to paste into a mail.

enum DictationRecord {
    /// The most calls kept: the oldest go first.
    static let capacity = 600

    /// One call, by its shape.
    struct Entry: Equatable {
        /// The text system's call ("insertText", "insertDictationResult", "replace", …) or what went out.
        var call: String
        /// Characters handed over (grapheme clusters), 0 for none.
        var count: Int = 0
        /// Line breaks among them ("\n", "\r", "\r\n").
        var breaks: Int = 0
        /// The whole text was one Return on its own.
        var lone: Bool = false
        /// A range's length, for a replace or a selection; nil for none.
        var range: Int?
        /// Milliseconds since the call before, nil for the first.
        var ms: Int?
        /// The same call with no text, over the same range, made this many times in a row (the text system reads
        /// the field around the caret often): kept as one line.
        var repeats: Int = 1
        /// The input mode's primary language as the call came ("en-US", "dictation"), or "none".
        var mode: String = "none"
        /// `UITextInputContext.current().isDictationInputExpected` as the call came.
        var expected: Bool = false
    }

    /// The shape of `text`: its characters, its line breaks, and whether it is one Return on its own. Nothing
    /// else of it.
    static func shape(_ text: String) -> (count: Int, breaks: Int, lone: Bool) {
        let breaks = text.filter { $0 == "\n" || $0 == "\r" || $0 == "\r\n" }.count
        return (text.count, breaks, text.count == 1 && breaks == 1)
    }

    /// One line of the record: only numbers, the call's name and the input mode's language.
    static func line(_ e: Entry) -> String {
        var parts = [e.ms.map { "+\($0)ms" } ?? "start", e.call + (e.repeats > 1 ? " ×\(e.repeats)" : "")]
        if e.count > 0 || e.call.hasPrefix("insert") { parts.append("chars \(e.count)") }
        if e.breaks > 0 { parts.append(e.lone ? "return alone" : "breaks \(e.breaks)") }
        if let range = e.range { parts.append("range \(range)") }
        parts.append("mode \(e.mode)")
        if e.expected { parts.append("dictation expected") }
        return parts.joined(separator: " · ")
    }

    /// The record kept so far, oldest first.
    private(set) static var entries: [Entry] = []
    private static var lastAt: Double?

    /// Keeps one call's shape, at `now` (seconds of uptime).
    static func note(_ call: String, text: String? = nil, range: Int? = nil, mode: String?, expected: Bool, at now: Double) {
        if text == nil, let last = entries.last, last.call == call, last.range == range, last.count == 0 {
            entries[entries.count - 1].repeats += 1
            lastAt = now; return
        }
        var entry = Entry(call: call, range: range, mode: mode ?? "none", expected: expected)
        if let text {
            let s = shape(text)
            entry.count = s.count; entry.breaks = s.breaks; entry.lone = s.lone
        }
        entry.ms = lastAt.map { Int(((now - $0) * 1000).rounded()) }
        lastAt = now
        entries.append(entry)
        if entries.count > capacity { entries.removeFirst(entries.count - capacity) }
    }

    // MARK: A line that goes to the Mac twice (Noah, 2026-12-22: "repeated twice ABAB")

    /// The line being typed on the Mac, until its line break: of a line that ended only its length and a hash of
    /// this run are kept (its letters and digits, small), for `againWithin` seconds.
    private static var line = ""
    private static var ended: [(count: Int, hash: Int, at: Double)] = []
    /// A line with fewer letters and digits than this may well be said twice ("yes").
    static let shortestLine = 6
    static let againWithin = 60.0

    /// What went to the Mac at `now`: `erased` backspaces, then `text`. Whether a line ended in it that had gone
    /// before (a second time with the words before it, as "how are you" and then "hello there" again): its letters
    /// and digits, else nil.
    static func sent(_ text: String, erased: Int = 0, at now: Double) -> Int? {
        line.removeLast(min(max(erased, 0), line.count))
        var again: Int?
        for character in text {
            guard character == "\n" || character == "\r" || character == "\r\n" else { line.append(character); continue }
            let said = Array(line.lowercased().filter { $0.isLetter || $0.isNumber })
            line = ""
            ended.removeAll { now - $0.at > againWithin }
            guard said.count >= shortestLine else { continue }
            if let before = ended.first(where: { $0.count <= said.count && $0.hash == said.suffix($0.count).hashValue }) {
                again = before.count
            }
            ended.append((said.count, said[...].hashValue, now))
        }
        return again
    }

    /// Everything kept, as the text Settings copies: a header line, then a line a call.
    static func text(header: String) -> String {
        ([header] + entries.map(line)).joined(separator: "\n")
    }

    static func clear() {
        entries = []
        lastAt = nil
        line = ""
        ended = []
    }

    /// Settings' row and its words.
    enum Copy {
        static let button = "Copy Dictation Record"
        static func footnote(_ calls: Int) -> String {
            "Debug builds only. What the keyboard and dictation sent here, as counts and timings, never the words: \(calls) so far. Copy it, then paste it into a mail."
        }
    }
}
#endif
