import Foundation

/// What an AI agent may do on this Mac through Sill, and what it is told when it may not (docs/mcp-plan.md §5, issue
/// #479). The model is never the guard: words on the screen can be written to steer it. So every rule is Sill's, asked
/// before each step and again right before each event, and anything not known counts as no.
///
/// - An agent is not a paired device: a locked Mac, another user's session and a dark screen (Darken this Mac's
///   screen) refuse it everything, the lock screen's password included.
/// - A person at the Mac says yes first, once a connection: Allow, or Look Only. No answer is a no.
/// - Sill itself, the Passwords app and Keychain Access, a password field, and macOS's own security questions are out
///   of reach whatever the person allowed.
/// - One agent at a time, at a bounded pace, and a stop holds for the rest of the connection.
///
/// Not here, because Noah's answers decide it (docs/mcp-plan.md §9): Always Allow, which apps ask first, what a touch
/// of the person's does, the agent's own desktop, and coming in over SSH.
/// Pure: Foundation only, checked with swiftc (Tests/checks/agent-rules).
enum AgentPolicy {
    // MARK: What is so now

    /// This Mac, read right before it is used.
    struct Conditions: Equatable, Sendable {
        /// Let AI agents use this Mac.
        var switchOn: Bool
        /// This user's session is on the screen and unlocked, by SessionLock's gate (anything unknown is locked).
        var unlocked: Bool
        /// Sill keeps this Mac's screen dark now.
        var dark: Bool
        static let nothingAllowed = Conditions(switchOn: false, unlocked: false, dark: true)
    }

    /// The person's answer to "may this agent use this Mac?".
    enum Consent: String, Equatable, Sendable { case notAsked, allowed, lookOnly, declined }

    /// Where a step would land, as macOS says right before it: the app that would get the click or the keys, or whose
    /// window would be seen.
    struct Target: Equatable, Sendable {
        /// Its bundle identifier; nil when macOS gives none.
        var app: String?
        /// It is this very process.
        var isSill = false
        /// The field with the keyboard is a password field.
        var passwordField = false
        /// macOS says some app has secure input on.
        var secureInput = false
    }

    // MARK: Refusals

    enum Refusal: String, CaseIterable, Codable, Sendable {
        case off, notSill, busy, starting
        case locked, dark
        case declined, noAnswer, askedLately, lookOnly, stopped
        case sill, passwords, passwordField, securityQuestion, unknownPlace
        case tooFast, badCall, gaveUp, notRunning, noReply

        /// What the model reads, and may pass on to the person.
        var sentence: String {
            switch self {
            case .off: "Sill is not letting AI agents use this Mac."
            case .notSill: "This did not come from Sill's own command, so Sill refused it."
            case .busy: "Another AI agent is using this Mac. Only one can at a time."
            case .starting: "Sill is still starting. Try again in a few seconds."
            case .locked: "This Mac is locked, or another user is on its screen. Stop, and tell the person."
            case .dark: "Sill is keeping this Mac's screen dark, so nobody there could see what you do. Stop, and tell the person."
            case .declined: "The person did not allow this. Stop, and do not ask again unless they tell you to."
            case .noAnswer: "Nobody at the Mac answered Sill's question, so this is not allowed. Tell the person."
            case .askedLately: "Sill asked the person a moment ago and got no yes, so it is not asking again yet. Stop, and tell the person."
            case .lookOnly: "The person lets you look, not click or type."
            case .stopped: "The person stopped you. Stop, and tell them how far you got."
            case .sill: "Sill's own windows and settings are out of reach."
            case .passwords: "Passwords and Keychain Access are out of reach."
            case .passwordField: "The keyboard is in a password field. Ask the person to type the password."
            case .securityQuestion: "macOS is asking the person a security question. Only they can answer it."
            case .unknownPlace: "Sill can't tell which app this would reach, so it did nothing. Look again."
            case .tooFast: "Too many steps at once. Wait a second, then go on."
            case .badCall: "Sill could not read this call."
            case .gaveUp: "This call was given up."
            case .notRunning: "Sill is not open on this Mac, or it is not letting AI agents use it. Tell the person."
            case .noReply: "Sill did not answer. Look again before you go on: the step may have been done."
            }
        }

        /// Whether the connection ends with it.
        var ends: Bool {
            switch self {
            case .off, .notSill, .busy, .starting, .notRunning: true
            default: false
            }
        }
    }

    // MARK: Who may connect

    /// Before a connection is taken: nil to take it.
    static func admit(sameUser: Bool, isSill: Bool, conditions: Conditions, busy: Bool) -> Refusal? {
        guard sameUser, isSill else { return .notSill }
        guard conditions.switchOn else { return .off }
        guard !busy else { return .busy }
        return nil
    }

    // MARK: Before a step

    /// What holds for every step, wherever it lands: nil to go on. `notAsked` passes, so the caller asks the person.
    static func before(_ tool: AgentTools.Name, consent: Consent, stopped: Bool, conditions: Conditions) -> Refusal? {
        guard conditions.switchOn else { return .off }
        guard !stopped else { return .stopped }
        // Before the question too: nobody could answer it at a locked or dark Mac.
        guard conditions.unlocked else { return .locked }
        guard !conditions.dark else { return .dark }
        switch consent {
        case .declined: return .declined
        case .lookOnly where !AgentTools.onlyLooks(tool): return .lookOnly
        case .notAsked, .lookOnly, .allowed: return nil
        }
    }

    /// Right before a window is looked at or an event is sent, with where it lands: nil to do it.
    static func mayTouch(_ tool: AgentTools.Name, consent: Consent, stopped: Bool, conditions: Conditions, target: Target?) -> Refusal? {
        if let no = before(tool, consent: consent, stopped: stopped, conditions: conditions) { return no }
        guard consent != .notAsked else { return .declined }
        guard let target else { return .unknownPlace }
        if target.isSill { return .sill }
        guard let app = target.app?.lowercased(), !app.isEmpty else { return .unknownPlace }
        if isSill(app) { return .sill }
        if isPasswords(app) { return .passwords }
        guard !AgentTools.onlyLooks(tool) else { return nil }
        if asksSecurity(app) { return .securityQuestion }
        if tool == .type || tool == .press, target.secureInput || target.passwordField { return .passwordField }
        return nil
    }

    /// A step's answer, once it is done: what was seen before a lock or a stop is not handed over after it.
    static func mayTell(consent: Consent, stopped: Bool, conditions: Conditions, tool: AgentTools.Name) -> Refusal? {
        before(tool, consent: consent, stopped: stopped, conditions: conditions)
    }

    // MARK: Apps

    private static func isOrBelongsTo(_ app: String, _ id: String) -> Bool { app == id || app.hasPrefix(id + ".") }

    /// Sill for Mac and whatever carries its name (Sill Camera, a test copy).
    static func isSill(_ app: String) -> Bool { isOrBelongsTo(app.lowercased(), "me.saffer.sill") }

    /// Passwords with its menu bar item, and Keychain Access.
    static func isPasswords(_ app: String) -> Bool {
        ["com.apple.passwords", "com.apple.keychainaccess"].contains { isOrBelongsTo(app.lowercased(), $0) }
    }

    /// The programs that put up macOS's own questions: a password, Touch ID, a permission, the login window.
    static let securityApps: Set<String> = [
        "com.apple.securityagent", "com.apple.localauthentication.uiagent", "com.apple.usernotificationcenter",
        "com.apple.accessibility.universalaccessauthwarn", "com.apple.loginwindow",
    ]
    static func asksSecurity(_ app: String) -> Bool { securityApps.contains { isOrBelongsTo(app.lowercased(), $0) } }

    // MARK: The question

    /// How long the person has to answer.
    static let answerWait: Double = 45
    /// After a no, or no answer, no agent is asked about for this long: a program that keeps coming back can't wear the
    /// person down.
    static let quietAfterNo: Double = 60

    static func mayAsk(lastNo: Double?, now: Double) -> Bool { lastNo.map { now - $0 >= quietAfterNo } ?? true }

    /// What the person's answer (nil: none in time) makes of the connection, and what the step is told. A no holds for
    /// the connection; after no answer the person may be asked again, later.
    static func answered(_ answer: Consent?) -> (consent: Consent, refusal: Refusal?) {
        switch answer {
        case .allowed?: (.allowed, nil)
        case .lookOnly?: (.lookOnly, nil)
        case .declined?, .notAsked?: (.declined, .declined)
        case nil: (.notAsked, .noAnswer)
        }
    }

    // MARK: Pace

    static let mostSteps = 10, mostPictures = 3
    /// A connection nobody uses ends after this long.
    static let unusedFor: Double = 30 * 60
    /// The most steps waiting at Sill's end.
    static let mostWaiting = MCPFront.mostWaiting
    /// The command gives up on an answer after this long: the question and the longest wait, with some left over.
    static let replyWait: Double = answerWait + AgentTools.longestWait + 30

    /// The steps of the last second.
    struct Pace: Equatable, Sendable {
        private var steps: [Double] = [], pictures: [Double] = []
        /// Counts this step; false when it is one too many (and then it is not counted).
        mutating func take(_ tool: AgentTools.Name, now: Double) -> Bool {
            steps.removeAll { now - $0 >= 1 }
            pictures.removeAll { now - $0 >= 1 }
            guard steps.count < AgentPolicy.mostSteps, tool != .look || pictures.count < AgentPolicy.mostPictures else { return false }
            steps.append(now)
            if tool == .look { pictures.append(now) }
            return true
        }
    }

    // MARK: The log

    /// One line a step: which tool, in which app, how it ended. Never what was typed, a window's title, a path, or
    /// what a picture or a window held.
    enum Log {
        static let start = "AI agents:"
        /// What an AI app calls itself, fit for one line: its first 40 letters, digits, spaces and . _ - only.
        static func name(_ s: String) -> String {
            let kept = s.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) || " ._-".unicodeScalars.contains($0) }
            let cut = String(String.UnicodeScalarView(kept).prefix(40)).trimmingCharacters(in: .whitespaces)
            return cut.isEmpty ? "an app that gives no name" : "“\(cut)”"
        }
        static func listening(_ path: String) -> String { "\(start) listening at \(path)" }
        static func cannotListen(_ why: String) -> String { "\(start) not listening: \(why)" }
        static func otherUser(_ uid: UInt32) -> String { "\(start) refused a program of another user (\(uid))" }
        static func refused(_ r: Refusal, pid: Int32) -> String { "\(start) refused pid \(pid): \(r.rawValue)" }
        static func connected(pid: Int32) -> String { "\(start) pid \(pid) connected" }
        static func asking(_ client: String, pid: Int32) -> String { "\(start) \(name(client)) (pid \(pid)) asks to use this Mac" }
        static func answer(_ c: Consent, _ r: Refusal?, pid: Int32) -> String { "\(start) pid \(pid): \(r == .noAnswer ? "no answer, so not allowed" : c == .allowed ? "allowed" : c == .lookOnly ? "may look only" : "not allowed")" }
        static func step(_ tool: AgentTools.Name, letters: Int?, app: String?, refusal: Refusal?, failed: Bool, pid: Int32) -> String {
            let what = tool.rawValue + (letters.map { " (\($0) character\($0 == 1 ? "" : "s"))" } ?? "")
            let place = app.map { " in \($0)" } ?? ""
            return "\(start) pid \(pid): \(what)\(place): \(refusal.map { "refused, \($0.rawValue)" } ?? (failed ? "could not" : "done"))"
        }
        static func stopped(pid: Int32) -> String { "\(start) pid \(pid) stopped by the person" }
        static func left(pid: Int32, steps: Int) -> String { "\(start) pid \(pid) left after \(steps) step\(steps == 1 ? "" : "s")" }
    }

    // MARK: The command

    enum Mode: Equatable { case app, serve }
    static let flag = "--mcp"
    static func mode(_ arguments: [String]) -> Mode { arguments.dropFirst().contains(flag) ? .serve : .app }
    static let socketName = "agent.sock"
    /// What the command says on stderr where this Sill has no agents to offer.
    static let notHere = "This version of Sill does not take AI agents."
}
