import Foundation

/// What the app does with a quick launch (QuickOpen.Request), pure: which Mac it may go to and how it gets there (`begin`),
/// what it asks of the Mac at each of its window lists (`decide`), and what this device remembers of a Mac for it (`Memory`).
/// StreamClient+QuickOpen carries it out. Checked by Tests/checks/quick-open.
///
/// It does only what the person's own taps would: the Mac's row on the connect screen (so the same key is asked for, the same
/// words show, and an unpaired or refused Mac is never dialled), then a thumbnail, an app in the Apps list or the Desktop
/// button. Anything the person taps meanwhile ends it.
enum QuickOpenPolicy {
    // MARK: - To the Mac

    enum Begin: Equatable {
        /// A Mac not saved here, or one that has to be paired again: Sill is in front, on what it showed.
        case nothing
        /// Connected to that Mac already.
        case here
        /// Its row dialled as soon as the connect screen lists it.
        case connect
        /// The same, after the session with another Mac has ended.
        case leaveFirst
    }

    /// `usable`: saved on this device, its key known and not refused. `pairing`: a pairing is under way or waits for the
    /// person, which a tap from outside must not take away. `session`: the connected Mac's ID (nil: none, or one not saved).
    static func begin(usable: Bool, pairing: Bool, connected: Bool, session: String?, macID: String) -> Begin {
        guard usable, !pairing else { return .nothing }
        guard connected else { return .connect }
        return session == macID ? .here : .leaveFirst
    }

    /// The Mac's row to dial: one a browser lists before the Remote one, which comes only once the network had its say. A
    /// listed row counts only once a tap on it would dial it pinned to the saved key (`pinned`). Until then it is waited for: a
    /// browser can list a Mac a moment before that Mac's record, which says how its door speaks, and the row reads "Update
    /// Sill" meanwhile. One that would ask to pair stays the person's to tap.
    static func row(_ rows: [(macID: String?, remote: Bool, pinned: Bool)], macID: String) -> Int? {
        rows.firstIndex { $0.macID == macID && !$0.remote && $0.pinned } ?? rows.firstIndex { $0.macID == macID && $0.remote }
    }

    // MARK: - On the Mac

    enum Showing: Equatable { case nothing, desktop, window(UInt32) }

    struct Window: Equatable {
        var id: UInt32
        var app: String
        var title: String
        var minimized = false
    }

    /// The facts of a window list the rule reads: what streams, the windows, the Desktop's stops (`stops`, the one shown and
    /// the Virtual Desktop's, from 1), whether the Desktop button first comes back from an app in full screen, and whether the
    /// Mac is locked.
    struct List: Equatable {
        var showing: Showing
        var windows: [Window] = []
        var stops: Int?
        var stop: Int?
        var virtual: Int?
        var returns = false
        var locked = false
        /// The Mac takes the Virtual Desktop by its name (WindowList.desktopByName).
        var byName = false
        /// This device's Start on the Virtual Desktop is on, and the Mac takes it.
        var startsOnVirtual = false
    }

    /// A quick launch under way. Times are seconds of the system's uptime.
    struct Pending: Equatable {
        var target: QuickOpen.Target
        var macID: String
        var since: Double
        /// Its Mac's row was dialled, or there was a session with it already.
        var dialled = false
        /// Whether the Mac is known to hear this device: false for a session from before the tap, until the Mac answers a ping
        /// sent after it (`heard`). While Sill was away iOS may have closed its connection, which it says only a moment later.
        var answers = true
        /// The Desktop button's steps sent, the stop the last one goes to and when it went.
        var steps = 0
        var expects: Int?
        var stepAt: Double = 0
        /// Its Mac's session was there at the tap: what shows was not chosen by the connection just made.
        var there = false
        /// How often the last step went out again, for a Mac that did not show it.
        var again = 0
        var cameBack = false
    }

    enum Action: Equatable {
        case none
        /// The Desktop asked for.
        case desktop
        /// A window's thumbnail, as tapped.
        case pick(UInt32)
        /// An app, as tapped in the Apps list.
        case open(String)
        /// The Desktop button, as tapped while the Desktop streams.
        case step
        /// The same step once more: the Mac did not show the last one.
        case stepAgain
        /// The Virtual Desktop, by its name.
        case virtualDesktop
    }

    /// A tap that has not come to its Mac's Desktop by now is over, so nothing changes under the person later.
    static let lasts = 60.0
    /// A step the Mac has not shown by now is the last: the Mac refused it, or its display does not come.
    static let stepLasts = 6.0
    /// A step not shown by now goes out again, `stepTries` times at most. A Mac from before `byName` drops one, without a word,
    /// that comes while its picture changes, and just after its first start the Desktop starts once more at the display's own
    /// rate: on 2026-12-27 a step from a 75 Hz display was lost each time, one from a 60 Hz display never.
    static let stepAgain = 3.0, stepTries = 2
    /// One onto the Virtual Desktop is given longer: the Mac may be making its display.
    static let virtualAgain = 4.0

    /// A quick launch on the session there is already: nothing is asked of it before `answers`.
    static func here(_ target: QuickOpen.Target, macID: String, since: Double) -> Pending {
        Pending(target: target, macID: macID, since: since, dialled: true, answers: false, there: true)
    }

    /// Whether the person's click, key or scroll ends it. Not while nothing streams, when the Mac has nowhere to put one: a
    /// finger on the black screen while the Virtual Desktop is made. Nor typed at the Mac's lock screen, on the way there.
    static func inputEnds(streaming: Bool, locked: Bool) -> Bool { streaming && !locked }

    /// The Mac's answer to a ping that this device sent at `sent` (uptime): one from before the tap says nothing of now.
    static func heard(_ p: Pending, sent: Double) -> Pending {
        var p = p
        if sent >= p.since { p.answers = true }
        return p
    }

    /// Its session ended: it goes on with the next one, which this device's reconnect makes, from the start. That one's
    /// first list is the Mac's word.
    static func sessionEnded(_ p: Pending) -> Pending {
        Pending(target: p.target, macID: p.macID, since: p.since, dialled: p.dialled, there: p.there)
    }

    static func expired(_ p: Pending, now: Double) -> Bool { now < p.since || now - p.since > lasts }

    /// What to ask at this list, and what is still to do after it (nil: done). Nothing before something streams: the device
    /// starts on the Desktop by itself (DiscoveryPolicy.autoDesktop), and a request between would race it. Nothing on a session
    /// that may be gone (`answers`): it would be lost with it, and the reconnect would show the Desktop alone. Nothing on a
    /// locked Mac, whose list has no windows.
    static func decide(_ pending: Pending, list: List, last: Recent?, now: Double) -> (action: Action, next: Pending?) {
        guard !expired(pending, now: now) else { return (.none, nil) }
        guard pending.answers, list.showing != .nothing, !list.locked else { return (.none, pending) }
        let toDesktop: Action = list.showing == .desktop ? .none : .desktop
        switch QuickOpen.opening(pending.target) {
        case .desktop:
            return offVirtual(pending, list: list, now: now)
        case .lastWindow:
            guard let last, let id = window(of: last.app, title: last.title, in: list.windows) else { return (toDesktop, nil) }
            return (list.showing == .window(id) ? .none : .pick(id), nil)
        case .app(let app):
            guard let id = window(of: app, title: last?.app == app ? last?.title : nil, in: list.windows) else { return (.open(app), nil) }
            return (list.showing == .window(id) ? .none : .pick(id), nil)
        case .virtualDesktop:
            return toVirtual(pending, list: list, now: now)
        }
    }

    /// Whether it waits for the Mac to show a step, so that it is looked at again without a new list: the Mac sends none for a
    /// step it dropped.
    static func waitsForStep(_ p: Pending) -> Bool { p.answers && p.expects != nil }

    /// To the Mac's own Desktop. Where one of its screens shows already, nothing; from the Virtual Desktop, the Desktop button's
    /// next stop, which is the main display (the Virtual Desktop is the last stop, DesktopDisplays.candidates): until 2026-12-28
    /// a widget's Desktop did nothing there, beside a Virtual that worked. From a window the Desktop first, and that step after
    /// it when the Desktop comes back on the Virtual Desktop. Only a connection this tap made keeps the Virtual Desktop, and only
    /// where the person chose to start on it: that is their Desktop as Sill starts.
    private static func offVirtual(_ pending: Pending, list: List, now: Double) -> (Action, Pending?) {
        guard let stops = list.stops, stops >= 2, let virtual = list.virtual, (1...stops).contains(virtual),
              pending.there || !list.startsOnVirtual else { return (list.showing == .desktop ? .none : .desktop, nil) }
        if list.showing == .desktop, let stop = list.stop, stop != virtual { return (.none, nil) }
        return bySteps(pending, list: list, stops: stops, virtual: virtual, now: now) { $0 != virtual }
    }

    /// To the Virtual Desktop, whatever shows: by its name, in one ask, where the Mac takes that. Else by the Desktop button's
    /// steps, each after the Mac shows the one before. A Mac whose Virtual Desktop
    /// this device starts on (its hello asked) shows it at the first list, and nothing is stepped.
    private static func toVirtual(_ pending: Pending, list: List, now: Double) -> (Action, Pending?) {
        guard let stops = list.stops, stops >= 2, let virtual = list.virtual, (1...stops).contains(virtual) else {
            return (list.showing == .desktop ? .none : .desktop, nil)
        }
        if list.byName { return (list.showing == .desktop && list.stop == virtual ? .none : .virtualDesktop, nil) }
        return bySteps(pending, list: list, stops: stops, virtual: virtual, now: now) { $0 == virtual }
    }

    /// By the Desktop button's steps, from any window, to a stop that is `there`, each looked for before the next is sent.
    private static func bySteps(_ pending: Pending, list: List, stops: Int, virtual: Int, now: Double, there: (Int) -> Bool) -> (Action, Pending?) {
        var p = pending
        guard list.showing == .desktop else {
            // The Desktop once; a list still from before it changes nothing.
            if p.expects != nil { return (.none, now - p.stepAt > stepLasts ? nil : p) }
            p.expects = 0
            p.stepAt = now
            return (.desktop, p)
        }
        if p.expects == 0 { p.expects = nil }
        if list.returns {
            // In an app's full screen the button first comes back from it.
            guard !p.cameBack else { return (.none, now - p.stepAt > stepLasts ? nil : p) }
            p.cameBack = true
            p.stepAt = now
            return (.step, p)
        }
        guard let stop = list.stop, (1...stops).contains(stop) else { return (.none, p) }
        if there(stop) { return (.none, nil) }
        if let expects = p.expects, expects != stop {
            guard now - p.stepAt > (expects == virtual ? virtualAgain : stepAgain) else { return (.none, p) }
            guard p.again < stepTries else { return (.none, nil) }
            p.again += 1
            p.expects = stop % stops + 1
            p.stepAt = now
            return (.stepAgain, p)
        }
        guard p.steps < stops else { return (.none, nil) }
        p.steps += 1
        p.again = 0
        p.expects = stop % stops + 1
        p.stepAt = now
        return (.step, p)
    }

    // MARK: - What it says of itself

    /// How a quick launch came to Sill.
    enum Door: String { case link = "a widget's link", button = "the Control Center button", menu = "Sill's icon", start = "Start on the Last Window" }

    /// Why a link was let be. Said in these words alone, never anything the link carried: any app can open one.
    enum Refused: String {
        case noGroup = "Sill has no App Group", noShelf = "there is no shelf", unreadable = "the shelf cannot be read yet"
        case otherPass = "its pass is not this device's", notOurs = "it is not one Sill makes"
    }

    /// Of a link `QuickOpen.request` did not take, with the shelf's pass.
    static func refused(_ url: URL, pass: String?) -> Refused {
        guard let pass else { return .noShelf }
        let given = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "pass" }?.value
        return given.map { QuickOpen.same($0, pass) } == true ? .notOurs : .otherPass
    }

    /// The line for the Mac's log (StreamClient.noteForMac) and a development build's own record as one comes: how it came,
    /// what kind of thing it asks for, and how it goes there. No app's name, no title, no Mac's: the Mac's own lines name the
    /// app it is asked for.
    static func came(_ door: Door, _ target: QuickOpen.Target, _ begin: Begin) -> String {
        let what: String, how: String
        switch target {
        case .desktop: what = "the Desktop"
        case .virtualDesktop: what = "the Virtual Desktop"
        case .lastWindow: what = "the last window"
        case .app: what = "an app"
        }
        switch begin {
        case .nothing: how = "not taken: that Mac has to be paired again, or a pairing is under way"
        case .here: how = "connected to that Mac already"
        case .connect: how = "connecting to that Mac"
        case .leaveFirst: how = "leaving another Mac first"
        }
        return "Quick launch: \(door.rawValue) asks for \(what); \(how)."
    }

    static func letBe(_ why: Refused) -> String { "Quick launch: a link did nothing: \(why.rawValue)." }

    /// How one ended. Each way has its line: one that ended without a word could not be told from one that never came.
    enum End: String {
        case asked = "the Mac was asked for it", already = "it shows already, nothing was asked"
        case person = "given up: something else was tapped or typed first", late = "given up: too late"
    }

    /// Of one that `decide` is done with.
    static func end(_ pending: Pending, _ action: Action, now: Double) -> End {
        if action != .none || pending.steps > 0 || pending.expects != nil || pending.cameBack { return .asked }
        return expired(pending, now: now) ? .late : .already
    }

    static func ended(_ end: End) -> String { "Quick launch: \(end.rawValue)." }

    /// The app's window with that title, else its first; one in the Mac's Dock only when it has no other.
    static func window(of app: String, title: String?, in windows: [Window]) -> UInt32? {
        let its = windows.filter { $0.app == app }
        let open = its.filter { !$0.minimized }
        return (open.first { $0.title == title } ?? open.first ?? its.first { $0.title == title } ?? its.first)?.id
    }

    // MARK: - What this device remembers

    /// An app watched on a Mac, with the title of its window watched last. The title never leaves the app.
    struct Recent: Codable, Equatable {
        var app: String
        var name: String
        var title: String
    }

    /// Of one Mac: the apps watched, the latest first, and the names of its favorites, which are kept by ID alone.
    struct Memory: Codable, Equatable {
        var recent: [Recent] = []
        var names: [String: String] = [:]
        /// Whether the Desktop was watched last, not `recent`'s first; nil in a memory from before 2026-12-29.
        var onDesktop: Bool?
    }

    /// What streams now, for the next connection (`startsOnLast`). Nothing streaming says nothing: the session is ending.
    static func showing(_ showing: Showing, in memory: Memory) -> Memory {
        var next = memory
        switch showing {
        case .nothing: break
        case .desktop: next.onDesktop = true
        case .window: next.onDesktop = false
        }
        return next
    }

    // MARK: - Start on the Last Window

    /// This device's own switch (issue #510), off unless turned on, never sent: a new connection goes back to the window
    /// watched last on that Mac, as a quick launch for Last Window does, with all its ends (the window gone: the Desktop; a
    /// locked Mac: waited for; the person's own tap or key: given up).
    static let startKey = "Sill.startOnLastWindow"
    static let startDefaultOn = false
    static let startTitle = String(localized: "Start on the Last Window")
    static func startFootnote(mac: String) -> String {
        String(localized: "Connecting goes back to the window you were on instead of \(mac)’s Desktop. If you were on the Desktop, or that window is gone, the Desktop shows.")
    }

    /// Whether a connection whose first list says so starts it. Never while something streams: that is another device's.
    static func startsOnLast(on: Bool, nothingStreams: Bool, memory: Memory?) -> Bool {
        guard on, nothingStreams, let memory else { return false }
        return memory.onDesktop != true && !memory.recent.isEmpty
    }

    static func start(macID: String, since: Double) -> Pending {
        Pending(target: .lastWindow, macID: macID, since: since, dialled: true)
    }

    static func watching(_ window: Recent, in memory: Memory) -> Memory {
        guard QuickOpen.isAppID(window.app), !QuickOpen.isSill(window.app) else { return memory }
        var next = memory
        next.recent = Array(([window] + memory.recent.filter { $0.app != window.app }).prefix(QuickOpen.appCap))
        return next
    }

    /// Whether the two differ in the windows' titles at most. A terminal's title changes for as long as it works, and no widget
    /// shows a title, so that alone is written down only when Sill leaves or the session ends.
    static func sameApps(_ a: Memory, _ b: Memory) -> Bool {
        a.names == b.names && a.recent.map { [$0.app, $0.name] } == b.recent.map { [$0.app, $0.name] }
    }

    /// What to remember of a pick brought to the Desktop (Bring Windows to the Desktop, on by default): there the Desktop goes
    /// on streaming, so no list ever names the window watched. A thumbnail's window; an app's window, as `window(of:)` finds
    /// it, or the app alone, without a title, when it has none yet. Nil for a window or an app the Mac does not list.
    static func brought(window: UInt32?, app: String?, windows: [Window], names: [String: String]) -> Recent? {
        let id = window ?? app.flatMap { self.window(of: $0, title: nil, in: windows) }
        if let w = windows.first(where: { $0.id == id }) { return Recent(app: w.app, name: names[w.app] ?? w.app, title: w.title) }
        guard window == nil, let app, let name = names[app] else { return nil }
        return Recent(app: app, name: name, title: "")
    }

    /// The favorites' names from the Mac's own list; one it does not list now (its disk is away) keeps the name it had.
    static func naming(_ favorites: [String], from apps: [(id: String, name: String)], in memory: Memory) -> Memory {
        let listed = Dictionary(apps.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        var next = memory
        next.names = favorites.reduce(into: [:]) { $0[$1] = listed[$1] ?? memory.names[$1] }
        return next
    }

    /// A Mac's apps for the shelf, each list whole, for the person to choose between: the favorites in their own order (one
    /// whose name is not known yet waits), and the ones watched last. Without the titles.
    static func favorites(_ ids: [String], memory: Memory) -> [QuickOpen.App] {
        Array(ids.filter { !QuickOpen.isSill($0) }.compactMap { id in memory.names[id].map { QuickOpen.App(id: id, name: $0) } }.prefix(QuickOpen.appCap))
    }

    static func recent(_ memory: Memory) -> [QuickOpen.App] {
        memory.recent.filter { !QuickOpen.isSill($0.app) }.prefix(QuickOpen.appCap).map { QuickOpen.App(id: $0.app, name: $0.name) }
    }

    /// The icon an app keeps on the shelf: the one its Mac shows now, else the one it had there (that Mac is not connected,
    /// or has not sent it yet).
    static func icon(of app: String, on macID: String, now: String?, before: QuickOpen.Shelf?) -> String? {
        if let now { return now }
        guard let mac = before?.macs.first(where: { $0.id == macID }) else { return nil }
        return (mac.favorites + mac.recent).first { $0.id == app && $0.icon != nil }?.icon
    }
}
