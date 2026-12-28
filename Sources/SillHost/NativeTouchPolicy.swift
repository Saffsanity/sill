import CoreGraphics
import Foundation
import StreamProtocol

/// Native touch (kind 57, NativeTouch.swift; docs/steps/2026-12-25-native-touch.md): when the Mac makes a touchscreen for
/// the display a device is shown, where a finger on the picture lands on it, and what becomes of the fingers when
/// something changes under them. Pure: it decides, NativeTouchHub does it on `sill.touch`, VirtualTouchscreen makes the
/// device. Checked by Tests/checks/native-touch.
///
/// Its switch is Settings › Streaming's Native Touch (HostConfig.nativeTouch), on by default (Noah, 2026-12-26). Devices are
/// offered it only by a Mac that can ever have it (`offered`); with any other their Touch Mode has two choices, as before it.
///
/// The fallback: whenever it cannot be (`No`), the window list says so and devices send a finger as before, Direct Touch.
/// Nothing is lost but the touches of that moment, which end as cancels, never as taps.
struct NativeTouchPolicy {
    /// macOS from which it is offered.
    static let macOS = (major: 27, minor: 3)

    static func takes(macOS v: (major: Int, minor: Int)) -> Bool { (v.major, v.minor) >= (macOS.major, macOS.minor) }

    /// Whether the window list says anything of it (`WindowList.nativeTouch`), so that a device has the choice: the switch is
    /// on, and neither this Mac's macOS nor this version of Sill rules it out for good. What passes (Accessibility not
    /// allowed yet, a darkened screen, a turned display) is a 0 there, and the choice stays.
    static func offered(on: Bool, macOS v: (major: Int, minor: Int), entitled: Bool) -> Bool { on && takes(macOS: v) && entitled }

    // MARK: Whether it can be

    /// Why not, for the log and the window list. In the order they are looked at.
    enum No: String, Equatable, CaseIterable {
        case off, oldMacOS, notApproved, noAccessibility, lockUnread, otherUser, darkened, nothingShown, noDisplay, turned, refused

        /// The log's words, after "Native Touch: ".
        var words: String {
            switch self {
            case .off: return "off."
            case .oldMacOS: return "this Mac needs macOS \(NativeTouchPolicy.macOS.major).\(NativeTouchPolicy.macOS.minor) or later. Devices use Direct Touch."
            case .notApproved: return "this version of Sill does not carry Apple’s approval for it. Devices use Direct Touch."
            case .noAccessibility: return "Sill needs Accessibility for it. Devices use Direct Touch."
            case .lockUnread: return "not until Sill has read whether this Mac is locked, a moment after it opens."
            case .otherUser: return "not while another user is on this Mac’s screen."
            case .darkened: return "not while this Mac’s screen is darkened. Devices use Direct Touch."
            case .nothingShown: return "nothing is shown to a device."
            case .noDisplay: return "what is shown is on no display of its own. Devices use Direct Touch."
            case .turned: return "not on a display that is turned. Devices use Direct Touch."
            case .refused: return "macOS did not take the touchscreen for this display. Devices use Direct Touch until Sill opens again."
            }
        }
    }

    /// The Mac's side.
    struct Mac: Equatable {
        var on = false
        var macOS = (major: 0, minor: 0)
        /// Sill's signature carries Apple's HID Virtual Device entitlement (PadEntitlement), or a test host's log.
        var entitled = false
        var accessibility = false
        var lock: LockPolicy.Reading = .unlocked
        /// Whether `lock` has been read at all (LockGate.established). Until it is, as Sill opens, `lock` says off console
        /// though nobody else is there: every launch's log named another user (Noah's Mac, 2026-12-26).
        var lockRead = true
        /// Darken this Mac's screen is up: it lights the screen again at the first input that is not a device's, and a
        /// touchscreen's touches cannot say they are.
        var dark = false

        static func == (a: Mac, b: Mac) -> Bool {
            a.on == b.on && a.macOS == b.macOS && a.entitled == b.entitled && a.accessibility == b.accessibility && a.lock == b.lock && a.lockRead == b.lockRead && a.dark == b.dark
        }
    }

    /// The display the devices are shown, whole or in part.
    struct Target: Equatable {
        var displayID: UInt32
        /// CGDisplayCreateUUIDFromDisplayID as text: the label the touchscreen carries.
        var uuid: String
        /// In global points (CGDisplayBounds).
        var bounds: CGRect
        /// CGDisplayRotation, degrees. How a touchscreen lies on a turned display is not known, so none is made there.
        var rotation = 0.0
        /// The pixels of its current mode, and the most it was made with: a virtual display's own (VirtualDisplay.backing),
        /// the same for every other.
        var pixels = CGSize.zero
        var backing = CGSize.zero
        var widthMM = 0.0
        var heightMM = 0.0
        /// Which display it is, for the touchscreen: a virtual display made again has the same UUID and is another display.
        var key: String { "\(displayID) \(uuid)" }
    }

    /// The log's line as a device chooses Native Touch, comes back to the front with it, or stops asking for it: from there on
    /// its fingers are touches, or Direct Touch's clicks (`in.pointer`).
    static func asks(_ on: Bool, device: String) -> String {
        "Native Touch: \(device) " + (on ? "asks for it." : "no longer asks for it: another Touch Mode, or its Sill is not in front.")
    }

    /// Whether macOS lays a touchscreen over all a virtual display was made with, not over the part its current mode uses
    /// (another project's finding, not tried by us). The test app's five taps on the Virtual Desktop say which: "touches land
    /// where they are aimed" keeps this false; "OFF" by the ratio of the two sizes makes it true.
    static let spansBacking = false

    /// What the Mac's pointer does after a finger's last lift (StreamCoordinator.pointerFollowsFinger; NativeTouchSettings).
    enum PointerFollow: String { case off, warp, move }
    /// For `move`: how long after the last lift, in seconds.
    static let pointerAfterLift = 0.3

    /// Why there is no touchscreen now, or nil where one can be.
    static func why(_ mac: Mac, shown: Bool, target: Target?, refused: Set<String>) -> No? {
        if !mac.on { return .off }
        if !takes(macOS: mac.macOS) { return .oldMacOS }
        if !mac.entitled { return .notApproved }
        if !mac.accessibility { return .noAccessibility }
        // At this Mac's lock screen it stays (Noah, 2026-12-25, after his lock screen trial: "I want to be able to use the touch
        // functionality on the lock screen. Don't remove it."): a paired device's fingers land there as its clicks and keys do.
        if !mac.lockRead { return .lockUnread }
        if mac.lock == .offConsole { return .otherUser }
        if mac.dark { return .darkened }
        if !shown { return .nothingShown }
        guard let target, target.bounds.width > 0, target.bounds.height > 0, UUID(uuidString: target.uuid) != nil else { return .noDisplay }
        if target.rotation.truncatingRemainder(dividingBy: 360) != 0 { return .turned }
        if refused.contains(target.uuid) { return .refused }
        return nil
    }

    // MARK: Where a finger lands

    /// A finger at (`x`, `y`) of the streamed frame, on the display: 0 to 1 each way, as the touchscreen's report has it.
    /// The frame is the source's rectangle `rect` in global points, as for every other input (InputLanding), so the
    /// device's zoom, its rotation and the picture's bars are already out of `x` and `y`. A window reaching past its
    /// display's edge: nil there for a finger that lands (`landing`), and held to the edge for one that moves.
    static func place(x: Double, y: Double, in rect: CGRect, on target: Target, landing: Bool, spansBacking: Bool = Self.spansBacking) -> (x: Double, y: Double)? {
        guard !rect.isNull, rect.width > 0, rect.height > 0, target.bounds.width > 0, target.bounds.height > 0 else { return nil }
        let px = Double(rect.minX) + InputLanding.unit(x) * Double(rect.width)
        let py = Double(rect.minY) + InputLanding.unit(y) * Double(rect.height)
        let fx = (px - Double(target.bounds.minX)) / Double(target.bounds.width)
        let fy = (py - Double(target.bounds.minY)) / Double(target.bounds.height)
        if landing, fx < 0 || fx > 1 || fy < 0 || fy > 1 { return nil }
        let part = spansBacking ? extent(target) : (x: 1, y: 1)
        return (min(1, max(0, fx)) * part.x, min(1, max(0, fy)) * part.y)
    }

    /// How much of what a virtual display was made with its current mode uses, each way.
    static func extent(_ t: Target) -> (x: Double, y: Double) {
        guard t.pixels.width > 0, t.pixels.height > 0, t.backing.width >= t.pixels.width, t.backing.height >= t.pixels.height else { return (1, 1) }
        return (Double(t.pixels.width / t.backing.width), Double(t.pixels.height / t.backing.height))
    }
}

/// What Sill.app's settings read of it.
package enum NativeTouchSettings {
    /// The hidden switch of the test builds before Settings › Streaming had one, a key nothing reads any more.
    package static let formerKey = "SillNativeTouch"
    /// What Sill.app saves for its switch at launch, before it forgets `formerKey`: what the hidden switch said, once, and
    /// nil to save nothing (it was never set, or the switch in Settings has been used, which wins).
    package static func toSave(former: Bool?, saved: Bool?) -> Bool? { saved == nil ? former : nil }
    /// A hidden choice while it is being settled on Noah's Mac, read each time so it can be changed while Sill runs:
    /// `defaults write me.saffer.sill.mac SillNativeTouchPointer -string off|warp|move`. Anything else, and nothing: off.
    static let pointerKey = "SillNativeTouchPointer"
    static var pointerFollow: NativeTouchPolicy.PointerFollow {
        UserDefaults.standard.string(forKey: pointerKey).flatMap(NativeTouchPolicy.PointerFollow.init(rawValue:)) ?? .off
    }
    package static var macOSTakesIt: Bool {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return NativeTouchPolicy.takes(macOS: (v.majorVersion, v.minorVersion))
    }
}

/// The touchscreen and the fingers on it, step by step: what comes in changes the state and gives back what to do. A value,
/// on `sill.touch`.
///
/// - The touchscreen is there only while a device's Touch Mode is Native Touch, `why` is nil, and for the display shown:
///   another display is another touchscreen.
/// - One device's fingers at a time: the first to touch has it until its last finger is gone, and another device's
///   fingers, or one's own that were down when the touches were taken back, count for nothing until they have all left.
/// - A finger that lands while the touchscreen is still being made (the picture's display changed, which a landing may be the
///   first to notice) waits for it, `patience` at most, then goes to it as it came.
/// - Whatever ends the touchscreen under a finger takes the touches back first (a cancel, then the lift), so nothing is
///   clicked and nothing stays held: another display, another user, Darken, the switch, the device gone, its silence. A lock and
///   an unlock take the touches back too, and the touchscreen stays: fingers land on the lock screen.
struct NativeTouchState {
    typealias Session = ObjectIdentifier
    typealias Report = TouchscreenReports.Finger

    enum Effect: Equatable {
        case make(NativeTouchPolicy.Target)
        case remove
        case report([Report])
        /// `WindowList.nativeTouch`, to every device.
        case say(Int)
        case line(String)
        /// Every finger of this device's touch was taken back by the device itself: no tap of it.
        case cancelled(Session)
    }

    /// For the display with this `Target.key`.
    enum Screen: Equatable { case none, making(String), ready(String) }

    private(set) var mac = NativeTouchPolicy.Mac()
    private(set) var shown = false
    private(set) var target: NativeTouchPolicy.Target?
    private(set) var asking: Set<Session> = []
    private(set) var refused: Set<String> = []
    private(set) var screen: Screen = .none
    private(set) var said = NativeTouch.not
    private var lineSaid: NativeTouchPolicy.No? = .off

    /// Whose fingers they are, where each is on the display, and those that landed off it (nothing until they leave).
    private(set) var owner: Session?
    private(set) var down: [Int: Report] = [:]
    private var outside: Set<Int> = []
    private var barred: Set<Session> = []
    private var heardAt = 0.0
    /// Of the touch under way: a finger of it was on the touchscreen, and one left in another way than taken back by its device.
    private var stroke = (landed: false, left: false)
    /// The fingers of one device that landed while the touchscreen was being made, message by message. Its first is the
    /// landing; of moves only the newest is kept.
    private(set) var waiting: (session: Session, since: Double, frames: [(fingers: [TouchFrame.Finger], rect: CGRect)])?
    /// How long they wait, in seconds: macOS takes 0.02 to 0.1 s, and a tap much later than the finger is not wanted.
    static let patience = 0.5

    var why: NativeTouchPolicy.No? { NativeTouchPolicy.why(mac, shown: shown, target: target, refused: refused) }
    var isReady: Bool { if case .ready = screen { return true }; return false }
    /// The log's line as the touchscreen has just been removed: why no finger is a touch from here on. Nil where another is being
    /// made, whose own line follows, and where `why` has just been said.
    var removedLine: String? {
        guard screen == .none else { return nil }
        switch why {
        case nil: return "Native Touch: the touchscreen is gone: " + (asking.isEmpty ? "no device asks for it now." : "Sill quits.")
        case .nothingShown?: return "Native Touch: the touchscreen is gone: " + NativeTouchPolicy.No.nothingShown.words
        case .some: return nil
        }
    }

    /// What went nowhere since the hub last asked (`takeLost`), for the log.
    private var lost: [(why: LostInput, session: Session?)] = []
    private mutating func lose(_ why: LostInput, _ session: Session?) { lost.append((why, session)) }
    mutating func takeLost() -> [(why: LostInput, session: Session?)] {
        guard !lost.isEmpty else { return [] }
        defer { lost = [] }
        return lost
    }

    // MARK: What changes

    mutating func update(_ new: NativeTouchPolicy.Mac) -> [Effect] {
        guard new != mac else { return [] }
        // Turned off and on again asks macOS afresh, and each device says again what it wants: with the switch off it hears
        // nothing of native touch, and cannot say that it chose another Touch Mode meanwhile.
        if mac.on, !new.on { refused = []; asking = [] }
        // The lock screen came up or went under a finger: it was aimed at what was there before.
        let locked = mac.lock != new.lock
        mac = new
        return (locked ? takeBack() : []) + settle()
    }

    /// What the devices are shown now: a display (`target`), or something on none.
    mutating func update(shown: Bool, target new: NativeTouchPolicy.Target?) -> [Effect] {
        guard shown != self.shown || new != target else { return [] }
        // The display took another size, or moved: the fingers were aimed at the one before.
        let moved = target?.key == new?.key && (target?.bounds != new?.bounds || target?.pixels != new?.pixels)
        self.shown = shown
        target = new
        return (moved ? takeBack() : []) + settle()
    }

    /// What the device is shown changed though the display did not (another window on it): the fingers were on the one before.
    mutating func sourceChanged() -> [Effect] { takeBack() }

    /// The device's Touch Mode is Native Touch, or no longer.
    mutating func asks(_ on: Bool, _ session: Session) -> [Effect] {
        let back = !on && holds(session) ? takeBack() : []
        if on { if asking.insert(session).inserted { barred.remove(session) } } else { asking.remove(session) }
        return back + settle()
    }

    mutating func gone(_ session: Session) -> [Effect] {
        let back = holds(session) ? takeBack() : []
        asking.remove(session)
        barred.remove(session)
        return back + settle()
    }

    /// The sessions there are: any other is gone.
    mutating func keep(_ sessions: Set<Session>) -> [Effect] {
        var out: [Effect] = []
        let left = asking.union(barred).union(owner.map { [$0] } ?? []).union(waiting.map { [$0.session] } ?? []).subtracting(sessions)
        for s in left { out += gone(s) }
        return out
    }

    /// macOS took the touchscreen made for `asked`, or did not.
    mutating func made(_ asked: NativeTouchPolicy.Target, taken: Bool, at now: Double) -> [Effect] {
        guard screen == .making(asked.key) else { return [] }
        if taken {
            screen = .ready(asked.key)
            return [.line("Native Touch: this Mac has a touchscreen for display \(target?.displayID ?? 0).")] + settle() + played(at: now)
        }
        refused.insert(asked.uuid)
        return settle()
    }

    /// Makes, removes and says what follows from the state.
    private mutating func settle() -> [Effect] {
        var out: [Effect] = []
        let no = why
        let wanted = no == nil && !asking.isEmpty ? target?.key : nil
        let has: String?
        switch screen { case .none: has = nil; case .making(let u), .ready(let u): has = u }
        if has != wanted {
            if has != nil { out += takeBack() + [.remove]; screen = .none }
            if wanted != nil, let target { screen = .making(target.key); out.append(.make(target)) }
        }
        // One line for each reason as it comes, with the switch on; nothing shown is no reason worth one.
        if no != lineSaid, no != .nothingShown {
            lineSaid = no
            if let no { out.append(.line("Native Touch: " + no.words)) }
        }
        let now = no != nil ? NativeTouch.not : isReady ? NativeTouch.ready : NativeTouch.can
        if now != said { said = now; out.append(.say(now)) }
        return out
    }

    // MARK: The fingers

    /// A device's fingers now, over the streamed `rect`.
    mutating func took(_ fingers: [TouchFrame.Finger], from session: Session, in rect: CGRect, at now: Double) -> [Effect] {
        let left = Self.left(fingers)
        if barred.contains(session) {
            if left { barred.remove(session) }
            lose(.touchBarred, session)
            return []
        }
        guard isReady, let target else {
            if waits(fingers, from: session, in: rect, at: now) { return [] }
            // Nothing takes them: those that are down stay out of it until they have left.
            lose(.touchNotReady, session)
            if !left { barred.insert(session) }
            return []
        }
        if let owner, owner != session {
            if !left { barred.insert(session) }
            lose(.touchOtherDevice, session)
            return []
        }
        heardAt = now
        var next: [Report] = [], cancels = false, off = false, unknown = false
        var here: Set<Int> = []
        for f in fingers.sorted(by: { $0.id < $1.id }) {
            here.insert(f.id)
            off = off || outside.contains(f.id)
            if let was = down[f.id] {
                let at = NativeTouchPolicy.place(x: f.x, y: f.y, in: rect, on: target, landing: false) ?? (was.x, was.y)
                let state: Report.State = f.end == nil ? .down : f.end == TouchFrame.Finger.up ? .lifted : .cancelled
                cancels = cancels || state == .cancelled
                next.append(Report(id: f.id, x: at.0, y: at.1, state: state))
            } else if f.end == nil, !outside.contains(f.id) {
                if let at = NativeTouchPolicy.place(x: f.x, y: f.y, in: rect, on: target, landing: true) {
                    next.append(Report(id: f.id, x: at.x, y: at.y))
                } else {
                    outside.insert(f.id)
                    off = true
                }
            } else if !outside.contains(f.id) {
                unknown = true          // it left, and never landed here: a whole tap may be gone with it
            }
            if f.end != nil { outside.remove(f.id) }
        }
        outside.formIntersection(here)
        if off { lose(.touchOutside, session) }
        if unknown { lose(.touchNeverLanded, session) }
        // One the device no longer names, though it never said how it left: taken back.
        for (id, was) in down where !here.contains(id) {
            next.append(Report(id: id, x: was.x, y: was.y, state: .cancelled))
            cancels = true
            stroke.left = true
        }
        next.sort { $0.id < $1.id }
        if next.contains(where: { $0.state == .down }) { stroke.landed = true }
        if next.contains(where: { $0.state == .lifted }) { stroke.left = true }
        let taken: [Effect] = left && stroke.landed && !stroke.left ? [.cancelled(session)] : []
        if left { stroke = (false, false) }
        let was = down
        down = [:]
        for r in next where r.state == .down { down[r.id] = r }
        owner = left ? nil : session
        guard !next.isEmpty, next != was.values.sorted(by: { $0.id < $1.id }) else {
            if !off, !unknown { lose(.touchSame, session) }
            return taken
        }
        return [.report(next)] + (cancels ? [.report(next.map { $0.state == .cancelled ? lifted($0) : $0 }.filter { $0.state != .lifted || wasCancelled($0.id, next) })] : []) + taken
    }

    private static func left(_ fingers: [TouchFrame.Finger]) -> Bool { fingers.allSatisfy { $0.end != nil } }

    /// Keeps `fingers` for the touchscreen being made. False where they are not to wait: none is being made, they are a
    /// second device's, no finger landed yet, or the landing is too long ago.
    private mutating func waits(_ fingers: [TouchFrame.Finger], from session: Session, in rect: CGRect, at now: Double) -> Bool {
        guard case .making = screen else { return false }
        guard var w = waiting else {
            guard !Self.left(fingers) else { return false }
            waiting = (session, now, [(fingers, rect)])
            return true
        }
        guard w.session == session else { return false }
        guard now - w.since <= Self.patience else { waiting = nil; return false }     // `took` counts this one, touch.notReady
        // A move after a move replaces it; a landing, the first or a finger more, and a lift stay.
        let two = w.frames.suffix(2).map(\.fingers)
        if two.count == 2, (two + [fingers]).allSatisfy({ $0.allSatisfy { $0.end == nil } && $0.map(\.id) == fingers.map(\.id) }) {
            w.frames.removeLast()
        }
        w.frames.append((fingers, rect))
        waiting = w
        return true
    }

    /// The touchscreen is there: what waited for it, in the order it came, unless it waited too long.
    private mutating func played(at now: Double) -> [Effect] {
        guard let w = waiting else { return [] }
        guard now - w.since <= Self.patience else { forgetWaiting(); return [] }
        waiting = nil
        var out: [Effect] = []
        for f in w.frames { out += took(f.fingers, from: w.session, in: f.rect, at: now) }
        return out
    }

    /// What waited goes nowhere; a finger of it still on the glass counts for nothing until it has left.
    private mutating func forgetWaiting() {
        if let w = waiting { lose(.touchNotReady, w.session) }
        if let w = waiting, let last = w.frames.last, !Self.left(last.fingers) { barred.insert(w.session) }
        waiting = nil
    }

    /// `session`'s fingers count for nothing until they have all left (a touch that only woke the display).
    mutating func bar(_ session: Session) -> [Effect] {
        let back = holds(session) ? takeBack() : []
        barred.insert(session)
        return back
    }

    /// A quiet connection under a finger: taken back after `NativeTouch.silence`.
    mutating func tick(at now: Double) -> [Effect] {
        guard !down.isEmpty, now - heardAt >= NativeTouch.silence else { return [] }
        return takeBack() + [.line("Native Touch: a device went quiet with a finger down, so the touch was taken back.")]
    }

    /// Sill quits.
    mutating func quit() -> [Effect] {
        let back = takeBack()
        guard screen != .none else { return back }
        screen = .none
        return back + [.remove]
    }

    /// Every finger that is down taken back: a cancel, then its lift. Its device's fingers count for nothing until they
    /// have left the glass.
    private mutating func takeBack() -> [Effect] {
        if !down.isEmpty { lose(.touchTakenBack, owner) }
        if let owner { barred.insert(owner) }
        forgetWaiting()
        owner = nil
        outside = []
        stroke = (false, false)
        guard !down.isEmpty else { return [] }
        let held = down.values.sorted { $0.id < $1.id }.map { r in var r = r; r.state = .cancelled; return r }
        down = [:]
        return [.report(held), .report(held.map(lifted))]
    }

    /// Whether the fingers down, or those that wait, are `session`'s.
    private func holds(_ session: Session) -> Bool { owner == session || waiting?.session == session }
    private func lifted(_ r: Report) -> Report { var r = r; r.state = .lifted; return r }
    private func wasCancelled(_ id: Int, _ list: [Report]) -> Bool { list.contains { $0.id == id && $0.state == .cancelled } }
}

/// The fingers macOS was told of, for the log's one line a second (`touch.landed`, `touch.lifted`, `touch.cancelled`): a lift
/// is what can be a tap, a cancel never is. A cancel is two reports, itself and its lift, and counts once. A value, the hub's.
struct NativeTouchTally {
    private var down: Set<Int> = []

    mutating func took(_ report: [TouchscreenReports.Finger]) -> (landed: Int, lifted: Int, cancelled: Int) {
        var n = (landed: 0, lifted: 0, cancelled: 0)
        for f in report {
            switch f.state {
            case .down: if down.insert(f.id).inserted { n.landed += 1 }
            case .lifted: if down.remove(f.id) != nil { n.lifted += 1 }
            case .cancelled: if down.remove(f.id) != nil { n.cancelled += 1 }
            }
        }
        return n
    }
}
