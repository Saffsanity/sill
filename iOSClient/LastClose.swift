import Foundation
#if canImport(StreamProtocol)
import StreamProtocol
#endif

/// How the last run of Sill on this device ended, when nobody ended it (issue #526: "the app closes when used on cellular",
/// with nothing more to go on). A run keeps a few words about itself while it lives (`Run`, in UserDefaults: which Sill,
/// whether it is on the screen, what its session is over and how far it got, how often iOS warned it of too little memory);
/// the next launch reads what the last one left. A run that went while Sill was on the screen closed by itself, and is kept
/// until another does, with iOS's own report of it when iOS gives one (MetricKit's crash diagnostic, `Crash`).
///
/// Nothing is sent anywhere by itself. "Copy Details for Support" (a long press on the version, at the bottom of the connect
/// screen and of Settings) copies `details`; and the log of a Mac this device is paired with gets one line (`note`) as the
/// next session with it begins. Neither names a Mac, an address, a window or a person.
///
/// Pure: Foundation and SafeText, checked in Tests/checks/last-close. `LastCloseKeeper` keeps it.
enum LastClose {
    /// What a session runs over, as iOS says it of this device's network.
    enum Link: String, Codable {
        case wifi, cellular, ethernet, other, none

        /// iOS's kinds of interface, in the order it lists them.
        enum Kind: Equatable { case wifi, cellular, wired, tunnel }

        /// A VPN's path says only that it is a tunnel, so what lies under it is the first real one iOS lists beside it.
        static func of(online: Bool, uses: [Kind], available: [Kind]) -> Link {
            guard online else { return .none }
            guard let kind = (uses + available).first(where: { $0 != .tunnel }) else { return .other }
            switch kind {
            case .wifi: return .wifi
            case .cellular: return .cellular
            case .wired: return .ethernet
            case .tunnel: return .other
            }
        }

        var words: String {
            switch self {
            case .wifi: return "on Wi-Fi"
            case .cellular: return "on cellular data"
            case .ethernet: return "on Ethernet"
            case .other: return "on a network of another kind"
            case .none: return "with no network"
            }
        }
    }

    /// The network as it is now.
    struct Net: Codable, Equatable {
        var link = Link.none
        /// A VPN is on.
        var vpn = false
        /// Low Data Mode.
        var lowData = false

        var words: String { link.words + (vpn ? ", with a VPN" : "") + (lowData ? ", in Low Data Mode" : "") }
    }

    /// The way in of a session.
    enum Way: String, Codable {
        case home, vpn, internet, address

        var words: String {
            switch self {
            case .home: return "at home"
            case .vpn: return "away, through a VPN"
            case .internet: return "away, over the internet"
            case .address: return "by address"
            }
        }
    }

    /// How far a session got.
    enum Step: String, Codable {
        case connected, picture
    }

    struct Session: Codable, Equatable {
        var began: Double
        var way: Way
        var step = Step.connected
        /// When it ended, and how (`ended`'s words); nil while it runs.
        var ended: Double?
        var how: String?
    }

    /// Where Sill is.
    enum Place: String, Codable {
        /// On the screen, in use.
        case front
        /// On the screen but not in use: the app switcher, Control Center, a call, on its way out.
        case leaving
        case background
    }

    /// One run of Sill: from its launch until iOS or the person ends it. Times in seconds since 1970.
    struct Run: Codable, Equatable {
        /// "Sill 0.7.0 (2298)", "iOS 27.1".
        var app: String
        var system: String
        var pid: Int32
        var started: Double
        /// When any of this last changed: the last thing known of a run that is gone.
        var at: Double
        var place = Place.background
        /// iOS said it is about to end Sill (the person closed it in the app switcher while it ran).
        var quit = false
        /// Nil until iOS says it.
        var net: Net?
        /// A Mac is being dialed, by a tap or by the automatic reconnect.
        var dialing = false
        var session: Session?
        /// iOS's warnings of too little memory, and the least memory Sill had left at one, in MB.
        var warnings = 0
        var leastMB: Int?

        init(app: String, system: String, pid: Int32, now: Double) {
            self.app = app; self.system = system; self.pid = pid; started = now; at = now
        }

        // Each of these says whether anything changed (what did not is not written again).

        mutating func moved(to place: Place, now: Double) -> Bool {
            guard place != self.place else { return false }
            self.place = place; at = now
            return true
        }

        mutating func network(_ net: Net, now: Double) -> Bool {
            guard net != self.net else { return false }
            self.net = net; at = now
            return true
        }

        mutating func dials(_ on: Bool, now: Double) -> Bool {
            guard on != dialing else { return false }
            dialing = on; at = now
            return true
        }

        mutating func connected(_ way: Way, now: Double) {
            session = Session(began: now, way: way); dialing = false; at = now
        }

        /// The session's first picture. False once it has had one, and without a session.
        mutating func picture(now: Double) -> Bool {
            guard session != nil, session?.ended == nil, session?.step == .connected else { return false }
            session?.step = .picture; at = now
            return true
        }

        /// The session ended: the first word of it stands (the end's own reason comes before what is cleared away after it).
        mutating func ended(_ how: String, now: Double) -> Bool {
            guard session != nil, session?.ended == nil else { return false }
            session?.ended = now; session?.how = SafeText.label(how, limit: 80); at = now
            return true
        }

        mutating func memoryWarning(leftMB: Int?, now: Double) {
            warnings += 1; at = now
            if let leftMB { leastMB = min(leastMB ?? leftMB, leftMB) }
        }

        /// It closed by itself: it was on the screen when it went, and iOS did not say that the person closed it. A run that
        /// went in the background is iOS making room, or the person in the app switcher: nothing to tell of.
        var closedByItself: Bool { !quit && place != .background }

        var netWords: String { net?.words ?? "network not known" }

        var connected: Bool { session.map { $0.ended == nil } ?? false }
    }

    /// iOS's report of a crash.
    struct Crash: Codable, Equatable {
        var pid: Int32?
        var words: String

        /// From a crash diagnostic's own values and its call stacks (MXCallStackTree's JSON). `calls`: how many are named.
        init(pid: Int32?, type: Int?, code: Int?, signal: Int?, termination: String?, exception: String?, stacks: Data?, calls: Int = 24) {
            self.pid = pid
            var parts: [String] = []
            if let type { parts.append(Self.types[type] ?? "exception \(type)") }
            if let signal { parts.append(Self.signals[signal] ?? "signal \(signal)") }
            if let code, code != 0 { parts.append("code \(code)") }
            if let termination { parts.append("“\(SafeText.label(termination, limit: 200))”") }
            if let exception { parts.append("“\(SafeText.label(exception, limit: 200))”") }
            let named = stacks.map { Self.calls($0, limit: calls) } ?? []
            if !named.isEmpty { parts.append("in " + named.joined(separator: ", ")) }
            words = parts.isEmpty ? "no more is known" : parts.joined(separator: ", ")
        }

        private static let types = [1: "EXC_BAD_ACCESS", 2: "EXC_BAD_INSTRUCTION", 3: "EXC_ARITHMETIC", 5: "EXC_SOFTWARE",
                                    6: "EXC_BREAKPOINT", 10: "EXC_CRASH", 11: "EXC_RESOURCE", 12: "EXC_GUARD"]
        private static let signals = [4: "SIGILL", 5: "SIGTRAP", 6: "SIGABRT", 8: "SIGFPE", 9: "SIGKILL", 10: "SIGBUS", 11: "SIGSEGV"]

        /// The calls of the thread that crashed (the one marked so, else the first), as iOS nests them: each one's program and
        /// its place in it, which that build's symbols name.
        static func calls(_ json: Data, limit: Int) -> [String] {
            guard let top = (try? JSONSerialization.jsonObject(with: json)) as? [String: Any] else { return [] }
            let tree = top["callStackTree"] as? [String: Any] ?? top
            let stacks = tree["callStacks"] as? [[String: Any]] ?? []
            guard let stack = stacks.first(where: { $0["threadAttributed"] as? Bool == true }) ?? stacks.first else { return [] }
            var frame = (stack["callStackRootFrames"] as? [[String: Any]])?.first
            var out: [String] = []
            while let f = frame, out.count < limit {
                out.append("\(SafeText.label(f["binaryName"] as? String ?? "?", limit: 40)) +\(f["offsetIntoBinaryTextSegment"] as? Int ?? 0)")
                frame = (f["subFrames"] as? [[String: Any]])?.first
            }
            return out
        }
    }

    /// What is kept of a run that closed by itself.
    struct Record: Codable, Equatable {
        var run: Run
        var crash: Crash?
        /// The Mac's log has had its line.
        var told = false

        /// iOS's report belongs to this run: the same process. Without its number, on an iOS that does not say it, any report
        /// that comes while this run has none.
        mutating func take(_ crash: Crash) -> Bool {
            guard self.crash == nil, crash.pid == nil || crash.pid == run.pid else { return false }
            self.crash = crash; told = false
            return true
        }
    }

    /// At launch: what is kept, from the run before this one and what was kept before it.
    static func kept(_ last: Run?, before: Record?) -> Record? {
        guard let last, last.closedByItself else { return before }
        return Record(run: last)
    }

    /// iOS's report of a crash, taken by what is kept, or by the run before this one, which may have gone in the background
    /// and been nothing to tell of until now; nil: it belongs to neither.
    static func reported(_ crash: Crash, kept: Record?, last: Run?) -> Record? {
        if var kept, kept.take(crash) { return kept }
        guard let last, crash.pid == last.pid, kept?.run.pid != last.pid else { return nil }
        return Record(run: last, crash: crash)
    }

    /// The Mac's log is told: not of a run that went while it was being left, which the person in the app switcher ends the
    /// same way, unless iOS has a report of it.
    static func tells(_ r: Record) -> Bool { !r.told && (r.run.place == .front || r.crash != nil) }

    /// The run in a few sentences: `when` writes a time as this device does.
    static func story(_ r: Record, when: (Double) -> String) -> String {
        let run = r.run
        var out = "Closed by itself after \(when(run.at)): \(run.app), \(run.system), \(run.netWords)"
        switch run.place {
        case .front: out += "."
        case .leaving: out += ", on the screen but not in use."
        case .background: out += ", in the background."
        }
        if let s = run.session {
            let got = "\(s.way.words), \(s.step == .picture ? "with its picture" : "no picture yet")"
            out += s.ended == nil ? " Connected since \(when(s.began)), \(got)." : " The session before it (\(got)) ended: \(s.how ?? "unknown")."
        } else {
            out += " No session yet."
        }
        if run.dialing { out += " It was connecting to a Mac." }
        if run.warnings > 0 {
            out += " Too little memory, said \(run.warnings) \(run.warnings == 1 ? "time" : "times")\(run.leastMB.map { ", \($0) MB left" } ?? "")."
        }
        out += " iOS's report: \(r.crash?.words ?? "none (it may have been closed in the app switcher, or the device turned off)")."
        return out
    }

    /// What "Copy Details for Support" copies. `exits`: iOS's own count of Sill's ends on a day (`exits(_:)`).
    static func details(app: String, device: String, now: Run?, kept: Record?, exits: String?, when: (Double) -> String) -> String {
        var lines = [app, device]
        if let now {
            lines.append("Now: \(now.netWords)")
            if let s = now.session, let how = s.how { lines.append("Last session, \(s.way.words), ended: \(how)") }
        }
        lines.append(kept.map { story($0, when: when) } ?? "Never closed by itself")
        if let exits { lines.append("iOS's count of the last day: \(exits)") }
        return lines.joined(separator: "\n")
    }

    /// The Mac's line, short enough for its log (DeviceNote cuts a line at 200 characters).
    static func note(_ r: Record) -> String {
        let doing = r.run.connected ? ", connected \(r.run.session!.way.words)" : r.run.dialing ? ", connecting" : ""
        return "Sill closed by itself here last time (\(r.run.netWords)\(doing)). iOS: \(r.crash?.words ?? "no report")"
    }

    /// iOS's daily count of how Sill ended, the ones that are nobody's wish and happened: "2 for memory, 1 for being stuck".
    static func exits(_ counts: [(what: String, count: Int)]) -> String? {
        let real = counts.filter { $0.count > 0 }
        return real.isEmpty ? nil : real.map { "\($0.count) \($0.what)" }.joined(separator: ", ")
    }
}
