import StreamProtocol

/// Why a device is told that the cursor stands in a text field, or that it does not: what the look that settled it read of
/// macOS (TextFocusLook), for Sill's log alone. On 2026-12-26 the log held 151 "none" and why for no one of them
/// (docs/steps/2026-12-26-log-lines.md). A role, whether it takes text and what macOS answered: never a field's text, a
/// title, an app's name, or that a field is a password's. Pure; `Tests/checks/log-lines`.
struct TextFocusWhy: Equatable, Sendable {
    /// Why no app was asked.
    enum NotAsked: Equatable, Sendable {
        case locked, noPermission, noAppInFront, anotherInFront, unknownApp, nothingStreams
        /// Sill is in front, or a window of its own has the keyboard (OwnApp.asksFocus).
        case sillItself
    }

    /// Why Sill stopped looking.
    enum Stopped: Equatable, Sendable {
        case nothingStreams, lockedPicture, locked, nobodyAsks, testHost
    }

    enum Reason: Equatable, Sendable {
        /// What has the keyboard, and whether it takes text.
        case element(role: String?, valueSettable: Bool, takesText: Bool)
        /// Nothing named. `answer`: macOS's own (an AXError); `appNamedOne`: the app in front named something, and macOS as a
        /// whole, which is asked for the Desktop, did not.
        case unnamed(answer: Int32?, appNamedOne: Bool)
        /// A terminal in front: what is typed goes to its shell, whatever it says. The role it names, if any.
        case terminal(role: String?)
        /// The app names nothing, and the last tap in it was on its text.
        case assumed
        case notAsked(NotAsked)
        case stopped(Stopped)
    }

    /// How a tap was known to be in the field.
    enum Tap: Equatable, Sendable {
        case onIt, textCursor, inFrame
    }

    var reason: Reason
    var tap: Tap?
    /// How long it had been so when it was said, in seconds; nil where nothing was waited for.
    var settled: Double?
    /// Looks since the last word that the app did not answer in time.
    var unanswered = 0

    /// What `look` says, `assumed` as TextFocusPolicy.state takes it; nil for a look with no answer, which says nothing.
    init?(_ look: TextFocusLook, assumed: Bool, tapped: Bool = false, settled: Double? = nil, unanswered: Int = 0) {
        if let why = look.notAsked {
            reason = .notAsked(why)
        } else {
            switch look.focus {
            case .noAnswer: return nil
            case .unnamed: reason = look.terminal ? .terminal(role: nil) : assumed ? .assumed : .unnamed(answer: look.answer, appNamedOne: look.appNamedOne)
            case .element(let e):
                let takes = TextFocusPolicy.state(look, assumed: false)?.editable == true
                reason = look.terminal && e.role == "AXTextArea" ? .terminal(role: e.role)
                    : .element(role: e.role, valueSettable: e.valueSettable, takesText: takes)
            }
        }
        if tapped { tap = look.under == .field ? .onIt : look.textCursor ? .textCursor : .inFrame }
        self.settled = settled
        self.unanswered = unanswered
    }

    init(stopped: Stopped) { reason = .stopped(stopped) }

    /// A role as the log says it. It is the app's own word, so one that is not made as macOS's are is not repeated.
    static func said(_ role: String?) -> String {
        guard let role, !role.isEmpty else { return "no role" }
        guard role.hasPrefix("AX"), role.count <= 40, !role.contains("Secure"), role.unicodeScalars.allSatisfy({ ("a"..."z").contains($0) || ("A"..."Z").contains($0) }) else { return "a role of the app's own" }
        return role
    }

    /// macOS's answers, as its headers name them (AXError).
    private static func said(answer: Int32?) -> String {
        switch answer {
        case nil: return "macOS was not asked"
        case 0: return "macOS named something else"
        case -25212: return "macOS answered no value, -25212"
        case -25211: return "macOS answered Accessibility is off for it, -25211"
        case -25205: return "macOS answered not supported, -25205"
        case -25202: return "macOS answered it is gone, -25202"
        case let other?: return "macOS answered \(other)"
        }
    }

    var words: String {
        var out: String
        switch reason {
        case .element(let role, let settable, let takes):
            out = "what has the keyboard takes \(takes ? "text" : "no text") (\(Self.said(role)), its value \(settable ? "can" : "can't") be set)"
        case .unnamed(let answer, let appNamedOne):
            out = (appNamedOne ? "macOS names nothing that has the keyboard, though the app in front does" : "the app in front names nothing that has the keyboard")
                + " (\(Self.said(answer: answer)))"
        case .terminal(let role): out = "a terminal is in front (\(role.map { Self.said($0) } ?? "it names nothing that has the keyboard"))"
        case .assumed: out = "the app in front names nothing that has the keyboard, and the last tap in it was on text"
        case .notAsked(.locked): out = "this Mac is locked"
        case .notAsked(.noPermission): out = "Accessibility is not allowed"
        case .notAsked(.noAppInFront): out = "no app is in front"
        case .notAsked(.anotherInFront): out = "the app that streams is not in front"
        case .notAsked(.unknownApp): out = "Sill does not know whose window streams"
        case .notAsked(.sillItself): out = "Sill itself has the keyboard"
        case .notAsked(.nothingStreams), .stopped(.nothingStreams): out = "nothing streams"
        case .stopped(.lockedPicture): out = "a locked Mac's still streams"
        case .stopped(.locked): out = "this Mac is locked"
        case .stopped(.nobodyAsks): out = "no device asks any more"
        case .stopped(.testHost): out = "a test host looks at no field of this Mac's"
        }
        switch tap {
        case .onIt: out += "; the tap is on it"
        case .textCursor: out += "; the Mac shows its text cursor at the tap"
        case .inFrame: out += "; the tap is inside its frame"
        case nil: break
        }
        if let settled { out += "; so for \(Int((settled * 1000).rounded())) ms" }
        if unanswered > 0 { out += "; \(unanswered) look\(unanswered == 1 ? "" : "s") before it had no answer in time" }
        return out
    }
}

/// The log's lines of what the devices are told, at most so many a minute. A value; `Tests/checks/log-lines`.
struct TextFocusLines {
    static let most = 60
    private var budget = LineBudget(most: most)
    /// The last word said that the cursor stands in a field, or in none; nil where the log is to begin anew (`withheld`).
    private var inField: Bool?

    /// `why`: the reason's words; `joined`: told to one device as it begins to ask, as last found.
    /// A field after a word that already says one has no line: the log has it, and that a second word went out is not for it.
    mutating func told(_ focus: TextFocus, why: String?, joined: Bool = false, at now: Double) -> [String] {
        let again = focus.editable && inField == true && focus.tap != true && !joined
        inField = focus.editable
        guard !again, let left = budget.take(at: now) else { return [] }
        let word = focus.tap == true ? "a tap in a text field" : focus.editable ? "editable" : "none"
        let reason = joined ? "a device begins to ask; " + (why.map { "last found: \($0)" } ?? "nothing is found yet") : why
        return (left > 0 ? ["Text focus: \(left) words before this one not written (at most \(Self.most) a minute are)."] : [])
            + ["Text focus: \(word)" + (reason.map { ": \($0)" } ?? "")]
    }

    /// Nothing is told while the Mac is locked: the first word after it has its line, whatever the last one was.
    mutating func withheld() { inField = nil }
}
