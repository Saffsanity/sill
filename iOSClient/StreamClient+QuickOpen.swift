import CryptoKit
import Foundation
import StreamProtocol
import UIKit
import WidgetKit

// Quick launch on the app's side (QuickOpen, QuickOpenPolicy): a request taken from a widget's link or from the Control Center
// button's action, carried out by the taps the person would make themselves; and the shelf the widgets read, written here,
// with the word to them that it changed. Main thread.
//
// Asleep without the App Group: `QuickOpen.file` is nil then, so no shelf and no pass are made, no link counts, and nothing is
// remembered of what is watched.

/// This device's own memory of the Macs, in the app's folder, and how both files are written.
enum QuickOpenShelf {
    /// The apps watched, with their windows' titles: the app's own folder, unreadable while the device is locked.
    static let memoryFile = SillDocuments.support.appendingPathComponent("Sill/QuickOpen", isDirectory: true).appendingPathComponent("memory.json")
    /// What the widgets were last told of (QuickOpen.face), in UserDefaults. A new name when the views draw another way, so that
    /// the widgets out there are told once more: 2, the icons' links (QuickAppIcon.picture, 2026-12-27).
    static let toldKey = "Sill.widgetsTold2"

    /// The apps' memory as every window of Sill's has it, one for all of them: with a copy in each, the window that wrote last
    /// took away what another had learned. Nil until it was read. `unwritten`: a title in it changed since it was written.
    static var memories: [String: QuickOpenPolicy.Memory]?
    static var unwritten = false

    /// The saved Macs, this device's names for them and the favorites as they are stored now, whichever window stored them.
    static var savedMacs: [SavedMac] { SavedMacs.decode(UserDefaults.standard.string(forKey: SavedMacs.defaultsKey)) }
    static var nicknames: [String: String] { MacTitles.decode(UserDefaults.standard.string(forKey: MacTitles.nicknamesKey)) }
    static var favorites: [String: [String]] { FavoriteApps.decode(UserDefaults.standard.dictionary(forKey: FavoriteApps.key)) }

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
        guard let file = QuickOpen.file else { quickOpenSays(QuickOpenPolicy.letBe(.noGroup)); return }
        let pass: String?
        switch QuickOpen.read(file) {
        case .none: pass = nil
        case .unreadable: quickOpenSays(QuickOpenPolicy.letBe(.unreadable)); return
        case .data(let data): pass = QuickOpen.decode(data)?.pass
        }
        guard let request = QuickOpen.request(from: url, pass: pass) else {
            quickOpenSays(QuickOpenPolicy.letBe(QuickOpenPolicy.refused(url, pass: pass)))
            return
        }
        quickOpen(request, from: .link)
    }

    /// One line of a quick launch's: to the Mac's log with this device's next report, a paired Mac's alone, and to a
    /// development build's own record. On 2026-12-27 a widget only opened Sill on a real iPhone, and nothing could say whether
    /// iOS had handed Sill its link.
    func quickOpenSays(_ line: String) {
        noteForMac(line)
        #if DEBUG
        QuickOpenRecorder.note(line)
        #endif
    }

    /// This window takes what the Control Center button asks for from now on: the one the person used last.
    @MainActor func takeQuickOpens() {
        QuickOpenDoor.taker = { [weak self] request in
            guard let self, self.windowPlace != .gone else { return false }     // closed: the window that opens now takes it
            self.quickOpen(request, from: .button)
            return true
        }
    }

    /// Goes to the request's Mac as a tap on its row would, and opens what it names there.
    func quickOpen(_ request: QuickOpen.Request, from door: QuickOpenPolicy.Door = .menu) {
        let saved = savedMac(request.macID)
        let usable = saved.map { $0.revoked != true && $0.newKey != true && $0.fingerprintData != nil } ?? false
        var busy = pendingLink != nil || homeAsk != nil
        if case .working = pairing { busy = true }
        let begin = QuickOpenPolicy.begin(usable: usable, pairing: busy, connected: connected, session: session?.macID, macID: request.macID)
        #if DEBUG
        print("quick open: \(request.target) on \(request.macID): \(begin)")
        #endif
        quickOpenSays(QuickOpenPolicy.came(door, request.target, begin))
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
        guard !QuickOpenPolicy.expired(pending, now: ProcessInfo.processInfo.systemUptime) else { quickOpening = nil; quickOpenSays(QuickOpenPolicy.ended(.late)); return }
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
        quickOpenSays(QuickOpenPolicy.ended(.person))
    }

    /// The Mac answered a ping sent at `sent` (uptime), four times a second: a quick launch on a session from before it goes on.
    func quickOpenHeard(sent: Double) {
        guard let pending = quickOpening else { return }
        guard !pending.answers else {
            if QuickOpenPolicy.waitsForStep(pending) { quickOpenList() }
            return
        }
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
            stops: hostDesktopDisplays, stop: hostDesktopDisplay, virtual: hostDesktopVirtual, returns: hostDesktopReturns, locked: macLocked,
            byName: (hostDesktopByName ?? 0) >= DesktopDisplays.byNameGeneration,
            startsOnVirtual: Self.startsOnVirtualDesktop && DesktopDisplays.startOffered(host: hostDesktopStart))
        let last = quickMemory()?[pending.macID]?.recent.first
        let (action, next) = QuickOpenPolicy.decide(pending, list: list, last: last, now: ProcessInfo.processInfo.systemUptime)
        quickOpening = next
        if next == nil, [.desktop, .virtualDesktop].contains(QuickOpen.opening(pending.target)) { chose(desktop: true) }
        if next == nil { quickOpenSays(QuickOpenPolicy.ended(QuickOpenPolicy.end(pending, action, now: ProcessInfo.processInfo.systemUptime))) }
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
        case .stepAgain: stepDesktopAgain()
        case .virtualDesktop: showVirtualDesktop()
        }
        return true
    }

    /// Whether the connection about to be made asks its Mac to start on the Virtual Desktop (Hello.desktopStart), whatever
    /// this device's own switch says and whatever stop the Mac showed last.
    var quickOpenStartsOnVirtual: Bool { quickOpening?.dialled == true && quickOpening?.target == .virtualDesktop }

    // MARK: - What it remembers, and the shelf

    /// Each saved Mac's memory; nil while there is no App Group, or while the file cannot be read.
    private func quickMemory() -> [String: QuickOpenPolicy.Memory]? {
        guard QuickOpen.file != nil, !savedMacsSeeded else { return nil }
        if let kept = QuickOpenShelf.memories { return kept }
        switch QuickOpen.read(QuickOpenShelf.memoryFile) {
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

    /// A connection's first list: with Start on the Last Window on, back to the window watched last on this Mac, by a quick
    /// launch's own way (`quickOpenList`, after the Desktop below streams). One the person asked for goes first.
    func startOnLastWindow() {
        guard quickOpening == nil, let id = session?.macID, savedMac(id) != nil,
              QuickOpenPolicy.startsOnLast(on: UserDefaults.standard.bool(forKey: QuickOpenPolicy.startKey), nothingStreams: active == .none,
                                           memory: quickMemory()?[id]) else { return }
        quickOpenSays(QuickOpenPolicy.came(.start, .lastWindow, .here))
        quickOpening = QuickOpenPolicy.start(macID: id, since: ProcessInfo.processInfo.systemUptime)
    }

    /// The person chose the Desktop, or a window or an app, for Start on the Last Window. The Desktop a quick launch asks for on
    /// its way (`quickOpenActs`) is no choice.
    func chose(desktop: Bool) {
        guard !(desktop && quickOpenActs), let id = session?.macID, savedMac(id) != nil, var all = quickMemory(),
              all[id]?.onDesktop != desktop else { return }
        all[id, default: .init()].onDesktop = desktop
        storeQuickMemory(all)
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
    /// no longer saved leave the shelf and the memory. The widgets are told when Sill leaves the front (`tellWidgets`).
    func publishQuickOpenShelf() {
        guard let file = QuickOpen.file, let all = quickMemory() else { return }
        let old: QuickOpen.Shelf?
        switch QuickOpen.read(file) {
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
            let memory = kept[mac.macID] ?? .init(), here = session?.macID == mac.macID
            func pictured(_ apps: [QuickOpen.App]) -> [QuickOpen.App] {
                apps.map { app in
                    var app = app
                    app.icon = QuickOpenPolicy.icon(of: app.id, on: mac.macID, now: here ? quickIcon(of: app.id) : nil, before: old)
                    return app
                }
            }
            return QuickOpen.Mac(id: mac.macID, name: names[mac.macID] ?? mac.name, kind: mac.kind,
                                 favorites: pictured(QuickOpenPolicy.favorites(FavoriteApps.list(favorites, id: mac.macID, name: mac.name), memory: memory)),
                                 recent: pictured(QuickOpenPolicy.recent(memory)))
        }
        let last = stored.filter { $0.lastConnectedAt != nil }.max { $0.lastConnectedAt! < $1.lastConnectedAt! }?.macID
        guard let shelf = QuickOpen.shelf(pass: old?.pass ?? QuickOpen.newPass(), macs: macs, last: last), shelf != old,
              let data = QuickOpen.encode(shelf) else { return }
        // Readable after the first unlock: widgets are drawn on a locked device.
        QuickOpenShelf.write(data, to: file, protection: .completeUntilFirstUserAuthentication)
        // A new pass: the links the widgets have carry the old one and open nothing, whatever they show. So they are told again.
        if old == nil { UserDefaults.standard.removeObject(forKey: QuickOpenShelf.toldKey) }
        // The icons no app on it has any more.
        let used = Set(shelf.macs.flatMap { $0.favorites + $0.recent }.compactMap(\.icon))
        let folder = file.deletingLastPathComponent().appendingPathComponent("icons", isDirectory: true)
        for name in (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [] where !used.contains(String(name.dropLast(4))) {
            try? FileManager.default.removeItem(at: folder.appendingPathComponent(name))
        }
    }

    /// The connected Mac's icon of an app, as a file beside the shelf: its name there. Made a file once for each picture, and
    /// again when the app comes back to the shelf after its icon went with it.
    private func quickIcon(of app: String) -> String? {
        guard let image = icons[app] else { return nil }
        if let kept = quickIcons[app], kept.image === image, let file = QuickOpen.iconFile(kept.name),
           FileManager.default.fileExists(atPath: file.path) { return kept.name }
        guard let png = image.pngData() else { return nil }
        let name = SHA256.hash(data: png).prefix(16).map { String(format: "%02x", $0) }.joined()
        guard let file = QuickOpen.iconFile(name) else { return nil }
        QuickOpenShelf.write(png, to: file, protection: .completeUntilFirstUserAuthentication)
        quickIcons[app] = (image, name)
        return name
    }

    /// The connected Mac's apps on the widgets' shelf whose icons are still the small ones, for this second's report; nil for
    /// none, always while there is no shelf or the Mac is not paired.
    func iconsToSharpen() -> [String]? {
        guard QuickOpen.file != nil, let id = session?.macID, let memory = quickMemory()?[id], let mac = savedMac(id) else { return nil }
        let apps = QuickOpenPolicy.favorites(FavoriteApps.list(QuickOpenShelf.favorites, id: id, name: mac.name), memory: memory) + QuickOpenPolicy.recent(memory)
        return sharpAsks.next(apps.map(\.id)) { app in icons[app].map { Int($0.size.width * $0.scale) } }
    }

    /// Sill leaves the front, and what the widgets show may be seen again: the shelf as it is now, and iOS told to draw them
    /// again only when what they draw from has changed since it was last told. So a widget costs nothing while Sill streams,
    /// and nothing at rest.
    func tellWidgets() {
        publishQuickOpenShelf()
        guard let file = QuickOpen.file, case .data(let data) = QuickOpen.read(file), let shelf = QuickOpen.decode(data),
              let face = QuickOpen.face(shelf), UserDefaults.standard.data(forKey: QuickOpenShelf.toldKey) != face else { return }
        UserDefaults.standard.set(face, forKey: QuickOpenShelf.toldKey)
        WidgetCenter.shared.reloadAllTimelines()
        if #available(iOS 18.0, *) { ControlCenter.shared.reloadAllControls() }
        #if DEBUG
        QuickOpenRecorder.note("widgets told to draw again")
        QuickOpenRecorder.placed()
        #endif
    }

    #if DEBUG
    /// `-SillQuickOpen <Mac ID>|first,desktop|virtual|last|app:<bundle ID>`: a quick launch at launch, without a widget. With
    /// `-SillQuickOpenAgain 1` it waits for the word `notifyutil -p me.saffer.sill.quickopen` inside the simulator instead, each
    /// time: a tap while Sill runs, on whatever it shows then (`simctl openurl` stops at iOS's own question).
    func quickOpenFromLaunchArgument() {
        guard UserDefaults.standard.string(forKey: "SillQuickOpenAgain") != nil else { quickOpenAsArgument(); return }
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
        let request = QuickOpen.Request(macID: macID, target: target)
        // `-SillQuickOpenAgain link`: by the very link a widget has, through iOS and `onOpenURL`.
        if UserDefaults.standard.string(forKey: "SillQuickOpenAgain") == "link", let file = QuickOpen.file, case .data(let data) = QuickOpen.read(file),
           let pass = QuickOpen.decode(data)?.pass, let url = QuickOpen.link(request, pass: pass) {
            UIApplication.shared.open(url) { print("quick open: the link \($0 ? "opened" : "refused by iOS")") }
            return
        }
        quickOpen(request)
    }
    #endif
}

#if DEBUG
/// What came of every link and press on this device (2026-12-27), and each time Sill came to the front, so that a tap which
/// brought no link shows as one: `quick-open.log` in the app's Documents, read from the device with `devicectl device copy
/// from` on the person's word. The lines the Mac's log gets and no more: no pass, no app's name, no title. At most 200 KB.
/// DEBUG only.
enum QuickOpenRecorder {
    private static let queue = DispatchQueue(label: "me.saffer.sill.quick-open-recorder")
    private static let stamp: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "MM-dd HH:mm:ss.SSS"
        return f
    }()

    static func note(_ line: String) {
        print("quick open: \(line)")
        let text = stamp.string(from: Date()) + " " + line + "\n", url = SillDocuments.quickOpenLog
        queue.async {
            if let size = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? Int, size > 200_000 { try? FileManager.default.removeItem(at: url) }
            guard let data = text.data(using: .utf8) else { return }
            guard let handle = try? FileHandle(forWritingTo: url) else { try? data.write(to: url); return }
            handle.seekToEndOfFile()
            handle.write(data)
            try? handle.close()
        }
    }

    /// Which of Sill's widgets this device has out, by iOS's own list: their kinds and sizes.
    static func placed() {
        WidgetCenter.shared.getCurrentConfigurations { result in
            switch result {
            case .success(let widgets): note("widgets out: " + (widgets.isEmpty ? "none" : widgets.map { "\($0.kind) \($0.family)" }.joined(separator: ", ")))
            case .failure(let error): note("widgets out: iOS does not say (\(error.localizedDescription))")
            }
        }
    }
}
#endif
