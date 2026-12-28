import Foundation
import CoreGraphics

/// Open Apps on the Virtual Desktop (HostConfig.virtualDesktopApps, on by default). Noah, 2026-11-29, whole: "I'd also like
/// to have a settings toggle (on by default) when the app launcher is used when virtual desktop is selected, it launches it
/// on the virtual desktop instead of in its own window." Asked whether an app open already moves its window over, whether
/// only the Apps list follows it, and whether a device shows the switch: "1) Window should move over 2) Apps list only
/// 3) Shown on the device too".
///
/// - **When** (`route`): an app picked from a device's Apps list (kind 7) while the switch is on and the stream shows the
///   Virtual Desktop goes there, and nothing is picked: the devices stay on it. Anywhere else, or with the switch off, it
///   is picked as before (StreamCoordinator's `pendingLaunch`). A tapped thumbnail (kind 4) picks as before, always.
/// - **Which window** (`choose`): one of the app's on the Virtual Desktop already is brought forward there; else its main
///   window, else its frontmost, a standard one not in full screen, is moved over; one in full screen on a real screen is
///   the person's own Space and is never moved (picked as before instead). An app with no such window on screen is opened
///   (as before, without taking focus) and its first standard window is waited for (`Waits`, 30 s): a splash or a panel is
///   not taken for it.
/// - **Where** (`placed`): no larger than the Virtual Desktop's visible area each way, at the same share of the room as on
///   its own display (DesktopWindowLedger.place), and it comes forward there (the coordinator activates its app and makes
///   it key: on the Desktop a device's keys go to the Mac's active app, so it could not type into it otherwise).
/// - **And back** (`Homes`, `moveAllOut`): a window brought over goes back where it was (its own frame, its own display)
///   when the Virtual Desktop goes, where the others left on it go to the main display (DesktopWindowLedger), and comes
///   back with them when it returns. One moved off it on the Mac meanwhile, or closed, is forgotten.
/// - A move Accessibility refuses, or no Accessibility at all, is picked as before, with one line.
///
/// Pure (Foundation, CoreGraphics): the moves go through DesktopWindowLedger.Access (WindowSizer.DesktopWindows on the Mac,
/// a test host's said windows in `TestApps`, a stand-in Mac in the check). Tests/checks/vd-apps.
enum VirtualDesktopApps {
    // MARK: Where a launch goes

    /// Where an app picked from a device's Apps list goes.
    enum Route: Equatable {
        /// As before: opened, and its first window picked for the devices (each streams it alone).
        case pick
        /// On the Virtual Desktop: nothing picked, the devices stay on it.
        case virtualDesktop
    }

    /// Open Apps on the Virtual Desktop on (`appsOn`), the stream showing the Virtual Desktop now (`shown`: the Desktop on
    /// its stop, a device connected, this Mac unlocked) and its display there in that role (`exists`: made; a test host's
    /// said one): the Virtual Desktop. Anything else: picked, as before.
    static func route(appsOn: Bool, shown: Bool, exists: Bool) -> Route {
        appsOn && shown && exists ? .virtualDesktop : .pick
    }

    // MARK: Which window

    /// One of the app's windows on screen, as the window server orders them (front to back), with what Accessibility says.
    struct Window: Equatable {
        var id: CGWindowID
        /// Global CG points, top-left origin.
        var frame: CGRect
        /// The app's main window (AXMain).
        var main = false
        /// A standard window (AXStandardWindow): not a panel, sheet, dialog, palette or splash, nor one with no
        /// Accessibility window to move it by.
        var standard = true
        /// In a full-screen Space.
        var fullScreen = false

        init(id: CGWindowID, frame: CGRect, main: Bool = false, standard: Bool = true, fullScreen: Bool = false) {
            self.id = id; self.frame = frame; self.main = main; self.standard = standard; self.fullScreen = fullScreen
        }
    }

    /// The window of an app that comes to the Virtual Desktop.
    enum Choice: Equatable {
        /// On it already: brought forward there, nothing moved.
        case there(CGWindowID)
        /// On a real screen: moved over.
        case move(CGWindowID)
        /// Only in full screen on a real screen (the person's own Space): never moved; picked as before.
        case fullScreen(CGWindowID)
        /// None on screen to bring (none standard): the app is asked for one, and its first is waited for.
        case none
    }

    /// `windows` front to back; `virtualDesktop` its bounds; `screens` every display's, the Virtual Desktop's among them. A
    /// standard window on it already (more of it there than anywhere, as the window server sees it: DesktopWindowLedger.isOn),
    /// the frontmost of those; else the main window, else the frontmost, of those not in full screen; else one in full
    /// screen, said so; else none.
    static func choose(_ windows: [Window], virtualDesktop vd: CGRect, among screens: [CGRect]) -> Choice {
        let standard = windows.filter(\.standard)
        if let w = standard.first(where: { DesktopWindowLedger.isOn($0.frame, vd, among: screens) }) { return .there(w.id) }
        let movable = standard.filter { !$0.fullScreen }
        if let w = movable.first(where: \.main) ?? movable.first { return .move(w.id) }
        if let w = standard.first(where: \.main) ?? standard.first { return .fullScreen(w.id) }
        return .none
    }

    // MARK: Where it goes

    /// Where a window at `frame`, in the visible area `from` of the display it is on, goes on the Virtual Desktop, whose
    /// visible area is `to`: no larger than it each way (a side larger held to it, the corner then at the area's), and
    /// otherwise at the same share of the room each way as where it was (DesktopWindowLedger.place: flush right stays
    /// flush right, the middle the middle), in whole points.
    static func placed(_ frame: CGRect, from: CGRect, to: CGRect) -> CGRect {
        let spot = DesktopWindowLedger.place(frame, from: from, to: to)
        return CGRect(x: spot.minX, y: spot.minY, width: min(frame.width, to.width.rounded(.down)),
                      height: min(frame.height, to.height.rounded(.down)))
    }

    /// Whether `placed` made it smaller.
    static func fitted(_ frame: CGRect, to area: CGRect) -> Bool {
        frame.width > area.width.rounded(.down) || frame.height > area.height.rounded(.down)
    }

    /// What became of a window brought onto the Virtual Desktop.
    enum Brought: Equatable {
        /// On it now, at this frame as the app took it (read back).
        case moved(CGRect)
        /// Not on it: Accessibility refused the move, or the app kept it where it was.
        case refused
        /// No frame: closed meanwhile, or its app does not answer.
        case gone
    }

    /// One window on a real screen onto the Virtual Desktop (`virtualDesktop` its bounds, `area` its visible area, `screens`
    /// every display's bounds): its frame read, put at `placed` (from its own display's visible area), read back and judged
    /// on it as the window server would (`isOn`); the frame it had kept in `homes` once it is there.
    static func bring<A: DesktopWindowLedger.Access>(_ id: CGWindowID, _ w: A.W, virtualDesktop vd: CGRect, area: CGRect,
                                                      screens: [CGRect], on a: inout A, homes: inout Homes) -> Brought {
        guard let frame = a.frame(w) else { return .gone }
        let from = a.visibleArea(around: frame).flatMap { $0.intersects(frame) ? $0 : nil } ?? frame
        _ = a.put(w, at: placed(frame, from: from, to: area))
        guard let took = a.frame(w), DesktopWindowLedger.isOn(took, vd, among: screens) else { return .refused }
        homes.brought(id, from: frame)
        return .moved(took)
    }

    // MARK: And back

    /// The windows Sill brought onto the Virtual Desktop for an app picked from the Apps list, each with the frame it had
    /// where it was: as the Virtual Desktop goes they go back there (`moveAllOut`), not to the main display's share, and
    /// they come back with the others when it returns (DesktopWindowLedger's book). In memory only, as the book.
    struct Homes: Equatable {
        private(set) var frames: [CGWindowID: CGRect] = [:]

        var isEmpty: Bool { frames.isEmpty }
        func home(_ id: CGWindowID) -> CGRect? { frames[id] }

        /// Window `id` was brought over from `frame` (a window brought again was elsewhere since: its home is where it was
        /// this time).
        mutating func brought(_ id: CGWindowID, from frame: CGRect) { frames[id] = frame }

        /// Only `ids` are on the Virtual Desktop now: any other was moved off it on the Mac, or closed, and is forgotten.
        mutating func keep(_ ids: Set<CGWindowID>) { frames = frames.filter { ids.contains($0.key) } }
    }

    /// A window Sill brought over goes back where it was as the Virtual Desktop goes: DesktopWindowLedger's way out (out
    /// of full screen first; one that will not leave is left to macOS), to `home` in place of the main display's share,
    /// read back and kept in `book`, so it comes back to its place on the Virtual Desktop when that returns. One that
    /// cannot be resized refuses its size and goes all the same: it went when it is at its home's corner. `wasFull` as
    /// DesktopWindowLedger.moveOut's.
    static func goHome<A: DesktopWindowLedger.Access>(_ id: CGWindowID, _ w: A.W, home: CGRect, area: CGRect, on a: inout A,
                                                       into book: inout DesktopWindowLedger.Book<A.W>,
                                                       wasFull: Bool = false) -> DesktopWindowLedger.Went {
        let full = wasFull || a.isFullScreen(w)
        if a.isFullScreen(w), !a.leaveFullScreen(w) { return .fullScreen }
        guard let frame = a.frame(w) else { return .gone }
        let done = a.put(w, at: home)
        let took = a.frame(w)
        // A window that cannot be resized refuses the size and still goes: judged by where it is then.
        guard done || took.map({ WindowRestore.same($0.origin, home.origin) }) == true else { return .refused }
        book.movedOut(id, handle: w, entry: DesktopWindowLedger.Entry(was: frame, area: area, put: took ?? home, fullScreen: full))
        return .moved(took ?? home)
    }

    /// The windows on the Virtual Desktop once those in full screen there (`full`) were asked out of it: they, then the others
    /// the list has `then`, which a full-screen Space kept out of it (they were left to macOS, and their homes forgotten). A
    /// window just out of full screen may be on no list for a moment, so `full` is kept whatever the list says.
    static func uncovered<W>(_ full: [(id: CGWindowID, w: W)], then: [(id: CGWindowID, w: W)]) -> [(id: CGWindowID, w: W)] {
        full + then.filter { t in !full.contains { $0.id == t.id } }
    }

    /// Every window on the Virtual Desktop out as it goes (`windows`, its visible area `area`): those Sill brought over back
    /// where they were (`goHome`), the rest to the main display's visible area `mainArea` as before
    /// (DesktopWindowLedger.moveAllOut). `homes` keeps only the windows on it: one moved off it on the Mac, or closed, is the
    /// person's. How many of the rest moved, of how many (the removal's line), and how many went back where they were.
    static func moveAllOut<A: DesktopWindowLedger.Access>(_ windows: [(id: CGWindowID, w: A.W)], homes: inout Homes, area: CGRect,
                                                           mainArea: CGRect, on a: inout A,
                                                           into book: inout DesktopWindowLedger.Book<A.W>,
                                                           full: Set<CGWindowID> = []) -> (moved: Int, of: Int, home: Int) {
        homes.keep(Set(windows.map { $0.id }))
        var home = 0
        var rest: [(id: CGWindowID, w: A.W)] = []
        for (id, w) in windows {
            guard let frame = homes.home(id) else { rest.append((id, w)); continue }
            if case .moved = goHome(id, w, home: frame, area: area, on: &a, into: &book, wasFull: full.contains(id)) { home += 1 }
        }
        let n = DesktopWindowLedger.moveAllOut(rest, area: area, mainArea: mainArea, on: &a, into: &book, full: full)
        return (n.moved, n.of, home)
    }

    // MARK: The wait for a window

    /// The apps opened to go on the Virtual Desktop whose first window has not come yet, each with when it was asked and by
    /// which device: one is taken by its first standard window on screen within `seconds`; then it is forgotten, and a
    /// window it opens later stays where macOS puts it.
    struct Waits: Equatable {
        static let seconds: Double = 30
        struct Ask: Equatable {
            var at: Double
            var device: String
        }
        private(set) var asked: [String: Ask] = [:]

        var isEmpty: Bool { asked.isEmpty }
        /// The apps waited for, in name order.
        var bundleIDs: [String] { asked.keys.sorted() }

        mutating func ask(_ bundleID: String, at now: Double, by device: String) { asked[bundleID] = Ask(at: now, device: device) }
        /// Its window came (or it was asked for again): waited for no more.
        mutating func took(_ bundleID: String) { asked[bundleID] = nil }
        /// The apps whose wait of `seconds` had ended by `now`, taken out in name order, for their lines.
        mutating func expire(at now: Double, seconds: Double = VirtualDesktopApps.Waits.seconds) -> [String] {
            let out = asked.filter { now - $0.value.at >= seconds }.keys.sorted()
            for b in out { asked[b] = nil }
            return out
        }
        /// Every app waited for, taken out in name order (the lock, the Virtual Desktop gone).
        mutating func clear() -> [String] {
            defer { asked = [:] }
            return bundleIDs
        }
    }

    // MARK: The lines (Sill.log: an app's name, never a window's title)

    /// "Virtual Desktop: opening Notes there for iPad mini; its first window goes onto it when it appears."
    static func openingLine(app: String, device: String) -> String {
        "Virtual Desktop: opening \(app) there for \(device); its first window goes onto it when it appears."
    }

    /// "Virtual Desktop: Mail's window moved onto it for iPad mini, from (40,60,1600×1000) to (0,33,1218×767), made to fit."
    static func movedLine(app: String, from: CGRect, to: CGRect, fitted: Bool, device: String) -> String {
        "Virtual Desktop: \(app)'s window moved onto it for \(device), from \(WindowRestore.text(from)) to \(WindowRestore.text(to))"
            + (fitted ? ", made to fit." : ".")
    }

    /// "Virtual Desktop: Mail's window is on it already; brought forward for iPad mini."
    static func thereLine(app: String, device: String) -> String {
        "Virtual Desktop: \(app)'s window is on it already; brought forward for \(device)."
    }

    /// Why a window is picked as before instead.
    enum Why: Equatable {
        /// Accessibility did not move it there.
        case refused
        /// This Mac has not given Sill Accessibility.
        case noAccessibility
        /// Its window is in full screen on a real screen.
        case fullScreen

        var words: String {
            switch self {
            case .refused: return "Accessibility did not move it there"
            case .noAccessibility: return "Sill needs Accessibility to move windows"
            case .fullScreen: return "its window is in full screen"
            }
        }
    }

    /// "Virtual Desktop: Keynote's window stays where it is (Accessibility did not move it there); picked it as before."
    static func pickedLine(app: String, why: Why) -> String {
        "Virtual Desktop: \(app)'s window stays where it is (\(why.words)); picked it as before."
    }

    /// "Virtual Desktop: Pages showed no window within 30 s; one it opens later stays where macOS puts it."
    static func expiredLine(app: String, seconds: Double) -> String {
        "Virtual Desktop: \(app) showed no window within \(Int(seconds.rounded())) s; one it opens later stays where macOS puts it."
    }

    /// "Virtual Desktop: it went before Pages's window came; that window stays where macOS puts it."
    static func goneBeforeLine(app: String) -> String {
        "Virtual Desktop: it went before \(app)'s window came; that window stays where macOS puts it."
    }

    /// "Virtual Desktop: no device looks at it any more; Pages's window stays where macOS put it."
    static func lookedAwayLine(app: String) -> String {
        "Virtual Desktop: no device looks at it any more; \(app)'s window stays where macOS put it."
    }

    /// "Virtual Desktop: 1 window opened on it from a device went back where it was."; nil for none.
    static func homeLine(_ n: Int) -> String? {
        guard n > 0 else { return nil }
        return n == 1 ? "Virtual Desktop: 1 window opened on it from a device went back where it was."
                      : "Virtual Desktop: \(n) windows opened on it from a device went back where they were."
    }

    // MARK: TEST ONLY (a --synthetic host with SILL_TEST_VIRTUAL_DESKTOP: nothing opened, moved or activated)

    static let testVariable = "SILL_TEST_VD_APPS"

    /// TEST ONLY: `SILL_TEST_VD_APPS` on a test host whose Virtual Desktop is only said: test apps (bundle IDs
    /// "me.saffer.sill.test.<name>", which no app has) and their windows, only said, so a test client's launch (kind 7)
    /// runs the coordinator's rules for real and nothing on this Mac opens, moves or comes forward. Entries separated by
    /// ";": `Name:closed:WxH@X,Y:AFTER` (not running; its first window appears AFTER seconds after a launch, at that frame
    /// in the test stops' global points), `Name:closed:never` (never shows one), `Name:open:WxH@X,Y[:refuses|:full|:nofull|:stays|:fixed]` (running
    /// with that window on screen; `refuses`: Accessibility refuses its moves; `full`: in full screen; `nofull`: its app has
    /// no full screen for it; `stays`: it says yes to full screen and never goes; `fixed`: of one size),
    /// `Name:bare:WxH@X,Y:AFTER` (running without a window, its last one closed; one appears AFTER seconds after it is asked
    /// for one), `:fixed` after AFTER for a window of one size, and `wait=S` (the wait for a first window, 1 to 120 s in place
    /// of 30).
    struct TestApps {
        struct App: Equatable {
            var name: String
            var bundleID: String
            var id: CGWindowID
            /// Its window's frame: on screen now (`open`), or where it appears (`closed`); nil: it never shows one.
            var frame: CGRect?
            var open: Bool
            /// Seconds from a launch to its first window (a closed app's).
            var after: Double
            var refuses = false
            var fullScreen = false
            /// Of one size: it takes a place and no other size (a calculator).
            var fixed = false
            /// Running without a window (closed all the same: its window appears when it is asked for one).
            var bare = false
            /// Its app has no full screen for it, or says yes and it never goes (FullScreenWhere).
            var noFullScreen = false, stays = false
        }

        var apps: [App] = []
        var wait: Double?
        /// The said windows as they are now: the stand-in Mac every move goes through.
        var mac = Said()
        /// The windows moved off the said Virtual Desktop, back when it returns (the coordinator's book is the Mac's).
        var book = DesktopWindowLedger.Book<CGWindowID>()

        func app(_ bundleID: String) -> App? { apps.first { $0.bundleID == bundleID } }

        /// "me.saffer.sill.test.notes" for "Notes".
        static func bundleID(_ name: String) -> String { "me.saffer.sill.test." + name.lowercased() }

        /// A said app picked as before (`route` said so): only said, since no app has its bundle ID.
        static func asBeforeLine(app: String) -> String {
            "Test apps: \(app) picked as before: its first window would stream alone (TEST ONLY: nothing opened or picked)."
        }

        /// The hook as `environment` has it on a host that may take it (`testHost`: --synthetic, never Sill.app's own; `on`:
        /// its Virtual Desktop said, SILL_TEST_VIRTUAL_DESKTOP), and its line at start; nil and no line without the variable,
        /// nil and a line where it is not taken or does not parse (whole, as every TEST ONLY spec here).
        static func read(environment: [String: String], testHost: Bool, on: Bool) -> (apps: TestApps?, line: String?) {
            let variable = VirtualDesktopApps.testVariable
            guard let raw = environment[variable], !raw.isEmpty else { return (nil, nil) }
            guard testHost, on else {
                return (nil, "\(variable) ignored: it needs a --synthetic test host whose Virtual Desktop is only said (SILL_TEST_VIRTUAL_DESKTOP=1).")
            }
            guard let t = parse(raw) else { return (nil, "\(variable)=\(raw) ignored: entries Name:closed:WxH@X,Y:AFTER, Name:closed:never, Name:open:WxH@X,Y[:refuses|:full|:nofull|:stays|:fixed], Name:bare:WxH@X,Y:AFTER (:fixed after AFTER) and wait=S, separated by ;.") }
            let names = t.apps.map { "\($0.name) (\($0.open ? "open" : $0.bare ? "without a window" : "closed"))" }.joined(separator: ", ")
            return (t, "Test apps: \(names) said, never opened, moved or activated (\(variable))"
                       + (t.wait.map { "; the wait for a first window \(Int($0)) s" } ?? "") + ".")
        }

        /// The spec, whole; nil when any entry does not parse, a name repeats, or none is given.
        static func parse(_ raw: String) -> TestApps? {
            var t = TestApps()
            for entry in raw.split(separator: ";").map({ $0.trimmingCharacters(in: .whitespaces) }) where !entry.isEmpty {
                if entry.hasPrefix("wait=") {
                    guard let s = Double(entry.dropFirst(5)), s.isFinite, s >= 1, s <= 120 else { return nil }
                    t.wait = s
                    continue
                }
                let f = entry.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
                guard f.count >= 3, !f[0].isEmpty, f[0].allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }),
                      t.app(bundleID(f[0])) == nil else { return nil }
                var app = App(name: f[0], bundleID: bundleID(f[0]), id: CGWindowID(9001 + t.apps.count), frame: nil, open: f[1] == "open", after: 0)
                switch (f[1], f.count) {
                case ("closed", 3) where f[2] == "never":
                    break
                case ("closed", 4), ("closed", 5), ("bare", 4), ("bare", 5):
                    guard let r = rect(f[2]), let s = Double(f[3]), s.isFinite, s >= 0, s <= 60, f.count == 4 || f[4] == "fixed" else { return nil }
                    app.frame = r; app.after = s; app.fixed = f.count == 5; app.bare = f[1] == "bare"
                case ("open", 3), ("open", 4):
                    guard let r = rect(f[2]) else { return nil }
                    app.frame = r
                    if f.count == 4 {
                        switch f[3] {
                        case "refuses": app.refuses = true
                        case "nofull": app.noFullScreen = true
                        case "stays": app.stays = true
                        case "full": app.fullScreen = true
                        case "fixed": app.fixed = true
                        default: return nil
                        }
                    }
                default:
                    return nil
                }
                t.apps.append(app)
            }
            guard !t.apps.isEmpty else { return nil }
            for a in t.apps where a.open { t.mac.show(a) }
            return t
        }

        /// "1100x700@200,150": a frame in global points.
        static func rect(_ s: String) -> CGRect? {
            let at = s.split(separator: "@").map(String.init)
            guard at.count == 2 else { return nil }
            let wh = at[0].split(separator: "x").compactMap { Double($0) }, xy = at[1].split(separator: ",").compactMap { Double($0) }
            guard wh.count == 2, xy.count == 2, wh[0] > 0, wh[1] > 0, (wh + xy).allSatisfy({ $0.isFinite && abs($0) < 100_000 }) else { return nil }
            return CGRect(x: xy[0], y: xy[1], width: wh[0], height: wh[1])
        }

        /// A closed app's first window, as it appears after a launch (none for one that never shows one).
        mutating func appear(_ bundleID: String) -> Bool {
            guard let a = app(bundleID), a.frame != nil else { return false }
            mac.show(a)
            return true
        }

        /// The app's windows on screen, as the Mac would list them for `choose`.
        func windows(_ bundleID: String) -> [Window] {
            guard let a = app(bundleID), let frame = mac.frames[a.id] else { return [] }
            return [Window(id: a.id, frame: frame, main: true, standard: true, fullScreen: mac.fullScreen.contains(a.id))]
        }

        /// The said windows on `display` (its bounds), as the Mac would list them as it goes.
        func windows(on display: CGRect, among screens: [CGRect]) -> [(id: CGWindowID, w: CGWindowID)] {
            mac.frames.keys.sorted().compactMap { id in
                mac.frames[id].flatMap { DesktopWindowLedger.isOn($0, display, among: screens) ? (id: id, w: id) : nil }
            }
        }

        /// The coordinator's `bringToVirtualDesktop` for a said app (`virtualDesktop` the said one's bounds, `screens` the test
        /// stops'): its said windows through `choose` and `bring` on the stand-in, and the line a Mac would print, said so; nil
        /// when it has no window on screen to bring (still waited for).
        mutating func bring(_ bundleID: String, virtualDesktop vd: CGRect, screens: [CGRect], device: String, homes: inout Homes) -> String? {
            guard let a = app(bundleID) else { return nil }
            mac.screens = screens
            let area = mac.visibleArea(around: vd) ?? vd
            switch VirtualDesktopApps.choose(windows(bundleID), virtualDesktop: vd, among: screens) {
            case .none:
                return nil
            case .there:
                return VirtualDesktopApps.thereLine(app: a.name, device: device) + " (TEST ONLY: said; nothing activated.)"
            case .fullScreen:
                return VirtualDesktopApps.pickedLine(app: a.name, why: .fullScreen) + " (TEST ONLY: said; nothing picked.)"
            case .move(let id):
                let from = mac.frames[id] ?? vd
                switch VirtualDesktopApps.bring(id, id, virtualDesktop: vd, area: area, screens: screens, on: &mac, homes: &homes) {
                case .moved(let took):
                    return VirtualDesktopApps.movedLine(app: a.name, from: from, to: took, fitted: VirtualDesktopApps.fitted(from, to: area), device: device)
                        + " (TEST ONLY: said; nothing moved or activated.)"
                case .refused, .gone:
                    return VirtualDesktopApps.pickedLine(app: a.name, why: .refused) + " (TEST ONLY: said; nothing picked.)"
                }
            }
        }

        /// The said windows off the said Virtual Desktop as it goes (`moveAllOut`, the first stop the main display): how many
        /// of the rest moved, of how many, and the line for those brought over, said so.
        mutating func goOut(virtualDesktop vd: CGRect, main: CGRect, screens: [CGRect], homes: inout Homes) -> (moved: Int, of: Int, line: String?) {
            mac.screens = screens + [vd]
            let area = mac.visibleArea(around: vd) ?? vd, mainArea = mac.visibleArea(around: main) ?? main
            let n = VirtualDesktopApps.moveAllOut(windows(on: vd, among: mac.screens), homes: &homes, area: area, mainArea: mainArea,
                                                  on: &mac, into: &book)
            return (n.moved, n.of, VirtualDesktopApps.homeLine(n.home).map { $0 + " (TEST ONLY: said; nothing moved.)" })
        }

        /// The said windows back on the said Virtual Desktop as it returns (DesktopWindowLedger.bringBack); the line, said
        /// so. `homes` is kept as it is: a window the person kept elsewhere is forgotten the next time it goes (`moveAllOut`).
        mutating func comeBack(virtualDesktop vd: CGRect, screens: [CGRect]) -> String? {
            guard !book.isEmpty else { return nil }
            mac.screens = screens
            let n = DesktopWindowLedger.bringBack(&book, area: mac.visibleArea(around: vd) ?? vd, on: &mac)
            return DesktopWindowLedger.backLine(n).map { $0 + " (TEST ONLY: said; nothing moved.)" }
        }
    }

    /// TEST ONLY: the said windows, as DesktopWindowLedger.Access sees a Mac: every move only changes a frame here, and a
    /// window that `refuses` keeps its own. Each display's visible area is its bounds less a menu bar of 33 points.
    struct Said: DesktopWindowLedger.Access, Equatable {
        var frames: [CGWindowID: CGRect] = [:]
        var fullScreen: Set<CGWindowID> = []
        var refuses: Set<CGWindowID> = []
        var fixed: Set<CGWindowID> = []
        var noFullScreen: Set<CGWindowID> = [], stays: Set<CGWindowID> = []
        /// Seconds paused so far (FullScreenWhere's waits, which take no time here).
        var clock = 0.0
        var names: [CGWindowID: String] = [:]
        /// The displays' bounds (the test stops', the said Virtual Desktop's among them), as the coordinator lists them.
        var screens: [CGRect] = []
        static let menuBar: CGFloat = 33

        mutating func show(_ a: TestApps.App) {
            guard let f = a.frame else { return }
            frames[a.id] = f
            names[a.id] = a.name
            if a.refuses { refuses.insert(a.id) }
            if a.fullScreen { fullScreen.insert(a.id) }
            if a.fixed { fixed.insert(a.id) }
            if a.noFullScreen { noFullScreen.insert(a.id) }
            if a.stays { stays.insert(a.id) }
        }

        func frame(_ w: CGWindowID) -> CGRect? { frames[w] }
        func isFullScreen(_ w: CGWindowID) -> Bool { fullScreen.contains(w) }
        func isListed(_ w: CGWindowID) -> Bool { frames[w] != nil }
        func visibleArea(around r: CGRect) -> CGRect? {
            func overlap(_ d: CGRect) -> CGFloat { let i = d.intersection(r); return i.isNull ? 0 : i.width * i.height }
            guard let d = screens.max(by: { overlap($0) < overlap($1) }) else { return nil }
            return CGRect(x: d.minX, y: d.minY + Self.menuBar, width: d.width, height: max(0, d.height - Self.menuBar))
        }
        mutating func setPosition(_ w: CGWindowID, _ p: CGPoint) -> WindowRestore.Write {
            guard var f = frames[w] else { return .refused(-25202) }
            if refuses.contains(w) { return .refused(-25200) }
            f.origin = p; frames[w] = f
            return .done
        }
        mutating func setSize(_ w: CGWindowID, _ s: CGSize) -> WindowRestore.Write {
            guard var f = frames[w] else { return .refused(-25202) }
            if refuses.contains(w) || fixed.contains(w) { return .refused(-25200) }
            f.size = s; frames[w] = f
            return .done
        }
        mutating func put(_ w: CGWindowID, at frame: CGRect) -> Bool {
            guard let old = frames[w] else { return true }
            if refuses.contains(w) { return false }
            frames[w] = fixed.contains(w) ? CGRect(origin: frame.origin, size: old.size) : frame
            return !fixed.contains(w) || old.size == frame.size
        }
        func name(_ w: CGWindowID) -> String { names[w] ?? "?" }
        mutating func leaveFullScreen(_ w: CGWindowID) -> Bool {
            fullScreen.remove(w)
            return true
        }
        mutating func goFullScreen(_ w: CGWindowID) -> Bool {
            fullScreen.insert(w)
            return true
        }
    }
}
