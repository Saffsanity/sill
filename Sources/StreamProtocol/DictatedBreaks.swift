import Foundation

// Dictated Line Breaks across a chat box's lines (kind 56, both ways; the device's switch is
// `SoftNewlines`, iOSClient). The rules of HostSettings.swift apply: JSON only, no enums of its own on
// the wire, every field optional, none ever renamed or retyped.
//
// Pure: Foundation and Input.swift only, so it is checked on its own with swiftc.

/// Kind 56, both ways. A device sends it only to a host whose window list says `dictatedBreaks` 1 or more
/// (`WindowList.dictatedBreaks`); a host sends it only in answer to one. A host from before maps kind 56 to
/// `.unknown` and skips it, and is never sent it.
///
/// Device → host, after the ⇧Return of a dictated line break went as kind 8 (an ask):
/// `{"ask":7}`: "say whether the field that ⇧Return went to takes it as a new line".
/// Host → device, its answer: `{"answer":7,"field":3}` (a new line there: a chat box, by `LineBreakField` on
/// the Mac, the Mac's own number for that field) or `{"answer":7}` (anything else, or not known).
/// Device → host, a correction that reaches back across such a line break (a guarded edit):
/// `{"field":3,"backspaces":12,"text":"Hello.\nWorld"}`: "only while field 3 still has the keyboard and still
/// takes ⇧Return as a new line: these backspaces, then this text, its line breaks as ⇧Return". Else the host
/// types none of it and answers `{"dropped":3}`, and the device forgets what it typed.
/// Nothing of the field's own text, its app's name or its kind ever goes to the device: only the number.
public struct DictatedBreak: Codable, Equatable, Sendable {
    /// What a host takes (`WindowList.dictatedBreaks`): 1, the ask, its answer and the guarded edit.
    public static let generation = 1
    /// The most backspaces or characters a guarded edit carries; a longer one is refused whole.
    public static let maxEdit = 4_000

    /// Device → host: the number of the dictated line break the device just sent.
    public var ask: Int?
    /// Host → device: the ask this answers.
    public var answer: Int?
    /// Host → device with `answer`: the field the break went to takes ⇧Return as a new line, and this is
    /// the Mac's number for it (left out otherwise). Device → host with `backspaces` and `text`: the field
    /// the guarded edit is for.
    public var field: Int?
    /// Device → host: a guarded edit's backspaces, sent first.
    public var backspaces: Int?
    /// Device → host: a guarded edit's text, after its backspaces; its line breaks go as ⇧Return.
    public var text: String?
    /// Host → device: a guarded edit for this field went nowhere.
    public var dropped: Int?

    public init(ask: Int? = nil, answer: Int? = nil, field: Int? = nil, backspaces: Int? = nil, text: String? = nil,
                dropped: Int? = nil) {
        self.ask = ask; self.answer = answer; self.field = field
        self.backspaces = backspaces; self.text = text; self.dropped = dropped
    }

    /// Whether this is a guarded edit (device → host) the host may type: a field, backspaces or text, and
    /// no more than `maxEdit` of either.
    public var isEdit: Bool {
        guard field != nil, ask == nil, answer == nil, dropped == nil else { return false }
        let count = backspaces ?? 0, length = text?.count ?? 0
        return count >= 0 && count <= Self.maxEdit && length <= Self.maxEdit && (count > 0 || length > 0)
    }

    /// ⇧Return as a keyboard sends it: shift's own key down, Return down and up carrying shift, shift up
    /// (the device's `KeyChord.press(0x28, with: .shift)`, which its check compares with this).
    public static let shiftReturn: [InputEvent] = [
        .key(hidUsage: 0xE1, down: true, modifiers: 1 << 17),
        .key(hidUsage: 0x28, down: true, modifiers: 1 << 17),
        .key(hidUsage: 0x28, down: false, modifiers: 1 << 17),
        .key(hidUsage: 0xE1, down: false, modifiers: 0),
    ]

    /// What a guarded edit types on the Mac, in order: its backspaces, then its text, every line break in it
    /// ("\n", "\r", "\r\n") as ⇧Return and the rest as text. Empty for anything but an edit.
    public var events: [InputEvent] {
        guard isEdit else { return [] }
        var out: [InputEvent] = Array(repeating: .text("\u{8}"), count: backspaces ?? 0)
        var run = ""
        for character in text ?? "" {
            if character == "\n" || character == "\r" || character == "\r\n" {
                if !run.isEmpty { out.append(.text(run)); run = "" }
                out += Self.shiftReturn
            } else {
                run.append(character)
            }
        }
        if !run.isEmpty { out.append(.text(run)) }
        return out
    }
}
