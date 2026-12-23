import Foundation
import Security

/// The look Sill Camera takes at the program that asks to feed it (docs/camera-plan.md §23): the code that RUNS, asked for
/// by an audit token, against Sill's requirement; then, only to tell the refusals apart, that program's file. What each
/// answer means is CameraFeedPolicy.look's. Nothing of CoreMediaIO here, so Tests/checks/camera-look runs it on programs of
/// its own: a genuine one, a stranger's, and one put in the other's place.
///
/// What macOS vouches for: an audit token names one process in one life of its pid (the kernel gives a new version at
/// every start and every exec), so an answer is never about another process that took the pid; the running code's identity
/// (its code directory's hash) is the kernel's, taken as the program was loaded, and `SecCodeCheckValidity` holds the file at
/// its path to that identity before it reads the signature there, so a file swapped in later answers for nobody. What it does
/// not: that the process does only what its code says once another program may drive it, which for Sill the hardened runtime
/// and library validation are there to refuse (no library but its own and Apple's, no debugger).
package enum CameraFeedLook {
    /// Everything seen of the client `pid` (CameraFeedPolicy.Seen). `connection`: the audit token CoreMediaIO holds for it,
    /// nil where it holds none; `connected`: the version of its pid as it connected, nil where that is not known;
    /// CameraFeedPolicy.token says which of the two its code is asked by, if either (refused then: a bare pid proves
    /// nothing). `passedOn` is for the log. `pass`: Sill's read pass, held for the length of the looks:
    /// macOS 27's camera-extension sandbox refuses even the running code's look without it, since that look reads the
    /// program's file (tried under the same rules, 2026-12-21: status 100001 without, 0 with it). `requirement` and
    /// `folder` are Sill's; the check gives its own.
    package static func seen(signingID: String?, pid: Int32, team: String?, connection: Data?, connected: Int32?,
                             passedOn: Bool? = nil, pass: String?, requirement text: String? = nil,
                             folder: String = CameraFeedPolicy.readableFolder) -> CameraFeedPolicy.Seen {
        let named = CameraFeedPolicy.named(pid: connection.flatMap(self.pid(of:)), empty: connection.map(empty) ?? false, client: pid)
        var s = CameraFeedPolicy.Seen(signingID: signingID, pid: pid, team: team, named: named, passedOn: passedOn)
        s.path = program(of: pid)
        guard let text = text ?? team.flatMap(CameraFeedPolicy.requirement(team:)), let wanted = requirement(text) else { return s }
        let bytes: Data
        s.token = CameraFeedPolicy.token(named, lifeKnown: connected != nil)
        switch s.token {
        case .connection: bytes = connection ?? Data()
        case .connected: bytes = token(pid: pid, version: connected ?? 0)
        case nil: return s
        }
        let taken = pass.map(CameraFeedPass.take)
        s.pass = taken.map { $0.handle == nil ? .refused($0.errno) : .taken } ?? CameraFeedPolicy.Pass.none
        defer { if let handle = taken?.handle { CameraFeedPass.giveBack(handle) } }
        s.process = running(bytes, wanted)
        if s.process != 0, let path = s.path, CameraFeedPolicy.fileLookable(path, in: folder), let bundle = CameraFeedPolicy.bundlePath(of: path) {
            s.file = file(bundle, wanted)
        }
        return s
    }

    /// The code of the process `token` names, as it runs, against `wanted`: 0 when it meets it.
    package static func running(_ token: Data, _ wanted: SecRequirement) -> Int32 {
        var code: SecCode?
        let found = SecCodeCopyGuestWithAttributes(nil, [kSecGuestAttributeAudit: token as CFData] as CFDictionary, [], &code)
        guard found == errSecSuccess, let code else { return found == errSecSuccess ? -67065 : found }
        return SecCodeCheckValidity(code, [], wanted)
    }

    /// The app at `bundle` as it is on disk now, against `wanted`.
    package static func file(_ bundle: String, _ wanted: SecRequirement) -> Int32 {
        var code: SecStaticCode?
        let made = SecStaticCodeCreateWithPath(URL(fileURLWithPath: bundle) as CFURL, [], &code)
        guard made == errSecSuccess, let code else { return made == errSecSuccess ? -67068 : made }
        return SecStaticCodeCheckValidity(code, [], wanted)
    }

    package static func requirement(_ text: String) -> SecRequirement? {
        var made: SecRequirement?
        return SecRequirementCreateWithString(text as CFString, [], &made) == errSecSuccess ? made : nil
    }

    /// The program `pid` runs, as the kernel names it (its sandbox lets Sill Camera ask, process-info-pidinfo); nil when
    /// there is none (it quit).
    package static func program(of pid: Int32) -> String? {
        var buffer = [UInt8](repeating: 0, count: 4 * Int(MAXPATHLEN))
        let n = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        guard n > 0 else { return nil }
        return String(decoding: buffer.prefix(Int(n)), as: UTF8.self)
    }

    // MARK: Audit tokens (`audit_token_t`: eight 32-bit words, the pid the sixth, the pid's version the last)

    package static func pid(of token: Data) -> Int32? { word(5, of: token) }

    /// Whether every word of `token` is 0: it names nobody.
    package static func empty(_ token: Data) -> Bool { token.allSatisfy { $0 == 0 } }

    /// The audit token of `pid` in its life `version`: what the looks read of one is these two words.
    package static func token(pid: Int32, version: Int32) -> Data {
        var words = [Int32](repeating: 0, count: 8)
        words[5] = pid
        words[7] = version
        return words.withUnsafeBytes { Data($0) }
    }

    /// Which life of `pid` runs now (proc_pidinfo's PROC_PIDUNIQIDENTIFIERINFO, not in the SDK's headers: 56 bytes, the
    /// version at 32); nil when there is none or the system does not say.
    package static func version(of pid: Int32) -> Int32? {
        var info = [UInt8](repeating: 0, count: 56)
        guard proc_pidinfo(pid, 17, 0, &info, Int32(info.count)) == Int32(info.count) else { return nil }
        return info.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 32, as: Int32.self) }
    }

    private static func word(_ n: Int, of token: Data) -> Int32? {
        guard token.count == 32 else { return nil }
        return token.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: n * 4, as: Int32.self) }
    }
}
