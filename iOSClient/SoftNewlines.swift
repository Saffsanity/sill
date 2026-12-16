import Foundation
#if canImport(StreamProtocol)
import StreamProtocol
#endif

// Dictated Line Breaks (`Sill.dictatedLineBreaks`, Settings › This iPad / This iPhone › Keys; #437, PR #440 by
// Wangnov, its review's findings fixed on top): a line break inside dictated text goes to the Mac as ⇧Return,
// which starts a new line in most chat boxes instead of sending, while a Return the person taps or presses
// still goes as Return and sends. Off unless turned on; never sent to the Mac.
//
// With it on:
//   - A line break inside a multi-character `insertText`, `unmarkText` or `replace` (dictation's "new line"
//     in a phrase, a voice keyboard's multi-line draft) goes out as `.softNewline` (⇧Return). It makes what
//     came before it final (`TextComposition.fence`) exactly as a Return does: in Terminal, a password field
//     or Spotlight ⇧Return acts as Return, so a correction that would reach back across it is refused and a
//     line that ran is never typed or run a second time (the review's finding 2). In a chat box the cost is
//     the one the switch off has today: such a correction (a capital, a full stop, a voice keyboard's polish
//     of the whole draft) is not sent, and the lines before the break stay as first typed.
//   - A Return the person presses on a hardware keyboard (`expectsHandReturn`, set as its press goes to the
//     text system) goes at once as Return.
//   - A Return on its own from the text system (the on-screen keyboard's, or a voice keyboard streaming
//     `insertText("line 1")`, `insertText("\n")`, `insertText("line 2")` token by token) waits at most
//     `coalesceWindow` (45 ms). It becomes ⇧Return only when the very next edit inside the window is text of
//     two characters or more (`isStreamedFollowUp`): a voice keyboard's next words. A single character (a
//     key tapped or pressed, however fast, however late the main thread handles it), a backspace, a
//     correction, a selection, a click, or nothing at all within the window: it goes as Return and sends
//     (the review's finding 1). More Returns on their own inside the window wait with it and go the same way.
//     Where the two cannot be told apart, the Return sends: a message split in two is the lesser harm than
//     one that never goes.
//   - With the key row's shift latched, only "\n" and "\t" go as ⇧Return and ⇧Tab, as before
//     (`takesLatchedShift`, the review's finding 4).
// With it off, every edit does what it did before the switch existed.
//
// Pure: Foundation + TextComposition + StreamProtocol only, checked standalone in `Tests/checks/soft-newlines`.

enum SoftNewlines {
    /// Device-local `UserDefaults` key. `-Sill.dictatedLineBreaks 1` turns it on for one run, `0` off.
    static let switchKey = "Sill.dictatedLineBreaks"
    /// Off unless turned on by this device's owner (per the 2026-11-18 rule).
    static let defaultOn = false

    /// How long a Return on its own from the text system waits (seconds) for a voice keyboard's next words.
    static let coalesceWindow: Double = 0.045

    enum Copy {
        static let title = "Dictated Line Breaks"
        static let footnote = "Line breaks in dictated text go to the Mac as Shift-Return, which starts a new line in most chat boxes instead of sending. Return on its own still sends. Not for Terminal or spreadsheets."
    }

    enum Action: Equatable {
        case text(String)
        case backspaces(Int)
        case softNewline
    }

    static func isEnabled(in defaults: UserDefaults = .standard) -> Bool {
        guard defaults.object(forKey: switchKey) != nil else { return defaultOn }
        return defaults.bool(forKey: switchKey)
    }

    /// A Return on its own: "\n", "\r" or "\r\n".
    static func isSingleNewline(_ text: String) -> Bool {
        text == "\n" || text == "\r" || text == "\r\n"
    }

    /// Whether the edit that follows a Return on its own inside `coalesceWindow` is a voice keyboard's next
    /// words, which make that Return a dictated line break: text of two characters or more. One character
    /// is a key (tapped, pressed, or composed by an input method), and the Return before it sends.
    static func isStreamedFollowUp(_ text: String) -> Bool {
        text.count >= 2
    }

    /// Whether a hardware key's press that goes to the text system is the person's own Return (Return, or
    /// the keypad's Enter), which then goes at once as Return.
    static func isReturnKey(_ usage: UInt16) -> Bool {
        usage == 0x28 || usage == 0x58
    }

    /// Which text from the text system goes to the Mac as ⇧Return or ⇧Tab while the key row's shift is
    /// latched: "\n" and "\t", as before the switch existed, on or off (a "\r" goes as text).
    static func takesLatchedShift(_ text: String) -> Bool {
        text == "\n" || text == "\t"
    }

    /// Expands `TextComposition.Output` into `Action`s. When `soft` is true, newly emitted ASCII line
    /// breaks ("\n", "\r", "\r\n") become `.softNewline` (`⇧Return`); literal U+2028 stays Unicode text.
    static func actions(for outputs: [TextComposition.Output], soft: Bool) -> [Action] {
        var result: [Action] = []
        for output in outputs {
            switch output {
            case .backspaces(let n):
                if n > 0 { result.append(.backspaces(n)) }
            case .text(let s):
                guard !s.isEmpty else { continue }
                guard soft else {
                    result.append(.text(s))
                    continue
                }
                var run = ""
                for ch in s {
                    if ch == "\n" || ch == "\r" || ch == "\r\n" {
                        if !run.isEmpty {
                            result.append(.text(run))
                            run = ""
                        }
                        result.append(.softNewline)
                    } else {
                        run.append(ch)
                    }
                }
                if !run.isEmpty {
                    result.append(.text(run))
                }
            }
        }
        return result
    }

    /// What the text system's edits send, with the switch on: a Return on its own held for at most
    /// `coalesceWindow`, and every line break among other text as ⇧Return. `TextComposition` keeps what was
    /// typed as it does with the switch off (its fence after every line break, soft or not).
    struct Gate: Equatable {
        var enabled: Bool = SoftNewlines.defaultOn
        /// When the Return on its own now held was handed over (the first, when several came in a row).
        private(set) var pendingReturnAt: Double?
        /// The Returns on their own held, each as the text system handed it over ("\n", "\r", "\r\n").
        private var pendingReturns: [String] = []
        /// A hardware Return's press went to the text system: the Return it hands over next is the
        /// person's, and goes at once. Any other edit ends it.
        var expectsHandReturn = false

        var hasPendingReturn: Bool { pendingReturnAt != nil }

        /// The held Returns go, as ⇧Return (`soft`) or as Return, before whatever comes next.
        private mutating func release(soft: Bool, in composition: inout TextComposition) -> [Action] {
            guard pendingReturnAt != nil else { return [] }
            let pending = pendingReturns
            pendingReturnAt = nil
            pendingReturns = []
            // One by one, as they came: a "\r" and a "\n" held together stay two Returns.
            return pending.flatMap { SoftNewlines.actions(for: composition.insert($0), soft: soft) }
        }

        /// An edit of text (`text`, typed or composed) comes while Returns are held: they become ⇧Return only
        /// if it came inside the window and is a voice keyboard's next words, else they go as Return.
        private mutating func settle(before text: String, at now: Double,
                                     in composition: inout TextComposition) -> [Action] {
            guard let armedAt = pendingReturnAt else { return [] }
            let streamed = enabled && now - armedAt <= SoftNewlines.coalesceWindow && SoftNewlines.isStreamedFollowUp(text)
            return release(soft: streamed, in: &composition)
        }

        mutating func insert(_ text: String, into composition: inout TextComposition, at now: Double) -> [Action] {
            let handReturn = expectsHandReturn
            expectsHandReturn = false
            guard enabled else {
                let flushed = flushPendingAsHard(in: &composition)
                return flushed + SoftNewlines.actions(for: composition.insert(text), soft: false)
            }
            let effective: String
            if composition.marked == nil, composition.selection == nil,
               !composition.retype.isEmpty, text.hasPrefix(composition.retype) {
                effective = String(text.dropFirst(composition.retype.count))
            } else {
                effective = text
            }
            let alone = SoftNewlines.isSingleNewline(effective) && !composition.isComposing && composition.selection == nil
            if alone, !handReturn, let armedAt = pendingReturnAt, now - armedAt <= SoftNewlines.coalesceWindow {
                // Another Return on its own inside the window (a voice keyboard's new paragraph, or two taps):
                // it waits with the first and goes the same way.
                pendingReturns.append(text)
                return []
            }
            let settled = settle(before: text, at: now, in: &composition)
            if alone {
                if handReturn {
                    return settled + SoftNewlines.actions(for: composition.insert(text), soft: false)
                }
                pendingReturnAt = now
                pendingReturns = [text]
                return settled
            }
            // A Return on its own over a selection or a composition is the person's: it goes as Return.
            let soft = !SoftNewlines.isSingleNewline(effective)
            return settled + SoftNewlines.actions(for: composition.insert(text), soft: soft)
        }

        /// A correction: any Return held goes as Return first (no voice keyboard's stream corrects), then the
        /// correction, refused by `TextComposition` where it would reach back across any line break sent.
        mutating func replace(_ range: NSRange, with text: String, taken: Int?,
                              in composition: inout TextComposition, at now: Double) -> [Action] {
            expectsHandReturn = false
            let flushed = flushPendingAsHard(in: &composition)
            let out = composition.replace(range, with: text, taken: taken)
            return flushed + SoftNewlines.actions(for: out, soft: enabled)
        }

        mutating func willSelect(in composition: inout TextComposition) -> [Action] {
            expectsHandReturn = false
            return flushPendingAsHard(in: &composition)
        }

        mutating func setMarked(_ text: String?, selected: NSRange,
                                in composition: inout TextComposition, at now: Double) -> [Action] {
            var prefix: [Action] = []
            if let text, !text.isEmpty {
                expectsHandReturn = false
                prefix = settle(before: text, at: now, in: &composition)
            }
            return prefix + SoftNewlines.actions(for: composition.setMarked(text, selected: selected), soft: false)
        }

        private func shouldSoftenMarked(in composition: TextComposition) -> Bool {
            enabled && !(composition.marked.map(SoftNewlines.isSingleNewline) ?? true)
        }

        mutating func unmark(in composition: inout TextComposition, at now: Double) -> [Action] {
            let flushed = composition.isComposing ? flushPendingAsHard(in: &composition) : []
            let soft = shouldSoftenMarked(in: composition)
            return flushed + SoftNewlines.actions(for: composition.unmark(), soft: soft)
        }

        /// The person's backspace: any Return held goes first, as Return, then the backspace, as with the
        /// switch off.
        mutating func deleteBackward(in composition: inout TextComposition) -> [Action] {
            expectsHandReturn = false
            let flushed = flushPendingAsHard(in: &composition)
            return flushed + SoftNewlines.actions(for: composition.deleteBackward(), soft: false)
        }

        mutating func commitComposition(in composition: inout TextComposition) -> [Action] {
            let flushed = flushPendingAsHard(in: &composition)
            let soft = shouldSoftenMarked(in: composition)
            return flushed + SoftNewlines.actions(for: composition.unmark(), soft: soft)
        }

        mutating func forget(in composition: inout TextComposition) -> [Action] {
            expectsHandReturn = false
            let flushed = flushPendingAsHard(in: &composition)
            let soft = shouldSoftenMarked(in: composition)
            let committed = SoftNewlines.actions(for: composition.unmark(), soft: soft)
            _ = composition.forget()
            return flushed + committed
        }

        mutating func flushPendingAsHard(in composition: inout TextComposition) -> [Action] {
            release(soft: false, in: &composition)
        }
    }
}
