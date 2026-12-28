import Foundation

/// Pairing from the terminal (issue #180; addhumal's PR #187, reworked on the branch pairing-cli; docs/steps/
/// 2026-12-15-pairing-cli.md): `/Applications/Sill.app/Contents/MacOS/Sill --pair-code`, run in Terminal or over
/// SSH by this Mac's user, asks the Sill that is running for a pairing code and shows it, with its QR code, in the
/// terminal, for a Mac nobody can see (#502, #515). Pure, so `Tests/checks/terminal-pairing` runs it with swiftc;
/// TerminalPairingLink.swift has the socket, the password check and the printing.
///
/// The door, as it stands:
/// - Who: a process of this Mac's user (the socket sits in a 0700 folder of theirs, and Sill checks the peer's user
///   ID), that is Sill's own program (each side checks the other's code signature against its own designated
///   requirement), that has a terminal to read a password at, and that knows this account's password, which Sill
///   checks itself with Open Directory. Another app of the same user cannot ask for a code without that password,
///   and nothing reaches the socket over the network. Three wrong passwords shut the door for 10 minutes.
/// - What: the same pairing window the menu's Pair iPhone or iPad… opens (RemoteAccess.openPairing: 12 digits, 5
///   minutes, one device, 5 wrong codes), so a code made this way is no weaker than the window's, and its pairing
///   is kept with the window's (the identity store), so it outlasts a restart. The window also opens on the Mac's
///   screen, as from the menu, so anyone at the Mac sees that a code is out.
/// - Where the code goes: only to the terminal that asked, over the socket; never to a file, a log line or the
///   window server's other viewers. It works for as long as that terminal waits: leaving (Control-C, a closed SSH
///   session) closes a window the terminal opened, so the code dies with it.
/// - Off: Settings › Devices' "Pair from the terminal" (`terminalPairing`, on unless set).
enum TerminalPairing {
    static let flag = "--pair-code"
    static let qrOffFlag = "--no-qr"
    /// The socket's name in its folder (`~/Library/Application Support/Sill/Terminal`, 0700).
    static let socketName = "pair.sock"
    /// Wrong passwords in a row before the door shuts, and for how long (seconds, a monotonic clock).
    static let maxWrongPasswords = 3
    static let shutFor: Double = 600
    /// How long the command waits for each answer (the password check, then the offer, which RemoteAccess makes at
    /// most `offerWait`, 3 s, after the window opens).
    static let answerWait: Double = 15

    enum Mode: Equatable {
        /// No `--pair-code`: the app starts as always.
        case app
        case help
        case pair(qr: Bool)
    }

    /// What this launch is: `--pair-code` (anywhere after the program's name), with `--help` or `-h` its help.
    static func mode(_ arguments: [String]) -> Mode {
        let args = arguments.dropFirst()
        guard args.contains(flag) else { return .app }
        if args.contains("--help") || args.contains("-h") { return .help }
        return .pair(qr: !args.contains(qrOffFlag))
    }

    // MARK: The messages (one JSON object a line, over the socket; this Mac only, never the wire)

    /// The command's one request.
    struct Request: Codable, Equatable {
        var password: String
    }

    /// Why Sill said no.
    enum Refusal: String, Codable, Equatable {
        /// Settings › Devices' switch is off.
        case off
        case wrongPassword
        /// Too many wrong passwords: `wait` seconds left.
        case shut
        /// The asker is not Sill's own program.
        case notSill
        /// Another terminal is pairing a device now.
        case busy
        /// Sill is still starting, or could not start.
        case starting
        /// The identity (the keychain) could not be used: no pairing at all.
        case unavailable
        /// The window did not open or offered nothing in time.
        case noCode
    }

    /// How a code that was shown ended.
    enum Ending: String, Codable, Equatable {
        case paired, expired, stopped, cancelled
    }

    /// Sill's answers: a refusal, the offer, then its ending.
    struct Reply: Codable, Equatable {
        var refused: Refusal?
        var triesLeft: Int?
        var wait: Int?
        var detail: String?
        var code: String?
        var link: String?
        var expiresIn: Int?
        var ended: Ending?
        var device: String?
        /// With the offer: this Mac's name for Sill, which devices list (Settings › General's Name), not the computer's.
        var mac: String?
    }

    static func encodeLine<T: Encodable>(_ value: T) -> Data {
        var data = (try? JSONEncoder().encode(value)) ?? Data()
        data.append(0x0A)
        return data
    }

    static func decodeReply(_ line: Data) -> Reply? { try? JSONDecoder().decode(Reply.self, from: line) }
    static func decodeRequest(_ line: Data) -> Request? { try? JSONDecoder().decode(Request.self, from: line) }

    // MARK: Wrong passwords

    /// Wrong passwords in a row, and the door shut after `maxWrongPasswords` of them, for `shutFor` seconds. A right
    /// password starts the count again. A monotonic clock, so a clock change moves nothing.
    struct Tries: Equatable {
        var wrong = 0
        var shutUntil: Double?

        /// Seconds the door stays shut, or nil when it is open.
        func shut(now: Double) -> Double? {
            guard let until = shutUntil, now < until else { return nil }
            return until - now
        }

        /// A wrong password: the tries left; 0 means the door just shut.
        mutating func wrongPassword(now: Double) -> Int {
            wrong += 1
            if wrong >= TerminalPairing.maxWrongPasswords {
                wrong = 0
                shutUntil = now + TerminalPairing.shutFor
                return 0
            }
            return TerminalPairing.maxWrongPasswords - wrong
        }

        mutating func rightPassword() {
            wrong = 0
            shutUntil = nil
        }
    }

    // MARK: The checks Sill makes, in order

    /// What Sill answers a request, before the password is checked: nil to go on and check it.
    static func refusalBeforePassword(sameUser: Bool, isSill: Bool, switchOn: Bool, shutFor: Double?,
                                      busy: Bool, started: Bool, identityOK: Bool) -> Refusal? {
        // Another user's process never gets an answer at all (the caller closes it); kept here so the order is one rule.
        guard sameUser, isSill else { return .notSill }
        guard switchOn else { return .off }
        if shutFor != nil { return .shut }
        if busy { return .busy }
        guard started else { return .starting }
        guard identityOK else { return .unavailable }
        return nil
    }

    /// The pairing window as the host's status shows it, for the terminal that waits on it.
    enum WindowSeen: Equatable {
        case open, closed, expired, stopped
        case paired(String)
    }

    /// How the terminal's code ended, from the window's state once its offer went out; nil while it is open.
    static func ending(_ seen: WindowSeen) -> (Ending, device: String?)? {
        switch seen {
        case .open: nil
        case .paired(let name): (.paired, name)
        case .expired: (.expired, nil)
        case .stopped: (.stopped, nil)
        case .closed: (.cancelled, nil)
        }
    }

    /// The terminal left before its code ended: the window closes only when the terminal opened it (no window was
    /// open when it asked), so a window the Mac's user or a device opened stays theirs.
    static func closesWindowWhenTerminalLeaves(windowWasOpen: Bool, ended: Bool) -> Bool {
        !windowWasOpen && !ended
    }

    // MARK: Words

    /// `Sill --pair-code --help`.
    static func help(program: String) -> String {
        """
        Pair an iPhone or iPad with this Mac from Terminal or over SSH, for a Mac you can't see.

        Usage: \(program) --pair-code [--no-qr]

        Sill must be running on this Mac, signed in as you. Type your Mac password when asked; the
        code then shows here, with a QR code to scan, and works once, for 5 minutes, while this waits.
        Press Control-C to stop: the code stops working.

        The pairing window opens on this Mac's screen too. Turn this off in Sill's Settings › Devices
        (Pair from the terminal).

          --no-qr   show the code without the QR code
          --help    show this
        """
    }

    static func passwordPrompt(user: String) -> String { "Sill needs your Mac password to show a pairing code.\nPassword for \(user): " }

    /// What the command prints when Sill says no.
    static func refusalLine(_ reply: Reply) -> String {
        switch reply.refused {
        case .off?: "Pairing from the terminal is off. Turn on Pair from the terminal in Sill's Settings › Devices."
        case .wrongPassword?:
            switch reply.triesLeft ?? 0 {
            case 0: "That password isn't right. Try again in 10 minutes."
            case 1: "That password isn't right. One more try, then wait 10 minutes."
            case let n: "That password isn't right. \(n) more tries."
            }
        case .shut?: "Too many wrong passwords. Try again in \(minutes(reply.wait ?? Int(shutFor)))."
        case .notSill?: "Pairing stopped: what answered isn't Sill."
        case .busy?: "Another terminal is pairing a device now. Try again when it's done."
        case .starting?: "Sill is still starting. Try again in a moment."
        case .unavailable?: "Sill can't pair devices now: \(reply.detail ?? "its key couldn't be read")."
        case .noCode?: "Sill didn't show a code. Try again."
        case nil: "Sill didn't answer."
        }
    }

    static let notRunning = "Sill isn't running. Open it first (open -a Sill), then try again."
    static let noTerminal = "Run this in Terminal or over SSH: it asks for your Mac password."
    static let timedOut = "Sill didn't answer. Try again."

    /// The offer, under the QR code.
    static func offerLines(code: String, expiresIn: Int, mac: String, device: String = "iPhone or iPad") -> [String] {
        [
            "Code: \(grouped(code))",
            "Works once, for \(minutes(expiresIn)).",
            "",
            "On the \(device), open Sill and tap \(mac) (away from home, tap Add a Mac…), then scan the QR code, or tap Enter Code Instead and type the code.",
            "",
            "Waiting for the \(device)… Press Control-C to stop; the code then stops working.",
        ]
    }

    static func endLine(_ ending: Ending, device: String?) -> String {
        switch ending {
        case .paired: "Paired \(device ?? "the device"). It stays paired, also after a restart; remove it in Sill's Settings › Devices."
        case .expired: "The code ran out. Run this again for a new one."
        case .stopped: "Pairing stopped after 5 wrong codes. Run this again for a new one."
        case .cancelled: "The pairing window was closed on the Mac; the code no longer works."
        }
    }

    static let stoppedByControlC = "Stopped. The code no longer works."

    /// "4829 1355 7208" (PairingCode.grouped's form, here so the check needs no StreamProtocol).
    static func grouped(_ code: String) -> String {
        guard code.count == 12, code.allSatisfy(\.isASCII), code.allSatisfy(\.isNumber) else { return code }
        let c = Array(code)
        return "\(String(c[0..<4])) \(String(c[4..<8])) \(String(c[8..<12]))"
    }

    static func minutes(_ seconds: Int) -> String {
        if seconds < 60 { let s = max(1, seconds); return "\(s) second\(s == 1 ? "" : "s")" }
        let m = Int((Double(seconds) / 60).rounded())
        return "\(m) minute\(m == 1 ? "" : "s")"
    }

    // MARK: The log (never the code, the link or the password)

    enum Log {
        static func asked(pid: Int32) -> String { "Pairing from the terminal: asked by process \(pid); checking the password." }
        static func wrongPassword(pid: Int32, left: Int) -> String {
            left == 0 ? "Pairing from the terminal: a wrong password from process \(pid); refused for \(Int(TerminalPairing.shutFor / 60)) minutes."
                      : "Pairing from the terminal: a wrong password from process \(pid) (\(left) tr\(left == 1 ? "y" : "ies") left)."
        }
        static func refused(_ r: Refusal, pid: Int32) -> String { "Pairing from the terminal: refused process \(pid) (\(r.rawValue))." }
        static func otherUser(uid: UInt32) -> String { "Pairing from the terminal: a connection from user ID \(uid) closed." }
        static func shown(pid: Int32) -> String { "Pairing from the terminal: a code shown in process \(pid)'s terminal." }
        static func ended(_ e: Ending, pid: Int32) -> String { "Pairing from the terminal: process \(pid)'s code ended (\(e.rawValue))." }
        static func left(pid: Int32, closed: Bool) -> String {
            "Pairing from the terminal: process \(pid) left" + (closed ? "; the pairing window it opened closed." : ".")
        }
        static func listening(_ path: String) -> String { "Pairing from the terminal: listening at \(path)." }
        static func cannotListen(_ why: String) -> String { "Pairing from the terminal unavailable: \(why)." }
        static func switchLine(on: Bool) -> String { "Pairing from the terminal: \(on ? "on" : "off") (Settings › Devices)." }
    }

    // MARK: Settings › Devices

    static let toggle = String(localized: "Pair from the terminal")
    /// The command kept on one line (no-break space and hyphens): the pane's text is read, not copied.
    static let footnote = String(localized: "For a Mac you can’t see: in Terminal or over SSH, run Sill\u{00A0}\u{2011}\u{2011}pair\u{2011}code (in Sill.app’s Contents/MacOS folder) and type this Mac’s password; the pairing code shows there. The pairing window opens on this Mac’s screen too.")

    // MARK: The QR code as text

    /// A QR code's modules (true is dark), as lines of half blocks, two rows a line, with a quiet zone of `quiet`
    /// modules. The caller paints them dark on light (ANSI black on white), so a dark terminal theme scans too.
    static func qrLines(_ modules: [[Bool]], quiet: Int = 2) -> [String] {
        let n = modules.count
        guard n > 0, modules.allSatisfy({ $0.count == n }) else { return [] }
        let size = n + 2 * quiet
        func dark(_ r: Int, _ c: Int) -> Bool {
            let (y, x) = (r - quiet, c - quiet)
            return y >= 0 && y < n && x >= 0 && x < n && modules[y][x]
        }
        var lines: [String] = []
        var r = 0
        while r < size {
            var line = ""
            for c in 0..<size {
                switch (dark(r, c), dark(r + 1, c)) {
                case (true, true): line += "█"
                case (true, false): line += "▀"
                case (false, true): line += "▄"
                case (false, false): line += " "
                }
            }
            lines.append(line)
            r += 2
        }
        return lines
    }
}
