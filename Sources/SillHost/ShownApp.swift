import Foundation

/// The app a window is listed under on a device: the name beside its thumbnail and the bundle identifier its icon goes by.
///
/// ScreenCaptureKit names the process that owns a window. For most windows that is the app a person knows. For some it is
/// a helper the app keeps inside its own bundle, which draws the app's windows for it: Steam's windows, Big Picture Mode
/// among them, belong to "Steam Helper" (…/Steam/Contents/Frameworks/Steam Helper.app: an agent with no place in the Dock
/// and no icon file), so a device's thumbnail said "Steam Helper" beside macOS's blank icon, the Apps list did not count
/// Steam as open, and Steam opened from a device "showed no window" (Noah, 2026-12-25). Such a window is the enclosing
/// app's.
///
/// A helper (`identity`): a process macOS gives no place in the Dock (an agent or a background process, not a regular
/// app) whose bundle lies inside an application's. An app kept inside another's bundle that is an app of its own
/// (Simulator inside Xcode, a virtual machine's inside its maker's, Docker Desktop inside Docker) has its Dock icon and
/// stays itself; so does every app that lies in no other's bundle, an agent's settings window too. One inside macOS's own
/// interface (the Dock's helpers inside the Dock: CatalogWindows.systemInterface) stays itself as well: that is no app.
///
/// The app it is listed under: the nearest enclosing bundle that is an application (`enclosing`; its Info.plist says
/// APPL), whatever its directory is called: Steam's is "Steam", with no ".app".
///
/// What a device is told changes (the list, its icons, whose menus they are, the Apps list's Last Used: `used`), and which processes are
/// asked for an app's windows when a device picks the app (`processes`). Sill.log's lines about a window, its capture and its sound go by the process that owns it, as before.
/// Pure, on plain values (WindowCatalog reads the bundles): Tests/checks/shown-app.
enum ShownApp {
    /// What a device is told of a window's app.
    struct Identity: Equatable {
        var name: String
        var bundleID: String
        /// The enclosing app's bundle on disk; nil for a window listed under its own process.
        var enclosing: String? = nil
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
            if CatalogWindows.systemInterface.contains(b.bundleID.lowercased()) { return own }
            return Identity(name: b.name, bundleID: b.bundleID, enclosing: outer)
        }
        return own
    }

    /// The app that is in use while `owner` is in front, by the bundle identifier the Apps list knows it by (its Last Used, AppUseRecord):
    /// the app a helper draws the windows of, else the process itself where it has a place in the Dock. Nil for any other agent.
    static func used(_ owner: Owner, bundle: (String) -> Bundle?) -> String? {
        let its = identity(of: owner, bundle: bundle)
        return (owner.regular || its.enclosing != nil) && !its.bundleID.isEmpty ? its.bundleID : nil
    }

    /// The name an Info.plist gives an app: its display name, else its bundle name, else its directory's without ".app".
    static func name(display: String?, bundle: String?, path: String) -> String {
        for name in [display, bundle] { if let name, !name.isEmpty { return name } }
        let last = path.split(separator: "/").last.map(String.init) ?? ""
        return last.hasSuffix(".app") ? String(last.dropLast(4)) : last
    }

    /// Which of the running processes with an app's bundle identifier is the app: the one with a place in the Dock, else
    /// the first. Steam's game overlay is a second process with Steam's own identifier, an agent.
    static func lead(_ regular: [Bool]) -> Int? { regular.firstIndex(of: true) ?? (regular.isEmpty ? nil : 0) }

    /// The processes asked for an app's windows, in this order: the app's own, then each other one a window listed under it
    /// belongs to (`owners`, in the list's order), once each.
    static func processes(own: Int32?, owners: [Int32]) -> [Int32] {
        var out: [Int32] = []
        for pid in [own].compactMap({ $0 }) + owners where !out.contains(pid) { out.append(pid) }
        return out
    }

    /// Which copy of an app a running one is opened again by, to ask it for a window as its Dock icon would: its own bundle
    /// when macOS opens it (`running`, a directory called "….app"), else the copy macOS or the Apps list knows. Steam runs
    /// from a directory with no ".app", which macOS refuses to open ("it is corrupt").
    static func opens(running: String?, known: [String?]) -> String? {
        ([running] + known).compactMap { $0 }.first { $0.hasSuffix(".app") || $0.hasSuffix(".app/") } ?? running
    }

    /// Sill.log's line, once for each helper while the host runs, so that the log says whose windows a device sees under
    /// another name.
    static func line(owner: Owner, as shown: Identity) -> String {
        "Catalog: \(owner.name)'s windows are listed as \(shown.name)'s (\(shown.bundleID)): it is a helper inside that app, with no place in the Dock."
    }
}
