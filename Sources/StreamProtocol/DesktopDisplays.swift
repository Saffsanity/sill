import CoreGraphics
import Foundation

/// The Desktop's stops: which of the Mac's displays the Desktop streams when it has more than one, and
/// the Desktop button that steps to the next (issue #91, Noah's decision of 2026-10-19: "the tapping
/// method"; the button "must show which desktop the user is on … and make it clear that tapping moves to
/// the next"). addhumal's PR #173, grown by phase 1 of docs/virtual-desktop-plan.md (§1):
///
/// - The stops (`candidates`): the screens macOS lists and has now (`role`, `online`): never the display Sill makes
///   for a picked window (the stage), nor macOS's 1x stand-in for a Mac with no screen, nor one an old look still
///   lists after it went; one per mirror set, in the arrangement's
///   order (left to right, then top to bottom, as System Settings › Displays draws them) turned so that
///   the main display (the one with the menu bar) comes first. "Desktop 1" is always the main display;
///   each tap moves one display to the right as they sit on the desk, wrapping to the leftmost after the
///   rightmost, and back to the main display after the last stop. A display's ID changes across a sleep
///   (2026-10-28: 21 became 53 and 52), so the numbers come from the arrangement, never from IDs.
/// - The stop the Desktop shows (`resolve`): the main display while this Mac is locked or another user is
///   on its screen (one stop: the lock screen's own display, and nothing of the others); else the one a
///   device stepped to, by its UUID, while it is connected; else the main display, with Virtual Display on
///   or off (issue #345). The choice is the Mac's, not a device's (there is one stream): kept while a device
///   is connected and for `choiceGrace` after the last one left (`keepsChoice`), so a reconnect or a move
///   to the cable comes back to it, and a session that starts later begins on the main display.
/// - A step (kind 47, `next`): the stop after the one shown. One that does not stream goes back to the
///   choice before it (`afterStep`). Input lands on the stop the capture runs on, never the one just
///   chosen (`landing`), and the Mac's pointer goes to the new stop's centre (`pointerTarget`).
/// - The rate (`rate`): the devices' rate, held to the shown stop's refresh rate when it reports one.
/// - The device's button (`button`): today's with one stop or a Mac from before this; with two or more,
///   the stop's label ("Desktop 2"), a dot per stop with the shown one filled while the Desktop streams
///   ("3/7" from seven stops), and VoiceOver's label, value and hint.
/// - The Virtual Desktop (phase 2b, plan §3 as revised 2026-11-18): the last stop, after the screens, while its switch
///   is on and Sill can make it (`candidates`' `virtualDesktop`), listed before its display exists (ID 0 until it is
///   made), its choice kept by a fixed key (`virtualDesktopChoice`), not a display's UUID; the window list's
///   `desktopVirtual` says which stop it is (`virtualNumber`), and the button shows `rectangle.dashed` and "Virtual"
///   on it, VoiceOver "Virtual Desktop, 3 of 3".
/// - Start on the Virtual Desktop (Noah, 2026-12-22: "when that is enabled, Virtual Desktop should be the first display
///   shown on the Desktop button"): a device's own switch, off by default. On, a device that connects while nothing
///   streams is shown the Virtual Desktop at once (`startsOnVirtual`, the host's rule: its hello asks, `Hello.desktopStart`),
///   and its button counts from the Virtual Desktop (`virtualFirst`, `place`): the dots, "1/7" and VoiceOver's "1 of 3"
///   begin with it, the Mac's screens follow in their order. The Mac's cycle is the same circle for every device (the
///   Virtual Desktop comes before the main display as much as after the last screen), so a step (kind 47) and "Desktop 2"
///   mean what they did, and two devices with the switch set differently agree on every stop.
/// - The Virtual Desktop by name (`Ask`, `toVirtual`; Noah, 2026-12-27: a widget's Virtual "only works from Desktop 2"): a
///   quick launch wants that stop and not the next one. Kind 47 with `{"stop":"virtual"}` goes there from any stop and any
///   window, waits for a change of the picture under way instead of being lost in it, and does nothing where it shows.
///
/// Pure (CoreGraphics and Foundation); checked by Tests/checks/desktop-displays.
public enum DesktopDisplays {
    /// A display as the host lists it.
    public struct Display: Equatable {
        public var id: UInt32
        /// The same display's across sleeps and replugs (CGDisplayCreateUUIDFromDisplayID), where its
        /// ID may change.
        public var uuid: String
        /// Global points, as CGDisplayBounds.
        public var frame: CGRect
        /// What it is (`Role`, from `role(vendor:product:madeByStage:)`): only a screen is a stop.
        public var role: Role
        /// Whether it is there now (CGDisplayIsOnline). A look lists the displays of its moment, and the next comes up
        /// to 2 s later: Sill's stage display, removed a second before a step, was counted as a third stop
        /// ("Desktop: display 1 of 3", Noah's test of PR #355, 2026-11-12), its vendor read 0 once it had gone.
        public var online: Bool
        /// The display this one mirrors (CGDisplayMirrorsDisplay), nil when it mirrors none: a mirror set
        /// is one stop.
        public var mirrors: UInt32?
        /// Its mode's refresh rate in Hz (CGDisplayModeGetRefreshRate), nil when it reports none.
        public var refreshHz: Double?
        /// Its name (NSScreen's localizedName, "DELL U2723QE"), for VoiceOver and the log; nil when not known.
        public var name: String?

        public init(id: UInt32, uuid: String, frame: CGRect, role: Role = .screen, online: Bool = true,
                    mirrors: UInt32? = nil, refreshHz: Double? = nil, name: String? = nil) {
            self.id = id; self.uuid = uuid; self.frame = frame; self.role = role; self.online = online
            self.mirrors = mirrors; self.refreshHz = refreshHz; self.name = name
        }
    }

    /// What a listed display is. Only a screen is one of the Desktop's stops (`candidates`).
    public enum Role: Equatable {
        /// A screen to show: the Mac's own, a monitor, a Sidecar iPad, an AirPlay display, another app's virtual display.
        case screen
        /// The display Sill makes for a picked window (VirtualStage, Virtual Display): it holds that window alone, so it
        /// is never a stop and never counted, today or later (Noah, 2026-11-12).
        case stage
        /// Sill's own Desktop display (product 0x0002: #200's for a Mac with no working screen, the Virtual Desktop of
        /// docs/virtual-desktop-plan.md §7): no screen of the Mac's. It is a stop only as the Virtual Desktop, by its role
        /// (`candidates`' `virtualDesktop`).
        case sillDesktop
        /// macOS's own 1x stand-in for a Mac with no screen (vendor 'unkn', model 'virt', seen on macOS 27, PR #200): no
        /// screen shows it.
        case standIn
    }

    /// Sill's display identities (docs/virtual-desktop-plan.md §7; macOS remembers a display by vendor, product and
    /// serial): the stage's (VirtualStage: vendor 0x5111, product 0x0001) and the Desktop's (product 0x0002).
    public static let sillVendor: UInt32 = 0x5111
    public static let stageProduct: UInt32 = 0x0001
    public static let desktopProduct: UInt32 = 0x0002
    /// What CoreGraphics reads of a display ID with no monitor behind it (a display that has gone): vendor and model.
    public static let noMonitor: UInt32 = 0xFFFF_FFFF

    /// A listed display's role, by what it is: the stage's identity (the stage of this Sill or of another on this Mac),
    /// or a display the stage made this run that reads no monitor now (removed, while an old look still lists it: its ID
    /// reads vendor and model 0xFFFFFFFF, measured 2026-11-12; 0 is taken the same way);
    /// else Sill's Desktop identity, macOS's stand-in, or a screen. An ID the stage once had that now reads another
    /// identity (display IDs change across a sleep) is that display. Never "any display with Sill's vendor number": the
    /// Virtual Desktop will be one, and a stop.
    public static func role(vendor: UInt32, product: UInt32, madeByStage: Bool) -> Role {
        if vendor == sillVendor && product == stageProduct { return .stage }
        if madeByStage && (vendor == noMonitor || vendor == 0) { return .stage }
        if vendor == sillVendor && product == desktopProduct { return .sillDesktop }
        if vendor == 0x756e6b6e && product == 0x76697274 { return .standIn }   // 'unkn', 'virt'
        return .screen
    }

    // MARK: The stops

    /// The stops, in the cycle's order: every screen on now (never the stage's display, Sill's Desktop display or
    /// macOS's stand-in, nor one an old look lists after it went), one per
    /// mirror set (a display that mirrors another one listed is that one's stop; two that say they mirror
    /// each other are both kept, so no display is ever lost), left to right and then top to bottom (ties
    /// by ID, so the order never flips between looks), turned to start at `main`'s stop: the main display
    /// itself, or the display it mirrors. Without it among them, the arrangement as it is.
    /// `virtualDesktop` (phase 2b: its switch on and Sill able to make it): the Virtual Desktop after them, the last stop
    /// (`virtualStop`); with no screen it is the only one, as Sill's display for a Mac with no screen.
    /// A screen that mirrors the Virtual Desktop (the host's Show it on this Mac's screens too, ScreenMirror) is that stop's.
    public static func candidates(_ displays: [Display], main: UInt32?, virtualDesktop: Bool = false) -> [Display] {
        let sills = virtualDesktop ? displays.first { $0.role == .sillDesktop && $0.online }?.id : nil
        let shown = displays.filter { $0.role == .screen && $0.online && (sills == nil || $0.mirrors != sills) }
        let byID = Dictionary(shown.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let stops = shown.filter { d in
            guard let m = d.mirrors, m != d.id, let primary = byID[m] else { return true }
            return primary.mirrors == d.id
        }
        let sorted = stops.sorted { ($0.frame.minX, $0.frame.minY, $0.id) < ($1.frame.minX, $1.frame.minY, $1.id) }
        let mainStop = sorted.firstIndex { $0.id == main }
            ?? displays.first { $0.id == main }?.mirrors.flatMap { m in sorted.firstIndex { $0.id == m } }
        let screens = mainStop.map { Array(sorted[$0...] + sorted[..<$0]) } ?? sorted
        return virtualDesktop ? screens + [virtualStop(displays)] : screens
    }

    /// The Virtual Desktop's choice, kept in place of a display's UUID (`resolve`'s `chosen`): its display is made again
    /// each time it is shown and may not exist yet, so the Desktop comes back to it by this, its role's, within the
    /// session span (after a reconnect, a window, a lock).
    public static let virtualDesktopChoice = "sill-virtual-desktop"
    /// Its name among the stops' names: VoiceOver's, the log's, and a 0.6.2 device's "Display 3 of 3, Virtual Desktop".
    public static let virtualDesktopName = "Virtual Desktop"

    /// The Virtual Desktop as a stop: Sill's Desktop display while it is on now (its ID and frame), else a stop with no
    /// display yet (ID 0, no frame), which a step onto it makes; its choice `virtualDesktopChoice` and its name
    /// `virtualDesktopName` either way.
    public static func virtualStop(_ displays: [Display]) -> Display {
        var stop = displays.first { $0.role == .sillDesktop && $0.online }
            ?? Display(id: 0, uuid: virtualDesktopChoice, frame: .zero, role: .sillDesktop)
        stop.uuid = virtualDesktopChoice
        stop.name = virtualDesktopName
        return stop
    }

    /// The Virtual Desktop's place among the stops, counting from 1, for the window list's `desktopVirtual`: only with
    /// two stops or more, as `desktopDisplays`; nil without it.
    public static func virtualNumber(in candidates: [Display]) -> Int? {
        guard candidates.count >= 2 else { return nil }
        return candidates.firstIndex { $0.role == .sillDesktop }.map { $0 + 1 }
    }

    /// The stop the Desktop shows: the first (the main display) while `mainOnly` (this Mac locked, or
    /// another user on its screen); else the one chosen by its UUID while it is connected; else the first.
    public static func resolve(chosen: String?, among candidates: [Display], mainOnly: Bool = false) -> Display? {
        if !mainOnly, let chosen, let d = candidates.first(where: { $0.uuid == chosen }) { return d }
        return candidates.first
    }

    /// The stop whose display the Desktop streams now: `resolve`'s, but while that is the Virtual Desktop before its
    /// display exists (a stop with ID 0: listed, not made yet), the first stop that has a display (the main display)
    /// meanwhile; the host makes it, and the Desktop moves onto it once a look lists it (phase 2b). Nil with none.
    public static func streamed(chosen: String?, among candidates: [Display], mainOnly: Bool = false) -> Display? {
        guard let d = resolve(chosen: chosen, among: candidates, mainOnly: mainOnly) else { return nil }
        return d.id != 0 ? d : candidates.first { $0.id != 0 }
    }

    /// How long the Mac keeps the stop a device stepped to after the last device left, in seconds: a
    /// Desktop asked for again within it (a reconnect, a move to the cable) comes back to it.
    public static let choiceGrace: Double = 30

    /// Whether the choice still stands: while a device is connected, and for `choiceGrace` after the last
    /// one left (`leftAt`, nil when none has left yet); a clock that went back counts as time passed.
    public static func keepsChoice(devices: Int, leftAt: Double?, now: Double) -> Bool {
        if devices > 0 { return true }
        guard let leftAt else { return true }
        return now >= leftAt && now - leftAt < choiceGrace
    }

    /// The stop after `current`, wrapping round; the first when `current` is not a stop; none with fewer
    /// than two.
    public static func next(after current: UInt32?, in candidates: [Display]) -> Display? {
        guard candidates.count > 1 else { return nil }
        guard let i = candidates.firstIndex(where: { $0.id == current }) else { return candidates[0] }
        return candidates[(i + 1) % candidates.count]
    }

    /// The choice kept after a step: the stepped-to stop's when the Desktop streams on it, else the choice
    /// before the step (ScreenCaptureKit can refuse a display, and the button steps only while the Desktop
    /// streams, so a choice that never streams would leave it black for good).
    public static func afterStep(stepped: String, previous: String?, streamed: Bool) -> String? {
        streamed ? stepped : previous
    }

    /// `current`'s place among the stops, counting from 1.
    public static func number(of current: UInt32?, in candidates: [Display]) -> Int? {
        candidates.firstIndex { $0.id == current }.map { $0 + 1 }
    }

    /// Where the Desktop's input lands and its pointer is judged: the stop its capture was built on, as
    /// the newest look places it, which is what the devices show; not the one a device just chose, which
    /// the catalog moves to before the capture restarts. Nil when that display is gone.
    public static func landing(streaming id: UInt32?, among candidates: [Display]) -> CGRect? {
        candidates.first { $0.id == id }?.frame
    }

    /// Where the Mac's pointer goes after the Desktop moves to `frame`: its centre, so the device's arrow
    /// shows at once; nil when the pointer is already on it.
    public static func pointerTarget(pointer: CGPoint?, on frame: CGRect) -> CGPoint? {
        if let pointer, frame.contains(pointer) { return nil }
        return CGPoint(x: frame.midX, y: frame.midY)
    }

    // MARK: Start on the Virtual Desktop

    /// The device's own switch (its Settings, Picture and Display) and its default.
    public static let startKey = "startOnVirtualDesktop"
    public static let startDefaultOn = false
    /// What a host that starts a device on the Virtual Desktop says in its window list (`WindowList.desktopStart`), and a
    /// device whose switch is on in its hello (`Hello.desktopStart`).
    public static let startGeneration = 1

    /// The same from a quick launch, which was asked for the Virtual Desktop just now: started there whatever stop still
    /// stands (`outright`). A host from before it reads it as the switch.
    public static let startOutright = 2

    /// The Mac takes the switch: its window list says `desktopStart` 1 or more. Else the row shows dimmed and nothing of it
    /// acts: the device starts on the main display, and its button counts as before.
    public static func startOffered(host: Int?) -> Bool { (host ?? 0) >= startGeneration }

    /// Whether a device asking for the Desktop is started on the Virtual Desktop (the host's rule): its hello said so
    /// (`asked`), nothing streams (`idle`: a device that joins another's stream sees that), the Virtual Desktop is one of
    /// two stops or more (its switch on, this Mac able to make it), and no other stop was chosen that still stands
    /// (`chosen`, kept 30 s after the last device left: a device back within them returns to it, as before; the Virtual
    /// Desktop itself chosen is a start on it too). Locked, the choice is taken and the main display shows until the unlock.
    /// `outright` (its hello said `startOutright`): whatever was chosen.
    public static func startsOnVirtual(asked: Bool, idle: Bool, chosen: String?, among candidates: [Display], outright: Bool = false) -> Bool {
        asked && idle && virtualNumber(in: candidates) != nil && (outright || chosen == nil || chosen == virtualDesktopChoice)
    }

    // MARK: The Virtual Desktop by name

    /// What a host that takes a stop by its name in kind 47 says in its window list (`WindowList.desktopByName`). A device
    /// sends a name to no other: one from before this would step to the next stop.
    public static let byNameGeneration = 1

    /// Kind 47's payload when it names a stop.
    private struct Named: Codable { var stop: String }
    private static let virtualName = "virtual"

    /// What a kind 47 asks for.
    public enum Ask: Equatable {
        /// The Desktop button's next stop: nothing in it, as every device has sent it.
        case next
        case virtualDesktop
        /// A name this host does not know, from a later device: nothing is done.
        case unknown
    }

    public static func ask(_ payload: Data) -> Ask {
        guard !payload.isEmpty else { return .next }
        guard payload.count <= 256, let named = try? JSONDecoder().decode(Named.self, from: payload) else { return .unknown }
        return named.stop == virtualName ? .virtualDesktop : .unknown
    }

    /// The payload that asks for the Virtual Desktop.
    public static var virtualDesktopAsk: Data { (try? JSONEncoder().encode(Named(stop: virtualName))) ?? Data() }

    /// Where an ask for the Virtual Desktop goes.
    public enum ToVirtual: Equatable {
        /// It shows already: nothing.
        case stays
        /// To its stop, whatever streams, its display made if need be.
        case goes
        /// It is no stop now (its switch off, this Mac cannot make it): the Desktop.
        case desktop
    }

    /// `desktop`: the Desktop streams, on the stop `streaming`.
    public static func toVirtual(desktop: Bool, streaming id: UInt32?, among candidates: [Display]) -> ToVirtual {
        guard let virtual = virtualNumber(in: candidates) else { return desktop ? .stays : .desktop }
        return desktop && number(of: id, in: candidates) == virtual ? .stays : .goes
    }

    /// The longest such an ask waits for a change of the picture under way: a display's rate is read just after it starts,
    /// and the Desktop starts again at that rate (0.17 s on Noah's 75 Hz screen, 2026-12-27), or the display is being made.
    public static let askWaits: Double = 5

    /// The stop the window list names (`WindowList.desktopDisplay`): the one streaming (`streaming`); while nothing streams
    /// (`idle`), the one the Desktop starts on, so a device's button says "Virtual" while the Virtual Desktop is made, not
    /// "Desktop 1" for that second. Nil with none.
    public static func listed(streaming id: UInt32?, idle: Bool, chosen: String?, among candidates: [Display], mainOnly: Bool) -> Int? {
        guard idle, let start = resolve(chosen: chosen, among: candidates, mainOnly: mainOnly) else { return number(of: id, in: candidates) }
        return candidates.firstIndex { $0.uuid == start.uuid }.map { $0 + 1 }
    }

    /// Whether a device's button counts from the Virtual Desktop: its switch on, a Mac that takes it, and the Virtual
    /// Desktop among the stops (`virtual`).
    public static func virtualFirst(on: Bool, host: Int?, virtual: Int?) -> Bool {
        on && startOffered(host: host) && virtual != nil
    }

    /// Stop `n`'s place on a device's button, from 1: the Mac's own number, or counted from the Virtual Desktop's stop
    /// (`virtual`) with `virtualFirst`, in the order the steps go: it, then the main display, then the others.
    public static func place(_ n: Int, of count: Int, virtual: Int?, virtualFirst: Bool) -> Int {
        guard virtualFirst, let virtual, count > 0, (1...count).contains(virtual), (1...count).contains(n) else { return n }
        return (n - virtual + count) % count + 1
    }

    // MARK: The rate

    /// The Desktop's rate on a stop: what the devices ask (`wanted`, already held to 24 and to the Mac's
    /// Frame Rate limit), held to the stop's refresh rate when its display reports one (above 0): a 60 Hz
    /// monitor's Desktop streams at 60, at the 60 fps bitrate, to a 120 Hz iPad, since its capture gives no
    /// more. Never held under 24; a rate past any display's is no rate at all.
    public static func rate(_ wanted: Int, refreshHz: Double?) -> Int {
        guard let hz = refreshHz, hz > 0, hz < 1000 else { return wanted }    // NaN is not > 0
        return min(wanted, max(24, Int(hz.rounded())))
    }

    // MARK: The device's button

    /// The most dots the button draws; from one more the place is written ("3/7").
    public static let maxDots = 6

    /// VoiceOver's label for today's button: with one stop, and from a Mac before this.
    public static var todaysLabel: String { String(localized: "Show the full Mac desktop") }

    /// VoiceOver's hint while a tap takes the Mac back from an app in its full screen.
    public static let returnsHint = String(localized: "Goes back from the full-screen app to the desktop.")

    /// The button's symbols: a screen's, and the Virtual Desktop's (a dashed screen).
    public static let desktopSymbol = "desktopcomputer"
    public static let virtualSymbol = "rectangle.dashed"
    /// The Virtual Desktop's label under its symbol.
    public static var virtualLabel: String { String(localized: "Virtual") }

    /// The Desktop button as a device draws it and VoiceOver reads it.
    public struct Button: Equatable {
        /// The SF Symbol: `desktopSymbol`, or `virtualSymbol` on the Virtual Desktop's stop.
        public var symbol: String
        /// Under the symbol: "Desktop", or the stop's "Desktop 2", or "Virtual".
        public var label: String
        /// One dot per stop, `lit` the shown one (counting from 1), while the Desktop streams on two to
        /// `maxDots` stops; none (0) otherwise.
        public var dots: Int
        public var lit: Int
        /// "3/7" in place of the dots while the Desktop streams on more than `maxDots` stops.
        public var counter: String?
        public var accessibilityLabel: String
        /// "Display 2 of 3, DELL U2723QE"; nil with today's button.
        public var accessibilityValue: String?
        /// "Shows the next display." while a tap steps, else "Shows the Mac’s desktop."; nil with today's.
        public var accessibilityHint: String?
        /// A tap sends kind 47 rather than picking the Desktop: the Mac's next stop, or back from an app in full screen.
        public var steps: Bool
    }

    /// The button for a Mac whose window list says `displays` stops with `current` shown, or that the
    /// Desktop comes back to (`WindowList.desktopDisplays`, `desktopDisplay`, `desktopDisplayNames`), and
    /// whether the Desktop streams now. One stop, which one unknown, or a Mac from before this: today's.
    /// While a window streams the label names the stop a tap brings back, and no dots show: that tap picks
    /// the Desktop, it does not step. `virtual`: the Virtual Desktop's stop (`WindowList.desktopVirtual`,
    /// phase 2b); on it, `virtualSymbol` over "Virtual", and VoiceOver's "Virtual Desktop, 3 of 3". `virtualFirst`: this
    /// device starts on the Virtual Desktop, so the places count from it (`place`): it is the first dot, and VoiceOver's
    /// "Virtual Desktop, 1 of 3", then "Display 1, DELL U2723QE, 2 of 3" on "Desktop 1". `returns`: a tap takes the Mac back
    /// from an app in its full screen (`WindowList.desktopReturns`); the label names the stop it comes back to, which is the
    /// one shown, and never the next.
    public static func button(displays: Int?, current: Int?, names: [String]?, desktopStreams: Bool, virtual: Int? = nil,
                              virtualFirst: Bool = false, returns: Bool = false) -> Button {
        guard let n = shown(displays: displays, current: current), let count = displays else {
            return Button(symbol: desktopSymbol, label: String(localized: "Desktop"), dots: 0, lit: 0, counter: nil, accessibilityLabel: todaysLabel,
                          accessibilityValue: nil, accessibilityHint: returns ? returnsHint : nil, steps: returns)
        }
        let onVirtual = virtual == n
        let at = place(n, of: count, virtual: virtual, virtualFirst: virtualFirst)
        let dots = desktopStreams && count <= maxDots ? count : 0
        return Button(symbol: onVirtual ? virtualSymbol : desktopSymbol,
                      label: label(displays: count, current: n, virtual: virtual), dots: dots, lit: dots > 0 ? at : 0,
                      counter: desktopStreams && count > maxDots ? "\(at)/\(count)" : nil,
                      accessibilityLabel: String(localized: "Desktop"),
                      accessibilityValue: onVirtual ? String(localized: "Virtual Desktop, \(at) of \(count)") : value(n, of: count, names: names, at: at),
                      accessibilityHint: returns ? returnsHint : desktopStreams ? String(localized: "Shows the next display.") : String(localized: "Shows the Mac’s desktop."),
                      steps: desktopStreams || returns)
    }

    /// The button's words under its symbol: "Desktop" with one stop, from a Mac before this, or when which
    /// one is not known; "Virtual" on the Virtual Desktop's stop (`virtual`); else "Desktop 2".
    public static func label(displays: Int?, current: Int?, virtual: Int? = nil) -> String {
        guard let n = shown(displays: displays, current: current) else { return String(localized: "Desktop") }
        return n == virtual ? virtualLabel : String(localized: "Desktop \(n)")
    }

    /// Whether the Desktop button's tap asks for the next stop (kind 47) rather than picking the Desktop:
    /// only while the Desktop streams, from a Mac that says it has two stops or more and which one shows.
    public static func tapSendsNext(desktopStreams: Bool, displays: Int?, current: Int?) -> Bool {
        button(displays: displays, current: current, names: nil, desktopStreams: desktopStreams).steps
    }

    /// A device's own step, kept on its button until the Mac's list shows where it landed: the stops as the button
    /// had them when the tap went out, and the stop the tap asked for. Stepping to a Virtual Desktop not yet made,
    /// the Mac's lists name another stop (or none) for the second macOS takes to make the display, and the button
    /// said "Desktop 1" before "Virtual" (Noah's iPhone Duo, 2026-12-21). Only the button's face: the picture and
    /// what the Mac streams are as before.
    public struct StepHold: Equatable {
        public var displays: Int
        public var expected: Int
        public var names: [String]?
        public var virtual: Int?
    }

    /// How long a button keeps a step the Mac has not shown: making the Virtual Desktop takes about a second; after
    /// this the button goes by the Mac's list again (a step the Mac refused).
    public static let stepHoldSeconds: Double = 3

    /// What the button keeps from a tap that steps: the stop after `current`, the first after the last. Nil when the
    /// tap does not step (`tapSendsNext`). `current` is what the button shows, a step still kept included, so a
    /// second tap goes on from the first.
    public static func stepHold(desktopStreams: Bool, displays: Int?, current: Int?, names: [String]?, virtual: Int?) -> StepHold? {
        guard tapSendsNext(desktopStreams: desktopStreams, displays: displays, current: current), let displays, let current else { return nil }
        return StepHold(displays: displays, expected: current % displays + 1, names: names, virtual: virtual)
    }

    /// Whether the button still shows the kept step: until the Mac's list shows that stop, or the time is up.
    public static func holds(_ hold: StepHold, current: Int?, elapsed: Double) -> Bool {
        if elapsed >= stepHoldSeconds || elapsed < 0 { return false }
        return current != hold.expected
    }

    /// VoiceOver's value: "Display 2 of 3, DELL U2723QE", with the stop's name only when the Mac named
    /// every stop; also what a device says after its own step lands. `at`: its place on a button that counts from the
    /// Virtual Desktop, said after the display's own number when they differ ("Display 1, DELL U2723QE, 2 of 3").
    public static func value(_ n: Int, of count: Int, names: [String]?, at: Int? = nil) -> String {
        let name = names.flatMap { $0.count == count && (1...count).contains(n) ? $0[n - 1] : nil }?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if let at, at != n { return name.isEmpty ? String(localized: "Display \(n), \(at) of \(count)") : String(localized: "Display \(n), \(name), \(at) of \(count)") }
        return name.isEmpty ? String(localized: "Display \(n) of \(count)") : String(localized: "Display \(n) of \(count), \(name)")
    }

    private static func shown(displays: Int?, current: Int?) -> Int? {
        guard let displays, displays > 1, let current, (1...displays).contains(current) else { return nil }
        return current
    }
}
