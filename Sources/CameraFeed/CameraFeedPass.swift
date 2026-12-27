import Foundation

/// The read pass Sill for Mac hands Sill Camera so that Sill Camera can check the Sill that runs (CameraFeedLook: the look
/// at the running code reads the program's file as well, which this sandbox allows only so): a sandbox extension token of the class every app sandbox honours for reading
/// (`com.apple.app-sandbox.read`; cmioextension.sb takes it through appsandbox-common.sb's `appsandbox-extensions`),
/// for the Applications folder and nothing else. Sill for Mac, which is not sandboxed, makes it; Sill Camera takes it
/// for the length of one check and gives it back, so its sandbox reads nothing of /Applications at any other time.
///
/// Why not the entitlement it had (com.apple.security.temporary-exception.files.absolute-path.read-only, 2026-11-29):
/// macOS 27.3's /System/Library/Sandbox/Profiles/cmioextension.sb answers that entitlement with `(allow filter)`, an
/// allow with no operation (application.sb has `(allow process-exec filter)` there), so the profile does not compile
/// ("sandbox compile: at least one operation required") and a camera extension that carries the entitlement dies in
/// `_libsecinit_appsandbox` at every launch, before its first line (found 2026-12-21: 70 crash reports in four hours
/// on Noah's Mac, Sill Camera never listed). With no entitlement the profile compiles.
///
/// What the pass proves: nothing. It opens a folder for reading; who the feeder is, Sill Camera still tells by
/// itself, from the code the client's process runs (CameraFeedLook). A stranger's pass lets Sill Camera read, for one
/// check, a folder the stranger could already read, and Sill Camera reads only the app it was going to check. One that
/// does not open the folder is never kept in the place of one that does (`opens`), so writing rubbish here stops nothing.
///
/// The three calls are libsystem_sandbox's, not in the SDK's headers: looked up by name (dlsym), never linked, so a
/// macOS without one gives nil here (Sill is then refused as "unchecked", with a line that says so) and neither Sill
/// nor Sill Camera fails to start. As SpeakerTap and PrivacyCurtain do.
package enum CameraFeedPass {
    private typealias Issue = @convention(c) (UnsafePointer<CChar>, UnsafePointer<CChar>, UInt32) -> UnsafeMutablePointer<CChar>?
    private typealias Consume = @convention(c) (UnsafePointer<CChar>) -> Int64
    private typealias Release = @convention(c) (Int64) -> Int32

    private static func symbol<T>(_ name: String, as type: T.Type) -> T? {
        // RTLD_DEFAULT: every image already loaded (libSystem holds libsystem_sandbox).
        dlsym(UnsafeMutableRawPointer(bitPattern: -2), name).map { unsafeBitCast($0, to: type) }
    }

    /// A pass to read `folder`, made by this process for any process to take; nil with the system's errno (0 when the
    /// call itself is missing) when none could be made, or when it is not one Sill Camera would take.
    package static func make(folder: String) -> (pass: String?, errno: Int32) {
        guard let issue = symbol("sandbox_extension_issue_file", as: Issue.self) else { return (nil, 0) }
        errno = 0
        guard let token = issue(CameraFeedPolicy.passClass, folder, 0) else { return (nil, errno) }
        defer { free(token) }
        let text = String(cString: token)
        return CameraFeedPolicy.passAcceptable(text) ? (text, 0) : (nil, E2BIG)
    }

    /// Takes `pass` into this process's sandbox; the handle to give back, or nil with the system's errno (0 when the
    /// call is missing).
    package static func take(_ pass: String) -> (handle: Int64?, errno: Int32) {
        guard let consume = symbol("sandbox_extension_consume", as: Consume.self) else { return (nil, 0) }
        errno = 0
        let handle = consume(pass)
        return handle < 0 ? (nil, errno) : (handle, 0)
    }

    /// Whether `pass` lets this process read `folder`: taken, the folder opened, given back.
    package static func opens(_ folder: String, with pass: String) -> Bool {
        guard CameraFeedPolicy.passAcceptable(pass), let handle = take(pass).handle else { return false }
        defer { giveBack(handle) }
        let opened = open(folder, O_RDONLY | O_DIRECTORY | O_CLOEXEC)
        guard opened >= 0 else { return false }
        close(opened)
        return true
    }

    /// Gives a taken pass back: this process's sandbox is as it was.
    package static func giveBack(_ handle: Int64) {
        _ = symbol("sandbox_extension_release", as: Release.self)?(handle)
    }
}
