import Foundation

// Dictated Line Breaks (`SoftNewlines`): each dictated line arrives once (Noah, 2026-12-22, on his iPhone Duo:
// "Message lines show up twice? New lines worked without sending but repeated twice ABAB").
//
// How iOS dictates into a view, as iOS 27.1's own UIKit does it (UIDictationController in the simulator runtime's
// UIKitCore, read, not run; docs/steps/2026-12-22-typing-bugs.md). A keyboard in a process of its own has the app
// make the same calls (UIKBRTIPartner):
//   1. a phrase's first partial result: `insertText(partial)`;
//   2. each later one: `replace(the whole partial before, with: the whole new partial)`, the range counted back
//      from the caret. Where the partial before is not found there, iOS cancels the dictation;
//   3. the phrase finished (a pause in speaking, the microphone's button, a key): `replace(the whole last partial,
//      with: "")`, `insertText(" ")` where a space belongs before it, and in the same turn
//      `insertDictationResult(the whole finished text)`.
//
// A line break in the phrase ("new line") goes to the Mac as ⇧Return, and what came before it is final there
// (`TextComposition.fence`): Terminal ran it. So 3's removal was refused, as any correction across the fence is,
// and the finished text was typed after what it was to replace: every line twice. A revised first line (2) was
// refused as well, and the text system, which looked for that partial next and did not find it, stopped listening.
//
// The rule now. The text system's document is always as the text system writes it. The lines the Mac has for good
// stay there as they were first typed. And of a text the text system writes in their place, only what follows them
// is typed: `rest` finds where that begins. What dictation took back (3) waits for the finished text
// (`TextComposition.behind`), so the Mac gets one edit, and none at all where nothing changed. The same rule reads
// the finished text of a phrase that the Mac's caret was moved away from meanwhile (a click on Send, say:
// `init(left:)`): what the Mac was typed of it is not typed again at the new caret.
//
// Pure: Foundation and TextComposition only, checked in `Tests/checks/dictated-lines` against a model of 1 to 3.

struct DictatedLines: Equatable {
    /// The longest what dictation took back waits for what replaces it (seconds), which iOS sends in the same turn;
    /// then it goes from the Mac by itself (a phrase deleted by voice, say).
    static let wait: Double = 0.25

    /// The document (`TextComposition.generation`) the places below are in.
    private var generation = 0
    /// Lines the Mac has for good that the document, from `began` to `upTo`, does not have all of: the text system
    /// took them back, or wrote words where a line break had gone. Empty while the document says itself what the
    /// Mac has.
    private var onMac = ""
    private var began = 0
    private var upTo = 0
    /// Where the phrase dictation is writing begins, nil when none is known to be.
    private var phrase: Int?
    /// Where the phrase it took back began, until the finished text comes or anything else is typed.
    private var takenBack: Int?

    init() {}

    /// A new document (`TextComposition.forget`: the Mac's caret moved, or may have) while the Mac had `phrase` of a
    /// phrase whose finished text is still to come.
    init(left phrase: String?, generation: Int) {
        self.generation = generation
        guard let phrase, !phrase.isEmpty else { return }
        onMac = phrase
        takenBack = 0
    }

    // MARK: What the text system does

    /// `text` was typed at the end of the document: a phrase's first partial result, when it is more than the one
    /// character a key types. No finished text is waited for any more.
    mutating func typed(_ text: String, in composition: TextComposition) {
        follow(composition)
        takenBack = nil
        phrase = text.count >= 2 ? max(composition.sent.utf16.count - text.utf16.count, 0) : nil
    }

    /// The document from `start` to its end written again: a phrase's next partial result.
    mutating func written(from start: Int, in composition: TextComposition) {
        follow(composition)
        takenBack = nil
        phrase = start
    }

    /// Anything else (a backspace, an input method, the finished text): no phrase is being dictated.
    mutating func ended() {
        takenBack = nil
        phrase = nil
    }

    /// Where the phrase dictation took back began, while its finished text is still to come.
    func takenBack(in composition: TextComposition) -> Int? {
        guard generation == composition.generation, let takenBack, takenBack <= composition.length else { return nil }
        return takenBack
    }

    /// What the Mac has of the phrase being dictated, or taken back; nil when none is.
    func phraseOnMac(in composition: TextComposition) -> String? {
        guard generation == composition.generation, let start = phrase ?? takenBack else { return nil }
        let units = Array(composition.sent.utf16)
        guard start <= units.count, upTo <= units.count else { return nil }
        return macText(from: start, to: units.count, of: units)
    }

    /// The text system writes `text` over `range`, on lines the Mac has for good or taking a phrase back: the
    /// document it wants, and how much of that, from its start, stands for what the Mac has for good: its fence.
    mutating func rewriting(_ range: NSRange, with text: String, in composition: TextComposition) -> (document: String, fence: Int) {
        follow(composition)
        let units = Array(composition.sent.utf16), fence = composition.fence
        let from = min(max(range.location, 0), units.count)
        let to = min(max(range.location + range.length, from), units.count)
        let document = Self.string(units[..<from]) + text + Self.string(units[to...])
        let added = text.utf16.count - (to - from)
        let takesBack = Self.isBlank(text) && to == units.count
        takenBack = takesBack ? from : nil
        phrase = takesBack || to < units.count ? nil : from
        guard to >= fence else {
            // All of it on lines that are final: the document changes, the Mac does not.
            if to <= began { began += added; upTo += added } else if from < upTo { (onMac, began, upTo) = ("", 0, 0) }
            return (document, fence + added)
        }
        guard from <= fence else { return (document, fence) }
        let lines = macText(from: from, to: fence, of: units)
        let cut = Self.rest(of: text, after: lines)
        let stands = Self.string(Array(text.utf16)[..<cut])
        let whole = Self.breaks(in: stands) >= Self.breaks(in: lines) && (Self.isBlank(lines) || !Self.isBlank(stands))
        (onMac, began, upTo) = whole ? ("", 0, 0) : (lines, from, from + cut)
        return (document, from + cut)
    }

    /// What the Mac has where the document goes from `start` to `end`: the document's own text, but for the part that
    /// stands for `onMac`.
    private func macText(from start: Int, to end: Int, of units: [UInt16]) -> String {
        if onMac.isEmpty || (start > began && start >= upTo) || end < upTo { return Self.string(units[start..<max(start, end)]) }
        if start <= began { return Self.string(units[start..<began]) + onMac + Self.string(units[upTo..<max(upTo, end)]) }
        let gone = Self.rest(of: onMac, after: Self.string(units[began..<start]))
        return Self.string(Array(onMac.utf16)[gone...]) + Self.string(units[upTo..<max(upTo, end)])
    }

    /// Another document than the places here are in, or one cut back into them (the person's backspaces): nothing is
    /// known but what the document says.
    private mutating func follow(_ composition: TextComposition) {
        if generation != composition.generation {
            self = DictatedLines()
            generation = composition.generation
        } else if upTo > composition.fence {
            (onMac, began, upTo) = ("", 0, 0)
        }
    }

    // MARK: What is still to be typed

    /// A letter, a digit or a line break of a text, as `rest` compares them: capitals, spaces and punctuation aside.
    private struct Mark {
        var key: String
        /// How much it counts: a letter 1, a letter that is a word of its own (Chinese, Japanese, Thai) 3, a line
        /// break 7, as much as the words "new line".
        var weight: Int
        /// Whether a word begins with it: only there may the text be cut.
        var startsWord: Bool
        var isBreak: Bool
        /// Its place in the text (UTF-16).
        var start: Int
        var end: Int
    }

    /// Where in `text` (UTF-16) what is still to be typed begins, when the Mac has `lines` for good. `text` says the
    /// same again, revised: a capital, a full stop, a word heard better, "new line" as words after all. It is cut
    /// where its beginning is most like `lines`: what they share counts for a cut, what the beginning has beside
    /// that counts against it, and nothing at all shared cuts nothing off. After a word, the punctuation that
    /// ends it goes with it, and the spaces after it where `lines` end in one.
    static func rest(of text: String, after lines: String) -> Int {
        let a = marks(lines), b = marks(text)
        var same = 0
        while same < a.count, same < b.count, a[same].key == b[same].key { same += 1 }
        // Of what differs: the most of `lines` found, in its order, in the first j marks of the text, for every j.
        var found = [Int](repeating: 0, count: b.count - same + 1)
        for mark in a[same...] {
            var corner = 0
            for j in found.indices.dropFirst() {
                let above = found[j]
                let match = b[same + j - 1].key == mark.key ? corner + mark.weight : 0
                found[j] = max(above, found[j - 1], match)
                corner = above
            }
        }
        var cut = 0, best = 0, read = 0, shared = 0
        for j in b.indices {
            read += b[j].weight
            if j < same { shared += b[j].weight }
            guard j + 1 == b.count || b[j + 1].startsWord else { continue }
            let likeness = 2 * (shared + (j < same ? 0 : found[j + 1 - same])) - read
            if likeness > best { (best, cut) = (likeness, j + 1) }
        }
        guard cut > 0 else { return 0 }
        let last = b[cut - 1], next = cut < b.count ? b[cut].start : text.utf16.count
        if last.isBreak { return last.end }
        // The spaces after it are the Mac's too only where `lines` end in one, or in a line break.
        let spaced = lines.last?.isWhitespace ?? false
        var at = last.end, spaces = false
        for character in Self.string(Array(text.utf16)[last.end..<next]) {
            if character.isWhitespace, spaced { spaces = true } else if spaces || character.isWhitespace { break }
            at += character.utf16.count
        }
        return at
    }

    private static func marks(_ text: String) -> [Mark] {
        var out: [Mark] = [], at = 0, inWord = false
        for character in text {
            let start = at
            at += character.utf16.count
            if isBreak(character) {
                out.append(Mark(key: "\n", weight: 7, startsWord: true, isBreak: true, start: start, end: at))
                inWord = false
            } else if character == "'" || character == "’" {
                continue                    // inside a word (don't) it does not end it
            } else if character.isWhitespace || character.isPunctuation {
                inWord = false
            } else {
                let alone = isWordAlone(character)
                out.append(Mark(key: character.lowercased(), weight: alone ? 3 : 1, startsWord: alone || !inWord,
                                isBreak: false, start: start, end: at))
                inWord = !alone
            }
        }
        return out
    }

    /// A line break as the Mac is sent one, or a Tab: what makes the text before it final (`TextInputRules`).
    private static func isBreak(_ character: Character) -> Bool {
        character == "\n" || character == "\r" || character == "\r\n" || character == "\t"
    }

    /// A letter of a script written without spaces between its words: Thai, Lao, Burmese, Khmer, Chinese, Japanese.
    private static func isWordAlone(_ character: Character) -> Bool {
        guard let scalar = character.unicodeScalars.first?.value else { return false }
        switch scalar {
        case 0x0E00...0x0EFF, 0x1000...0x109F, 0x1780...0x17FF, 0x3040...0x30FF, 0x3400...0x9FFF, 0xF900...0xFAFF,
             0x20000...0x3FFFF: return true
        default: return false
        }
    }

    private static func breaks(in text: String) -> Int { text.reduce(0) { $0 + (isBreak($1) ? 1 : 0) } }

    /// Nothing but spaces, or nothing at all: what a phrase taken back leaves, with the space iOS types before the
    /// finished text.
    static func isBlank(_ text: String) -> Bool { text.allSatisfy { $0.isWhitespace && !isBreak($0) } }

    private static func string(_ units: some Collection<UInt16>) -> String { String(decoding: units, as: UTF16.self) }
}
