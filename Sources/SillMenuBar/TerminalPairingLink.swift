import AppKit
import CoreImage
import Darwin
import OpenDirectory
import Security
import SillHostCore

/// Pairing from the terminal's two ends (TerminalPairing has the rules and the words): the command
/// (`Sill --pair-code`, run before anything else in main.swift, so nothing it prints reaches Sill.log) and
/// the running Sill's side, a Unix socket in `~/Library/Application Support/Sill/Terminal` (0700, this user's).
/// One JSON object a line: Sill answers a connection at once (ready, or why not), the command sends the
/// password, Sill checks it with Open Directory and answers with the code and the link (for the QR code),
/// then with how the code ended.
///
/// TEST ONLY: the bare SillMenuBar binary (never Sill.app) listens, and its command dials, only with
/// SILL_TEST_TERMINAL_PAIRING_DIR=<a 0700 folder>; with SILL_TEST_TERMINAL_PASSWORD=<text> on a test host
/// (`--synthetic`) Sill takes that text instead of asking Open Directory, and the command sends it instead of
/// asking at the terminal. Sill.app ignores both.
enum TerminalPairingLink {
    /// The socket's folder, or nil where this program never takes the command (the bare binary without the
    /// test folder).
    static var folder: URL? {
        if !AppModel.bundled {
            guard let dir = ProcessInfo.processInfo.environment["SILL_TEST_TERMINAL_PAIRING_DIR"], !dir.isEmpty else { return nil }
            return URL(fileURLWithPath: dir, isDirectory: true)
        }
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        return support.appendingPathComponent("Sill/Terminal", isDirectory: true)
    }

    /// The test password, on a test host or its command only.
    static var testPassword: String? {
        guard !AppModel.bundled, let p = ProcessInfo.processInfo.environment["SILL_TEST_TERMINAL_PASSWORD"] else { return nil }
        return p
    }

    // MARK: Both ends

    /// The folder exists, is a folder (not a link), is this user's and no one else can enter it; made so if missing.
    static func privateFolder(_ url: URL) -> String? {
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        var st = stat()
        guard lstat(url.path, &st) == 0 else { return "its folder couldn’t be made" }
        guard (st.st_mode & S_IFMT) == S_IFDIR else { return "its folder is not a folder" }
        guard st.st_uid == getuid() else { return "its folder belongs to another user" }
        if st.st_mode & 0o077 != 0, chmod(url.path, 0o700) != 0 { return "its folder is open to others" }
        return nil
    }

    static func address(_ path: String) -> sockaddr_un? {
        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        let room = MemoryLayout.size(ofValue: addr.sun_path)
        guard bytes.count < room else { return nil }
        withUnsafeMutableBytes(of: &addr.sun_path) { raw in
            for (i, b) in bytes.enumerated() { raw[i] = b }
            raw[bytes.count] = 0
        }
        addr.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        return addr
    }

    /// The other end's user ID and process ID.
    static func peer(_ fd: Int32) -> (uid: uid_t, pid: pid_t)? {
        var uid: uid_t = 0, gid: gid_t = 0
        guard getpeereid(fd, &uid, &gid) == 0 else { return nil }
        var pid: pid_t = 0
        var len = socklen_t(MemoryLayout<pid_t>.size)
        guard getsockopt(fd, SOL_LOCAL, LOCAL_PEERPID, &pid, &len) == 0 else { return nil }
        return (uid, pid)
    }

    /// The other end is this very program, by its code signature: it satisfies this process's own designated
    /// requirement (Sill.app's: its identifier and team; the bare binary's: its own build).
    static func peerIsThisProgram(_ fd: Int32) -> Bool {
        var token = audit_token_t()
        var len = socklen_t(MemoryLayout<audit_token_t>.size)
        guard getsockopt(fd, SOL_LOCAL, LOCAL_PEERTOKEN, &token, &len) == 0 else { return false }
        let tokenData = withUnsafeBytes(of: &token) { Data($0) }
        var guest: SecCode?
        guard SecCodeCopyGuestWithAttributes(nil, [kSecGuestAttributeAudit: tokenData] as CFDictionary, [], &guest) == errSecSuccess,
              let guest else { return false }
        var me: SecCode?
        guard SecCodeCopySelf([], &me) == errSecSuccess, let me else { return false }
        var mine: SecStaticCode?
        guard SecCodeCopyStaticCode(me, [], &mine) == errSecSuccess, let mine else { return false }
        var requirement: SecRequirement?
        guard SecCodeCopyDesignatedRequirement(mine, [], &requirement) == errSecSuccess, let requirement else { return false }
        return SecCodeCheckValidity(guest, [], requirement) == errSecSuccess
    }

    static func send(_ fd: Int32, _ data: Data) -> Bool {
        data.withUnsafeBytes { raw -> Bool in
            var off = 0
            while off < raw.count {
                let n = Darwin.write(fd, raw.baseAddress! + off, raw.count - off)
                if n <= 0 { return false }
                off += n
            }
            return true
        }
    }

    /// Lines from a socket, each waited for at most `timeout` seconds (nil: as long as it takes).
    final class LineReader {
        let fd: Int32
        private var buffer = Data()
        init(fd: Int32) { self.fd = fd }

        enum Result { case line(Data), closed, timedOut }

        func next(timeout: Double?) -> Result {
            let deadline = timeout.map { Date().addingTimeInterval($0) }
            while true {
                if let i = buffer.firstIndex(of: 0x0A) {
                    let line = buffer.subdata(in: buffer.startIndex..<i)
                    buffer.removeSubrange(buffer.startIndex...i)
                    return .line(line)
                }
                if buffer.count > 64 * 1024 { return .closed }
                var p = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
                let wait = deadline.map { Int32(max(0, $0.timeIntervalSinceNow) * 1000) } ?? -1
                let r = poll(&p, 1, wait)
                if r == 0 { return .timedOut }
                if r < 0 { if errno == EINTR { continue }; return .closed }
                var chunk = [UInt8](repeating: 0, count: 4096)
                let n = Darwin.read(fd, &chunk, chunk.count)
                if n <= 0 { return .closed }
                buffer.append(contentsOf: chunk[0..<n])
            }
        }
    }

    // MARK: The command

    /// `Sill --pair-code`: runs and exits; otherwise returns at once and the app starts.
    static func runIfAsked(_ arguments: [String] = CommandLine.arguments) {
        switch TerminalPairing.mode(arguments) {
        case .app: return
        case .help:
            out(TerminalPairing.help(program: AppModel.bundled ? "/Applications/Sill.app/Contents/MacOS/Sill" : (arguments.first ?? "Sill")))
            exit(0)
        case .pair(let qr):
            exit(runCommand(qr: qr))
        }
    }

    private static func out(_ s: String) { FileHandle.standardOutput.write(Data((s + "\n").utf8)) }
    private static func err(_ s: String) { FileHandle.standardError.write(Data((s + "\n").utf8)) }

    private static func runCommand(qr: Bool) -> Int32 {
        guard let folder, let addr = address(folder.appendingPathComponent(TerminalPairing.socketName).path) else {
            err(TerminalPairing.notRunning); return 1
        }
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { err(TerminalPairing.notRunning); return 1 }
        var a = addr
        let connected = withUnsafePointer(to: &a) { p in
            p.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        guard connected == 0 else { err(TerminalPairing.notRunning); return 1 }
        // The password goes only to Sill itself: this user's, and this very program.
        guard let p = peer(fd), p.uid == getuid(), peerIsThisProgram(fd) else {
            err(TerminalPairing.refusalLine(.init(refused: .notSill))); return 1
        }
        let reader = LineReader(fd: fd)
        // Sill says at once whether it takes a password now.
        guard case .line(let first) = reader.next(timeout: TerminalPairing.answerWait), let ready = TerminalPairing.decodeReply(first) else {
            err(TerminalPairing.timedOut); return 1
        }
        if ready.refused != nil { err(TerminalPairing.refusalLine(ready)); return 1 }
        guard var password = testPassword ?? readPassword() else { err(TerminalPairing.noTerminal); return 1 }
        let sent = send(fd, TerminalPairing.encodeLine(TerminalPairing.Request(password: password)))
        password = String(repeating: "\0", count: password.utf8.count)
        guard sent else { err(TerminalPairing.timedOut); return 1 }
        guard case .line(let answer) = reader.next(timeout: TerminalPairing.answerWait), let offer = TerminalPairing.decodeReply(answer) else {
            err(TerminalPairing.timedOut); return 1
        }
        if offer.refused != nil { err(TerminalPairing.refusalLine(offer)); return 1 }
        guard let code = offer.code else { err(TerminalPairing.refusalLine(.init(refused: .noCode))); return 1 }
        out("")
        if qr, let link = offer.link {
            for line in qrText(link) { out(line) }
            out("")
        }
        let mac = offer.mac ?? Host.current().localizedName ?? "this Mac"
        for line in TerminalPairing.offerLines(code: code, expiresIn: offer.expiresIn ?? 300, mac: mac) { out(line) }
        installControlC()
        // The code works while this waits; its window's end (or Sill's) ends this.
        while true {
            switch reader.next(timeout: nil) {
            case .line(let l):
                guard let r = TerminalPairing.decodeReply(l), let ended = r.ended else { continue }
                out("")
                out(TerminalPairing.endLine(ended, device: r.device))
                return ended == .paired ? 0 : 1
            case .closed, .timedOut:
                out("")
                err("Sill stopped answering; the code no longer works.")
                return 1
            }
        }
    }

    /// From the terminal itself (`/dev/tty`, as sudo reads it), never echoed; nil when there is none.
    private static func readPassword() -> String? {
        let tty = open("/dev/tty", O_RDWR | O_NOCTTY)
        guard tty >= 0 else { return nil }
        defer { close(tty) }
        guard send(tty, Data(TerminalPairing.passwordPrompt(user: NSUserName()).utf8)) else { return nil }
        var saved = termios()
        guard tcgetattr(tty, &saved) == 0 else { return nil }
        var quiet = saved
        quiet.c_lflag &= ~tcflag_t(ECHO)
        quiet.c_lflag |= tcflag_t(ICANON)
        guard tcsetattr(tty, TCSAFLUSH, &quiet) == 0 else { return nil }
        var bytes: [UInt8] = []
        var byte: UInt8 = 0
        while Darwin.read(tty, &byte, 1) == 1, byte != 0x0A, byte != 0x0D, bytes.count < 1024 { bytes.append(byte) }
        _ = tcsetattr(tty, TCSAFLUSH, &saved)
        _ = send(tty, Data("\n".utf8))
        defer { for i in bytes.indices { bytes[i] = 0 } }
        return String(decoding: bytes, as: UTF8.self)
    }

    /// Control-C: one line, then out; closing the socket closes the window this terminal opened.
    private static let controlCLine: [UInt8] = Array(("\n" + TerminalPairing.stoppedByControlC + "\n").utf8)
    private static func installControlC() {
        _ = controlCLine.count
        signal(SIGINT) { _ in
            TerminalPairingLink.controlCLine.withUnsafeBytes { _ = Darwin.write(1, $0.baseAddress, $0.count) }
            _exit(130)
        }
    }

    /// The link's QR code, black on white whatever the terminal's colours.
    private static func qrText(_ link: String) -> [String] {
        guard let filter = CIFilter(name: "CIQRCodeGenerator") else { return [] }
        filter.setValue(Data(link.utf8), forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")
        guard let image = filter.outputImage else { return [] }
        let n = Int(image.extent.width)
        guard n > 0, n == Int(image.extent.height) else { return [] }
        var pixels = [UInt8](repeating: 255, count: n * n * 4)
        let context = CIContext(options: [.useSoftwareRenderer: true])
        context.render(image, toBitmap: &pixels, rowBytes: n * 4, bounds: image.extent, format: .RGBA8,
                       colorSpace: CGColorSpaceCreateDeviceRGB())
        // The bitmap's first row is the code's top (its finders top-left, top-right and bottom-left: tried with Core
        // Image's own detector on the branch, the flipped reading being a mirror image).
        let modules = (0..<n).map { row in (0..<n).map { col in pixels[(row * n + col) * 4] < 128 } }
        let black = "\u{1B}[30;47m", reset = "\u{1B}[0m"
        return TerminalPairing.qrLines(modules).map { black + $0 + reset }
    }
}

// MARK: Sill's end

/// The running Sill's side: one terminal at a time. Accepting, the checks of the peer and the password run on a
/// queue of their own; everything that touches the model or its tries on the main actor.
@MainActor
final class TerminalPairingServer {
    private weak var model: AppModel?
    private var listenFD: Int32 = -1
    private var acceptSource: DispatchSourceRead?
    private let queue = DispatchQueue(label: "me.saffer.sill.terminal-pairing")
    private var tries = TerminalPairing.Tries()
    private var busy = false
    /// The offer the terminal that waits is owed, delivered by AppModel's `pairingOffered`.
    private var awaitingOffer: ((RemoteAccess.PairingOffer) -> Void)?
    private var socketPath: String?

    init(model: AppModel) { self.model = model }

    private static func monotonic() -> Double { Double(clock_gettime_nsec_np(CLOCK_MONOTONIC)) / 1e9 }

    /// Listens, when this program takes the command. Its one line says where, or why not.
    func start() {
        guard let folder = TerminalPairingLink.folder else { return }
        if let why = TerminalPairingLink.privateFolder(folder) { print(TerminalPairing.Log.cannotListen(why)); return }
        let path = folder.appendingPathComponent(TerminalPairing.socketName).path
        guard var addr = TerminalPairingLink.address(path) else { print(TerminalPairing.Log.cannotListen("its path is too long")); return }
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { print(TerminalPairing.Log.cannotListen("no socket")); return }
        unlink(path)   // one a Sill before this one left
        let bound = withUnsafePointer(to: &addr) { p in
            p.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        guard bound == 0, chmod(path, 0o600) == 0, listen(fd, 4) == 0 else {
            close(fd); print(TerminalPairing.Log.cannotListen("the socket couldn’t be opened (\(String(cString: strerror(errno))))")); return
        }
        _ = fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK)
        listenFD = fd
        socketPath = path
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        source.setEventHandler { [weak self] in
            let client = accept(fd, nil, nil)
            guard client >= 0 else { return }
            _ = fcntl(client, F_SETFL, fcntl(client, F_GETFL) & ~O_NONBLOCK)
            var on: Int32 = 1
            setsockopt(client, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
            Self.serve(client, server: self)
        }
        source.resume()
        acceptSource = source
        print(TerminalPairing.Log.listening(path))
        print(TerminalPairing.Log.switchLine(on: model?.settings.terminalPairing ?? true))
    }

    /// The socket goes with the app (a crash leaves it; the next Sill replaces it).
    func stop() {
        acceptSource?.cancel()
        if listenFD >= 0 { close(listenFD); listenFD = -1 }
        if let socketPath { unlink(socketPath) }
    }

    /// AppModel's offer hook: the first offer after the terminal's window opened goes to it (true).
    func offered(_ offer: RemoteAccess.PairingOffer) -> Bool {
        guard let take = awaitingOffer else { return false }
        awaitingOffer = nil
        take(offer)
        return true
    }

    // MARK: One terminal

    /// On the queue: the peer's checks, then the conversation, hopping to the main actor for every decision.
    private nonisolated static func serve(_ fd: Int32, server: TerminalPairingServer?) {
        Thread.detachNewThread {
            defer { close(fd) }
            guard let peer = TerminalPairingLink.peer(fd) else { return }
            guard peer.uid == getuid() else {
                print(TerminalPairing.Log.otherUser(uid: peer.uid)); return
            }
            let isSill = TerminalPairingLink.peerIsThisProgram(fd)
            let refusal: TerminalPairing.Reply? = DispatchQueue.main.sync {
                MainActor.assumeIsolated {
                    guard let server else { return TerminalPairing.Reply(refused: .starting) }
                    return server.admit(isSill: isSill, pid: peer.pid)
                }
            }
            if let refusal { _ = TerminalPairingLink.send(fd, TerminalPairing.encodeLine(refusal)); return }
            defer { DispatchQueue.main.async { MainActor.assumeIsolated { server?.busy = false } } }
            print(TerminalPairing.Log.asked(pid: peer.pid))
            _ = TerminalPairingLink.send(fd, TerminalPairing.encodeLine(TerminalPairing.Reply()))
            let reader = TerminalPairingLink.LineReader(fd: fd)
            // Two minutes to type a password.
            guard case .line(let line) = reader.next(timeout: 120), let request = TerminalPairing.decodeRequest(line) else { return }
            let right = passwordIsRight(request.password)
            let checked: TerminalPairing.Reply? = DispatchQueue.main.sync {
                MainActor.assumeIsolated { server?.passwordChecked(right, pid: peer.pid) }
            }
            guard let first = checked else { return }
            guard first.refused == nil else { _ = TerminalPairingLink.send(fd, TerminalPairing.encodeLine(first)); return }
            // The window opens on the main actor; its offer comes back here.
            let semaphore = DispatchSemaphore(value: 0)
            let box = OfferBox()
            var wasOpen = false
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let server else { semaphore.signal(); return }
                    wasOpen = server.windowSeen() == .open
                    box.mac = server.model?.coordinator?.macName
                    server.awaitingOffer = { offer in box.offer = offer; semaphore.signal() }
                    server.model?.pairFromTerminal()
                }
            }
            let gotOffer = semaphore.wait(timeout: .now() + TerminalPairing.answerWait) == .success
            guard gotOffer, let offer = box.offer else {
                DispatchQueue.main.async { MainActor.assumeIsolated { server?.awaitingOffer = nil } }
                _ = TerminalPairingLink.send(fd, TerminalPairing.encodeLine(TerminalPairing.Reply(refused: .noCode)))
                return
            }
            let reply = TerminalPairing.Reply(code: offer.code, link: offer.url,
                                              expiresIn: max(1, Int(offer.expiresAt.timeIntervalSinceNow.rounded())), mac: box.mac)
            guard TerminalPairingLink.send(fd, TerminalPairing.encodeLine(reply)) else { return }
            print(TerminalPairing.Log.shown(pid: peer.pid))
            // Waits for the window's end, or the terminal's: a twice-a-second look at the host's status, and a
            // look at the socket for the terminal leaving.
            while true {
                let seen: TerminalPairing.WindowSeen = DispatchQueue.main.sync {
                    MainActor.assumeIsolated { server?.windowSeen() ?? .closed }
                }
                if let end = TerminalPairing.ending(seen) {
                    _ = TerminalPairingLink.send(fd, TerminalPairing.encodeLine(TerminalPairing.Reply(ended: end.0, device: end.device)))
                    print(TerminalPairing.Log.ended(end.0, pid: peer.pid))
                    return
                }
                if case .closed = reader.next(timeout: 0.5) {
                    let closes = TerminalPairing.closesWindowWhenTerminalLeaves(windowWasOpen: wasOpen, ended: false)
                    DispatchQueue.main.async { MainActor.assumeIsolated { if closes { server?.model?.cancelPairing() } } }
                    print(TerminalPairing.Log.left(pid: peer.pid, closed: closes))
                    return
                }
            }
        }
    }

    private final class OfferBox: @unchecked Sendable { var offer: RemoteAccess.PairingOffer?; var mac: String? }

    /// Before the password: nil to take one (and the terminal is now the one), else the refusal.
    private func admit(isSill: Bool, pid: pid_t) -> TerminalPairing.Reply? {
        let remote = model?.remote
        let now = Self.monotonic()
        let shut = tries.shut(now: now)
        guard let refusal = TerminalPairing.refusalBeforePassword(
            sameUser: true, isSill: isSill, switchOn: model?.settings.terminalPairing ?? false, shutFor: shut, busy: busy,
            started: remote != nil, identityOK: remote?.identityProblem == nil) else {
            busy = true
            return nil
        }
        print(TerminalPairing.Log.refused(refusal, pid: pid))
        return TerminalPairing.Reply(refused: refusal, wait: shut.map { Int($0.rounded(.up)) }, detail: remote?.identityProblem)
    }

    /// After the password: a refusal, or an empty reply to go on and open the window.
    private func passwordChecked(_ right: Bool, pid: pid_t) -> TerminalPairing.Reply {
        if right {
            tries.rightPassword()
            return TerminalPairing.Reply()
        }
        let left = tries.wrongPassword(now: Self.monotonic())
        print(TerminalPairing.Log.wrongPassword(pid: pid, left: left))
        return TerminalPairing.Reply(refused: .wrongPassword, triesLeft: left)
    }

    private func windowSeen() -> TerminalPairing.WindowSeen {
        switch model?.coordinator?.status.snapshot.remote?.pairing {
        case .open?: .open
        case .paired(let name)?: .paired(name)
        case .expired?: .expired
        case .stopped?: .stopped
        case .closed?, nil: .closed
        }
    }

    /// This account's password, by Open Directory (as the login window checks it); on a test host the test
    /// password instead. Off the main actor: it can take a moment.
    private nonisolated static func passwordIsRight(_ password: String) -> Bool {
        if CommandLine.arguments.contains("--synthetic"), let test = TerminalPairingLink.testPassword { return password == test }
        do {
            let node = try ODNode(session: ODSession.default(), type: ODNodeType(kODNodeTypeAuthentication))
            let record = try node.record(withRecordType: kODRecordTypeUsers, name: NSUserName(), attributes: nil)
            try record.verifyPassword(password)
            return true
        } catch {
            return false
        }
    }
}
