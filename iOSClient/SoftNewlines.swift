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
//     or Spotlight ⇧Return acts as Return, so nothing ever reaches back across it and a line that ran is never
//     typed or run a second time (the review's finding 2): the lines before the break stay as first typed.
//   - An edit that would change those lines (a capital, a full stop, a voice keyboard's polish of the whole
//     draft, and the end of every phrase Apple's dictation hears: it takes the phrase back whole and hands the
//     finished text over) is typed from where they end, so each line arrives once (`DictatedLines`, which says
//     what iOS sends; Noah, 2026-12-22: "repeated twice ABAB"). What it took back waits for the finished text
//     (`takenBackAt`), at most `DictatedLines.wait`: the Mac gets the difference as one edit.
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
//     one that never goes. A third-party voice keyboard gives an app no sign of its own (its "new line" and its
//     Return key are the same `insertText("\n")` from its document proxy), so this stays its rule.
//   - Text dictation hands over by its own call (`insertDictationResult`, which the input view has so that
//     dictation uses it: UITextInput.h; no key ever reaches it): every line break in it goes as ⇧Return at
//     once, a Return on its own too, however small or slow its pieces (`insertDictated`). A Return through
//     `insertText` is the keyboard's, even while dictation runs (its keyboard stays up and its Return looks
//     the same there), and goes by the rule above: where the two cannot be told apart, the Return sends.
//   - To a Mac that answers kind 56 (`asks`; DictatedBreaks.swift, the Mac's LineBreakField), each edit that
//     sends ⇧Return asks whether the field it went to takes it as a new line (a chat box of an app the Mac
//     knows). Yes, and nothing more final since: the fence goes back to where it was before that edit
//     (`answered`), and a correction across those line breaks goes as one guarded edit (`Action.guarded`),
//     which the Mac types only while that field still has the keyboard, and else drops, and the device then
//     forgets what it typed. Terminal, a password field, a spreadsheet, any app the Mac does not know, an
//     older Mac, or no answer: no correction crosses, as before.
//   - With the key row's shift latched, only "\n" and "\t" go as ⇧Return and ⇧Tab, as before
//     (`takesLatchedShift`, the review's finding 4).
// With it off, every edit does what it did before the switch existed, and nothing goes as kind 56.
//
// Pure: Foundation + TextComposition + StreamProtocol only, checked standalone in `Tests/checks/soft-newlines`.
// DEBUG builds keep the shape of what the text system sends (DictationRecord) for Settings to copy.

enum SoftNewlines {
    /// Device-local `UserDefaults` key. `-Sill.dictatedLineBreaks 1` turns it on for one run, `0` off.
    static let switchKey = "Sill.dictatedLineBreaks"
    /// Off unless turned on by this device's owner (per the 2026-11-18 rule).
    static let defaultOn = false

    /// How long a Return on its own from the text system waits (seconds) for a voice keyboard's next words.
    static let coalesceWindow: Double = 0.045

    enum Copy {
        static let title = String(localized: "Dictated Line Breaks")
        static let footnote = String(localized: "Line breaks in dictated text go to the Mac as Shift-Return, which starts a new line in most chat boxes instead of sending. Return on its own still sends. Not for Terminal or spreadsheets.")
    }

    enum Action: Equatable {
        case text(String)
        case backspaces(Int)
        case softNewline
        /// After the ⇧Return(s) of an edit, to a Mac that answers kind 56 (`Gate.asks`): ask whether the field
        /// they went to takes ⇧Return as a new line (`DictatedBreak.ask`).
        case ask(Int)
        /// A correction across dictated line breaks the Mac said went to a chat box (`DictatedBreak` with
        /// `field`): typed on the Mac only while that field has the keyboard, its line breaks as ⇧Return.
        case guarded(field: Int, backspaces: Int, text: String)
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
        /// The Mac answers kind 56 (`WindowList.dictatedBreaks` 1 or more), set at each edit as `enabled` is:
        /// each edit that sends ⇧Return asks it whether the field takes ⇧Return as a new line, and while it
        /// says yes, dictation's corrections may cross those line breaks (`answered`, `replace`).
        var asks = false
        /// The edits asked about and not yet answered: where the fence was before each and after it, in which
        /// of the composition's documents, and which field was open then.
        private var asked: [Int: Asked] = [:]
        private var lastAsk = 0
        /// The asks the Mac said yes to that could not open yet (a later edit, asked before this answer came,
        /// is still closed after them), by ask, with the field: each opens once what follows it has.
        private var yes: [Int: Int] = [:]
        /// Counts every Return or Tab that went as Return or Tab: an ask from before one opens nothing (what it made
        /// final is past the Mac's caret, even once the person's backspaces take the fence back to where it was).
        private var finals = 0
        /// The Mac's number for the field the open line breaks went to (`answered`), while the fence is back at
        /// `openedTo` in document `openGeneration`; nil when none is open.
        private(set) var openField: Int?
        private var openedTo: Int?
        private var openGeneration = 0
        /// The phrase dictation is writing, and what of it the Mac has for good.
        private var lines = DictatedLines()
        /// When dictation took its phrase back, while the Mac still has it (`TextComposition.behind`).
        private(set) var takenBackAt: Double?

        private struct Asked: Equatable {
            var generation: Int
            var finals: Int
            var before: Int
            var after: Int
            var openField: Int?
        }

        var hasPendingReturn: Bool { pendingReturnAt != nil }

        /// When what waits here goes by itself (`flushPendingAsHard`): a Return on its own, or what dictation took back.
        var due: Double? {
            pendingReturnAt.map { $0 + SoftNewlines.coalesceWindow } ?? takenBackAt.map { $0 + DictatedLines.wait }
        }

        /// Whether line breaks are open now: the Mac said they went to a chat box, and nothing since made what
        /// came before them final.
        func isOpen(_ composition: TextComposition) -> Bool {
            openField != nil && composition.generation == openGeneration && composition.fence == openedTo
        }

        /// What an edit that sent ⇧Return adds, to a Mac that answers kind 56: its ask, after its last ⇧Return.
        /// Only an edit that made more final (`before`, the fence before it) in the same document, with no
        /// Return or Tab of its own among its text: one with a Return or a Tab stays final, as it is.
        private mutating func asking(_ actions: [Action], before: Int, generation: Int,
                                     in composition: TextComposition) -> [Action] {
            guard enabled, asks, composition.generation == generation, composition.fence > before,
                  let last = actions.lastIndex(of: .softNewline) else { return actions }
            for case .text(let typed) in actions where TextInputRules.carriesReturnOrTab(typed) { return actions }
            lastAsk += 1
            // The field open as this edit began (the fence back at `openedTo`): its line breaks lie before it.
            let wasOpen = openField != nil && generation == openGeneration && before == openedTo
            asked[lastAsk] = Asked(generation: generation, finals: finals, before: before, after: composition.fence,
                                   openField: wasOpen ? openField : nil)
            var out = actions
            out.insert(.ask(lastAsk), at: last + 1)
            return out
        }

        /// The Mac's answer to an ask (`DictatedBreak.answer`): `field`, its number for a field where ⇧Return is
        /// a new line, or nil. With a field, and nothing made more final since, the fence goes back to where
        /// it was before that edit, so dictation may correct across its line breaks there; never across those
        /// another field took (a field open when it was asked that is not this one).
        mutating func answered(_ ask: Int, field: Int?, in composition: inout TextComposition) {
            guard let edit = asked[ask], let field, enabled, asks,
                  composition.generation == edit.generation, edit.finals == finals else {
                asked[ask] = nil
                return
            }
            yes[ask] = field
            // Each yes whose edit ends where the fence is now opens, back to where that edit began; then the one
            // before it, if the Mac said yes to it too.
            var opened = true
            while opened {
                opened = false
                for (id, f) in yes {
                    guard let e = asked[id] else { yes[id] = nil; continue }
                    guard e.generation == composition.generation, e.finals == finals else {
                        asked[id] = nil; yes[id] = nil; continue
                    }
                    if let open = e.openField, open != f { asked[id] = nil; yes[id] = nil; continue }
                    if isOpen(composition), let open = openField, open != f, e.after == openedTo {
                        asked[id] = nil; yes[id] = nil; continue
                    }
                    guard composition.reopen(at: e.after, to: e.before) else { continue }
                    asked[id] = nil; yes[id] = nil
                    openField = f
                    openedTo = e.before
                    openGeneration = e.generation
                    opened = true
                    break
                }
            }
        }

        /// `change` made to the composition, its line breaks as ⇧Return when `soft`, run through `asking`.
        private mutating func typing(_ soft: Bool, in composition: inout TextComposition,
                                    _ change: (inout TextComposition) -> [TextComposition.Output]) -> [Action] {
            let before = composition.fence, generation = composition.generation
            let actions = SoftNewlines.actions(for: change(&composition), soft: soft)
            for case .text(let typed) in actions where TextInputRules.carriesReturnOrTab(typed) { finals += 1 }
            return soft ? asking(actions, before: before, generation: generation, in: composition) : actions
        }

        /// The held Returns go, as ⇧Return (`soft`) or as Return, before whatever comes next.
        private mutating func release(soft: Bool, in composition: inout TextComposition) -> [Action] {
            guard pendingReturnAt != nil else { return [] }
            let pending = pendingReturns
            pendingReturnAt = nil
            pendingReturns = []
            // One by one, as they came: a "\r" and a "\n" held together stay two Returns.
            var out: [Action] = []
            for held in pending { out += typing(soft, in: &composition) { $0.insert(held) } }
            return out
        }

        /// An edit of text (`text`, typed or composed) comes while Returns are held: they become ⇧Return only
        /// if it came inside the window and is a voice keyboard's next words, else they go as Return.
        private mutating func settle(before text: String, at now: Double,
                                     in composition: inout TextComposition) -> [Action] {
            let caughtUp = catchUp(in: &composition)
            guard let armedAt = pendingReturnAt else { return caughtUp }
            let streamed = enabled && now - armedAt <= SoftNewlines.coalesceWindow && SoftNewlines.isStreamedFollowUp(text)
            return caughtUp + release(soft: streamed, in: &composition)
        }

        // MARK: A phrase dictation writes again (DictatedLines)

        /// Whether an edit goes by `DictatedLines`: it would change lines the Mac has for good, or it takes a phrase
        /// back with line breaks in it that are open (`isOpen`).
        private func rewrites(_ range: NSRange, with text: String, taken: Int?, in composition: TextComposition) -> Bool {
            guard composition.marked == nil else { return false }
            if let refusal = composition.refusal(range, with: text, taken: taken) { return refusal == .final }
            return isOpen(composition) && DictatedLines.isBlank(text) && range.location + range.length >= composition.length
                && TextInputRules.carriesReturnOrTab(composition.text(from: range.location))
        }

        /// `text` over `range`, on lines the Mac has for good: the document is as the text system writes it, and the
        /// Mac gets what follows those lines. A phrase taken back goes from the Mac with what replaces it.
        private mutating func rewrite(_ range: NSRange, with text: String, in composition: inout TextComposition,
                                      at now: Double) -> [Action] {
            let open = isOpen(composition)
            let (document, fence) = lines.rewriting(range, with: text, in: composition)
            // Every place kept of this document may have moved: an answer still to come opens nothing.
            asked = [:]
            yes = [:]
            composition.stand(document, fence: fence)
            if open { openedTo = fence }
            if lines.takenBack(in: composition) != nil {
                takenBackAt = now
                return []
            }
            return bringUpToDate(&composition)
        }

        /// What dictation took back goes from the Mac too: nothing came in its place.
        private mutating func catchUp(in composition: inout TextComposition) -> [Action] {
            guard takenBackAt != nil else { return [] }
            return bringUpToDate(&composition)
        }

        /// The Mac is brought to the document (`TextComposition.catchUp`): across line breaks still open as one guarded
        /// edit, which leaves them open; else as any edit.
        private mutating func bringUpToDate(_ composition: inout TextComposition) -> [Action] {
            takenBackAt = nil
            if isOpen(composition), let field = openField, let to = openedTo {
                let before = composition.afterFence
                var next = composition
                var backspaces = 0, typed = ""
                for output in next.catchUp() {
                    switch output {
                    case .backspaces(let n): backspaces += n
                    case .text(let t): typed += t
                    }
                }
                if TextInputRules.carriesReturnOrTab(String(before.suffix(backspaces))) {
                    composition = next
                    composition.reopen(at: composition.fence, to: to)
                    return [.guarded(field: field, backspaces: backspaces, text: typed)]
                }
            }
            return typing(true, in: &composition) { $0.catchUp() }
        }

        mutating func insert(_ text: String, into composition: inout TextComposition, at now: Double) -> [Action] {
            let handReturn = expectsHandReturn
            expectsHandReturn = false
            guard enabled else {
                let flushed = flushPendingAsHard(in: &composition)
                return flushed + typing(false, in: &composition) { $0.insert(text) }
            }
            if takenBackAt != nil, composition.selection == nil, DictatedLines.isBlank(text),
               let from = lines.takenBack(in: composition) {
                // The space iOS types before the finished text of the phrase it just took back.
                return rewrite(composition.toEnd(from: from), with: composition.text(from: from) + text, in: &composition, at: now)
            }
            defer { lines.typed(text, in: composition) }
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
                    return settled + typing(false, in: &composition) { $0.insert(text) }
                }
                pendingReturnAt = now
                pendingReturns = [text]
                return settled
            }
            // A Return on its own over a selection or a composition is the person's: it goes as Return.
            let soft = !SoftNewlines.isSingleNewline(effective)
            return settled + typing(soft, in: &composition) { $0.insert(text) }
        }

        /// Text dictation hands over by its own call (`insertDictationResult`, which no key ever reaches): every
        /// line break in it is a dictated one, a Return on its own too, at once, however small or slow its
        /// pieces. A Return held from the keyboard before it goes by its own rule first (`settle`).
        mutating func insertDictated(_ text: String, into composition: inout TextComposition, at now: Double) -> [Action] {
            guard enabled else { return insert(text, into: &composition, at: now) }
            expectsHandReturn = false
            defer { lines.ended() }
            if composition.marked == nil, composition.selection == nil, let from = lines.takenBack(in: composition) {
                // The finished text of the phrase dictation took back, or of one the Mac's caret was moved away from.
                let whole = composition.text(from: from) + text
                return rewrite(composition.toEnd(from: from), with: whole, in: &composition, at: now) + catchUp(in: &composition)
            }
            let settled = settle(before: text, at: now, in: &composition)
            return settled + typing(true, in: &composition) { $0.insert(text) }
        }

        /// A correction: any Return held goes as Return first (no voice keyboard's stream corrects), then the
        /// correction; where it would reach back across any line break sent, only what follows those lines
        /// (`rewrite`; with the switch off `TextComposition` refuses it whole).
        /// While line breaks are open (`isOpen`: the Mac said they went to a chat box), a correction that reaches
        /// back across them goes as one guarded edit (`Action.guarded`), which the Mac types only while that
        /// field has the keyboard, and they stay open; a correction after the last of them goes as any does.
        mutating func replace(_ range: NSRange, with text: String, taken: Int?,
                              in composition: inout TextComposition, at now: Double) -> [Action] {
            expectsHandReturn = false
            let flushed = flushPendingAsHard(in: &composition)
            if enabled, rewrites(range, with: text, taken: taken, in: composition) {
                return flushed + rewrite(range, with: text, in: &composition, at: now)
            }
            if enabled, composition.refusal(range, with: text, taken: taken) == nil {
                if range.location + range.length >= composition.length { lines.written(from: range.location, in: composition) } else { lines.ended() }
            }
            if enabled, asks, isOpen(composition), let field = openField, let to = openedTo,
               let closed = TextInputRules.endOfReturnOrTab(in: composition.sent), closed > to,
               composition.refusal(range, with: text, taken: taken) == nil,
               composition.changes(before: closed, range, with: text) {
                let out = composition.replace(range, with: text, taken: taken)
                composition.reopen(at: composition.fence, to: to)
                var backspaces = 0, typed = ""
                for output in out {
                    switch output {
                    case .backspaces(let n): backspaces += n
                    case .text(let t): typed += t
                    }
                }
                guard backspaces > 0 || !typed.isEmpty else { return flushed }
                return flushed + [.guarded(field: field, backspaces: backspaces, text: typed)]
            }
            return flushed + typing(enabled, in: &composition) { $0.replace(range, with: text, taken: taken) }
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
                lines.ended()
            }
            return prefix + SoftNewlines.actions(for: composition.setMarked(text, selected: selected), soft: false)
        }

        private func shouldSoftenMarked(in composition: TextComposition) -> Bool {
            enabled && !(composition.marked.map(SoftNewlines.isSingleNewline) ?? true)
        }

        mutating func unmark(in composition: inout TextComposition, at now: Double) -> [Action] {
            let flushed = composition.isComposing ? flushPendingAsHard(in: &composition) : []
            let soft = shouldSoftenMarked(in: composition)
            return flushed + typing(soft, in: &composition) { $0.unmark() }
        }

        /// The person's backspace: any Return held goes first, as Return, then the backspace, as with the
        /// switch off.
        mutating func deleteBackward(in composition: inout TextComposition) -> [Action] {
            expectsHandReturn = false
            let flushed = flushPendingAsHard(in: &composition)
            lines.ended()
            return flushed + SoftNewlines.actions(for: composition.deleteBackward(), soft: false)
        }

        mutating func commitComposition(in composition: inout TextComposition) -> [Action] {
            let flushed = flushPendingAsHard(in: &composition)
            let soft = shouldSoftenMarked(in: composition)
            return flushed + typing(soft, in: &composition) { $0.unmark() }
        }

        mutating func forget(in composition: inout TextComposition) -> [Action] {
            expectsHandReturn = false
            let flushed = flushPendingAsHard(in: &composition)
            let soft = shouldSoftenMarked(in: composition)
            let committed = SoftNewlines.actions(for: composition.unmark(), soft: soft)
            // Of a phrase still being dictated the finished text is to come: what the Mac has of it is not typed again.
            let phrase = enabled ? lines.phraseOnMac(in: composition) : nil
            _ = composition.forget()
            lines = DictatedLines(left: phrase, generation: composition.generation)
            return flushed + committed
        }

        /// Everything that waits here goes: what dictation took back, and a Return on its own as Return.
        mutating func flushPendingAsHard(in composition: inout TextComposition) -> [Action] {
            catchUp(in: &composition) + release(soft: false, in: &composition)
        }
    }
}
