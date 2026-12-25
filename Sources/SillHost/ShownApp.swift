import Foundation

/// The app a window is listed under on a device: the name beside its thumbnail and the bundle identifier its icon goes by.
///
/// ScreenCaptureKit names the process that owns a window. For most windows that is the app a person knows. For some it is
/// a helper the app keeps inside its own bundle, which draws the app's windows for it: Steam's windows, Big Picture Mode
/// among them, belong to "Steam Helper" (…/Steam/Contents/Frameworks/Steam Helper.app: an agent with no place in the Dock
/// and no icon file), so a device's thumbnail said "Steam Helper" beside macOS's blank icon, and the Apps list did not
/// count Steam as open (Noah, 2026-12-25). Such a window is the enclosing app's.
///
/// A helper (`identity`): a process macOS gives no place in the Dock (an agent or a background process, not a regular
/// app) whose bundle lies inside an application's. An app kept inside another's bundle that is an app of its own
/// (Simulator inside Xcode, a virtual machine's inside its maker's, Docker Desktop inside Docker) has its Dock icon and
/// stays itself; so does every app that lies in no other's bundle, an agent's settings window too.
///
/// The app it is listed under: the nearest enclosing bundle that is an application (`enclosing`; its Info.plist says
/// APPL), whatever its directory is called: Steam's is "Steam", with no ".app".
///
/// Only what a device is told changes: the Mac's own log, its capture and its sound go by the process as before.
/// Pure, on plain values (WindowCatalog reads the bundles): Tests/checks/shown-app.
enum ShownApp {
    /// What a device is told of a window's app.
    struct Identity: Equatable {
        var name: String
        var bundleID: String
    }

    /// The process that owns a window, as macOS knows it.
    struct Owner: Equatable {
        var name: String
        var bundleID: String
        /// Its bundle's place on disk (NSRunningApplication.bundleURL); nil for a process with none.
        var bundlePath: String?
        /// It has a place in the Dock (NSApplication.ActivationPolicy.regular).
        var regular: Bool
    }

    /// A directory read as a bundle.
    struct Bundle: Equatable {
        /// An application's (CFBundlePackageType APPL): not a framework's, a plug-in's or a service's.
        var isApp: Bool
        var bundleID: String
        /// As a person knows it: its name while it runs, else its Info.plist's.
        var name: String
    }

    /// The directories whose `Contents` the bundle at `path` lies in, nearest first:
    /// "/a/Steam/Contents/Frameworks/Steam Helper.app" has "/a/Steam". None for a bundle in no other's.
    static func enclosing(_ path: String) -> [String] {
        let parts = path.split(separator: "/", omittingEmptySubsequences: true)
        guard parts.count >= 3 else { return [] }
        // The last part is the bundle itself; a "Contents" needs a directory above it and something below.
        return (1..<(parts.count - 1)).reversed().filter { parts[$0] == "Contents" }.map { "/" + parts[..<$0].joined(separator: "/") }
    }

    /// What a window of `owner` is listed under. `bundle` reads a directory as a bundle, nil where it is none.
    static func identity(of owner: Owner, bundle: (String) -> Bundle?) -> Identity {
        let own = Identity(name: owner.name, bundleID: owner.bundleID)
        guard !owner.regular, let path = owner.bundlePath else { return own }
        for outer in enclosing(path) {
            guard let b = bundle(outer), b.isApp, !b.bundleID.isEmpty, !b.name.isEmpty else { continue }
            return Identity(name: b.name, bundleID: b.bundleID)
        }
        return own
    }

    /// Sill.log's line, once for each helper while the host runs, so that the log says whose windows a device sees under
    /// another name.
    static func line(owner: Owner, as shown: Identity) -> String {
        "Catalog: \(owner.name)'s windows are listed as \(shown.name)'s (\(shown.bundleID)): it is a helper inside that app's bundle, with no place in the Dock."
    }
}
