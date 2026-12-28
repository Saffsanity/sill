import AppKit
import Foundation
import CoreGraphics
import ScreenCaptureKit
import StreamProtocol

/// Every display Sill makes, in one place (docs/virtual-desktop-plan.md §9 as revised 2026-11-18, phase 2b): one
/// manager for the stage's display (a picked window's, VirtualStage) and the Desktop's (one display in two roles: a Mac
/// with no working screen's, PR #200, and the Virtual Desktop's), so the Virtual Desktop and the stage never make two of
/// one role, nor one in a way the other does not know. It owns, for each role (SillDisplayRole):
/// - making it, with the role's identity (the private CGVirtualDisplay, VirtualDisplay.swift), and waiting until it is
///   online at its mode with a number of its own (DisplayNumbers, #357: else one more is made beside it) and until
///   ScreenCaptureKit lists it;
/// - the guard for #380 (DisplayMakeGuard): its marker just before the private calls, taken back once Sill has lived with
///   the display for a while, or it failed or went; whether the guard holds; and the main thread's watch close from each
///   change on (MainWatch.closely), so a hang in one is in the log before a person gives up on it;
/// - what became of the Mac's own screens after each make and removal, for the log (DisplayFacts, #333);
/// - its lost callback: macOS removed it on its own (a sleep, display arbitration), handed to the role's `onLost`;
/// - removing it;
/// - telling the catalog which displays are Sill's (the stage's IDs, `WindowCatalog.stageDisplayIDs`, kept for the run,
///   so a stage display that went is never one of the Desktop's stops);
/// - macOS's reconfiguration callback (#200's, one for the process, never removed: `watchReconfiguration`);
/// - the teardown at Quit and at the signals (`removeAll`, after the stage's window went home);
/// - TEST ONLY, a test host's display that is only said to be made (`say`: SILL_TEST_HEADLESS, SILL_TEST_VIRTUAL_DESKTOP),
///   so the rules around a display run on loopback with nothing made: the seam a dry run goes through.
///
/// What a role does with its display stays its own: the stage places its window, measures the menu bar and remakes the
/// display for it; the coordinator decides when the Desktop's is made and when it goes (HeadlessDesktopPolicy.Watch for a
/// Mac with no working screen, VirtualDesktopLife for the Virtual Desktop).
/// Each asks this for the display, and each display's lines are its owner's, as they were.
///
/// Threading: main actor, as the stage and the coordinator. A display's termination handler runs on its private queue
/// and hops here with `Task { @MainActor }`.
@MainActor
final class SillDisplays {
    let catalog: WindowCatalog
    /// The guard for #380 (Sill.app's, and a test host's under SILL_TEST_MAKE_GUARD; nil in the CLI, which keeps none).
    var makeGuard: DisplayMakeGuard.Store?
    /// What a role does when macOS removes its display on its own (the window server: a sleep, display arbitration),
    /// called on the main actor once the display is forgotten here. The stage puts its window home and stages it again;
    /// the coordinator, for the Desktop's (either role), counts it gone and starts a Desktop that showed it again on what
    /// is left (phase 2b). A role with none is told nothing, and its display is kept as it was until its owner removes it.
    var onLost: [SillDisplayRole: () -> Void] = [:]

    private var made: [SillDisplayRole: VirtualDisplay] = [:]
    private var listedBy: [SillDisplayRole: SCDisplay] = [:]
    /// Displays of the role made before the one in `made` that have another display's number (DisplayNumbers): there until
    /// the next one is up, whose number goes by how many are there.
    private var sharers: [SillDisplayRole: [VirtualDisplay]] = [:]
    /// The role's display that another is taking the place of (`makeInPlace`), with what the manager knew of it: there until
    /// the Desktop streams the new one (`oldGoes`), or for good when that one is no use (`putBack`).
    private var leaving: [SillDisplayRole: (display: VirtualDisplay, generation: Int, make: Int?, listed: SCDisplay?)] = [:]
    /// Sill's displays whose number another of its own had for a moment (`waitUntilUp`): macOS may read no mode of one since.
    private var numberHad: Set<CGDirectDisplayID> = []
    /// The guard's number of the make announced last (`willMake`), and of each role's display (DisplayMakeGuard.Store).
    private var announced = 0
    private var makes: [SillDisplayRole: Int] = [:]
    /// Sill's displays it removed, and when (seconds of uptime): macOS lists one online for up to a second more.
    private var removed: [CGDirectDisplayID: Double] = [:]
    /// The Mac's screens as they were before Sill's last change of the displays, and the looks after it (DisplayFacts).
    private var screensBefore: [DisplayFacts.Screen]?
    private var screensLook: Task<Void, Never>?
    /// TEST ONLY: the roles whose display a test host said it made (`say`).
    private var said: Set<SillDisplayRole> = []
    /// What macOS's display changes call (`watchReconfiguration`), once registered.
    private var onReconfigured: (@MainActor () async -> Void)?
    /// Bumped per display made, so a late termination callback for an old display is ignored (the stage's rule).
    private var generation = 0
    private var generations: [SillDisplayRole: Int] = [:]

    init(catalog: WindowCatalog) {
        self.catalog = catalog
    }

    /// The role's display, while it exists.
    func display(_ role: SillDisplayRole) -> VirtualDisplay? { made[role] }

    /// Whether the role has a display: one made, or (a test host's) one said to be made.
    func exists(_ role: SillDisplayRole) -> Bool { made[role] != nil || said.contains(role) }

    /// TEST ONLY: whether a test host said it made the role's display (`say`), with none made.
    func isSaid(_ role: SillDisplayRole) -> Bool { said.contains(role) }

    /// ScreenCaptureKit's listing of the role's display, once `waitUntilListed` found it.
    func listed(_ role: SillDisplayRole) -> SCDisplay? { listedBy[role] }

    /// Whether the guard for #380 holds: Sill stopped while making a display two runs in a row, and makes none by itself
    /// until Try Again.
    var guardHolds: Bool { makeGuard?.holds == true }

    /// Just before the private calls that make a display of `role`: the guard's marker, written and synced. The stage
    /// writes it before its old display goes too (#380's stops came right after "Removed virtual display N", a remake).
    func willMake(_ role: SillDisplayRole) {
        announced = makeGuard?.willMake(role.rawValue) ?? 0
    }

    /// Makes `role`'s display at `widthPt`×`heightPt` points, `scale` and `refreshHz`, with the role's identity, in place
    /// of the role's old one, which its owner removed first; `otherModes`: more sizes listed beside it (none: macOS lists
    /// such a mode as not usable, probes P2 and P2b); `backing`: pixels each way its backing holds at least, so the live
    /// display can take another size in place (the Virtual Desktop's: VirtualDesktopSize.backing; none: its own);
    /// `hdr`: an HDR display from its first settings (HDRPolicy: the Virtual Desktop's, and a window's that came from an HDR screen);
    /// `beside`: how many of the role's are kept beside it (`waitUntilUp`'s alone); `kind`: which kind of serial it gets (`SillDisplayRole.hdrKind`; nil:
    /// `hdr`'s own). A
    /// throw is VirtualDisplay's (a missing private method, a size out of bounds, a mode refused), with the guard's marker
    /// taken back as a make that failed. The display is online a moment later (`waitUntilUp`).
    func make(_ role: SillDisplayRole, widthPt: Int, heightPt: Int, scale: Int = 2, refreshHz: Double,
              otherModes: [VirtualDisplay.ModeSize] = [], backing: (wide: Int, high: Int)? = nil, beside: Int = 0,
              hdr: Bool = false, kind: Bool? = nil) throws -> VirtualDisplay {
        let d: VirtualDisplay
        MainWork.began("making a display of Sill's")
        MainWatch.shared.closely()
        // In the file before the private calls: the last line of a run that ends in them (#380).
        print("Displays: making Sill's display for \(role == .stage ? "a window" : "the Desktop"), \(widthPt)×\(heightPt) pt @\(scale)× at \(Int(refreshHz)) Hz\(hdr ? ", HDR" : "").")
        HostLog.shared.flush()
        noteScreens()
        do {
            d = try VirtualDisplay(name: role.name, widthPt: widthPt, heightPt: heightPt, scale: scale, refreshHz: refreshHz,
                                   vendorID: role.vendor, productID: role.product, serialNum: role.serial(beside: beside, hdr: kind ?? hdr), otherModes: otherModes,
                                   backing: backing, hdr: hdr)
        } catch {
            makeGuard?.over(announced)
            throw error
        }
        lookAtScreens(after: .came)
        generation += 1
        let gen = generation
        generations[role] = gen
        made[role] = d
        makes[role] = announced
        listedBy[role] = nil
        // Never one of the Desktop's stops (DesktopDisplays.role), even once it has gone.
        if role == .stage { catalog.stageDisplayIDs.insert(d.displayID) }
        // Nor the one that is to take the place of the role's, until its windows are on it (`turnOver`).
        if leaving[role] != nil { catalog.setAside.insert(d.displayID) }
        // Fires on the display's private queue; the roles live on the main actor.
        d.onTerminated = { [weak self] in Task { @MainActor [weak self] in self?.lost(role, generation: gen) } }
        return d
    }

    // MARK: One display in the place of another (VirtualDesktopLife's `swap`: Color changed while a device shows it)

    /// Makes another display of `role` beside the one it has, at that one's size, scale, rate and backing, an HDR one or not, with a serial
    /// of the other kind than the old one's (SillDisplayRole.hdrKind: macOS makes no second display of one identity). `size`: the size it should have, for one that
    /// a change of Color in place left at another. It is
    /// the role's display from here on, waited for as every one (`waitUntilUp`); the old one stays, with its windows, and stays the
    /// Desktop's stop, until `turnOver`. A throw leaves the role as it was.
    func makeInPlace(_ role: SillDisplayRole, size: VirtualDisplay.ModeSize, hdr: Bool) throws -> VirtualDisplay {
        guard let old = made[role], leaving[role] == nil else {
            makeGuard?.over(announced)              // nothing is made
            throw VirtualDisplay.Failure.noDisplayID
        }
        leaving[role] = (old, generations[role] ?? 0, makes[role], listedBy[role])
        do {
            return try make(role, widthPt: size.width, heightPt: size.height, scale: old.scale, refreshHz: old.refreshHz,
                            backing: old.backing, hdr: hdr, kind: !SillDisplayRole.hdrKind(old.serialNum))
        } catch {
            leaving[role] = nil
            throw error
        }
    }

    /// The new one is the Desktop's stop from the catalog's next look on, and the old one none.
    func turnOver(_ role: SillDisplayRole) {
        guard let old = leaving[role], let d = made[role] else { return }
        catalog.setAside.remove(d.displayID)
        catalog.setAside.insert(old.display.displayID)
    }

    /// The old one goes, and is waited for a second at most: macOS arranges the displays anew as it does, and only then is
    /// the new one's mode sure.
    func oldGoes(_ role: SillDisplayRole) async {
        guard let id = dropLeaving(role) else { return }
        let t0 = Date()
        while WindowCatalog.onlineDisplayIDs().contains(id), Date().timeIntervalSince(t0) < 1 {
            try? await Task.sleep(for: .milliseconds(50))
        }
        if let d = made[role], d.bounds.width > 0 { await d.waitUntilOnline(timeout: 1) }
    }

    /// The new one goes, and the one that was there is the role's again, as it was.
    func putBack(_ role: SillDisplayRole) {
        guard let old = leaving.removeValue(forKey: role) else { return }
        dropSharers(role)
        if let d = made.removeValue(forKey: role) {
            catalog.setAside.insert(d.displayID)
            goes(role)
            drop(d)
        }
        catalog.setAside.remove(old.display.displayID)
        made[role] = old.display
        generations[role] = old.generation
        makes[role] = old.make
        listedBy[role] = old.listed
    }

    @discardableResult
    private func dropLeaving(_ role: SillDisplayRole) -> CGDirectDisplayID? {
        guard let old = leaving.removeValue(forKey: role) else { return nil }
        if let make = old.make { makeGuard?.over(make) }
        return drop(old.display)
    }

    /// What `waitUntilUp` came to.
    struct Up {
        /// The role's display: the one `make` returned, or another made beside it for a number of its own.
        let display: VirtualDisplay
        /// Online at the mode asked for.
        let online: Bool
        /// The display that has its number after every try (DisplayNumbers): nothing may stream it.
        let shares: DisplayNumbers.Display?
    }

    /// Waits until `first`, which `make` just made for `role`, is online at its mode (VirtualDisplay.waitUntilOnline, which
    /// selects it with public CoreGraphics if macOS brought it up at another), and has a number of its own (DisplayNumbers,
    /// issue #357): while another display has its number, one more is made beside it at the same size and rate, which gets
    /// the next number, and those before go once the last is up. `mayMake`: asked before each more (a Mac locked meanwhile
    /// makes none). The guard's marker goes when a display never came up, or
    /// once Sill has lived with it (`livesWith`). Removed meanwhile (switched off, off the console, Quit): that display, gone.
    func waitUntilUp(_ first: VirtualDisplay, as role: SillDisplayRole, timeout: TimeInterval = 3,
                     mayMake: () -> Bool = { true }) async -> Up {
        var d = first, count = 1
        var online = await comeUp(d, as: role, timeout: timeout)
        while let other = await sharingOnceNumbered(d, as: role) {
            if other.what == .sills { numberHad.insert(other.id) }
            guard DisplayNumbers.again(after: count), mayMake() else {
                print(DisplayNumbers.gaveUpLine(other: other, made: count))
                dropSharers(role)
                return Up(display: d, online: online, shares: other)
            }
            print(DisplayNumbers.sharedLine(mine: d.displayID, other: other))
            willMake(role)
            guard let next = try? make(role, widthPt: d.widthPt, heightPt: d.heightPt, scale: d.scale, refreshHz: d.refreshHz,
                                       backing: d.backing, beside: count, hdr: d.hdr, kind: SillDisplayRole.hdrKind(d.serialNum)) else {
                dropSharers(role)
                return Up(display: d, online: online, shares: other)
            }
            sharers[role, default: []].append(d)
            (d, count) = (next, count + 1)
            online = await comeUp(d, as: role, timeout: timeout)
        }
        if count > 1 {
            // macOS arranges the displays anew as the others go: only then is this one's place, and its mode, to be read.
            let gone = Set(dropSharers(role)), t0 = Date()
            while !gone.isDisjoint(with: WindowCatalog.onlineDisplayIDs()), Date().timeIntervalSince(t0) < 1 {
                try? await Task.sleep(for: .milliseconds(50))
            }
            if made[role] === d, d.bounds.width > 0 {
                online = await d.waitUntilOnline(timeout: 1)
                print(DisplayNumbers.ownLine(mine: d.displayID, number: CGDisplayUnitNumber(d.displayID)))
            }
        }
        return Up(display: d, online: online, shares: nil)
    }

    private func comeUp(_ d: VirtualDisplay, as role: SillDisplayRole, timeout: TimeInterval) async -> Bool {
        let online = await d.waitUntilOnline(timeout: timeout)
        guard made[role] === d, let make = makes[role] else { return online }      // removed meanwhile, its marker with it
        if d.bounds.width > 0 { livesWith(role, make: make) } else { makeGuard?.over(make) }
        return online
    }

    /// Up is no proof yet (#380): the guard's count goes back, and its marker goes, once Sill has lived with this display
    /// for a while.
    private func livesWith(_ role: SillDisplayRole, make: Int) {
        guard makeGuard != nil else { return }
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(DisplayMakeGuard.settle))
            guard let self, self.makes[role] == make else { return }
            self.makeGuard?.lived(make, seconds: DisplayMakeGuard.settle)
        }
    }

    /// The role's displays kept for their number's sake go; the IDs they had.
    @discardableResult
    private func dropSharers(_ role: SillDisplayRole) -> [CGDirectDisplayID] {
        (sharers.removeValue(forKey: role) ?? []).map(drop)
    }

    /// One of two displays of a role goes, its fellow staying; the ID it had.
    @discardableResult
    private func drop(_ d: VirtualDisplay) -> CGDirectDisplayID {
        MainWatch.shared.closely()
        noteScreens()
        let id = d.displayID
        removed[id] = MainWork.uptime()
        d.destroy()
        lookAtScreens(after: .went)
        return id
    }

    // MARK: The displays' numbers (DisplayNumbers, issue #357)

    /// The displays online now, with the number macOS gave each; not one Sill has just removed, which macOS still lists.
    func numbers() -> [DisplayNumbers.Display] {
        let now = MainWork.uptime()
        removed = removed.filter { now - $0.value < 3 }
        return WindowCatalog.onlineDisplayIDs().filter { removed[$0] == nil }.map { id in
            let role = catalog.role(of: id)
            return DisplayNumbers.Display(id: id, number: CGDisplayUnitNumber(id), what: role == .screen ? .screen : role == .standIn ? .standIn : .sills,
                                          name: role == .screen ? VirtualStage.screen(for: id).map { SafeText.label($0.localizedName) } : nil)
        }
    }

    /// The other display that has the number of the role's; nil with none, or no display of the role's.
    func sharing(_ role: SillDisplayRole) -> DisplayNumbers.Display? {
        made[role].flatMap { DisplayNumbers.sharing($0.displayID, in: numbers()) }
    }

    /// macOS reads no mode of the role's display, which is still there, since another had its number for a moment (DisplayNumbers): it can
    /// take no other size and streams at half its sharpness. Asked once this Mac's displays are quiet.
    func unread(_ role: SillDisplayRole) -> Bool {
        guard let d = made[role], d.displayID != 0, numberHad.contains(d.displayID) else { return false }
        return d.reading == nil
    }

    /// The displays online that are not this Sill's own: what its next one is made beside.
    func otherIDs() -> Set<UInt32> {
        let mine = Set(made.values.map(\.displayID))
        return Set(numbers().map(\.id)).subtracting(mine)
    }

    /// `sharing` for a display that has just come up: its number can take a moment more, half a second at most.
    private func sharingOnceNumbered(_ d: VirtualDisplay, as role: SillDisplayRole) async -> DisplayNumbers.Display? {
        guard made[role] === d, d.bounds.width > 0 else { return nil }
        for _ in 0..<10 where CGDisplayUnitNumber(d.displayID) == DisplayNumbers.none { try? await Task.sleep(for: .milliseconds(50)) }
        return made[role] === d ? sharing(role) : nil
    }

    // MARK: What a change does to the Mac's own screens (DisplayFacts, issues #333 and #380)

    /// The Mac's screens now, just before a change of Sill's displays; a change while the last one's looks still run keeps
    /// what those go by, so one that changed is said once.
    private func noteScreens() {
        if screensBefore == nil { screensBefore = screens() }
    }

    /// The Mac's screens again after the change (`DisplayFacts.looks`), each look against the one before.
    private func lookAtScreens(after change: DisplayFacts.Change) {
        screensLook?.cancel()
        guard screensBefore?.isEmpty == false else { screensBefore = nil; return }       // no screen of the Mac's to go dark
        screensLook = Task { @MainActor [weak self] in
            var waited = 0.0
            for seconds in DisplayFacts.looks {
                try? await Task.sleep(for: .seconds(seconds - waited))
                waited = seconds
                guard !Task.isCancelled, let self, let before = self.screensBefore else { return }
                let now = self.screens()
                for line in DisplayFacts.lines(before: before, after: now, change: change, seconds: seconds) { print(line) }
                self.screensBefore = now
            }
            self?.screensBefore = nil
        }
    }

    private func screens() -> [DisplayFacts.Screen] {
        WindowCatalog.onlineDisplayIDs().filter { catalog.role(of: $0) == .screen }.map { id in
            let b = CGDisplayBounds(id), mode = CGDisplayCopyDisplayMode(id)
            let uuid = CGDisplayCreateUUIDFromDisplayID(id).map { CFUUIDCreateString(nil, $0.takeRetainedValue()) as String }
            return DisplayFacts.Screen(uuid: uuid ?? "display \(id)", name: SafeText.label(VirtualStage.screen(for: id)?.localizedName ?? "display \(id)"),
                                       widthPt: Int(b.width), heightPt: Int(b.height),
                                       scale: mode.map { b.width > 0 ? Int((Double($0.pixelWidth) / Double(b.width)).rounded()) : 1 } ?? 1,
                                       hz: Int((mode?.refreshRate ?? 0).rounded()), asleep: CGDisplayIsAsleep(id) != 0)
        }
    }

    /// Waits until ScreenCaptureKit lists `d`, `role`'s display, as it lists new displays a little after CoreGraphics
    /// does, and keeps the listing (`listed`); `points`, at that size (a display that changed size in place: the Virtual
    /// Desktop's follow). Bounded: without Screen Recording this call has been seen to never return while a virtual
    /// display exists. Nil when it never did within `timeout`, or `d` is no longer the role's display.
    func waitUntilListed(_ d: VirtualDisplay, as role: SillDisplayRole, timeout: TimeInterval = 3,
                         points: (width: Int, height: Int)? = nil) async -> SCDisplay? {
        let t1 = Date()
        var listed: SCDisplay?
        while Date().timeIntervalSince(t1) < timeout {
            let remaining = max(0.2, timeout - Date().timeIntervalSince(t1))
            if let c = await WindowCatalog.shareableContent(excludingDesktopWindows: true, onScreenWindowsOnly: true, timeout: remaining),
               let found = c.displays.first(where: { shown in shown.displayID == d.displayID
                   && (points.map { shown.width == $0.width && shown.height == $0.height } ?? true) }) { listed = found; break }
            try? await Task.sleep(for: .milliseconds(100))
        }
        guard let listed, made[role] === d else { return nil }
        listedBy[role] = listed
        return listed
    }

    /// Removes `role`'s display at once (VirtualDisplay.destroy: macOS takes it away; the window server moves any window
    /// on it to a real display): the ID it had, for its owner's line, or nil when there was none. Call it after the
    /// windows Sill put there went home (VirtualStage.releaseWindow, StageRelease).
    @discardableResult
    func remove(_ role: SillDisplayRole) -> CGDirectDisplayID? {
        if made[role] != nil {
            MainWork.began("removing a display of Sill's")
            MainWatch.shared.closely()
        }
        said.remove(role)
        listedBy[role] = nil
        dropLeaving(role)
        dropSharers(role)
        guard let d = made.removeValue(forKey: role) else {
            goes(role)
            return nil
        }
        noteScreens()
        let id = d.displayID
        removed[id] = MainWork.uptime()
        d.destroy()
        lookAtScreens(after: .went)
        goes(role)
        return id
    }

    /// The role's display has gone, which is no stop of Sill's: its make is over for the guard. The stage writes the marker
    /// of the next make before this one goes, and that one stays (DisplayMakeGuard.Store.over).
    private func goes(_ role: SillDisplayRole) {
        if let make = makes.removeValue(forKey: role) { makeGuard?.over(make) }
    }

    /// Quit and the signals (StreamCoordinator.shutdownForExit, once the stage's window went home through its own
    /// `release`): every display Sill made goes at once, and what a test host said it made.
    func removeAll() {
        for role in SillDisplayRole.allCases { remove(role) }
    }

    /// TEST ONLY (a test host with SILL_TEST_HEADLESS): the role's display is said to be made, never made: no private
    /// call, no ID; it exists (`exists`) until `remove`, and counts as one that came up for the guard's marker (a test
    /// host's own, under SILL_TEST_MAKE_GUARD), which goes once the host has lived with it (`livesWith`). The rules around
    /// it run as on a Mac; nothing reaches the window server.
    func say(_ role: SillDisplayRole) {
        MainWatch.shared.closely()
        said.insert(role)
        makes[role] = announced
        livesWith(role, make: announced)
    }

    /// macOS's display changes (the lid opened, a monitor plugged in, back from a user switch, a display Sill made or
    /// removed): `handler` on the main actor for each change macOS reports, its beginning left out. One callback for the
    /// process, registered on the first call and never removed, its context unretained: safe only while one manager
    /// lives as long as the process, which the coordinator's is (AppModel and the CLI each make one coordinator; the
    /// assessment of 2026-11-18, note 11); a second would need it undone first. It needs the AppKit loop, as every
    /// reconfiguration callback (VirtualDisplay.swift, "Event loop").
    func watchReconfiguration(_ handler: @escaping @MainActor () async -> Void) {
        guard onReconfigured == nil else { return }
        onReconfigured = handler
        CGDisplayRegisterReconfigurationCallback({ _, flags, context in
            guard !flags.contains(.beginConfigurationFlag), let context else { return }
            let displays = Unmanaged<SillDisplays>.fromOpaque(context).takeUnretainedValue()
            Task { @MainActor in await displays.onReconfigured?() }
        }, Unmanaged.passUnretained(self).toOpaque())
    }

    /// macOS tore the display down on its own (its termination handler; `destroy` may fire it too, which is ignored, as
    /// is an older display's). Forgotten here, then the role's `onLost`; a role with none keeps it as it was.
    private func lost(_ role: SillDisplayRole, generation gen: Int) {
        guard gen == generations[role], made[role] != nil, let handler = onLost[role] else { return }
        // It was to take the place of the one there: that one stays.
        if leaving[role] != nil { putBack(role); return }
        made[role] = nil
        listedBy[role] = nil
        dropSharers(role)
        goes(role)
        handler()
    }
}
