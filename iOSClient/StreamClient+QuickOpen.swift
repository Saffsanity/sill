import Foundation
import StreamProtocol

// Quick launch on the app's side (QuickOpen, QuickOpenPolicy): a request taken from a link or an App Intent, carried out by
// the taps the person would make themselves, and the shelf the widgets will read. Main thread.
//
// Asleep until Sill has its App Group: without the entitlement `QuickOpenShelf.file` is nil, so no shelf and no pass are made,
// no link counts, and nothing is remembered of what is watched.

/// Where the shelf is, in the App Group's container, and this device's own memory of the Macs, in the app's.
enum QuickOpenShelf {
    static let group = "group.me.saffer.sill"

    /// Nil without the App Group.
    static let file: URL? = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?
        .appendingPathComponent("QuickOpen", isDirectory: true).appendingPathComponent("shelf.json")
    /// The apps watched, with their windows' titles: the app's own folder, unreadable while the device is locked.
    static let memoryFile = SillDocuments.support.appendingPathComponent("Sill/QuickOpen", isDirectory: true).appendingPathComponent("memory.json")

    /// The apps' memory as every window of Sill's has it, one for all of them: with a copy in each, the window that wrote last
    /// took away what another had learned. Nil until it was read. `unwritten`: a title in it changed since it was written.
    static var memories: [String: QuickOpenPolicy.Memory]?
    static var unwritten = false

    /// The saved Macs, this device's names for them and the favorites as they are stored now, whichever window stored them.
    static var savedMacs: [SavedMac] { SavedMacs.decode(UserDefaults.standard.string(forKey: SavedMacs.defaultsKey)) }
    static var nicknames: [String: String] { MacTitles.decode(UserDefaults.standard.string(forKey: MacTitles.nicknamesKey)) }
    static var favorites: [String: [String]] { FavoriteApps.decode(UserDefaults.standard.dictionary(forKey: FavoriteApps.key)) }

    enum Read { case none, unreadable, data(Data) }

    /// A file that is there and cannot be read (the device is locked) is not one that is missing: nothing is written over it.
    static func read(_ file: URL) -> Read {
        guard FileManager.default.fileExists(atPath: file.path) else { return .none }
        return (try? Data(contentsOf: file)).map(Read.data) ?? .unreadable
    }

    /// Never in a backup: the pass is this device's alone, and the rest is made again.
    static func write(_ data: Data, to file: URL, protection: FileProtectionType) {
        var folder = file.deletingLastPathComponent()
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.protectionKey: protection])
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try folder.setResourceValues(values)
            try data.write(to: file, options: [.atomic, protection == .complete ? .completeFileProtection : .completeFileProtectionUntilFirstUserAuthentication])
        } catch {
            #if DEBUG
            print("quick open: \(file.lastPathComponent) not written: \(error.localizedDescription)")
            #endif
        }
    }
}

extension StreamClient {
    // MARK: - A request

    /// A `sill://open` link. Only one of this device's own widgets' counts (QuickOpen.request); any other does nothing.
    func quickOpen(link url: URL) {
        guard let file = QuickOpenShelf.file, case .data(let data) = QuickOpenShelf.read(file),
              let request = QuickOpen.request(from: url, pass: QuickOpen.decode(data)?.pass) else {
            #if DEBUG
            print("quick open: a link that is not this device's own: ignored")
            #endif
            return
        }
        quickOpen(request)
    }

    /// Goes to the request's Mac as a tap on its row would, and opens what it names there.
    func quickOpen(_ request: QuickOpen.Request) {
        let saved = savedMac(request.macID)
        let usable = saved.map { $0.revoked != true && $0.newKey != true && $0.fingerprintData != nil } ?? false
        var busy = pendingLink != nil || homeAsk != nil
        if case .working = pairing { busy = true }
        let begin = QuickOpenPolicy.begin(usable: usable, pairing: busy, connected: connected, session: session?.macID, macID: request.macID)
        #if DEBUG
        print("quick open: \(request.target) on \(request.macID): \(begin)")
        #endif
        let pending = QuickOpenPolicy.Pending(target: request.target, macID: request.macID, since: ProcessInfo.processInfo.systemUptime)
        switch begin {
        case .nothing:
            return
        case .here:
            quickOpening = QuickOpenPolicy.here(request.target, macID: request.macID, since: pending.since)
            quickOpenTaps += 1
        case .connect:
            // A session lost or ended while Sill was away comes back by itself as Sill does, maybe with another Mac: not now,
            // neither its reconnect, waiting or running, nor the dial it has under way.
            reconnect = nil
            reconnectAtReturn = nil
            if connection != nil || remoteDial != nil { disconnect() }
            quickOpening = pending
            continueQuickOpen()
        case .leaveFirst:
            disconnect()                // which ends any quick launch before this one
            quickOpening = pending
            continueQuickOpen()         // `finishDisconnect` calls it again when the session is over
        }
    }

    /// Dials the Mac's row once the connect screen lists it (within DiscoveryPolicy.networkFirst: a Remote row at the latest).
    func continueQuickOpen() {
        guard var pending = quickOpening, !pending.dialled, !connected else { return }
        guard !QuickOpenPolicy.expired(pending, now: ProcessInfo.processInfo.systemUptime) else { quickOpening = nil; return }
        // Pinned to its key or not at all, and not given up for a row that is not yet: `discoveryChanged` calls this again.
        let rows = macs.map { row in
            (macID: row.savedID, remote: row.route == .remote,
             pinned: row.savedID == pending.macID && homeDecision(row, macID: pending.macID, tap: true) == .pinned)
        }
        guard let at = QuickOpenPolicy.row(rows, macID: pending.macID) else {
            #if DEBUG
            if rows.contains(where: { $0.macID == pending.macID }) { print("quick open: its Mac is listed, not yet as one to dial: waiting") }
            #endif
            return
        }
        let row = macs[at]
        pending.dialled = true
        quickOpening = pending
        connect(to: row, quick: true)
    }

    /// The person did something themselves: what a quick launch still had to do is dropped.
    func endQuickOpen() {
        guard quickOpening != nil, !quickOpenActs else { return }
        quickOpening = nil
    }

    /// The Mac answered a ping sent at `sent` (uptime), four times a second: a quick launch on a session from before it goes on.
    func quickOpenHeard(sent: Double) {
        guard let pending = quickOpening, !pending.answers else { return }
        quickOpening = QuickOpenPolicy.heard(pending, sent: sent)
        if quickOpening?.answers == true { quickOpenList() }
    }

    /// The next thing a quick launch asks of its Mac, at a window list. True when it asked for a source.
    @discardableResult
    func quickOpenList() -> Bool {
        guard let pending = quickOpening, connected, session?.macID == pending.macID else { return false }
        let showing: QuickOpenPolicy.Showing
        switch active {
        case .none: showing = .nothing
        case .desktop: showing = .desktop
        case .window(let id): showing = .window(id)
        }
        let list = QuickOpenPolicy.List(
            showing: showing,
            windows: quickWindows,
            stops: hostDesktopDisplays, stop: hostDesktopDisplay, virtual: hostDesktopVirtual, returns: hostDesktopReturns, locked: macLocked)
        let last = quickMemory()?[pending.macID]?.recent.first
        let (action, next) = QuickOpenPolicy.decide(pending, list: list, last: last, now: ProcessInfo.processInfo.systemUptime)
        quickOpening = next
        guard action != .none else { return false }
        #if DEBUG
        print("quick open: \(action)\(next == nil ? ", done" : "")")
        #endif
        quickOpenActs = true
        defer { quickOpenActs = false }
        switch action {
        case .none: break
        case .desktop: select(.desktop)
        case .pick(let id): pick(window: id)
        case .open(let app): if bringsToDesktop { bringToDesktop(app: app) } else { launch(bundleID: app) }
        case .step: tapDesktop()
        }
        return true
    }

    /// Whether the connection about to be made asks its Mac to start on the Virtual Desktop (Hello.desktopStart), whatever
    /// this device's own switch says.
    var quickOpenStartsOnVirtual: Bool { quickOpening?.dialled == true && quickOpening?.target == .virtualDesktop }

    // MARK: - What it remembers, and the shelf

    /// Each saved Mac's memory; nil while there is no App Group, or while the file cannot be read.
    private func quickMemory() -> [String: QuickOpenPolicy.Memory]? {
        guard QuickOpenShelf.file != nil, !savedMacsSeeded else { return nil }
        if let kept = QuickOpenShelf.memories { return kept }
        switch QuickOpenShelf.read(QuickOpenShelf.memoryFile) {
        case .unreadable: return nil
        case .none: QuickOpenShelf.memories = [:]
        case .data(let data): QuickOpenShelf.memories = (try? JSONDecoder().decode([String: QuickOpenPolicy.Memory].self, from: data)) ?? [:]
        }
        return QuickOpenShelf.memories
    }

    /// A window or an app brought to the Desktop (`bringToDesktop`): watched from now on, though the Desktop is what streams.
    func rememberBrought(window: UInt32?, app: String?) {
        let names = Dictionary(apps.map { ($0.bundleID, $0.name) } + windows.map { ($0.bundleID, $0.appName) }, uniquingKeysWith: { $1 })
        rememberForQuickOpen(QuickOpenPolicy.brought(window: window, app: app, windows: quickWindows, names: names))
    }

    /// The window list as the rules read it.
    private var quickWindows: [QuickOpenPolicy.Window] {
        windows.map { .init(id: $0.id, app: $0.bundleID, title: $0.title, minimized: $0.minimized == true) }
    }

    /// The window that streams, or the one just `brought`, and the favorites' names, as the connected saved Mac has them now.
    func rememberForQuickOpen(_ brought: QuickOpenPolicy.Recent? = nil) {
        guard let id = session?.macID, savedMac(id) != nil, let all = quickMemory() else { return }
        let before = all[id] ?? .init()
        var memory = before
        if case .window(let window) = active, let w = windows.first(where: { $0.id == window }) {
            memory = QuickOpenPolicy.watching(.init(app: w.bundleID, name: w.appName, title: w.title), in: memory)
        }
        if let brought { memory = QuickOpenPolicy.watching(brought, in: memory) }
        if !apps.isEmpty { memory = QuickOpenPolicy.naming(FavoriteApps.list(QuickOpenShelf.favorites, id: id, name: macName), from: apps.map { (id: $0.bundleID, name: $0.name) }, in: memory) }
        guard memory != before else { return }
        let next = all.merging([id: memory]) { $1 }
        guard !QuickOpenPolicy.sameApps(memory, before) else {
            QuickOpenShelf.memories = next
            QuickOpenShelf.unwritten = true
            return
        }
        storeQuickMemory(next)
        publishQuickOpenShelf()
    }

    private func storeQuickMemory(_ next: [String: QuickOpenPolicy.Memory]) {
        QuickOpenShelf.memories = next
        QuickOpenShelf.unwritten = false
        guard let data = try? JSONEncoder().encode(next) else { return }
        QuickOpenShelf.write(data, to: QuickOpenShelf.memoryFile, protection: .complete)
    }

    /// The shelf written when it changed: the saved Macs, a name or a favorite changed, another app watched, a Mac used. Macs
    /// no longer saved leave the shelf and the memory. (The widgets, once there are any, are told to read it again here.)
    func publishQuickOpenShelf() {
        guard let file = QuickOpenShelf.file, let all = quickMemory() else { return }
        let old: QuickOpen.Shelf?
        switch QuickOpenShelf.read(file) {
        case .unreadable: return
        case .none: old = nil
        case .data(let data): old = QuickOpen.decode(data)
        }
        // From what is stored, not from what this window read as it opened: another of Sill's windows may have paired since.
        let stored = QuickOpenShelf.savedMacs, favorites = QuickOpenShelf.favorites
        let names = MacTitles.titles(stored.map { ($0.macID, $0.name, $0.pairedAt) }, nicknames: QuickOpenShelf.nicknames)
        let saved = Set(stored.map(\.macID))
        let kept = all.filter { saved.contains($0.key) }
        if kept.count != all.count || QuickOpenShelf.unwritten { storeQuickMemory(kept) }
        let macs = stored.map { mac in
            QuickOpen.Mac(id: mac.macID, name: names[mac.macID] ?? mac.name,
                          apps: QuickOpenPolicy.apps(favorites: FavoriteApps.list(favorites, id: mac.macID, name: mac.name), memory: kept[mac.macID] ?? .init()))
        }
        let last = stored.filter { $0.lastConnectedAt != nil }.max { $0.lastConnectedAt! < $1.lastConnectedAt! }?.macID
        guard let shelf = QuickOpen.shelf(pass: old?.pass ?? QuickOpen.newPass(), macs: macs, last: last), shelf != old,
              let data = QuickOpen.encode(shelf) else { return }
        // Readable after the first unlock: widgets are drawn on a locked device.
        QuickOpenShelf.write(data, to: file, protection: .completeUntilFirstUserAuthentication)
    }

    #if DEBUG
    /// `-SillQuickOpen <Mac ID>|first,desktop|virtual|last|app:<bundle ID>`: a quick launch at launch, without a widget. With
    /// `-SillQuickOpenAgain 1` it waits for the word `notifyutil -p me.saffer.sill.quickopen` inside the simulator instead, each
    /// time: a tap while Sill runs, on whatever it shows then (`simctl openurl` stops at iOS's own question).
    func quickOpenFromLaunchArgument() {
        guard UserDefaults.standard.bool(forKey: "SillQuickOpenAgain") else { quickOpenAsArgument(); return }
        Self.quickOpenAgain = { [weak self] in self?.quickOpenAsArgument() }
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), nil, { _, _, _, _, _ in
            DispatchQueue.main.async { StreamClient.quickOpenAgain?() }
        }, "me.saffer.sill.quickopen" as CFString, nil, .deliverImmediately)
    }

    private static var quickOpenAgain: (() -> Void)?

    private func quickOpenAsArgument() {
        guard let raw = UserDefaults.standard.string(forKey: "SillQuickOpen") else { return }
        let parts = raw.split(separator: ",", maxSplits: 1).map(String.init)
        guard parts.count == 2, let macID = parts[0] == "first" ? savedMacs.first?.macID : parts[0] else { return }
        let target: QuickOpen.Target
        switch parts[1] {
        case "desktop": target = .desktop
        case "virtual": target = .virtualDesktop
        case "last": target = .lastWindow
        case let app where app.hasPrefix("app:"): target = .app(String(app.dropFirst(4)))
        default: return
        }
        quickOpen(.init(macID: macID, target: target))
    }
    #endif
}
