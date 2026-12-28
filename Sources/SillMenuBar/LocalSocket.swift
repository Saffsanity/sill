import Darwin
import Foundation
import Security

/// A private Unix socket between two runs of this very program: what pairing from the terminal
/// (TerminalPairingLink) and the AI agents' command (AgentLink) share. A folder only this user can enter, one JSON
/// object a line, and each end's look at who the other is: its user, and its code signature. Nothing here listens on
/// a network. Foundation, Security and Darwin only, so Tests/checks/agent-link compiles it as it is.
enum LocalSocket {
    /// The folder exists, is a folder (not a link), is this user's and no one else can enter it; made so if missing.
    /// Nil when so, else why not.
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

    /// A listening socket at `path`, this user's alone, in place of one an earlier Sill left; or why not.
    static func listener(at path: String) -> (fd: Int32, why: String?) {
        guard var addr = address(path) else { return (-1, "its path is too long") }
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return (-1, "no socket") }
        unlink(path)   // one a Sill before this one left
        let bound = withUnsafePointer(to: &addr) { p in
            p.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        guard bound == 0, chmod(path, 0o600) == 0, listen(fd, 4) == 0 else {
            let why = String(cString: strerror(errno))
            close(fd)
            return (-1, "the socket couldn’t be opened (\(why))")
        }
        _ = fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK)
        return (fd, nil)
    }

    /// The next connection of `listener`'s, blocking and with no signal at a write to one that left.
    static func accepted(_ listener: Int32) -> Int32? {
        let client = accept(listener, nil, nil)
        guard client >= 0 else { return nil }
        _ = fcntl(client, F_SETFL, fcntl(client, F_GETFL) & ~O_NONBLOCK)
        quiet(client)
        return client
    }

    /// A connection to the socket at `path`, nil when nobody listens there.
    static func dial(_ path: String) -> Int32? {
        guard var addr = address(path) else { return nil }
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return nil }
        let connected = withUnsafePointer(to: &addr) { p in
            p.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        guard connected == 0 else { close(fd); return nil }
        quiet(fd)
        return fd
    }

    private static func quiet(_ fd: Int32) {
        var on: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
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
                if n < 0, errno == EINTR { continue }
                if n <= 0 { return false }
                off += n
            }
            return true
        }
    }

    /// Lines from a socket or a pipe, each waited for at most `timeout` seconds (nil: as long as it takes).
    final class LineReader {
        let fd: Int32
        private let limit: Int
        private var buffer = Data()
        /// How much of `buffer` was looked through and holds no line's end.
        private var seen = 0
        /// The rest of a line that was too long is being dropped.
        private var skipping = false

        /// `limit`: the longest line taken.
        init(fd: Int32, limit: Int = 64 * 1024) { self.fd = fd; self.limit = limit }

        /// `tooLong` comes once for each line over the limit, which is dropped whole.
        enum Result { case line(Data), tooLong, closed, timedOut }

        func next(timeout: Double?) -> Result {
            let deadline = timeout.map { Date().addingTimeInterval($0) }
            while true {
                if let i = buffer[(buffer.startIndex + seen)...].firstIndex(of: 0x0A) {
                    let line = buffer.subdata(in: buffer.startIndex..<i)
                    buffer = buffer.subdata(in: (i + 1)..<buffer.endIndex)
                    seen = 0
                    if skipping { skipping = false; continue }
                    if line.count > limit { return .tooLong }
                    return .line(line)
                }
                seen = buffer.count
                if buffer.count > limit || skipping {
                    let first = !skipping
                    skipping = true
                    buffer = Data()
                    seen = 0
                    if first { return .tooLong }
                }
                if let deadline {
                    var p = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
                    let r = poll(&p, 1, Int32(min(max(0, deadline.timeIntervalSinceNow) * 1000, Double(Int32.max))))
                    if r == 0 { return .timedOut }
                    if r < 0 { if errno == EINTR { continue }; return .closed }
                }
                var chunk = [UInt8](repeating: 0, count: 64 * 1024)
                let n = Darwin.read(fd, &chunk, chunk.count)
                if n < 0, errno == EINTR { continue }
                if n <= 0 { return .closed }
                buffer.append(contentsOf: chunk[0..<n])
            }
        }
    }
}
