/// What a window staged on Sill's virtual display is captured with (issue #331). Pure: `applications` are the running
/// copies of the window's app as LaunchServices lists them and `windows` the on-screen windows, the same kinds of
/// input at staging and at every catalog poll (WindowCatalog.CaptureSnapshot), or the two judgements could disagree
/// and restart the capture every poll.
///
/// The only copy of its app running (main's path): its app's filter, which follows the app's menus, popovers, sheets
/// and tooltips the moment they open. Another process of the same bundle identifier running (a second copy: `open
/// -n`, a second profile or data folder): ScreenCaptureKit's app filter, by every sign, goes by the bundle identifier
/// and left this copy's windows out, a blank picture. Then the capture is the whole of Sill's display but Sill's own
/// windows and macOS's own interface (`leavesOut`): nothing on the stage but the staged window and what it opens
/// (the stage's eviction scan sends everything else home), so the copy's menus show the moment macOS draws them,
/// with no list of its windows to keep and no restart when they come and go (Noah, 2026-11-12: a menu that waited
/// for the catalog's next look and restarted the stream "is not acceptable"). A window with no owner: itself alone.
struct StageCaptureWindows: Equatable {
    struct Application: Equatable {
        let pid: Int32
        let bundleID: String
    }

    struct Window {
        let id: UInt32
        let owner: Application?
    }

    enum Filter: Equatable {
        /// The app's own filter: the only copy of its app running.
        case application(Int32)
        /// Another copy runs: everything on Sill's display but what `leavesOut` names.
        case display
        /// A window with no owner: itself alone.
        case window(UInt32)
    }

    let selectedID: UInt32
    let filter: Filter

    init(selected: Window, applications: [Application], windows: [Window]) {
        selectedID = selected.id
        guard let owner = selected.owner else {
            filter = .window(selected.id)
            return
        }
        let owners = applications + windows.compactMap(\.owner)
        let collision = !owner.bundleID.isEmpty && owners.contains {
            $0.pid != owner.pid && $0.bundleID.lowercased() == owner.bundleID.lowercased()
        }
        filter = collision ? .display : .application(owner.pid)
    }

    /// The apps a `.display` capture leaves out: this process (Sill's Settings, its log, the pairing window with its
    /// code) and macOS's own interface, whatever lands on Sill's display (CatalogWindows.systemInterface: the
    /// wallpaper, whose place behind the window's corners stays the stream's black background, the Dock, Stage
    /// Manager, Control Center, the menu bar's extras, notifications, the screenshot tools).
    static func leavesOut(_ app: Application, ownPID: Int32) -> Bool {
        app.pid == ownPID || CatalogWindows.systemInterface.contains(app.bundleID.lowercased())
    }
}
