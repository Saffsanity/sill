import Foundation
import AppKit
import QuartzCore
import CoreGraphics
import ApplicationServices
import Darwin
import os
import StreamProtocol

/// Turns client input into CGEvents aimed at the streamed source.
///
/// The client sends positions as fractions of the video frame (0…1); everything here maps them
/// onto `rect`, the source's current screen rectangle in CG global coordinates (points, top-left
/// origin — the same space CGEvent uses), so the phone never learns anything about Mac geometry
/// and a window that moves or resizes just changes `rect`.
///
/// Threading: main actor. Input arrives on the network queue and hops here through the
/// coordinator, and posting CGEvents from the main thread is fine.
///
/// Every post of a pointer or scroll event is noted in the PointerWatch just before it happens
/// (`watch`), so the pointer moving under it reads as Sill's own motion, not the Mac's. A synthetic
/// host posts nothing (`dryRun`). A device's key held down repeats here, as the Mac's own keyboard
/// repeats a key (KeyRepeat: posted events never repeat by themselves).
@MainActor
final class InputInjector {
    /// Two downs of the same button within this time and distance are a double (then triple) click.
    private static let multiClickInterval: CFTimeInterval = 0.35
    private static let multiClickSlop: CGFloat = 12

    private struct ButtonState {
        var isDown = false
        /// The device whose down of it went last, while it is down: once the Mac no longer serves that
        /// device, its up of this button is the only input of it that still goes (RevokedInput).
        var owner: KeyStrokes.Device?
        var clicks: Int64 = 1
        var lastDownAt: CFAbsoluteTime = -1_000
        var lastDownPoint: CGPoint = .zero
    }

    /// `.privateState` isolates Sill's synthetic pointer and scroll events from third-party remote
    /// desktop agents or input-method utilities that leave undocumented flag bits (e.g. 0x20000000)
    /// or stuck virtual button state in `.hidSystemState`, which otherwise makes WindowServer drop
    /// clicks silently. Standard modifiers physically held on the Mac (`Self.modifierBits`) are still
    /// merged explicitly onto pointer and scroll events (`effectiveMouseFlags()`), and every event
    /// carries `DarkenPolicy.eventTag` (`kCGEventSourceUserData`), so while this Mac's screen is dark
    /// a device's keys, clicks and pointer never count as a person's at the Mac (DarkenPolicy rule 7).
    private let source: CGEventSource? = {
        let source = CGEventSource(stateID: .privateState)
        source?.userData = DarkenPolicy.eventTag
        return source
    }()

    /// Modifiers held by connected devices merged with standard modifiers (`shift`, `control`,
    /// `option`, `command`) physically held on the Mac, stripping any non-modifier HID state bits.
    private func effectiveMouseFlags() -> CGEventFlags {
        let physical = !dryRun ? (CGEventSource.flagsState(.hidSystemState).rawValue & Self.modifierBits) : 0
        return CGEventFlags(rawValue: keys.heldFlags | physical)
    }
    private var lastMoveArrival: CFTimeInterval = 0   // jitter probe, see apply()
    private var left = ButtonState()
    private var right = ButtonState()
    /// An Apple Pencil's left button, apart from kind 8's: as with Sidecar's Pencil, its down goes
    /// whoever else holds the button, and its stroke drags until its own up (PenTablet).
    private var penButton = ButtonState()

    /// The Mac's pointer (docs/pointer-visibility-plan.md §4.5): told just before each post of a
    /// pointer or scroll event, never after. The network queue reads the pointer while this posts,
    /// so a read could fall between the post taking effect and a note made after it, and take
    /// Sill's own move for the Mac's; that matters most for a held click, posted a second or more
    /// after it was read, when the arrival's settle is long over. Keys and text note nothing: they
    /// do not move the pointer.
    var watch: PointerWatch?
    /// A synthetic host (the plan's Q10): every event that would be posted is counted (`in.dry`,
    /// one per post: a pointer or scroll event one, a typed character or a Return two) and none
    /// reaches the Mac, since the test pattern is not the screen; the per-type counters stay at
    /// zero and no Accessibility reminder prints. With the TEST ONLY scripted pointer a pointer
    /// event moves that pointer to its position instead (PointerWatch.sillMoved(to:)).
    var dryRun = false
    /// TEST ONLY (SILL_TEST_INPUT_LOG=1, a synthetic host, which posts nothing: `testInputLog`): each
    /// event a dry run would post is printed, a keyboard event with the flags it was made with ("Test
    /// input: key 49 up (none)"), a pointer or scroll event with those the last keyboard event would
    /// have left in the HID state table, which it would start from ("Test input: left mouse down
    /// (none) at 756,474", a button's with where it goes): what a device's keys leave for its next
    /// click, without posting anything; and the check a key's up arms (`KeyUpCheck`). A scroll event
    /// says its point deltas, phase and place ("Test input: scroll dy 12 dx 0, gesture changed (none)
    /// at 756,474"), so a test reads which way a device's scroll went (positive dy moves the content
    /// down) and where it lands. A held key's repeat says so ("Test input: key 123 repeat (option)"),
    /// and its start says when the repeats come ("Test input: key 123 repeats after 0.50 s, every 0.033 s").
    var testLog = false
    /// The flags of the last keyboard event posted (a dry run's: that would have been), which the HID
    /// state table holds by KeyStrokes' inference: the check after a key's up reads the table against
    /// it, and the TEST ONLY log gives it to each pointer event.
    private var lastKeyFlags: UInt64 = 0
    /// Where the last pointer event went: a synthetic host's pointer, which it never reads.
    private var lastPointerLocation: CGPoint = .zero
    /// The streamed source's display's own pixel scale (StreamCoordinator sets it as each pipeline
    /// starts; nil for the test pattern): a position lands at most on that display's last pixel row
    /// and column (InputLanding).
    var displayScale: CGFloat?

    // MARK: Entry point

    /// One device's input. `device` is its connection, whose keys KeyStrokes keeps down until they
    /// come up or it leaves (`releaseKeys`). `rect` is the streamed source's rectangle, or `.null` for
    /// input with nowhere to land that still goes (`isUpOfSomethingDown`: StreamCoordinator), a
    /// button's up then going where the pointer is.
    func apply(_ event: InputEvent, in rect: CGRect, from device: KeyStrokes.Device) {
        // A Mac off console takes nothing from a device but the up of what it holds down (LockPolicy,
        // docs/locked-mac-plan.md): the coordinator decides first; this is the last word before a post.
        if lockReading?() == .offConsole, !releasesWhatItHolds(event, from: device) {
            Stats.shared.bump("in.locked")
            return
        }
        // An open menu of Sill's own would take the key, its Quit Sill among them (DeviceKeys, rule 2).
        if heldFromOwnMenu(event) { return }
        if !dryRun { remindAboutAccessibilityIfNeeded() }
        settleHeld(before: event, from: device)
        switch event {
        case .pointer(let action, let x, let y):
            // Jitter probe: how evenly do pointer moves arrive? A Pencil or trackpad drag should
            // land every 8–16 ms; buckets above that are the stutter the device user feels.
            if action == .move {
                let now = CACurrentMediaTime()
                let gap = now - lastMoveArrival
                lastMoveArrival = now
                if gap < 1.0 {
                    if gap > 0.100 { Stats.shared.bump("in.gap>100ms") }
                    else if gap > 0.050 { Stats.shared.bump("in.gap>50ms") }
                    else if gap > 0.025 { Stats.shared.bump("in.gap>25ms") }
                }
            }
            pointer(action, at: point(x, y, in: rect), from: device)
        case .scroll(let x, let y, let dx, let dy):
            scroll(at: point(x, y, in: rect), dx: dx * rect.width, dy: dy * rect.height, from: device)
        case .text(let string):
            type(string, from: device)
        case .scrollGesture(let phase, let x, let y, let reversed):
            scrollGesture(phase, at: point(x, y, in: rect), reversed: reversed)
        case .key(let hidUsage, let down, let modifiers):
            key(hidUsage: hidUsage, down: down, modifiers: modifiers, from: device)
        case .magnify(let phase, let x, let y, let amount):
            pinch(.magnify, phase, at: point(x, y, in: rect), value: amount, from: device)
        case .rotate(let phase, let x, let y, let degrees):
            pinch(.rotate, phase, at: point(x, y, in: rect), value: degrees, from: device)
        case .inputSource(let language):
            switchInputSource(language)
        case .specialKey(let name, let modifiers):
            specialKey(name, modifiers: modifiers, from: device)
        case .combination(let character, let modifiers):
            combination(character, modifiers: modifiers, from: device)
        }
    }

    /// Whether an open menu of Sill's own has the keyboard now (DeviceKeys, rule 2).
    private func ownMenuTakesKeys() -> Bool {
        DeviceKeys.menuTakes(mode: RunLoop.main.currentMode?.rawValue, locked: lockReading?().locked == true)
    }
    /// Said once a run: a device typed while Sill's own menu was open.
    private var saidOwnMenu = false

    /// A device's key or text that an open menu of Sill's own would take: not posted, counted, and said once. The up of a
    /// key that is down on the Mac goes as ever, so none stays down.
    private func heldFromOwnMenu(_ event: InputEvent) -> Bool {
        guard DeviceKeys.holdsBack(event, menuTakes: ownMenuTakesKeys(), upOfSomethingDown: isUpOfSomethingDown(event)) else { return false }
        if case .key(_, false, _) = event { return true }       // the up of a key held back: nothing to say
        DeviceKeys.count()
        if !saidOwnMenu { saidOwnMenu = true; print(DeviceKeys.Words.menu) }
        return true
    }

    /// Where a device's position lands on the Mac: its fraction of `rect`, held to the rectangle's
    /// last pixel row and column (InputLanding: a device's bottom edge, y = 1, is `rect.maxY`, the row
    /// past the last); with no source to place it on (`.null`), where the pointer is now.
    private func point(_ x: Double, _ y: Double, in rect: CGRect) -> CGPoint {
        if rect.isNull { return pointerNow() }
        return InputLanding.point(x: x, y: y, in: rect, displayScale: displayScale)
    }

    /// Where the Mac's pointer is: read (no permission) on a host that posts; on a synthetic host,
    /// which never reads the real pointer, where its last pointer event went.
    private func pointerNow() -> CGPoint {
        if !dryRun, let location = CGEvent(source: nil)?.location { return location }
        return lastPointerLocation
    }

    /// The one place an event reaches the Mac: posted, or in a dry run only counted. True when it
    /// was posted. Noted first (OwnPosts, run 9 of PR #400), so the darkening never takes it for a person's.
    private func post(_ event: CGEvent) -> Bool {
        OwnPosts.posted(keyDown: event.type == .keyDown)
        LeftBehind.posted(event.type)
        if Self.isKeyboard(event.type) { lastKeyFlags = event.flags.rawValue & (KeyStrokes.capsLock | Self.modifierBits) }
        if dryRun {
            if testLog, !quietLog { logTest(event) }
            Stats.shared.bump("in.dry")
            return false
        }
        event.post(tap: .cghidEventTap)
        return true
    }

    private static func isKeyboard(_ type: CGEventType) -> Bool { type == .keyDown || type == .keyUp || type == .flagsChanged }

    /// TEST ONLY: one line for an event a dry run would have posted (`testLog`).
    private func logTest(_ event: CGEvent) {
        // The function row's media keys and volume (SpecialKeys.Button): the button and its state are in the system event's data.
        if let button = NSEvent(cgEvent: event), button.type == .systemDefined {
            let read = SpecialKeys.Button.read(data1: button.data1)
            print("Test input: button \(read.type) \(read.down ? "down" : "up") (\(KeyStrokes.names(event.flags.rawValue)))")
            return
        }
        let what: String
        switch event.type {
        case .keyDown, .keyUp, .flagsChanged:
            // What it carries beside the modifiers, as a keyboard's event does (KeyEventFlags), on a line of its own.
            if let own = KeyEventFlags.described(event.flags.rawValue) { print("Test input: the next key as a keyboard's: \(own)") }
            let key = event.getIntegerValueField(.keyboardEventKeycode)
            let repeated = event.type == .keyDown && event.getIntegerValueField(.keyboardEventAutorepeat) != 0
            // Typed text's key down says first what it types (TypedKeys), on a line of its own.
            if event.type == .keyDown, !repeated, let typed = Self.typedString(event) { print("Test input: typing \(typed)") }
            what = "key \(key) " + (repeated ? "repeat" : event.type == .keyDown ? "down" : event.type == .keyUp ? "up" : "flags changed")
            print("Test input: \(what) (\(KeyStrokes.names(lastKeyFlags)))")
            return
        case .mouseMoved: what = "pointer move"
        case .leftMouseDown: what = "left mouse down"
        case .leftMouseUp: what = "left mouse up"
        case .leftMouseDragged: what = "left mouse drag"
        case .rightMouseDown: what = "right mouse down"
        case .rightMouseUp: what = "right mouse up"
        case .rightMouseDragged: what = "right mouse drag"
        case .scrollWheel: what = Self.scrollTestText(event)
        case Self.gestureEventType:
            // A pinch or a turn (`postGesture`): its value, its phase (1 began, 2 changed, 4 ended) and where.
            let rotate = event.getIntegerValueField(Self.gestureSubtypeField) == Self.subtype(.rotate)
            what = rotate ? "rotate \(event.getDoubleValueField(Self.rotationField))"
                : "magnify \(event.getDoubleValueField(Self.magnificationField))"
            print("Test input: \(what) (phase \(event.getIntegerValueField(Self.gesturePhaseField))) "
                  + "at \(Int(event.location.x.rounded())),\(Int(event.location.y.rounded()))")
            return
        case .tabletProximity:
            print("Test input: pen \(event.getIntegerValueField(.tabletProximityEventEnterProximity) != 0 ? "enters" : "leaves")")
            return
        default: what = "event \(event.type.rawValue)"
        }
        // A button's event says where it goes: a button's up with no source goes where the pointer is.
        // So does a scroll event: the window under its location is the one it scrolls, every event of
        // a gesture (`postScroll`).
        let placed = event.type != .mouseMoved
        var at = placed ? " at \(Int(event.location.x.rounded())),\(Int(event.location.y.rounded()))" : ""
        // A move's and a drag's travel, as the event carries it (PointerDelta).
        if PointerTravel.carries(event.type) {
            at += " delta \(event.getIntegerValueField(.mouseEventDeltaX)),\(event.getIntegerValueField(.mouseEventDeltaY))"
        }
        // A pen's point says its pressure and tilt, as the event carries them, and how far back the stroke
        // clock timed it (PenClock: a point of a stroke whose samples came in a burst is timed as drawn).
        var pen = ""
        if event.type != .scrollWheel, event.getIntegerValueField(.mouseEventSubtype) == Int64(CGEventMouseSubtype.tabletPoint.rawValue) {
            pen = String(format: " pen %.3f tilt %.2f,%.2f", event.getDoubleValueField(.tabletEventPointPressure),
                         event.getDoubleValueField(.tabletEventTiltX), event.getDoubleValueField(.tabletEventTiltY))
            if event.timestamp != 0 {
                let back = (Double(clock_gettime_nsec_np(CLOCK_UPTIME_RAW)) - Double(event.timestamp)) / 1_000_000
                pen += String(format: ", timed %.1f ms back", max(back, 0))
            }
        }
        print("Test input: \(what) (\(KeyStrokes.names(lastKeyFlags)))\(at)\(pen)")
    }

    /// TEST ONLY: the Unicode string set on a key event, quoted ("\"H\""; a control character as its U+ code), or nil.
    private static func typedString(_ event: CGEvent) -> String? {
        var length = 0
        var units = [UniChar](repeating: 0, count: 8)
        event.keyboardGetUnicodeString(maxStringLength: units.count, actualStringLength: &length, unicodeString: &units)
        guard length > 0 else { return nil }
        let text = String(utf16CodeUnits: units, count: min(length, units.count))
        let shown = text.unicodeScalars.map { $0.value < 0x20 || $0.value == 0x7F ? String(format: "U+%04X", $0.value) : String($0) }.joined()
        return "\"\(shown)\""
    }

    /// TEST ONLY: a scroll event as the log gives it, "scroll dy 12 dx 0, gesture changed": its point
    /// deltas, vertical first as the event's axes are (`postScroll`'s wheel1 and wheel2, the device's dy
    /// and dx in points: positive moves the content down or right), and where it is in a gesture: its
    /// scroll phase (began, changed, ended), its momentum phase (the coast's begin, continue, end), or
    /// neither (a wheel's plain delta); and "against the fingers" where a gesture says so (ScrollMark).
    private static func scrollTestText(_ event: CGEvent) -> String {
        let dy = event.getIntegerValueField(.scrollWheelEventPointDeltaAxis1)
        let dx = event.getIntegerValueField(.scrollWheelEventPointDeltaAxis2)
        var phase: String
        switch (event.getIntegerValueField(.scrollWheelEventScrollPhase), event.getIntegerValueField(.scrollWheelEventMomentumPhase)) {
        case (Int64(CGScrollPhase.began.rawValue), _): phase = "gesture began"
        case (Int64(CGScrollPhase.changed.rawValue), _): phase = "gesture changed"
        case (Int64(CGScrollPhase.ended.rawValue), _): phase = "gesture ended"
        case (_, Int64(CGMomentumScrollPhase.begin.rawValue)): phase = "coast began"
        case (_, Int64(CGMomentumScrollPhase.continuous.rawValue)): phase = "coast"
        case (_, Int64(CGMomentumScrollPhase.end.rawValue)): phase = "coast ended"
        case (0, 0): phase = "wheel"
        case (let scroll, let momentum): phase = "phase \(scroll)/\(momentum)"
        }
        if phase != "wheel", !ScrollMark.isSet(on: event) { phase += ", against the fingers" }
        return "scroll dy \(dy) dx \(dx), \(phase)"
    }

    /// TEST ONLY: SILL_TEST_INPUT_LOG, read once at the coordinator's start. "1" on a synthetic host
    /// (which posts nothing) turns the log on; anything else, or any other host, is ignored with one
    /// line. Nothing prints without the variable.
    static func testInputLog(synthetic: Bool, environment env: [String: String]) -> (on: Bool, line: String?) {
        guard let value = env["SILL_TEST_INPUT_LOG"], !value.isEmpty else { return (false, nil) }
        guard synthetic else { return (false, "SILL_TEST_INPUT_LOG ignored: only a --synthetic host takes it.") }
        guard value == "1" else { return (false, "SILL_TEST_INPUT_LOG=\(value) ignored: 1 turns it on.") }
        return (true, "Test input log: each event this host would post is printed; a --synthetic host posts none.")
    }

    // MARK: A pinch and a turn (PinchGestures)

    /// The trackpad's magnify and rotate gestures have no public CGEvent constructor. Each is the window
    /// server's gesture event (NSEventTypeGesture, 29) with its subtype (8 magnify, 5 rotate), its value
    /// (field 113, the magnification; field 114, the turn in degrees) and a phase around it (field 132:
    /// 1 began, 2 changed, 4 ended), the fields AppKit reads for `NSEvent.magnification` and
    /// `NSEvent.rotation`: private numbers, as `SymbolicHotKeys` and the virtual display are private API.
    /// The magnify's were tried by the PR's author on macOS 27.2 (Maps, Safari, Figma); the rotate's are
    /// the same table's and wait for a device test (docs/steps/2026-11-19-ready-261.md).
    private static let gestureEventType = CGEventType(rawValue: 29)!
    private static let gestureSubtypeField = CGEventField(rawValue: 110)!
    private static let magnificationField = CGEventField(rawValue: 113)!
    private static let rotationField = CGEventField(rawValue: 114)!
    private static let gesturePhaseField = CGEventField(rawValue: 132)!
    private static func subtype(_ kind: PinchGestures.Kind) -> Int64 { kind == .magnify ? 8 : 5 }
    private static func phaseValue(_ phase: PinchPhase) -> Int64 {
        switch phase { case .began: return 1; case .changed: return 2; case .ended: return 4 }
    }
    /// What a device's pinch and turn have open on the Mac, and where (PinchGestures, pure).
    private var pinches = PinchGestures()
    private var pinchWatchdog: Task<Void, Never>?

    /// One event of a device's pinch or turn: the pointer under it first when it begins, then its gesture
    /// event, every event of one gesture where it began (PinchGestures).
    private func pinch(_ kind: PinchGestures.Kind, _ phase: PinchPhase, at location: CGPoint, value: Double, from device: KeyStrokes.Device) {
        Stats.shared.bump("in.pinchPhase")
        let step = pinches.apply(kind, phase, value: value, at: location, pointer: pointerNow())
        // Nothing open takes it (PinchGestures.idleTimeout ended it, or its began never came), or it is no number.
        if step == .nothing { LostInputs.count(value.isFinite ? .pinchClosed : .notFinite, from: device, person: phase != .ended) }
        for p in step.ending { postGesture(p) }
        if let to = step.movePointerTo { pointer(.move, at: to) }
        for p in step.posts { postGesture(p) }
        rearmPinchWatchdog()
    }

    private func postGesture(_ p: PinchGestures.Post) {
        guard let event = CGEvent(source: source) else { LostInputs.count(.noEvent); return }
        event.type = Self.gestureEventType
        event.location = p.at
        event.setIntegerValueField(Self.gestureSubtypeField, value: Self.subtype(p.kind))
        event.setIntegerValueField(Self.gesturePhaseField, value: Self.phaseValue(p.phase))
        event.setDoubleValueField(p.kind == .magnify ? Self.magnificationField : Self.rotationField, value: p.value)
        watch?.sillMoved(to: p.at)   // before the post, as every pointer and scroll event (`watch`)
        lastPointerLocation = p.at
        if post(event) { Stats.shared.bump(p.kind == .magnify ? "in.magnify" : "in.rotate") }
    }

    /// `PinchGestures.idleTimeout` with no event while a gesture is open: it ends there (a device that
    /// dropped off mid-pinch). Main actor, inherited from this method, as the scroll watchdog's.
    private func rearmPinchWatchdog() {
        pinchWatchdog?.cancel()
        guard pinches.isOpen else { pinchWatchdog = nil; return }
        pinchWatchdog = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(PinchGestures.idleTimeout * 1_000_000_000))
            guard !Task.isCancelled, let self, self.pinches.isOpen else { return }
            for p in self.pinches.idle() { self.postGesture(p) }
            Stats.shared.bump("in.pinchTimeout")
        }
    }

    // MARK: Pointer

    /// How far each move takes the pointer, which the event says as a mouse's does (PointerDelta, issue #481).
    private var travel = PointerTravel()

    /// `device`: whose input it is (nil for the host's own let-go at its end, `releaseAll`); a button's
    /// down makes it the button's owner until its up.
    /// `pen`: the event is an Apple Pencil's point and carries a tablet pen's pressure and tilt
    /// (PenEvents.stamp); everything else about it is the mouse event kind 8 posts, but its button,
    /// which is the pen's own (`penButton`): its move is a drag exactly while its tip is down, as
    /// Sidecar posts a Pencil's, whatever kind 8's buttons are doing.
    /// `time`: a pen's point of a stroke, timed by the stroke clock (PenClock), in seconds on the event
    /// clock; nil leaves the event the time macOS gives it as it is posted.
    private func pointer(_ action: PointerAction, at location: CGPoint, from device: KeyStrokes.Device? = nil, pen: PenPoint? = nil,
                         time: Double? = nil) {
        let type: CGEventType
        let button: CGMouseButton
        var clicks: Int64 = 1

        switch action {
        case .move where pen != nil:
            type = pen?.tipDown == true ? .leftMouseDragged : .mouseMoved; button = .left; clicks = penButton.clicks
        case .leftDown where pen != nil:
            beginClick(&penButton, at: location, by: device)
            type = .leftMouseDown; button = .left; clicks = penButton.clicks
        case .leftUp where pen != nil:
            penButton.isDown = false
            type = .leftMouseUp; button = .left; clicks = penButton.clicks
        case .move:
            // A move with a button held is a drag; sending .mouseMoved instead would break
            // text selection and window dragging.
            if left.isDown { type = .leftMouseDragged; button = .left; clicks = left.clicks }
            else if right.isDown { type = .rightMouseDragged; button = .right; clicks = right.clicks }
            else { type = .mouseMoved; button = .left }
        case .leftDown:
            beginClick(&left, at: location, by: device)
            type = .leftMouseDown; button = .left; clicks = left.clicks
        case .leftUp:
            left.isDown = false; left.owner = nil
            type = .leftMouseUp; button = .left; clicks = left.clicks   // the up carries the down's count
        case .rightDown:
            beginClick(&right, at: location, by: device)
            type = .rightMouseDown; button = .right; clicks = right.clicks
        case .rightUp:
            right.isDown = false; right.owner = nil
            type = .rightMouseUp; button = .right; clicks = right.clicks
        }

        guard let event = CGEvent(mouseEventSource: source, mouseType: type,
                                  mouseCursorPosition: location, mouseButton: button) else { LostInputs.count(.noEvent, from: device); return }
        event.flags = effectiveMouseFlags()
        if type != .mouseMoved { event.setIntegerValueField(.mouseEventClickState, value: clicks) }
        // The travel of a move or a drag, in the two fields a mouse's motion fills beside its place: an event made at
        // a position says 0, 0, which a hover or a drag that goes by the motion takes for none (issue #481).
        let went = travel.went(to: location, at: Self.clock(), from: pointerNow)
        if PointerTravel.carries(type) {
            event.setIntegerValueField(.mouseEventDeltaX, value: went.dx)
            event.setIntegerValueField(.mouseEventDeltaY, value: went.dy)
            event.setIntegerValueField(.eventUnacceleratedPointerMovementX, value: went.dx)
            event.setIntegerValueField(.eventUnacceleratedPointerMovementY, value: went.dy)
        }
        // One synthetic "finger": a constant event number keeps a down/drag/up sequence coherent.
        event.setIntegerValueField(.mouseEventNumber, value: 0)
        if let pen { PenEvents.stamp(event, with: pen) }
        if let time { event.timestamp = PenClock.timestamp(time) }
        watch?.sillMoved(to: location)   // before the post (see `watch`); a dry run moves the scripted pointer
        lastPointerLocation = location
        if post(event) { Stats.shared.bump(pen == nil ? "in.pointer" : "in.pen") }
    }

    // MARK: Apple Pencil

    /// The Pencil as a tablet pen (docs/pencil-pressure-plan.md §4): what is in range, whose tip is
    /// down. PenTablet decides; `perform` posts.
    private var penTablet = PenTablet()
    /// The stroke clock (PenClock, from pull request #381): a stroke's events timed by the Pencil's own
    /// spacing.
    private var penClock = PenClock()
    /// TEST ONLY (`SILL_TEST_PEN_CLOCK=arrival`, PenClock.mode, read by every host): no stroke clock,
    /// every event timed as it is posted, so the two can be compared in drawing apps.
    var penClockArrival = false
    /// Waits out the pen's last message, then lets it leave (`PenTablet.idleLeave`).
    private var penIdle: Task<Void, Never>?

    /// One device's pen message (kind 45), already `checked()`. `rect` as for `apply`: `.null` for
    /// one with nowhere to land that still goes (`penStillGoes`).
    func pen(_ input: PenInput, in rect: CGRect, from device: KeyStrokes.Device) {
        if !dryRun { remindAboutAccessibilityIfNeeded() }
        let others = penTablet.isAnothers(than: device)
        let posts = penTablet.take(input, from: device, now: CFAbsoluteTimeGetCurrent())
        // A leave with no pen in range has nothing to let go of; anything else that posts nothing went nowhere.
        if posts.isEmpty, input.phase != PenInput.leave { LostInputs.count(others ? .penOther : .penNothing, from: device) }
        perform(posts, in: rect, from: device)
        armPenIdle()
    }

    /// Whether a pen message with nowhere to land still goes (PenTablet.stillGoes): the up of the
    /// pen's tip, and a leave.
    func penStillGoes(_ input: PenInput) -> Bool { PenTablet.stillGoes(input, tipDown: penTablet.tipDown) }

    private func perform(_ posts: [PenTablet.Post], in rect: CGRect, from device: KeyStrokes.Device? = nil) {
        for item in posts {
            switch item {
            case .enter, .leave:
                guard let event = PenEvents.proximity(entering: item == .enter, source: source) else { LostInputs.count(.noEvent, from: device); continue }
                event.location = pointerNow()
                if post(event) { Stats.shared.bump("in.penProximity") }
            case .move(let place, let pen):
                pointer(.move, at: point(place.x, place.y, in: rect), from: device, pen: pen,
                        time: pen.tipDown ? strokeTime(pen) : nil)
            case .down(let place, let pen):
                pointer(.leftDown, at: point(place.x, place.y, in: rect), from: device, pen: pen,
                        time: penClockArrival ? nil : penClock.down(pen, now: Self.eventClock()))
            case .up(let place, let pen):
                pointer(.leftUp, at: place.map { point($0.x, $0.y, in: rect) } ?? pointerNow(), from: device, pen: pen,
                        time: strokeTime(pen))
                penClock.end()
            }
        }
    }

    /// A point of the stroke under way, by the stroke clock (nil: timed as posted).
    private func strokeTime(_ pen: PenPoint) -> Double? {
        penClockArrival ? nil : penClock.during(pen, now: Self.eventClock())
    }

    /// Now on the event clock, in seconds: the Mac's time since it started, which AppKit reads a
    /// CGEvent's timestamp in (as nanoseconds; PenClock).
    private static func eventClock() -> Double { Double(clock_gettime_nsec_np(CLOCK_UPTIME_RAW)) / 1_000_000_000 }

    /// One task while the pen is in range with its tip up: it sleeps until the pen's last message
    /// is `idleLeave` old, then posts its leave. A message meanwhile only moves the time it waits
    /// for; with the tip down there is nothing to wait for, and the next message arms it again.
    private func armPenIdle() {
        guard penIdle == nil, penTablet.leavesIn(now: CFAbsoluteTimeGetCurrent()) != nil else { return }
        penIdle = Task { [weak self] in
            while let self, let wait = self.penTablet.leavesIn(now: CFAbsoluteTimeGetCurrent()) {
                if wait <= 0 {
                    self.perform(self.penTablet.idle(now: CFAbsoluteTimeGetCurrent()), in: .null)
                    break
                }
                try? await Task.sleep(for: .seconds(wait))
            }
            self?.penIdle = nil
        }
    }

    /// Whether this input is the up of a key or a button the Mac has down, which still goes when the
    /// input has nowhere to land (DroppedInput, StreamCoordinator): its down was posted, its up has
    /// not been.
    func isUpOfSomethingDown(_ event: InputEvent) -> Bool {
        DroppedInput.stillGoes(event, keyDown: keys.isDown, leftDown: left.isDown, rightDown: right.isDown)
    }

    /// Whether this input of `device`, a device the Mac no longer serves (its pairing removed, Remote
    /// Access or internet access off, Require pairing on) or one that has left, is the up of a key or a
    /// button it pressed and the Mac still has down: the only input of it that still goes
    /// (RevokedInput, StreamCoordinator), a button's where the pointer is (`.null`).
    func releasesWhatItHolds(_ event: InputEvent, from device: KeyStrokes.Device) -> Bool {
        RevokedInput.stillGoes(event, from: device, keyOwner: { keys.down[$0] },
                               leftOwner: left.isDown ? left.owner : nil, rightOwner: right.isDown ? right.owner : nil)
    }

    private func beginClick(_ state: inout ButtonState, at location: CGPoint, by device: KeyStrokes.Device?) {
        let now = CFAbsoluteTimeGetCurrent()
        let moved = hypot(location.x - state.lastDownPoint.x, location.y - state.lastDownPoint.y)
        if now - state.lastDownAt <= Self.multiClickInterval && moved <= Self.multiClickSlop {
            state.clicks += 1            // 2 = double-click, 3 = triple, and on up from there
        } else {
            state.clicks = 1
        }
        state.isDown = true
        state.owner = device
        state.lastDownAt = now
        state.lastDownPoint = location
    }

    // MARK: Scroll

    /// `dx`/`dy` are already in points of the source rectangle, with the protocol's natural sign:
    /// positive dy means the content should move down the screen.
    ///
    /// That matches kCGScrollWheelEventDeltaAxis1 as-is: a positive axis-1 delta is "scroll up",
    /// i.e. the viewport moves toward the top of the document and the content slides down — the
    /// same result as a natural-scrolling trackpad swipe downwards. Axis 2 works the same way
    /// (positive scrolls left, so the content slides right), so neither value is negated. The
    /// system's natural-scrolling preference flips the hardware driver's deltas, not ours, so a
    /// synthetic event means the same thing whichever way the Mac is set. Which way the fingers went
    /// is said beside them (ScrollMark).
    ///
    /// Inside a gesture the delta is stamped with the phase the Mac expects from a trackpad (see
    /// `ScrollState`); outside one it goes out exactly as before, a bare pixel wheel event.
    private func scroll(at location: CGPoint, dx: Double, dy: Double, from device: KeyStrokes.Device) {
        // The wheel fields are whole points. Carry the rounding remainder into the next event, or
        // a slow drag (and the end of every momentum tail) made of sub-point steps scrolls nothing.
        // Int(Double) traps on NaN, infinity and anything past Int's range, so a malformed delta
        // from the wire is dropped and a huge one clamped before converting.
        guard dx.isFinite, dy.isFinite else { LostInputs.count(.notFinite, from: device); return }
        let limit = Double(Int32.max)
        let exact = CGPoint(x: dx + scrollRemainder.x, y: dy + scrollRemainder.y)
        let wheel1 = min(max(exact.y.rounded(), -limit), limit)
        let wheel2 = min(max(exact.x.rounded(), -limit), limit)
        scrollRemainder = CGPoint(x: exact.x - wheel2, y: exact.y - wheel1)
        if abs(scrollRemainder.x) >= 1 || abs(scrollRemainder.y) >= 1 { scrollRemainder = .zero }  // after a clamp
        let w1 = Int32(wheel1), w2 = Int32(wheel2)

        switch scrollState {
        case .idle:
            postScroll(at: location, wheel1: w1, wheel2: w2, phase: nil, momentum: nil)
        case .gesture(let begun):
            postScroll(at: location, wheel1: w1, wheel2: w2,
                       phase: begun ? .changed : .began, momentum: nil)
            scrollState = .gesture(begun: true)
        case .momentum(let begun):
            postScroll(at: location, wheel1: w1, wheel2: w2,
                       phase: nil, momentum: begun ? .continuous : .begin)
            scrollState = .momentum(begun: true)
        }
        lastScrollLocation = location
        rearmScrollWatchdog()
        if !dryRun { Stats.shared.bump("in.scroll") }
    }

    /// Where the scroll gesture in progress is. One at a time: the client has one scroll surface
    /// in use, and its gestures never overlap (it ends momentum before beginning a new gesture).
    ///
    /// A Mac trackpad scroll is not a stream of wheel ticks but a phased gesture, and AppKit keys
    /// its behaviour off the phases: it rubber-bands past an edge only while a gesture is under
    /// way, springs back on Ended unless momentum follows, and treats momentum events as the
    /// coast after lift-off. The client brackets its deltas with `.scrollGesture` messages; this
    /// turns them into the phase fields:
    ///
    ///   began          → nothing yet; the first delta goes out as kCGScrollPhaseBegan (1)
    ///   deltas         → kCGScrollPhaseChanged (2)
    ///   ended          → one zero-delta event, kCGScrollPhaseEnded (4)
    ///   momentumBegan  → nothing yet; the first delta is kCGMomentumScrollPhaseBegin (1)
    ///   deltas         → kCGMomentumScrollPhaseContinue (2), scroll phase 0
    ///   momentumEnded  → one zero-delta event, kCGMomentumScrollPhaseEnd (3)
    ///
    /// A boundary with no delta inside it (a gesture that never moved) posts nothing, so the Mac
    /// never sees an Ended without its Began.
    private enum ScrollState {
        case idle                     // bare wheel deltas: an older client, or a lone tick
        case gesture(begun: Bool)     // fingers down; begun once the Began event is out
        case momentum(begun: Bool)    // fingers up, client-generated coast
    }

    private var scrollState = ScrollState.idle
    private var scrollRemainder = CGPoint.zero
    /// The gesture's or coast's own word that its deltas go against the fingers (ScrollMark), from its beginning.
    private var scrollReversed: Bool?
    /// Where the last scroll event went, for the closing event the watchdog posts.
    private var lastScrollLocation = CGPoint.zero
    private var scrollWatchdog: Task<Void, Never>?

    /// A gesture or coast whose closing message never comes (the client dropped off mid-scroll)
    /// would leave the Mac's content stretched past its edge indefinitely. If a gesture goes this
    /// long with no traffic it is closed here. Fingers resting mid-scroll send nothing, so the
    /// gesture limit is generous; momentum ticks at 60 Hz, so a half-second gap means it died.
    private static let gestureIdleTimeout: Double = 2
    private static let momentumIdleTimeout: Double = 0.5

    private func scrollGesture(_ phase: ScrollPhase, at location: CGPoint, reversed: Bool?) {
        Stats.shared.bump("in.scrollPhase")
        switch phase {
        case .began:
            closeScroll(at: location)   // defensive: anything still open ends first
            scrollState = .gesture(begun: false)
            scrollReversed = reversed
            scrollRemainder = .zero
        case .ended:
            if case .gesture(begun: true) = scrollState {
                postScroll(at: location, wheel1: 0, wheel2: 0, phase: .ended, momentum: nil)
            }
            scrollState = .idle
        case .momentumBegan:
            closeScroll(at: location)
            scrollState = .momentum(begun: false)
            scrollReversed = reversed
        case .momentumEnded:
            if case .momentum(begun: true) = scrollState {
                postScroll(at: location, wheel1: 0, wheel2: 0, phase: nil, momentum: .end)
            }
            scrollState = .idle
        }
        lastScrollLocation = location
        rearmScrollWatchdog()
    }

    /// Posts the closing event for whatever phase is open, then goes idle.
    private func closeScroll(at location: CGPoint) {
        switch scrollState {
        case .gesture(begun: true):
            postScroll(at: location, wheel1: 0, wheel2: 0, phase: .ended, momentum: nil)
        case .momentum(begun: true):
            postScroll(at: location, wheel1: 0, wheel2: 0, phase: nil, momentum: .end)
        default:
            break
        }
        scrollState = .idle
    }

    private func rearmScrollWatchdog() {
        scrollWatchdog?.cancel()
        let timeout: Double
        switch scrollState {
        case .idle: scrollWatchdog = nil; return
        case .gesture: timeout = Self.gestureIdleTimeout
        case .momentum: timeout = Self.momentumIdleTimeout
        }
        // Main actor, inherited from this method: the state it touches is never shared.
        scrollWatchdog = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
            guard !Task.isCancelled, let self else { return }
            self.scrollWentQuiet()
        }
    }

    /// Closes the open phase on the Mac but keeps the gesture's shape, un-begun: if the client
    /// was only resting and deltas resume, they start a fresh Began (or momentum Begin) rather
    /// than continuing a phase the Mac has already seen end.
    private func scrollWentQuiet() {
        let state = scrollState
        closeScroll(at: lastScrollLocation)
        switch state {
        case .gesture: scrollState = .gesture(begun: false)
        case .momentum: scrollState = .momentum(begun: false)
        case .idle: break
        }
        Stats.shared.bump("in.scrollTimeout")
    }

    /// One scroll-wheel CGEvent. With neither phase set it is the plain pixel wheel event this
    /// injector always sent; with either, the trackpad fields go on top.
    ///
    /// What the pixel-unit constructor already fills in (checked by reading the fields back):
    /// IsContinuous = 1, PointDeltaAxis1/2 = wheel1/2, DeltaAxis1/2 = a line count, and
    /// FixedPtDeltaAxis1/2 = the same motion in *lines* (pixels / 10, 16.16 fixed point — 7 px
    /// reads back as 0.7). So:
    ///   • IsContinuous and PointDelta are set explicitly anyway: they are what makes this a
    ///     precise trackpad scroll to AppKit (`hasPreciseScrollingDeltas`, `scrollingDeltaY`), and
    ///     the gesture must not depend on a constructor default.
    ///   • FixedPtDelta is deliberately left as the constructor made it. It backs NSEvent's legacy
    ///     line-based `deltaY`; writing the point deltas there would inflate that tenfold for
    ///     every app still reading it. (`setDoubleValueField` would do the 16.16 conversion if it
    ///     ever needs setting — CGEventField exposes all of these in Swift, nothing is missing.)
    private func postScroll(at location: CGPoint, wheel1: Int32, wheel2: Int32,
                            phase: CGScrollPhase?, momentum: CGMomentumScrollPhase?) {
        guard let event = CGEvent(scrollWheelEvent2Source: source, units: .pixel, wheelCount: 2,
                                  wheel1: wheel1, wheel2: wheel2, wheel3: 0) else { LostInputs.count(.noEvent); return }
        event.flags = effectiveMouseFlags()
        // A scroll event carries its own location; without it the scroll lands wherever the
        // cursor happens to be rather than under the client's finger. Every event, the closing
        // zero-delta ones included, so the whole gesture is routed to the same window.
        event.location = location
        if phase != nil || momentum != nil {
            event.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
            event.setIntegerValueField(.scrollWheelEventPointDeltaAxis1, value: Int64(wheel1))
            event.setIntegerValueField(.scrollWheelEventPointDeltaAxis2, value: Int64(wheel2))
            // Exactly one of the two is non-zero: momentum events carry scroll phase 0.
            event.setIntegerValueField(.scrollWheelEventScrollPhase, value: Int64(phase?.rawValue ?? 0))
            event.setIntegerValueField(.scrollWheelEventMomentumPhase, value: Int64(momentum?.rawValue ?? 0))
        }
        // Which way the fingers went, for the Mac's swipes (#334).
        ScrollMark.set(ScrollMark.followsFingers(phased: phase != nil || momentum != nil, reversed: scrollReversed), on: event)
        // Whether a scroll event posted with a location moves the cursor is not known: the note
        // comes first either way (see `watch`).
        watch?.sillMoved()
        _ = post(event)
    }

    // MARK: Text

    private func type(_ string: String, from device: KeyStrokes.Device) {
        // A device types text with none of its modifier keys down: any it still holds goes up first
        // (KeyStrokes.text), as the characters carry no flags but their own Shift. Its characters are keys
        // pressed after the held one, which stops repeating (KeyRepeat).
        post(keys.text(from: device))
        stopRepeating()
        // The Mac's layout's own keys, the string on each (TypedKeys, #258): what reads the keycode and Shift (the
        // iOS Simulator, a virtual machine, the lock screen's password field) gets the key a person would press,
        // and AppKit the string. Key 0 and the string alone, as before, for a character no key types plain or with
        // Shift, and for everything while an input method is the Mac's input source (LayoutKeys.typing). Read
        // once per text, so one text is typed with one layout.
        let typing = LayoutKeys.typing(inputMethod: layout.inputMethod(), locked: lockReading?().locked == true)
        let table = typing == .keys ? layout.current() : [:]
        for event in TypedKeys.events(for: string, table: table, typing: typing) {
            if event.virtualKey == TypedKeys.shiftKey, event.units.isEmpty {
                // Shift's own key, as KeyStrokes posts a modifier's (a flags-changed event; its up checked a
                // quarter of a second later, KeyUpCheck): its up leaves no flag in the HID state table.
                post([KeyStroke(virtualKey: event.virtualKey, down: event.down, flags: event.flags)])
                continue
            }
            guard let posted = CGEvent(keyboardEventSource: source, virtualKey: event.virtualKey, keyDown: event.down) else { LostInputs.count(.noEvent, from: device); continue }
            if !event.units.isEmpty {
                posted.keyboardSetUnicodeString(stringLength: event.units.count, unicodeString: event.units)
            }
            // Exactly the flags TypedKeys gives (Shift or none), explicitly: an event made from this source after
            // a ⌘Space (the Spotlight key) could otherwise inherit ⌘, which Spotlight's field ignores (typing into
            // Spotlight did nothing, 2026-09-23).
            posted.flags = CGEventFlags(rawValue: event.flags)
            _ = post(posted)
        }
        if !dryRun { countTyped("in.text", string.count) }
    }

    /// Counts what was typed, but never at this Mac's locked screen: what is typed there is the password, and the log
    /// prints the counters every second, so they would say how long it is (the security review of 2026-12-21).
    private func countTyped(_ counter: String, _ n: Int = 1) {
        guard lockReading?().locked != true else { return }
        Stats.shared.bump(counter, by: n)
    }

    /// The Mac's keyboard layout and input source, for typed text (LayoutReader), and the unlock's password's keys.
    private let layout = LayoutReader()

    /// The layout's table now (LayoutKeys, every entry): the one reader typed text uses, for the unlock's password
    /// (UnlockKeys.typing), so both type a character with the same key.
    func layoutTable() -> [Character: LayoutKeys.Press] { layout.current() }

    /// What the layout types with each key, for a keyboard a device draws itself (`KeyLegends`); nil for a US layout.
    func keyLegends() -> KeyLegends? { layout.keyLegends() }
    /// TEST ONLY: `SILL_TEST_LAYOUT` (LayoutReader.startTest).
    func startTestLayout(synthetic: Bool, environment: [String: String]) -> String? { layout.startTest(synthetic: synthetic, environment: environment) }

    private func tap(virtualKey: CGKeyCode) {
        for down in [true, false] {
            guard let event = CGEvent(keyboardEventSource: source, virtualKey: virtualKey, keyDown: down) else { continue }
            event.flags = []       // plain Return, Tab, Delete: never a leftover modifier
            _ = post(event)
        }
    }

    // MARK: Unlock (kind 51)

    /// A device's password at this Mac's own lock screen (UnlockTyping, UnlockKeys): the coordinator has decided,
    /// at this moment, that the lock screen is up; the keys go now, in one go, nothing queued between them. Any key the
    /// device still holds goes up first and a held key stops repeating. Each event is made from `source` with exactly
    /// its flags, a character's with its string as well, so an app or field that reads either gets the same. A dry
    /// run's test log says one line, never which keys (they would spell the password): `quietLog` holds its lines.
    /// Returns how many events went (posted, or counted in a dry run).
    @discardableResult
    func typeUnlock(_ events: [UnlockKeys.Event], from device: KeyStrokes.Device) -> Int {
        guard lockReading?() != .offConsole else { Stats.shared.bump("in.locked"); return 0 }   // the last word, as `apply`'s
        post(keys.text(from: device))
        stopRepeating()
        quietLog = true
        defer { quietLog = false }
        var count = 0
        for e in events {
            guard let event = CGEvent(keyboardEventSource: source, virtualKey: e.virtualKey, keyDown: e.down) else { LostInputs.count(.noEvent, from: device); continue }
            event.flags = CGEventFlags(rawValue: e.flags)
            if let character = e.character {
                let units = Array(String(character).utf16)
                event.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
            }
            _ = post(event)
            count += 1
        }
        return count
    }

    /// True while `typeUnlock` posts: the dry run's test log prints nothing per event.
    private var quietLog = false

    // MARK: Keys

    /// Which Mac key each device key is, the flags each event carries, and the keys down (KeyStrokes,
    /// pure): a key's up leaves only what modifier keys still hold, so no chord leaves its modifiers
    /// in the HID state table that the next click and scroll start from.
    private var keys = KeyStrokes()

    private func key(hidUsage: UInt16, down: Bool, modifiers: UInt64, from device: KeyStrokes.Device) {
        guard let strokes = keys.key(usage: hidUsage, down: down, modifiers: modifiers, from: device) else {
            LostInputs.count(.unknownKey, from: device, person: down)
            return
        }
        post(strokes, by: device)
    }

    /// A combination a device names by its character (`InputEvent.combination`): the key that has it on this Mac's layout, down
    /// and up with its modifiers' own keys around it, as a device's own keys go (CombinationKeys says which). One of macOS's own
    /// two goes as a gesture's shortcut does. None at a locked Mac, whose lists offer none: a device sends it plain keys.
    private func combination(_ text: String, modifiers: UInt64, from device: KeyStrokes.Device) {
        if lockReading?().locked == true { Stats.shared.bump("in.locked"); return }
        let macOS = dryRun ? [:] : SymbolicHotKeys.read(CombinationKeys.macOS.keys.sorted()) ?? [:]
        guard let character = KeyCombination.read(text),
              let press = CombinationKeys.press(character, modifiers: modifiers, layout: layout.whole(), hotKeys: macOS) else {
            Stats.shared.bump("in.unknownKey")
            return
        }
        switch press {
        case .macOS(let keyCode, let flags): chord(keyCode: keyCode, flags: flags)
        case .key(let usage, let all):
            for step in CombinationKeys.strokes(usage: usage, modifiers: all) {
                key(hidUsage: step.usage, down: step.down, modifiers: step.modifiers, from: device)
            }
        }
    }

    /// What each keyboard event carries beside its modifiers, as a keyboard's does: a key's own fn and numeric pad,
    /// and which key of a pair is down (KeyEventFlags).
    private var keyFlags = KeyEventFlags()

    /// Posts KeyStrokes' events in order, each made from `source` with exactly its flags and what a
    /// keyboard's event has beside them (`keyFlags`; a modifier's own keycode makes a flags-changed
    /// event), and has each up checked a quarter of a second later
    /// (KeyUpCheck: the table read just before each down, a read that needs no permission). Each is
    /// told to the repeat (KeyRepeat.posted), `device`'s key down with the Mac's settings now: the
    /// held key repeats, and stops at its up.
    private func post(_ strokes: [KeyStroke], letGo: Bool = false, by device: KeyStrokes.Device? = nil) {
        defer { if !strokes.isEmpty { repeatChanged() } }
        for stroke in strokes {
            repeating.posted(virtualKey: stroke.virtualKey, down: stroke.down, flags: stroke.flags, by: device,
                             at: Self.clock(), timing: stroke.down ? Self.macTiming() : nil)
            guard let event = CGEvent(keyboardEventSource: source, virtualKey: stroke.virtualKey, keyDown: stroke.down) else { LostInputs.count(.noEvent, from: device); continue }
            event.flags = CGEventFlags(rawValue: keyFlags.posting(stroke))
            LeftBehind.key(stroke.virtualKey, down: stroke.down)
            // A dry run reads no table: what it would hold is the last event's flags, none of them the Mac's own.
            let table = stroke.down && !dryRun ? CGEventSource.flagsState(.hidSystemState).rawValue : lastKeyFlags
            let check = upCheck.posting(stroke, table: table, posted: lastKeyFlags)
            if post(event) { countTyped(letGo ? "in.keyLetGo" : "in.key") }
            guard let check else { continue }
            if !dryRun { checkKeyModifiersLeft(check.id, key: stroke.virtualKey); continue }
            // A dry run's table is its own: the check reads it at once, and it holds nothing it should not.
            _ = upCheck.read(check.id, table: lastKeyFlags, posted: lastKeyFlags, held: keys.heldFlags)
            if testLog { print("Test input: key \(stroke.virtualKey) up: the table read again in 0.25 s for \(KeyStrokes.names(check.cleared))") }
        }
    }

    /// Who came, who left with a button down, and what becomes of it (HeldButtons, pure).
    private var held = HeldButtons()

    /// A device's connection was registered; `key`, the one it showed, says whose it is.
    func deviceCame(_ device: KeyStrokes.Device, key: Data?) {
        if held.waits(device) { letGo(of: device) }     // its number was an ended connection's
        held.came(device, key: key, at: Self.clock())
    }

    /// Before `event` of `device` lands: what a device gone quiet, or one that has left, still holds goes up
    /// first, where the pointer is, or its button becomes `device`'s, the same one on its next connection.
    private func settleHeld(before event: InputEvent, from device: KeyStrokes.Device) {
        var holders = Set(keys.down.values)
        for button in [left, right] where button.isDown { if let owner = button.owner { holders.insert(owner) } }
        holders.remove(device)
        for holder in holders {
            switch held.step(holder, heardAt: heardFrom?(holder), event, from: device, now: Self.clock()) {
            case .stays: break
            case .goesOn: hand(from: holder, to: device)
            case .letGo: letGo(of: holder)
            }
        }
    }

    private func hand(from holder: KeyStrokes.Device, to device: KeyStrokes.Device) {
        if left.isDown, left.owner == holder { left.owner = device }
        if right.isDown, right.owner == holder { right.owner = device }
        held.settled(holder)
    }

    /// Everything `device` holds down goes up, its buttons too, though no up of it came.
    private func letGo(of device: KeyStrokes.Device) {
        held.settled(device)
        if (left.isDown && left.owner == device) || (right.isDown && right.owner == device) { Stats.shared.bump("in.buttonLetGo") }
        releaseWhatIsDown(of: device, buttons: true)
    }

    /// A device left: every key it still holds down goes up (KeyStrokes.release), so a key or a
    /// modifier whose up it never sent (its connection ended in between) does not stay down on the
    /// Mac and make the next click a ⌘-click. Counted, `in.keyLetGo`, when posted. A device the Mac
    /// no longer served (`revoked`) lets go of a button it holds down too, where the pointer is
    /// (RevokedInput.buttonsLetGo), or every later move would be a drag. Any other device's button goes up
    /// within two seconds of its last word, `heardAt` (by `clock`), unless the drag goes on over the
    /// connection its session moved to (HeldButtons).
    func releaseKeys(of device: KeyStrokes.Device, revoked: Bool = false, heardAt: Double) {
        releaseWhatIsDown(of: device, buttons: revoked)
        let holds = (left.isDown && left.owner == device) || (right.isDown && right.owner == device)
        switch held.left(device, holds: holds, heardAt: heardAt, now: Self.clock()) {
        case .letGo: if holds { letGo(of: device) }
        case .goesOn(let next): hand(from: device, to: next)
        case .waits(let seconds):
            // Main actor, inherited from this method, as the scroll watchdog's.
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(seconds))
                guard let self, self.held.waits(device) else { return }
                self.letGo(of: device)
            }
        }
    }

    private func releaseWhatIsDown(of device: KeyStrokes.Device, buttons: Bool) {
        post(keys.release(device), letGo: true)
        perform(penTablet.deviceLeft(device), in: .null)   // its pen's button up, the pen out of range
        for action in RevokedInput.buttonsLetGo(by: device, revoked: buttons, leftOwner: left.isDown ? left.owner : nil,
                                                rightOwner: right.isDown ? right.owner : nil) {
            pointer(action, at: pointerNow())
        }
    }

    /// The host is going: a pinch or a turn a device left open ends (PinchGestures.releaseAll), every key
    /// any device holds down goes up (KeyStrokes.releaseAll), then a button still down, where the pointer
    /// is, so nothing a device pressed outlives Sill on the Mac.
    func releaseAll() {
        for p in pinches.releaseAll() { postGesture(p) }
        pinchWatchdog?.cancel()
        post(keys.releaseAll(), letGo: true)
        stopRepeating()
        perform(penTablet.releaseAll(), in: .null)
        if left.isDown { pointer(.leftUp, at: pointerNow()) }
        if right.isDown { pointer(.rightUp, at: pointerNow()) }
    }

    /// Shift, control, option and command: the modifiers that change a click or a scroll.
    private static let modifierBits = KeyStrokes.shift | KeyStrokes.control | KeyStrokes.option | KeyStrokes.command
    /// Each key down on the Mac with the modifiers its down put in the table: what its up should take
    /// out, for `checkKeyModifiersLeft`.
    private var upCheck = KeyUpCheck()
    /// Said once a run: a key's up left modifiers set.
    private var saidKeyModifiersLeft = false

    /// A quarter of a second after a key's up that should have taken modifiers out of the HID state
    /// table (check `id`, KeyUpCheck.posting), the table is read again (a read, no permission): what
    /// it still holds of them, that no key down on the Mac holds and no key posted since carried
    /// (KeyUpCheck.read), is counted, `in.keyModifiersLeft`, and said the first time with the key. A
    /// key's up is meant to put the table back (KeyStrokes, inferred); a device test shows at once if
    /// it does not. As the gestures' chords do (docs/trackpad-gestures-plan.md §7.3, their
    /// `checkModifiersLeft`).
    private func checkKeyModifiersLeft(_ id: Int, key: UInt16) {
        // Main actor, inherited from this method, as the scroll watchdog's.
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard let self else { return }
            let still = self.upCheck.read(id, table: CGEventSource.flagsState(.hidSystemState).rawValue,
                                          posted: self.lastKeyFlags, held: self.keys.heldFlags)
            guard still != 0 else { return }
            Stats.shared.bump("in.keyModifiersLeft")
            guard !self.saidKeyModifiersLeft else { return }
            self.saidKeyModifiersLeft = true
            print("Keys: a quarter of a second after a device's key \(key) came up, this Mac's modifier keys still read "
                  + "\(KeyStrokes.names(still)) (not before it went down); a click or a scroll may act as if they were held "
                  + "until a key is typed.")
        }
    }

    // MARK: Key repeat

    /// The held key that repeats (KeyRepeat, pure): the last key a device pressed, after the Mac's
    /// Delay Until Repeat and at its Key Repeat Rate, until it comes up, another key goes down, its
    /// device goes quiet or leaves, or input has nowhere to land.
    private var repeating = KeyRepeat()
    /// Steps the repeat at the times it names while a key is held (`repeatChanged`): one at a time.
    private var repeatTask: Task<Void, Never>?
    /// The press the task steps for (its key and when it went down): another starts the task afresh.
    private var repeatScheduled: (key: UInt16, pressedAt: Double)?
    /// When a device was last heard from (StreamServer.lastHeard, set by the coordinator; the same
    /// clock as `clock`): a held key repeats only while its device is (KeyRepeat.silence). Unset, as
    /// in the checks' glue, every device counts as heard now.
    var heardFrom: ((KeyStrokes.Device) -> Double?)?
    /// Where a repeat would land now (the coordinator's, KeyRepeat.Landing). Unset: on the source.
    var repeatLanding: (() -> KeyRepeat.Landing)?
    /// The lock's reading now (the coordinator's: SessionLock's gate; LockPolicy). Off console nothing is
    /// posted but the up of what a device holds down; locked, no gesture's shortcut and no key repeat.
    /// Unset: as ever.
    var lockReading: (() -> LockPolicy.Reading)?

    /// The repeat's clock: seconds of system uptime (StreamServer.lastHeard's).
    static func clock() -> Double { ProcessInfo.processInfo.systemUptime }

    /// The Mac's own Delay Until Repeat and Key Repeat Rate (System Settings › Keyboard), as NSEvent
    /// reads them now (0.5 s and 1/30 s on the Mac this was built on), or nil when they say no repeat.
    private static func macTiming() -> KeyRepeat.Timing? {
        KeyRepeat.timing(delay: NSEvent.keyRepeatDelay, interval: NSEvent.keyRepeatInterval)
    }

    /// No key repeats any more (text, a gesture's shortcut, the host's end; and the coordinator's:
    /// input with nowhere to land, a switch dropping what was held). The key stays down on the Mac
    /// until its up comes.
    func stopRepeating() {
        repeating.stop()
        repeatChanged()
    }

    /// The held key may have changed (pressed, up, replaced, stopped): the task steps for a new press,
    /// or ends. A modifier's change to the same press needs nothing: each step reads what it carries.
    private func repeatChanged() {
        let now = repeating.held.map { (key: $0.virtualKey, pressedAt: $0.pressedAt) }
        if let now, let was = repeatScheduled, was.key == now.key, was.pressedAt == now.pressedAt { return }
        repeatScheduled = now
        repeatTask?.cancel()
        repeatTask = nil
        guard now != nil else { return }
        if testLog, let held = repeating.held {
            print("Test input: key \(held.virtualKey) repeats after \(String(format: "%.2f", held.timing.delay)) s, every "
                  + "\(String(format: "%.3f", held.timing.interval)) s")
        }
        // Main actor, inherited from this method, as the scroll watchdog's.
        repeatTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let wait = self?.repeatStep() else { return }
                try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
            }
        }
    }

    /// One step of the held key's repeat now (KeyRepeat.step): a repeat posted or not, and how long
    /// until the next; nil when nothing repeats any more.
    private func repeatStep() -> Double? {
        // A locked Mac repeats no key (LockPolicy): the coordinator stops the repeat at the lock, and a
        // step that comes first finds the gate.
        if lockReading?().locked == true {
            repeating.stop()
            repeatScheduled = nil
            repeatTask = nil
            return nil
        }
        let now = Self.clock()
        var heard: Double? = now
        if let held = repeating.held, let heardFrom { heard = heardFrom(held.device) }
        switch repeating.step(at: now, heard: heard, landing: ownMenuTakesKeys() ? .nowhere : repeatLanding?() ?? .lands, holding: keys.heldFlags) {
        case .idle:
            repeatScheduled = nil
            repeatTask = nil
            return nil
        case .wait(let until):
            return max(0.001, until - now)
        case .post(let virtualKey, let flags, let next):
            postRepeat(virtualKey: virtualKey, flags: flags)
            return max(0.001, next - Self.clock())
        }
    }

    /// The held key's down again with the autorepeat flag (kCGKeyboardEventAutorepeat: NSEvent's
    /// isARepeat), as the Mac's keyboard repeats a key, carrying the flags KeyRepeat gives. Not a new
    /// down: KeyStrokes and the check after its up keep the down they have. `in.keyRepeat`, or in a dry
    /// run `in.dry` and, TEST ONLY, its line.
    private func postRepeat(virtualKey: UInt16, flags: UInt64) {
        guard let event = CGEvent(keyboardEventSource: source, virtualKey: virtualKey, keyDown: true) else { return }
        event.flags = CGEventFlags(rawValue: keyFlags.repeating(virtualKey, flags: flags))
        event.setIntegerValueField(.keyboardEventAutorepeat, value: 1)
        if post(event) { countTyped("in.keyRepeat") }
    }

    // MARK: Gestures

    /// A trackpad gesture's shortcut (kind 28, docs/trackpad-gestures-plan.md §7.3): the key down
    /// with exactly the flags the Mac stored for it (GestureChords), fn included, which the key path
    /// above cannot carry, and the key up. Keycodes 160 and 131 are the Mission Control and
    /// Launchpad keys of Apple keyboards, which no HID usage from a device names. Accessibility, as
    /// all input. The coordinator calls it only on a host that advertises; a dry run posts nothing
    /// here either.
    ///
    /// The key up carries the flags the HID system's state table held before the chord, not the
    /// chord's (KeyStrokes.chord): what the devices' modifier keys hold, and the Mac's own keyboard.
    /// Events posted from `source` leave their flags in that table (CGEventSource.h: its
    /// "accumulated information on modifier flag state … placed in effect by posting events"), and
    /// every pointer and scroll event made from `source` afterwards starts from them: a key up with
    /// control and fn would make the device's next tap a control-click (a context menu) and its next
    /// scroll a control-scroll (the screen zooms where Accessibility's zoom uses control), as the
    /// Spotlight key's ⌘ once reached the text typed after it (`type`). The shortcut acts on the key
    /// down. `checkModifiersLeft` says so in the log if the table still holds the chord's modifiers.
    func chord(keyCode: UInt16, flags: UInt64) {
        // No gesture's shortcut at a locked Mac (LockPolicy): the coordinator refuses it first.
        if lockReading?().locked == true { Stats.shared.bump("in.locked"); return }
        if !dryRun { remindAboutAccessibilityIfNeeded() }
        let before = CGEventSource.flagsState(.hidSystemState).rawValue & (GestureChords.modifierBits | KeyStrokes.capsLock)
        let strokes = KeyStrokes.chord(virtualKey: keyCode, flags: flags, before: before)
        // Both made before either is posted, so a key never goes down without its up.
        let events = strokes.compactMap { CGEvent(keyboardEventSource: source, virtualKey: $0.virtualKey, keyDown: $0.down) }
        guard events.count == strokes.count else { LostInputs.count(.noEvent); return }
        for (event, stroke) in zip(events, strokes) { event.flags = CGEventFlags(rawValue: stroke.flags) }
        let posted = post(events[0])
        _ = post(events[1])
        stopRepeating()                 // the chord is a key pressed after the held one
        guard posted else { return }
        Stats.shared.bump("in.gesture")
        checkModifiersLeft(chord: flags, before: before)
    }

    /// Said once a run: a chord left modifiers set that were not set before it.
    private var saidModifiersLeft = false

    /// A quarter of a second after a posted chord, the HID state table is read again (a read, which
    /// needs no permission): a modifier the chord carried (shift, control, option, command or fn)
    /// that is set now and was not before is counted, `in.gestureModifiersLeft`, and said the first
    /// time. A device test (docs/trackpad-gestures-plan.md §9.5, P2) then shows at once whether the
    /// key up put the table back.
    private func checkModifiersLeft(chord: UInt64, before: UInt64) {
        let carried = chord & GestureChords.modifierBits & ~before
        guard carried != 0 else { return }
        // Main actor, inherited from this method, as the scroll watchdog's.
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard let self else { return }
            let left = CGEventSource.flagsState(.hidSystemState).rawValue & carried
            guard left != 0 else { return }
            Stats.shared.bump("in.gestureModifiersLeft")
            guard !self.saidModifiersLeft else { return }
            self.saidModifiersLeft = true
            print("Gestures: after a gesture's shortcut this Mac's modifier keys still read \(GestureChords.modifierNames(left)) "
                  + "(not before it); a click or a scroll may act as if they were held until a key is typed.")
        }
    }

    // MARK: The input source (issue #482)

    /// This Mac's input sources, and a test host's (MacInputSources; the coordinator starts it).
    let inputSources = MacInputSources()
    /// When the last few switches were made (`clock`), for InputSourceSwitch.perSecond.
    private var switchedAt: [Double] = []

    /// A device's keyboard is now `language`'s, or its Caps Lock was pressed (nil): the input source this Mac has for
    /// it (InputSourceSwitch), by the Mac's own shortcut pressed as a keyboard presses it, or selected. None at a
    /// locked Mac: its login screen has input sources of its own, which are not this session's.
    ///
    /// The shortcut's two short waits hold the main actor on purpose: what the device types next is handled after it,
    /// so the first letter after a switch is typed with the new source. At most `perSecond` a second, the devices
    /// together.
    private func switchInputSource(_ said: String?) {
        if lockReading?().locked == true { Stats.shared.bump("in.locked"); return }
        var language: String?
        if let said {
            guard let tag = InputSource.tag(said) else { LostInputs.count(.undecodable); return }       // no language: never taken for its Caps Lock
            language = tag
        }
        let now = Self.clock()
        switchedAt = switchedAt.filter { now - $0 < 1 && $0 <= now }
        guard switchedAt.count < InputSourceSwitch.perSecond else { Stats.shared.bump("in.inputSourceTooMany"); return }
        switchedAt.append(now)
        guard let table = inputSources.table(for: language) else {
            // Only a test host that was given none (MacInputSources): it says what it was told all the same.
            print(InputSourceSwitch.line(language, .nothing("this test host has no input sources")))
            LostInputs.count(.inputSourceNothing)
            return
        }
        let outcome = InputSourceSwitch.resolve(language, table)
        print(InputSourceSwitch.line(language, outcome))
        guard case .change(let source, let method) = outcome else { LostInputs.count(.inputSourceNothing); return }
        stopRepeating()                 // the switch is a key pressed after the held one
        switch method {
        case .shortcut(let keyCode, let flags):
            for step in InputSourceSwitch.strokes(keyCode: keyCode, flags: flags, held: keys.heldFlags) {
                post([step.stroke])
                if step.wait > 0, !dryRun { usleep(UInt32(step.wait * 1_000_000)) }
            }
            inputSources.pretend(source.id)
        case .select:
            guard inputSources.select(source.id) else {
                print("Input source: macOS did not select \(source.name).")
                LostInputs.count(.inputSourceNothing)
                return
            }
        }
        Stats.shared.bump("in.inputSource")
    }

    // MARK: An Apple keyboard's function row (issue #297)

    /// One press of a key of the function row as its icon says (SpecialKeys: which events, with which flags), posted as an
    /// Apple keyboard's own. A name this Sill does not know presses nothing. None at a locked Mac, whose lists offer none: its
    /// login screen is not this session's.
    private func specialKey(_ name: String, modifiers: UInt64, from device: KeyStrokes.Device) {
        guard let key = SpecialKey(rawValue: name) else { LostInputs.count(.unknownKey, from: device); return }
        if lockReading?().locked == true { Stats.shared.bump("in.locked"); return }
        switch SpecialKeys.press(key, modifiers: modifiers, held: keys.heldFlags) {
        case .keys(let strokes): post(strokes, by: device)
        case .buttons(let buttons): post(buttons)
        }
    }

    /// The media keys' and the volume's events: no key's, but the system event every such key makes (NSEvent's
    /// `.systemDefined`; SpecialKeys.Button), with the tag every event of Sill's carries (`source`). Both are made before
    /// either is posted, so none goes down without its up.
    private func post(_ buttons: [SpecialKeys.Button]) {
        let events = buttons.compactMap { b in
            NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(b.eventFlags)),
                               timestamp: Self.clock(), windowNumber: 0, context: nil, subtype: SpecialKeys.Button.subtype,
                               data1: b.data1, data2: -1)?.cgEvent
        }
        guard events.count == buttons.count else { LostInputs.count(.noEvent); return }
        for event in events {
            event.setIntegerValueField(.eventSourceUserData, value: DarkenPolicy.eventTag)
            if post(event) { Stats.shared.bump("in.specialKey") }
        }
    }

    // MARK: Accessibility permission

    private static var lastReminder: CFAbsoluteTime = 0

    /// Without Accessibility trust the window server drops every event we post, silently: no
    /// error, no callback, just a cursor that never moves. Ask once at startup, and say plainly
    /// which app has to be ticked (the permission belongs to whatever launched this process).
    static func ensureAccessibility() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true] as CFDictionary
        if AXIsProcessTrustedWithOptions(options) { return }
        print("""
        Input needs Accessibility permission, and it is not granted yet: CGEvents will be \
        dropped silently until it is.
        \(AccessibilityPlace.current.path), then enable \(launchingAppName()) \
        (the app this host was launched from — Terminal, iTerm, or the Claude app's terminal — \
        not SillHost itself). Restart the host afterwards.
        """)
    }

    /// One line every 30 s while input is arriving and still going nowhere, so the phone tapping
    /// at a dead Mac is visible in the host's log instead of looking like a network problem.
    private func remindAboutAccessibilityIfNeeded() {
        guard !AXIsProcessTrusted() else { return }
        LostInputs.count(.noAccessibility)      // macOS drops what is posted, whatever the other counters say
        let now = CFAbsoluteTimeGetCurrent()
        guard now - Self.lastReminder > 30 else { return }
        Self.lastReminder = now
        print("Input is arriving but Accessibility is still off: enable \(Self.launchingAppName()) "
              + "in \(AccessibilityPlace.current.path).")
    }

    /// The parent process, which is the app the permission actually attaches to. Launched by
    /// LaunchServices (Finder, `open`, a login item) the parent is launchd and the permission
    /// belongs to the app bundle itself: name it ("Sill") rather than "launchd".
    private static func launchingAppName() -> String {
        if getppid() == 1, let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String {
            return "\"\(name)\""
        }
        let fallback = "the app that launched this host"
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, ProcessInfo.processInfo.processIdentifier]
        guard sysctl(&mib, 4, &info, &size, nil, 0) == 0 else { return fallback }
        let parent = info.kp_eproc.e_ppid
        var buffer = [CChar](repeating: 0, count: 1024)
        guard proc_name(parent, &buffer, UInt32(buffer.count)) > 0 else { return fallback }
        let name = String(cString: buffer)
        return name.isEmpty ? fallback : "\"\(name)\""
    }
}

/// When Sill last posted an event, and a key down, on the system's uptime (run 9 of PR #400): InputInjector notes each
/// before it posts (a dry run too: what it would have posted), so the darkening never takes a device's input for a
/// person's at the Mac where no observer can see whose it is: a key the window server counted under secure input
/// (DarkenPolicy.hiddenKey) and VoiceOver turning on (DarkenPolicy's `voiceOver`). Read from any thread.
enum OwnPosts {
    private struct Times { var any: Double? = nil; var key: Double? = nil }
    private static let times = OSAllocatedUnfairLock(initialState: Times())

    static func posted(keyDown: Bool) {
        let now = ProcessInfo.processInfo.systemUptime
        times.withLock { t in
            t.any = now
            if keyDown { t.key = now }
        }
    }

    /// Seconds since Sill last posted anything, nil for never.
    static func sinceAny() -> Double? {
        let now = ProcessInfo.processInfo.systemUptime
        return times.withLock { $0.any.map { now - $0 } }
    }

    /// Seconds since Sill last posted a key down, nil for never.
    static func sinceKey() -> Double? {
        let now = ProcessInfo.processInfo.systemUptime
        return times.withLock { $0.key.map { now - $0 } }
    }
}
