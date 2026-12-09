/// Removable Volumes, macOS's permission for an app to read and write external drives (TCC's
/// kTCCServiceSystemPolicyRemovableVolumes; System Settings › Privacy & Security › Files & Folders, where
/// Sill shows once macOS has asked). Sill needs it for the Apps list's look at external drives (#370:
/// the second look, when a device connects) and for a files folder on one (#391). macOS asks by itself,
/// with Packaging/Info.plist's NSRemovableVolumesUsageDescription, the first time Sill reads such a
/// drive; Sill never asks. What Settings › Permissions shows of it (AGENT-RULES rule 16, Noah,
/// 2026-11-29: every permission has its row), and the files section's warning while it is refused.
/// Pure (values in, words out), so Tests/checks/permission-rows lists every state; the live answer is
/// RemovableVolumesAccess's, which never prompts.
enum RemovableVolumesPermission {
    /// What macOS says of Sill: allowed, refused, not asked yet, or `unknown` where TCC's preflight is
    /// not found (no answer to show).
    enum Access: Equatable, Sendable { case allowed, denied, notAsked, unknown }

    /// TCC's preflight answer (0 allowed, 1 refused, anything else not yet asked), nil where it is not found.
    static func access(preflight: Int32?) -> Access {
        guard let preflight else { return .unknown }
        switch preflight {
        case 0: return .allowed
        case 1: return .denied
        default: return .notAsked
        }
    }

    /// What the row shows at its right.
    enum Status: Equatable {
        /// The other rows' "Allowed" with a green check.
        case allowed
        /// A button to Files & Folders; `warning`: the other rows' orange triangle before it.
        case button(String, warning: Bool)
        /// Plain words, no button: Sill is not listed in Files & Folders until macOS has asked.
        case words(String)
    }

    static func status(_ access: Access) -> Status {
        switch access {
        case .allowed: return .allowed
        case .denied: return .button(openSettings, warning: true)
        case .notAsked: return .words(notAsked)
        case .unknown: return .button(openSettings, warning: false)
        }
    }

    // Settings › Permissions, the row in the form of Screen Recording's and Accessibility's
    static let title = String(localized: "Removable Volumes")
    static let explanation = String(localized: "Lets Sill show the apps on your external drives on your iPhone or iPad, and save files from devices to a folder on one. macOS asks the first time Sill needs it.")
    static let allowed = String(localized: "Allowed")
    static let openSettings = String(localized: "Open System Settings…")
    static let notAsked = String(localized: "Not asked yet")
    /// Privacy & Security › Files & Folders (PermissionsModel.openPrivacyPane).
    static let anchor = "Privacy_FilesAndFolders"

    /// Whether a files folder may be on another disk: a path under /Volumes/. The path alone: a look at
    /// the folder itself could make macOS ask.
    static func onAnotherDisk(_ path: String?) -> Bool {
        guard let path, path.hasPrefix("/Volumes/") else { return false }
        return !path.dropFirst("/Volumes/".count).isEmpty
    }

    /// Under Settings › General's files section while its folder may be on another disk and macOS has
    /// refused Sill Removable Volumes, else nil.
    static func filesWarning(folderPath: String?, access: Access) -> String? {
        guard access == .denied, onAnotherDisk(folderPath) else { return nil }
        return filesRefused
    }
    static let filesRefused = String(localized: "If this folder is on an external drive, Sill can’t save files there. Allow Removable Volumes in Settings › Permissions.")
}
