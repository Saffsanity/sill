import Darwin
import Foundation

/// Removable Volumes for Sill as macOS says it (RemovableVolumesPermission.Access). macOS has no public
/// call to read it, so this reads TCC.framework's preflight where it is found (as Sill reads the window
/// server's private pointer calls), and says `unknown` where it is not. A read never prompts, and never
/// looks at a drive. Read with the other permissions (PermissionsModel.refresh).
enum RemovableVolumesAccess {
    private typealias Preflight = @convention(c) (CFString, CFDictionary?) -> Int32
    private static let service = "kTCCServiceSystemPolicyRemovableVolumes" as CFString
    private static let preflight: Preflight? = {
        guard let handle = dlopen("/System/Library/PrivateFrameworks/TCC.framework/Versions/A/TCC", RTLD_NOW) else { return nil }
        return dlsym(handle, "TCCAccessPreflight").map { unsafeBitCast($0, to: Preflight.self) }
    }()

    static func read() -> RemovableVolumesPermission.Access {
        RemovableVolumesPermission.access(preflight: preflight.map { $0(service, nil) })
    }
}
