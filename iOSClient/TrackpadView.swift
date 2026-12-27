import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass
import StreamProtocol

/// The portrait trackpad: the well, its dot grid, the hint, and the touch surface itself.
///
/// The opposite input model to `InputOverlay`, which is direct-touch — there the pointer goes where
/// you touch. Here the pad is relative, like a Mac's, so this side has to remember where the
/// pointer is; the wire format is unchanged, an absolute position in frame coordinates.
struct Trackpad: View {
    let send: (InputEvent) -> Void
    /// Writes this device's own pointer, the pad's cursor (`StreamClient.setOwnPointer`, from the
    /// trackpad): a fraction of the frame.
    let setPointer: (CGPoint) -> Void
    /// The feed's anchor and re-seeds, from one look (`StreamClient.pointerFeedState`), so the pad
    /// carries on from wherever the pointer is: where the Mac's arrow shows, or where something else
    /// on this device left it.
    let feed: () -> (anchor: CGPoint?, reseeds: Int)
    /// Fingers on the pad (`StreamClient.trackpadFingers`); only Q1's flip reads them.
    let onFingers: (Int) -> Void
    let latched: KeyModifiers
    let onModifiersConsumed: () -> Void
    /// The part of `latched` a click leaves latched (ModifierLock).
    var locked: KeyModifiers = []
    /// What the pad's vertical motion is measured against: nil is its own height (see
    /// `TrackpadSurface.verticalSpan`).
    var verticalSpan: CGFloat? = nil
    /// A three- or four-finger gesture, for the Mac (`StreamClient.sendGesture`). True when it went.
    var sendGesture: (TrackpadGestures.Gesture, Int) -> Bool = { _, _ in false }
    /// Whether a finger stroke that began at this time says nothing: the hand that holds the Pencil
    /// rests here while it draws on the picture above (`StreamClient.fingersSilent`).
    var fingersSilent: (TimeInterval) -> Bool = { _ in false }
    /// The hint at its foot: hidden while the touch controller lies over the pad (TouchPadLayer).
    var hintShown = true

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 22, style: .continuous) }

    var body: some View {
        ZStack {
            Palette.trackpad
            TrackpadDots().allowsHitTesting(false)
            TrackpadView(send: send, setPointer: setPointer, feed: feed, onFingers: onFingers,
                         latched: latched, onModifiersConsumed: onModifiersConsumed, locked: locked,
                         verticalSpan: verticalSpan, sendGesture: sendGesture, fingersSilent: fingersSilent)
            if hintShown {
                VStack {
                    Spacer(minLength: 0)
                    Text("Drag to move the pointer. Tap to click, two fingers to scroll.")
                        .font(.system(size: 13))
                        .foregroundStyle(Palette.muted)
                        .multilineTextAlignment(.center)
                }
                .padding(18)
                .allowsHitTesting(false)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
    }
}

/// 1 pt dots on an 18 pt grid, the board's texture for "this surface is the one you drag on".
struct TrackpadDots: View {
    var body: some View {
        Canvas { context, size in
            let step: CGFloat = 18
            let radius: CGFloat = 1
            let dot = GraphicsContext.Shading.color(.white.opacity(0.07))
            var y = step / 2
            while y < size.height {
                var x = step / 2
                while x < size.width {
                    context.fill(Path(ellipseIn: CGRect(x: x - radius, y: y - radius,
                                                        width: radius * 2, height: radius * 2)),
                                 with: dot)
                    x += step
                }
                y += step
            }
        }
    }
}

/// Follow the Pointer's link from a trackpad to the picture it moves the pointer over (StreamZoom.FollowPointer, PR
/// #327): the picture's zoom, read at each move of the pointer (the picture can zoom without the trackpad being made
/// again), and the picture's follow, handed the pointer (a fraction of the frame) after a move with the switch on
/// while the picture is zoomed. The portrait stream screen gives it to everything on it (`.environment(\.trackpadFollow,
/// …)` on its body), so every `TrackpadView` there takes it, the upright pad and one laid over the picture alike
/// (`moveCursor`); the landscape screen gives none, its only pad being Trackpad mode's over the picture, which no
/// pinch zooms (TouchMode.directTouchRowsAct). Without one, the whole picture and nothing to follow.
struct TrackpadFollow {
    var zoom: () -> StreamZoom = { StreamZoom() }
    var follow: (CGPoint) -> Void = { _ in }
}

private struct TrackpadFollowKey: EnvironmentKey {
    static let defaultValue = TrackpadFollow()
}

extension EnvironmentValues {
    /// The picture's zoom and follow for the trackpads under a stream screen (TrackpadFollow).
    var trackpadFollow: TrackpadFollow {
        get { self[TrackpadFollowKey.self] }
        set { self[TrackpadFollowKey.self] = newValue }
    }
}

// MARK: - Surface

struct TrackpadView: UIViewRepresentable {
    let send: (InputEvent) -> Void
    let setPointer: (CGPoint) -> Void
    let feed: () -> (anchor: CGPoint?, reseeds: Int)
    let onFingers: (Int) -> Void
    let latched: KeyModifiers
    let onModifiersConsumed: () -> Void
    var locked: KeyModifiers = []
    var verticalSpan: CGFloat? = nil
    var sendGesture: (TrackpadGestures.Gesture, Int) -> Bool = { _, _ in false }
    /// Trackpad mode (TouchMode, #178): this pad lies over the picture, whose input view is under it. Read once, as
    /// the surface is made (`TrackpadSurface.overPicture`).
    var overPicture = false
    /// Over the picture: where the Apple Pencil's touches and a connected trackpad's or mouse's clicks go, the
    /// picture's input view (`InputOverlayView.takePointerTouch`), which takes them where they point.
    var pointerTouch: (UITouch.Phase, UITouch, UIEvent?) -> Void = { _, _, _ in }
    var fingersSilent: (TimeInterval) -> Bool = { _ in false }
    /// Trackpad Only (#551): no picture, so a move goes as a relative nudge (`InputEvent.nudge`).
    var pictureless = false
    /// Width of the Mac's main display in points (Mac Tracking Speed).
    var macDisplayWidth: CGFloat = TrackpadMacTracking.fallbackWidth
    /// Conservative edge/palm rejection inset (points); 0 disables edge rejection.
    var edgeInset: CGFloat = 0

    func makeUIView(context: Context) -> TrackpadSurface {
        let view = TrackpadSurface(frame: .zero, overPicture: overPicture)
        // The pointer closures go in before the first update as well: the surface reads the feed as
        // it joins the window, and that need not wait for `updateUIView`.
        view.setPointer = setPointer
        view.feed = feed
        view.onFingers = onFingers
        return view
    }

    func updateUIView(_ uiView: TrackpadSurface, context: Context) {
        uiView.send = send
        uiView.picture = context.environment.trackpadFollow
        uiView.setPointer = setPointer
        uiView.feed = feed
        uiView.onFingers = onFingers
        uiView.lockedModifiers = locked
        uiView.latchedModifiers = latched
        uiView.verticalSpan = verticalSpan
        uiView.pictureless = pictureless
        uiView.macDisplayWidth = macDisplayWidth
        uiView.edgeInset = edgeInset
        uiView.sendGesture = sendGesture
        uiView.pointerTouch = pointerTouch
        uiView.fingersSilent = fingersSilent
        // Called from a gesture callback, never from inside a SwiftUI update, so the binding write
        // it performs needs no hop to the next runloop turn.
        uiView.onModifiersConsumed = onModifiersConsumed
        uiView.macTakesPinch = context.environment.macTakesPinch
    }
}

final class TrackpadSurface: UIView, UIGestureRecognizerDelegate {
    var send: (InputEvent) -> Void = { _ in }
    /// Follow the Pointer's link to the picture (TrackpadFollow: its zoom, and its follow), from the stream
    /// screen's environment at each update; `moveCursor` reads it with the switch (StreamZoom.FollowPointer).
    var picture = TrackpadFollow()
    /// Writes this device's own pointer (`StreamClient.setOwnPointer`, from the trackpad: a fraction
    /// of the frame). Called with the virtual cursor on every move, click, drag and scroll, so the
    /// sprite follows the finger at touch rate rather than a network round trip behind it. Never
    /// cleared when the pad leaves the screen: the pointer outlives a rotation (in landscape it
    /// hides, and comes back in portrait).
    var setPointer: (CGPoint) -> Void = { _ in }
    /// The feed's anchor and re-seeds (`StreamClient.pointerFeedState`). See `pad`.
    var feed: () -> (anchor: CGPoint?, reseeds: Int) = { (nil, 0) }
    /// Fingers on the pad, whenever the count changes (`StreamClient.trackpadFingers`).
    var onFingers: (Int) -> Void = { _ in }
    /// Modifiers the key row is holding for the next click. Cleared here when one is spent.
    var latchedModifiers: KeyModifiers = []
    var lockedModifiers: KeyModifiers = []
    var onModifiersConsumed: (() -> Void)?
    /// How far a finger travels down the pad for the share of the frame that the pad's width is
    /// across: nil is the pad's own height. A phone's pad is far taller than the picture's shape,
    /// so it passes its width ÷ 1.6 (PhonePortraitLayout.trackpadSpan): a stroke then moves the
    /// pointer as far down as across on a 16:10 picture, and the extra height is room, not a slower
    /// pointer. Pointer motion, two-finger scrolling and its coast all use it.
    var verticalSpan: CGFloat?
    /// Trackpad Only (#551): there is no picture, so a move goes as `InputEvent.nudge` and every other event
    /// lands at the Mac's live pointer. Hold-then-drag is disabled there: dragging is two taps, the second
    /// holding the button down.
    var pictureless = false {
        didSet { holdDrag?.isEnabled = !pictureless }
    }
    /// Width of the Mac's main display in points, for Mac Tracking Speed's fraction per finger point.
    var macDisplayWidth: CGFloat = TrackpadMacTracking.fallbackWidth
    private var macTracking = TrackpadMacTracking()
    /// Conservative edge/palm rejection inset for large Trackpad Only surfaces (TrackpadPalmGuard).
    var edgeInset: CGFloat = 0 {
        didSet {
            if edgeInset != oldValue {
                palmGuard = TrackpadPalmGuard(config: .init(edgeInset: edgeInset))
            }
        }
    }
    private var palmGuard = TrackpadPalmGuard(config: .init(edgeInset: 0))
    /// How far a finger travels across for a share of the frame's width: the pad's width, or with no picture its
    /// shorter side, so pointer speed feels consistent in portrait and landscape.
    private var xSpan: CGFloat { pictureless ? min(bounds.width, bounds.height) : bounds.width }
    /// `verticalSpan`, or the pad's height; with no picture, `xSpan` on a 16:10 screen.
    private var ySpan: CGFloat {
        if pictureless { return xSpan / 1.6 }
        return verticalSpan.flatMap { $0 > 0 ? $0 : nil } ?? bounds.height
    }
    /// A three- or four-finger gesture the pad decided, for the Mac (`StreamClient.sendGesture`,
    /// which checks this device's switch and the Mac's `gestures`, and shows the Desktop first while
    /// a window streams). True when it went, which the light tick follows.
    var sendGesture: (TrackpadGestures.Gesture, Int) -> Bool = { _, _ in false }
    /// Trackpad mode (TouchMode, #178): this pad lies over the picture, as the whole picture's trackpad, instead of
    /// below it. Only a finger is then the pad's (`TouchMode.taker`): its recognizers take fingers alone, as the
    /// picture's own do ("Every finger recognizer is direct-touch only", InputOverlayView), so the Apple Pencil's
    /// touches and a connected trackpad's or mouse's clicks reach `touchesBegan` intact and go on to the picture
    /// (`pointerTouch`), and the events that carry no touch (the pointer's hover and scrolls, a trackpad's pinch)
    /// pass through to it (`point(inside:with:)`). The on-screen trackpad is main's, every touch its own.
    private(set) var overPicture = false
    /// Over the picture: the picture's input view, which takes the Pencil's touches and the pointer's clicks where
    /// they point (`InputOverlayView.takePointerTouch`). Each touch with the phase it is in.
    var pointerTouch: (UITouch.Phase, UITouch, UIEvent?) -> Void = { _, _, _ in }
    /// Every direct touch, for three-finger strokes: from the moment three fingers are down, nothing
    /// of the stroke reaches the Mac but its gesture (`strokes.silent`, each finger handler's first
    /// line).
    private let strokes = StrokeObserver()
    /// Whether a finger stroke that began at this time says nothing because of the Pencil
    /// (`StreamClient.fingersSilent`, PenStrokes.Palm): in the laptop layouts the hand that holds it
    /// rests on this pad while it draws on the picture above.
    var fingersSilent: (TimeInterval) -> Bool = { _ in false }
    /// The stroke under way is such a palm's: no pointer move, click, scroll or gesture comes of it.
    /// Never while the press-and-hold drag holds the button, which must still come up.
    private var palm: Bool { !dragging && fingersSilent(strokes.strokeBeganAt) }

    /// The virtual cursor, in frame coordinates (0…1), starting in the middle, clamped, so pushing
    /// past an edge parks the pointer there instead of losing it (PadCursor, pure, checked in
    /// Tests/checks/pointer-presence). The source of truth for where a click lands. The feed only
    /// re-seeds it: a stroke's first finger, and the pad joining a window, carry on from the anchor
    /// (`adoptAnchor`), where the Mac's arrow is or where something else on this device (a Pencil,
    /// a tap, the pad this one replaced across a rotation) left the pointer; and a move, a click, a
    /// scroll or a drag first catches up (`catchUp`), so after the Mac took the pointer, or moved
    /// it on, under a resting finger the next move carries on from the Mac's pointer instead of
    /// pulling it back.
    private var pad = PadCursor()
    private var cursor: CGPoint { pad.cursor }
    /// Counts the fingers on the pad for `onFingers`, whatever the other recognizers take.
    private let fingerCounter = FingerCounter(target: nil, action: nil)
    /// Whether this session's Mac takes a two-finger pinch and turn (the stream screen's say, `macTakesPinch` in
    /// the environment): under Pinch's Zoom on ‹Mac› the pad's pinch goes to it, where the pointer is (PinchRouting).
    var macTakesPinch = false
    /// Two fingers on the pad under Zoom on ‹Mac›: the picture's one rule decides whether they scroll, as ever, or
    /// pinch, and with Rotate on ‹Mac› turn, on the Mac where the pointer is (StreamZoom.Stroke, `Target.mac`;
    /// `pinchTouch`). Under Zoom Picture its answer is never asked, and two fingers scroll as before.
    private var pinchStroke = StreamZoom.Stroke()
    /// What the pad's pinch and turn have open on the Mac, where the pointer was as they began (MacPinchSent).
    private var pinchSent = MacPinchSent()
    /// The stroke under way sent the Mac a pinch or a turn: its two fingers' lift is no right click
    /// (`handleTwoFingerTap`). Cleared as the next stroke's first finger lands.
    private var pinchedThisStroke = false

    /// How far the pointer travels for a full swipe across the pad: Trackpad Speed (`TrackpadSpeed`, issue #86; 1.25
    /// frames per swipe at 1.0×, the default and the pad's constant before it). The client does not know the Mac's
    /// size, so a real trackpad's pt-for-pt acceleration is not available to copy. Read at each move, as Follow the
    /// Pointer's switch is, so the slider in Settings is felt at once, by a stroke under way too.
    private var speed: TrackpadSpeed { TrackpadSpeed.stored(UserDefaults.standard.string(forKey: TrackpadSpeed.defaultsKey)) }

    // One-finger pointer motion: the tracker, from touch-down.

    private let tracker = FingerTracker(target: nil, action: nil)
    /// How far a finger travels from where it landed before the pointer starts to follow. Small
    /// enough to feel instant, big enough that a clean tap clicks without nudging the pointer first.
    private static let trackSlop: CGFloat = 2
    /// Where the tracked finger was at the last move turned into pointer motion (its touch-down
    /// point until it clears the slop), in this view's points.
    private var trackLast: CGPoint = .zero
    /// True once the tracked finger has cleared the slop.
    private var trackLive = false
    /// Set when the pan turned this stroke into a two-finger scroll; cleared when the tracker begins
    /// the next stroke. Backs up the tracker's own second-finger check (`FingerTracker`).
    private var trackSuspended = false

    // Two-finger scrolling, and one-finger motion whenever the tracker is not driving: the pan.

    private var lastTranslation: CGPoint = .zero
    private var panTouches = 0
    /// True while two fingers are scrolling: between the `.scrollGesture(.began)` and `.ended`
    /// this view sent.
    private var scrolling = false
    /// Pad velocity at the last two-finger callback. When one finger of two lifts first the scroll
    /// ends there, and the recognizer's velocity at that moment is polluted by the centroid jump.
    private var scrollVelocity: CGPoint = .zero
    /// Two-finger tap vs a small scroll: total finger travel since the second finger landed, and whether
    /// the stroke already scrolled (then it never also right-clicks).
    private var twoFingerTapTravel: CGFloat = 0
    private var twoFingerTapValid = true
    private var scrolledThisStroke = false
    /// -1 while this device's Reverse Scrolling turns the scroll in progress around, else 1
    /// (`ScrollDirection`, the overlay's rule for a finger's drag): read as each two-finger scroll
    /// begins, so its deltas and the coast after its lift keep the direction it began with.
    private var scrollFactor: CGFloat = 1
    /// The coast after a two-finger flick. Shared engine with the direct-touch overlay.
    private let momentum = ScrollMomentum()
    /// True between a long press's start and the finger lifting: the button is down and moves drag.
    private var dragging = false
    /// Double-tap-and-drag (Trackpad Only): the second tap holds the left button down until the finger lifts,
    /// so no one-second hold is needed. `lastTapAt` is the previous tap that landed within the double-tap time.
    private var tapDrag = false
    /// When the last single tap clicked (its recogniser action). A second touch landing within 0.9 s of
    /// this holds the button down: double-tap-and-drag.
    private var lastTapAt: TimeInterval = 0
    private var suppressTap = false
    private var holdDrag: UILongPressGestureRecognizer?
    /// Modifier bits currently pressed down around a click, so the ups can mirror the downs.
    private var held: KeyModifiers = []

    /// Shared tactile feedback renderer (TrackpadHaptics / TrackpadHapticPolicy).
    private let haptics = TrackpadHaptics()

    override convenience init(frame: CGRect) {
        self.init(frame: frame, overPicture: false)
    }

    /// `overPicture`: Trackpad mode's pad over the picture (fixed for the surface's life).
    init(frame: CGRect, overPicture: Bool) {
        super.init(frame: frame)
        self.overPicture = overPicture
        backgroundColor = .clear
        isOpaque = false
        isMultipleTouchEnabled = true

        // One finger moves the pointer from its first point of travel; see `FingerTracker`. It only
        // watches (cancelsTouchesInView off), so it takes nothing from the recognizers below or
        // from touchesBegan.
        tracker.addTarget(self, action: #selector(handleTrack))
        tracker.minimumPressDuration = 0
        tracker.allowableMovement = .greatestFiniteMagnitude
        tracker.cancelsTouchesInView = false
        tracker.delegate = self
        addGestureRecognizer(tracker)

        // Two fingers scroll. The pan moves the pointer with one finger only when the tracker is
        // not driving, typically after a scroll when one finger of the two lifts and the other
        // carries on, as it can on a Mac.
        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan))
        pan.minimumNumberOfTouches = 1
        pan.maximumNumberOfTouches = 2
        pan.delegate = self
        addGestureRecognizer(pan)

        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
        tap.numberOfTapsRequired = 1
        tap.numberOfTouchesRequired = 1
        addGestureRecognizer(tap)

        let twoFingerTap = UITapGestureRecognizer(target: self, action: #selector(handleTwoFingerTap))
        twoFingerTap.numberOfTapsRequired = 1
        twoFingerTap.numberOfTouchesRequired = 2
        addGestureRecognizer(twoFingerTap)

        // Press and hold, then drag: the left button goes down and stays down, so a window or a
        // selection can be dragged from the pad. It has to run alongside the tracker, which is what
        // actually moves the pointer while the button is held.
        let longPress = UILongPressGestureRecognizer(target: self, action: #selector(handleLongPress))
        longPress.minimumPressDuration = 0.45
        // Any deliberate small movement (2 pt, the tap slop) cancels the hold, so adjusting the cursor
        // slowly never turns into a drag or selection.
        longPress.allowableMovement = 2
        longPress.numberOfTouchesRequired = 1
        longPress.delegate = self
        addGestureRecognizer(longPress)
        holdDrag = longPress

        // Only counts: it never recognizes, takes no touch from anyone and delays nothing.
        fingerCounter.onCount = { [weak self] n in self?.onFingers(n) }
        fingerCounter.delegate = self
        addGestureRecognizer(fingerCounter)

        // Three fingers or more: a gesture for the Mac, never a click, a drag or a scroll
        // (StrokeObserver, TrackpadGestures). It only watches, as the counter does; no stroke goes
        // silent while the press-and-hold drag holds the button, which must still come up.
        strokes.holding = { [weak self] in self?.dragging ?? false }
        // Every finger of a stroke, for whether two of them pinch for the Mac (`pinchTouch`).
        strokes.onTouch = { [weak self] touch in self?.pinchTouch(touch) }
        strokes.onSilenced = { [weak self] in self?.strokeSilenced() }
        strokes.onGesture = { [weak self] gesture, fingers in self?.gestureDecided(gesture, fingers: fingers) }
        addGestureRecognizer(strokes)

        // Over the picture, fingers alone (`overPicture`): a recognizer that does not take a touch neither cancels
        // nor delays it, so the Pencil's and the pointer's reach the touch callbacks below whole. The stroke
        // observer takes direct touches only already, and hears the rest only to end a silence.
        if overPicture {
            for recognizer in [tracker, pan, tap, twoFingerTap, longPress, fingerCounter] as [UIGestureRecognizer] {
                recognizer.allowedTouchTypes = Self.fingerTouchTypes
            }
            tracker.fingersOnly = true
        }
    }

    /// The touch kinds that are a finger's (`TouchMode.taker`), for the recognizers of the pad over the picture: a
    /// direct touch, and an indirect one, which no iPhone or iPad makes.
    private static let fingerTouchTypes: [NSNumber] = [UITouch.TouchType.direct, .indirect, .pencil, .indirectPointer]
        .filter { TouchMode.taker(TouchMode.Arrival(touch: $0)) == .trackpad }
        .map { NSNumber(value: $0.rawValue) }

    /// Whether `touch` is this pad's: every touch on the on-screen trackpad; over the picture, a finger's.
    private func isPads(_ touch: UITouch) -> Bool {
        !overPicture || TouchMode.taker(TouchMode.Arrival(touch: touch.type)) == .trackpad
    }

    /// Over the picture, the touches that are not a finger's go on to the picture's input view (`pointerTouch`), in
    /// their phase; the rest, the pad's, are returned. On the on-screen trackpad every touch is returned.
    private func handOn(_ phase: UITouch.Phase, _ touches: Set<UITouch>, _ event: UIEvent?) -> Set<UITouch> {
        guard overPicture else { return touches }
        let others = touches.filter { !isPads($0) }
        guard !others.isEmpty else { return touches }
        for touch in others { pointerTouch(phase, touch, event) }
        return touches.subtracting(others)
    }

    required init?(coder: NSCoder) { fatalError() }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

    // MARK: - Pointer

    private func moveCursor(dx: CGFloat, dy: CGFloat) {
        guard bounds.width > 0, bounds.height > 0 else { return }
        if pictureless {
            if TrackpadMacTracking.enabled {
                // Mac Tracking Speed: Apple's pointer acceleration, the Mac's own slow-speed distance, and
                // Trackpad Speed as a multiplier on top (1.0x is the Mac's tracking speed).
                let step = macTracking.step(dx: dx, dy: dy, at: CACurrentMediaTime(),
                                            displayWidth: macDisplayWidth, scale: speed)
                send(.nudge(dx: Double(step.x), dy: Double(step.y)))
                return
            }
            // Both as shares of the pointer display's width, scaled by the user's Trackpad Speed setting.
            let step = speed.step(dx: dx, dy: dy, width: xSpan, ySpan: xSpan)
            send(.nudge(dx: Double(step.x), dy: Double(step.y)))
            return
        }
        catchUp()
        // Follow the Pointer (StreamZoom.FollowPointer, PR #327; off unless turned on), read at each move.
        // On: frame fractions are magnified with the picture, so the step is undone by its zoom, and
        // zooming into a small target makes it easier to reach instead of speeding the pointer up (a
        // held button's drag too); then the picture follows the pointer near its edges (`picture`). Off,
        // as before: the step in frame fractions whatever the zoom, and the picture stays where two
        // fingers put it. Only pointer motion: the pad's two-finger scroll is the same either way.
        let following = followsPointer
        let zoom = picture.zoom()
        // Trackpad Speed (TrackpadSpeed, #86), as it stands now: the finger's travel as fractions of the frame.
        let step = StreamZoom.FollowPointer.padStep(speed.step(dx: dx, dy: dy, width: bounds.width, ySpan: ySpan),
                                                    zoom: zoom, on: following)
        pad.move(dx: Double(step.x), dy: Double(step.y))
        // The sprite first, since it is the feedback the finger is waiting for; then the picture, which
        // follows the pointer; then the Mac, whose cursor still has to follow for clicks to land there.
        // No rate limit needed here: sendInput coalesces moves to one every 8 ms.
        setPointer(cursor)
        if StreamZoom.FollowPointer.follows(zoom: zoom, on: following) { picture.follow(cursor) }
        send(.pointer(.move, x: cursor.x, y: cursor.y))
    }

    /// Follow the Pointer, this device's switch (`StreamZoom.FollowPointer`), as it stands now.
    private var followsPointer: Bool {
        StreamZoom.FollowPointer.on(stored: UserDefaults.standard.object(forKey: StreamZoom.FollowPointer.key))
    }

    /// A stroke's first finger, or the pad joining a window: the cursor carries on from the anchor,
    /// where the pointer is now (the Mac's arrow, or where this device last put it). Carrying on from
    /// there keeps the next move from jumping back to the pad's stale idea of it, and makes a tap
    /// click where the pointer is seen. No anchor yet (nothing known this session): it stays.
    private func adoptAnchor() {
        let f = feed()
        pad.adopt(anchor: f.anchor, reseeds: f.reseeds)
    }

    /// Before a move, a click, a scroll or a drag reads the cursor: when the Mac or another device
    /// took the pointer, or moved it on, since the pad last looked, the cursor carries on from the
    /// anchor (the Mac's pointer).
    private func catchUp() {
        let f = feed()
        pad.catchUp(anchor: f.anchor, reseeds: f.reseeds)
    }

    /// True while the tracker owns one-finger motion: its finger is down, and the stroke has not
    /// become a two-finger one. Otherwise the pan moves the pointer.
    private var trackerDriving: Bool {
        (tracker.state == .began || tracker.state == .changed)
            && !tracker.sawSecondFinger && !trackSuspended
    }

    /// One finger, from touch-down: the pointer follows as soon as the finger clears the slop.
    /// Once a second finger joins, this stroke's motion belongs to the pan (scroll, then one-finger
    /// moves after a lift, with its own rebase) until every finger is up.
    @objc private func handleTrack() {
        guard !strokes.silent, !palm else { return }
        switch tracker.state {
        case .began:
            trackSuspended = false
            trackLive = false
            macTracking.reset()
            trackLast = tracker.location(in: self)
            // The pad over the picture with full screen's controls hidden: the swipe in held this stroke while it
            // judged it (EdgeRecognizers.heldLanding), so the tracker begins only as it lets the stroke go, up to
            // 8 pt on. The pointer carries the travel from where the finger landed, as an unheld stroke's does.
            if overPicture, let window, let held = EdgeRecognizers.heldLanding(in: window) {
                trackLast = convert(held, from: window)
            }
        case .changed:
            guard trackerDriving else { return }
            let location = tracker.location(in: self)
            let movement = CGPoint(x: location.x - trackLast.x, y: location.y - trackLast.y)
            if !trackLive {
                guard TrackpadStrokeStart.firstStep(movement, after: Self.trackSlop) != nil else { return }
                trackLive = true
                // Trackpad Only: the first sample past the tap slop becomes the stroke's anchor and moves
                // nothing. A fast first sample can be 8–10 pt; subtracting only the slop still jumped the
                // cursor by the rest (Noah, 2026-12-25: "still jumping when starting to touch").
                if pictureless {
                    trackLast = location
                    return
                }
            }
            trackLast = location
            guard movement != .zero else { return }
            moveCursor(dx: movement.x, dy: movement.y)
        case .ended, .cancelled:
            trackLive = false
            // The pan recogniser cancels the view's touches once it recognizes (about 10 pt of travel), so the
            // drag cannot wait for touchesEnded: the tracker's own end is the finger lifting.
            if tapDrag { endTapDrag() }
        default:
            trackLive = false
        }
    }

    /// One or two fingers. The touch count is re-read every callback, so dropping a second finger
    /// onto the pad mid-stroke turns a move into a scroll without lifting off first.
    ///
    /// Two fingers are a Mac-trackpad scroll gesture: `.began` when the second finger is down,
    /// deltas, `.ended` when either finger lifts, then momentum if it was a flick. One finger only
    /// moves the pointer and leaves a coasting scroll alone, as on a Mac — and only when the
    /// tracker is not already doing it, which it normally is: the pan begins ~10 pt into a stroke,
    /// the tracker at touch-down.
    @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
        guard !strokes.silent else { return }
        if palm { strokeSilenced(); return }   // a scroll the palm had begun ends here, with no coast
        switch gesture.state {
        case .began:
            panTouches = gesture.numberOfTouches
            if panTouches >= 2 {
                lastTranslation = .zero
                twoFingersBegan()
            } else {
                // The pan has already held back its ~10 pt of hysteresis. Rebase past it, and if
                // this stroke is the pan's to drive, move by it now instead of as a jump on the
                // next callback.
                let translation = gesture.translation(in: self)
                lastTranslation = translation
                if !trackerDriving, translation != .zero {
                    moveCursor(dx: translation.x, dy: translation.y)
                }
            }
        case .changed:
            let translation = gesture.translation(in: self)
            guard gesture.numberOfTouches == panTouches else {
                // A finger joined or left: rebase, or the jump in the translation becomes a jolt.
                panTouches = gesture.numberOfTouches
                lastTranslation = translation
                if panTouches >= 2, !scrolling {
                    twoFingersBegan()
                } else if panTouches < 2, scrolling {
                    // Fingers rarely lift together, so this is usually the flick's lift-off.
                    endScroll(momentumVelocity: scrollVelocity)
                }
                return
            }
            let dx = translation.x - lastTranslation.x
            let dy = translation.y - lastTranslation.y
            lastTranslation = translation
            if panTouches >= 2 { scrollVelocity = gesture.velocity(in: self) }
            guard dx != 0 || dy != 0 else { return }
            if panTouches >= 2 {
                // Two fingers the Mac's pinch scroll nothing (`twoFingersBegan`).
                if scrolling { scroll(dx: dx, dy: dy) }
            } else if !trackerDriving {
                moveCursor(dx: dx, dy: dy)
            }
        case .ended:
            if scrolling { endScroll(momentumVelocity: gesture.velocity(in: self)) }
            lastTranslation = .zero
            panTouches = 0
        default:
            // Cancelled or failed: the system took the touches, so close the gesture but no coast.
            if scrolling { endScroll(momentumVelocity: nil) }
            lastTranslation = .zero
            panTouches = 0
        }
    }

    /// A new two-finger gesture ends any coast still running first (its `.momentumEnded` goes out
    /// before this `.began`), so the host never has two scrolls open.
    private func beginScroll() {
        momentum.stop()
        scrolling = true
        scrollFactor = CGFloat(ScrollDirection.factor(.pad, reversed: StreamClient.reverseScrollOn))
        // From here the tracker must not move the pointer under the scroll, even if UIKit never
        // showed it the second finger.
        trackSuspended = true
        scrollVelocity = .zero
        // The scroll hands this device the pointer where the cursor is: the sprite shows it there
        // (after the Mac took the pointer, the Mac's arrow becomes the pad's).
        catchUp()
        setPointer(cursor)
        send(.scrollGesture(.began, x: cursor.x, y: cursor.y))
    }

    /// Two fingers moved `dx`, `dy` points on the pad: the scroll at the cursor, as fractions of the
    /// frame measured as the pointer's motion is (the pad's width across, `ySpan` down). Natural sign,
    /// same as the direct-touch overlay (fingers down, content down), turned around while Reverse
    /// Scrolling is on (`scrollFactor`).
    private func scroll(dx: CGFloat, dy: CGFloat) {
        guard bounds.width > 0, bounds.height > 0 else { return }
        catchUp()
        send(.scroll(x: cursor.x, y: cursor.y,
                     dx: dx / xSpan * scrollFactor, dy: dy / ySpan * scrollFactor))
    }

    /// Closes the gesture and, given a lift-off velocity fast enough to be a flick, coasts. The
    /// coast stays at the cursor where the scroll ended, even if one finger then moves the
    /// pointer: the Mac routes a whole gesture, momentum included, to the view it began in. It
    /// coasts the way the scroll went (`scrollFactor`).
    private func endScroll(momentumVelocity velocity: CGPoint?) {
        scrolling = false
        let at = cursor
        send(.scrollGesture(.ended, x: at.x, y: at.y))
        guard let velocity else { return }
        // Begin and end capture the send closure rather than self, so the end still goes out if
        // this view is torn down mid-coast.
        let send = self.send
        momentum.start(
            velocity: CGPoint(x: velocity.x * scrollFactor, y: velocity.y * scrollFactor), rate: FrameClock.steps(in: window),
            onBegin: { send(.scrollGesture(.momentumBegan, x: at.x, y: at.y)) },
            onStep: { [weak self] step in
                // Converted to frame fractions exactly as live two-finger deltas are.
                guard let self, self.bounds.width > 0, self.bounds.height > 0 else { return }
                self.send(.scroll(x: at.x, y: at.y,
                                  dx: step.x / self.xSpan, dy: step.y / self.ySpan))
            },
            onEnd: { send(.scrollGesture(.momentumEnded, x: at.x, y: at.y)) })
    }

    /// Over the picture (Trackpad mode, #178), the events that carry no touch and are not a finger's (TouchMode.taker:
    /// iPadOS's pointer hovering, the Pencil hovering, a trackpad's or a wheel's scroll, a trackpad's pinch or
    /// rotation) fall through to what lies under the pad, the picture's input view, whose recognizers take them as
    /// in Direct Touch. A touch is the pad's to hit: which of them are a finger's only its kind says, as it lands
    /// (`handOn`). The on-screen trackpad is hit by everything, as on main.
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        if overPicture, let type = event?.type, let arrival = TouchMode.Arrival(event: type),
           TouchMode.taker(arrival) == .picture { return false }
        return super.point(inside: point, with: event)
    }

    /// Two fingers resting on the pad stop a coasting scroll, as on a Mac trackpad, before the pan
    /// has even recognized. One finger does not: that is the pointer, and it may move freely
    /// while the content coasts. Over the picture, a touch that is not a finger's goes on to the
    /// picture first (`handOn`), and only fingers count.
    private func palmSample(_ touch: UITouch) -> TrackpadPalmGuard.TouchSample {
        TrackpadPalmGuard.TouchSample(id: ObjectIdentifier(touch).hashValue,
                                      point: touch.location(in: self),
                                      majorRadius: touch.majorRadius,
                                      radiusReliable: touch.majorRadius > 0 && touch.majorRadiusTolerance < 20)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        var touches = handOn(.began, touches, event)
        if edgeInset > 0 {
            touches = touches.filter { touch in
                guard touch.type == .direct else { return true }
                return palmGuard.began(palmSample(touch), in: bounds, holdingDrag: dragging) == .accept
            }
        }
        guard !touches.isEmpty else { return }
        super.touchesBegan(touches, with: event)
        let down = event?.touches(for: self)?
            .filter { $0.phase != .ended && $0.phase != .cancelled && isPads($0) }.count ?? 0
        let directDown = event?.touches(for: self)?
            .filter { $0.phase != .ended && $0.phase != .cancelled && $0.type == .direct }.count ?? 0
        if directDown == 2 {
            twoFingerTapTravel = 0
            twoFingerTapValid = true
            scrolledThisStroke = false
        }
        // The first finger of a new stroke: carry on from wherever the pointer is now.
        if down == touches.count { adoptAnchor() }
        // Spin the Taptic Engine up now, so a tap's click lands without its start-up delay.
        haptics.prepare()
        let touchNow = CACurrentMediaTime()
        let quickPreviousTap = lastTapAt > 0 && touchNow - lastTapAt <= TrackpadTapDrag.current
        if pictureless, down == 1, !dragging, quickPreviousTap,
           touches.contains(where: { $0.type == .direct }) {
            // Second tap after a quick previous tap: hold the left button down from here, so moving drags
            // and lifting releases (no hold-and-wait). Lifting without moving is the second click of a
            // double-click. Timed from the touches themselves, not the tap recogniser, so a slow double-tap
            // still works.
            lastTapAt = 0
            dragging = true
            tapDrag = true
            suppressTap = true
            haptics.play(.dragEngage)
            catchUp()
            setPointer(cursor)
            pressModifiers()
            send(.pointer(.leftDown, x: cursor.x, y: cursor.y))
        } else if pictureless {
            // A fresh touch starts clean: a drag's suppressed tap must never swallow the next click.
            suppressTap = false
        }
        if down >= 2 { momentum.stop() }
    }

    // The rest of a touch's life, for the pad over the picture: the Pencil's and the pointer's go on to the picture,
    // as their landing did (`handOn`); a finger's, and every touch on the on-screen trackpad, to UIView's own.
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        var touches = handOn(.moved, touches, event)
        if edgeInset > 0 {
            touches = touches.filter { touch in
                guard touch.type == .direct else { return true }
                return palmGuard.moved(palmSample(touch), in: bounds) == .accept
            }
        }
        if let event,
           let active = event.touches(for: self)?.filter({
               $0.phase != .ended && $0.phase != .cancelled && $0.type == .direct
           }), active.count >= 2 {
            for touch in active {
                let now = touch.location(in: self), before = touch.previousLocation(in: self)
                twoFingerTapTravel += hypot(now.x - before.x, now.y - before.y)
            }
            if twoFingerTapTravel > 5 { twoFingerTapValid = false }
        }
        if !touches.isEmpty { super.touchesMoved(touches, with: event) }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        let touches = handOn(.ended, touches, event)
        if edgeInset > 0 {
            for touch in touches where touch.type == .direct { palmGuard.ended(ObjectIdentifier(touch).hashValue) }
        }
        if tapDrag { endTapDrag() }
        if !touches.isEmpty { super.touchesEnded(touches, with: event) }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        let touches = handOn(.cancelled, touches, event)
        if edgeInset > 0 {
            for touch in touches where touch.type == .direct { palmGuard.ended(ObjectIdentifier(touch).hashValue) }
        }
        // A pan cancelling the view's touches is not the finger lifting; the tracker's end ends a drag.
        if !touches.isEmpty { super.touchesCancelled(touches, with: event) }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if !dragging { palmGuard.reset() }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil, pictureless { haptics.prepare() }
        if window == nil {
            // This device's pointer is left alone: it outlives this view across a rotation.
            momentum.stop()
            // A drag the pad is taken away in the middle of (a rotation) has ended by now: UIKit
            // cancels the long press before the pad leaves its window, and its end (`handleLongPress`)
            // sends the button's up and the modifiers' and spends the latch (a rig on a private
            // simulator, 2026-09-27: the removal animated or not, the touch cancelled first, the long
            // press taken off the pad first).
            #if DEBUG
            if InputScript.pad === self { InputScript.pad = nil }
            #endif
        } else {
            adoptAnchor()
            #if DEBUG
            // `-SillInputScript`'s pad steps and `-SillInputTest`'s trackpad run go to the on-screen trackpad. In
            // Trackpad mode upright there are two pads, the picture's over the one below it: the picture's is the
            // script's only while no on-screen pad is (sideways), whichever joins first, and never runs the test.
            if !overPicture || InputScript.pad == nil { InputScript.pad = self }
            if !overPicture { runInputTest() }
            #endif
        }
    }

    @objc private func handleTap() {
        if suppressTap {
            suppressTap = false
            return
        }
        guard !strokes.silent, !palm else { return }
        click(down: .leftDown, up: .leftUp)
        if pictureless { lastTapAt = CACurrentMediaTime() }
    }

    /// Lifting the second tap (or a cancellation): the held button comes back up.
    private func endTapDrag() {
        guard tapDrag else { return }
        tapDrag = false
        dragging = false
        lastTapAt = 0
        haptics.play(.dragRelease)
        catchUp()
        setPointer(cursor)
        send(.pointer(.leftUp, x: cursor.x, y: cursor.y))
        releaseModifiers()
        consumeLatch()
    }

    /// Two fingers is the right button, the way a Mac trackpad's secondary click works.
    @objc private func handleTwoFingerTap() {
        guard !strokes.silent, !pinchedThisStroke, !palm, twoFingerTapValid,
              !scrolledThisStroke, !scrolling else { return }
        click(down: .rightDown, up: .rightUp)
    }

    @objc private func handleLongPress(_ gesture: UILongPressGestureRecognizer) {
        guard !pictureless, !strokes.silent, !palm else { return }
        switch gesture.state {
        case .began:
            dragging = true
            // Firmer than a click: the button is now held down.
            haptics.play(.dragEngage)
            catchUp()
            setPointer(cursor)
            pressModifiers()
            send(.pointer(.leftDown, x: cursor.x, y: cursor.y))
        case .ended, .cancelled, .failed:
            guard dragging else { return }
            dragging = false
            // Softer: the button coming back up.
            haptics.play(.dragRelease)
            catchUp()
            setPointer(cursor)
            send(.pointer(.leftUp, x: cursor.x, y: cursor.y))
            releaseModifiers()
            consumeLatch()
        default:
            break
        }
    }

    // MARK: - Three fingers

    /// A stroke just went silent (TrackpadGestures: three fingers down): a two-finger scroll already
    /// under way ends here, with no coast. Pointer motion before the third finger stays (at most
    /// `chordTravel`); nothing else of the stroke goes out but its gesture.
    private func strokeSilenced() {
        if scrolling { endScroll(momentumVelocity: nil) }
        // A pinch or turn the stroke had open on the Mac ends where it is.
        var none = StreamZoom()
        pinchStroke.silenced(zoom: &none)
        sendPadPinch()
    }

    /// The stroke's gesture, decided as one of its three fingers lifts: to the Mac, with a light tick
    /// when it went (an iPhone's; an iPad has no Taptic Engine). A latched modifier stays latched: a
    /// gesture is not a keystroke.
    private func gestureDecided(_ gesture: TrackpadGestures.Gesture, fingers: Int) {
        guard !palm else { return }
        if sendGesture(gesture, fingers) { haptics.play(.gestureCommit) }
    }

    // MARK: - A pinch for the Mac

    /// Every finger of a stroke, from the stroke observer, to the picture's one rule (`pinchStroke`), with the pad's
    /// own points: the pad zooms no picture, so the rule only says whether two fingers scroll or pinch for the Mac.
    /// What a pinch is for is taken as the stroke's first finger lands (`padTarget`).
    private func pinchTouch(_ touch: StrokeObserver.Touch) {
        var none = StreamZoom()
        switch touch {
        case .down(let id, let point):
            if pinchStroke.fingers == 0 { pinchedThisStroke = false }
            pinchStroke.down(id, at: point, zoom: none, target: padTarget())
        case .moved(let moves): pinchStroke.moved(moves, zoom: &none, in: bounds.size)
        case .up(let id), .cancelled(let id): pinchStroke.up(id, zoom: &none)
        }
        sendPadPinch()
    }

    /// The Mac's own pinch, and its turn with Rotate on ‹Mac›, under Zoom on ‹Mac› for a Mac that takes it
    /// (PinchRouting, `.pad`); otherwise `.picture`, which the pad never asks about: its two fingers scroll.
    private func padTarget() -> StreamZoom.Stroke.Target {
        let zoomOnMac = PinchRouting.zoomOnMacStored
        guard PinchRouting.owner(.pad, zoomOnMac: zoomOnMac, macTakesPinch: macTakesPinch) == .mac else { return .picture }
        return .mac(turns: PinchRouting.turns(.pad, zoomOnMac: zoomOnMac, rotate: PinchRouting.rotateStored, macTakesPinch: macTakesPinch))
    }

    /// The pan saw two fingers: the Mac's scroll, as ever, unless the stroke is the Mac's pinch, which the rule
    /// decides as the pan begins if it has not already (a pinch's spacing, or turn, more than its midpoint moved);
    /// a pinch scrolls nothing, and the pointer stays where it is.
    private func twoFingersBegan() {
        scrolledThisStroke = true
        if pinchStroke.target != .picture {
            pinchStroke.panBegan()
            sendPadPinch()
            guard pinchStroke.scrollsMac else { trackSuspended = true; return }
        }
        beginScroll()
    }

    /// The rule's last steps, out to the Mac as its pinch and turn where the pointer is (`cursor`, caught up as each
    /// begins: MacPinchSent.event), as the Mac's own trackpad has them. The first to begin stops a coast, as a new
    /// scroll does, and shows this device's pointer there.
    private func sendPadPinch() {
        guard !pinchStroke.macSteps.isEmpty else { return }
        guard macTakesPinch else { pinchSent.forget(); return }
        for step in pinchStroke.macSteps {
            let wasOpen = pinchSent.isOpen
            let here: () -> (x: Double, y: Double)? = { [self] in
                catchUp()
                return (Double(cursor.x), Double(cursor.y))
            }
            let event: InputEvent?
            switch step {
            case .magnify(let phase, let amount): event = pinchSent.event(.magnify, phase, amount, from: .stroke, at: here)
            case .rotate(let phase, let degrees): event = pinchSent.event(.rotate, phase, degrees, from: .stroke, at: here)
            }
            guard let event else { continue }
            if !wasOpen {
                momentum.stop()
                setPointer(cursor)
            }
            pinchedThisStroke = true
            send(event)
        }
    }

    /// The click itself carries no position beyond the cursor and no modifiers: pointer events have
    /// no modifier field at all, which is why the latched ones are pressed around it below.
    private func click(down: PointerAction, up: PointerAction) {
        haptics.play(down == .rightDown ? .rightClick : .leftClick)
        catchUp()
        setPointer(cursor)
        pressModifiers()
        send(.pointer(down, x: cursor.x, y: cursor.y))
        send(.pointer(up, x: cursor.x, y: cursor.y))
        releaseModifiers()
        consumeLatch()
    }

    // MARK: - Latched modifiers

    // A ⌘-click has to be exactly that on the Mac: the command key physically down while the mouse
    // button goes down and up. `InputEvent.pointer` has nowhere to put a modifier, so each latched
    // modifier's own key (ctrl 0xE0, shift 0xE1, opt 0xE2, cmd 0xE3) is pressed before the click and
    // released after it, each event carrying the flags in force at that moment.

    private func pressModifiers() {
        held = latchedModifiers
        KeyChord.modifiersDown(held).forEach(send)
    }

    private func releaseModifiers() {
        KeyChord.modifiersUp(held).forEach(send)
        held = []
    }

    private func consumeLatch() {
        guard let left = ModifierLock.used(latched: latchedModifiers, locked: lockedModifiers) else { return }
        latchedModifiers = left
        onModifiersConsumed?()
    }

    #if DEBUG
    // MARK: - The input script (`-SillInputScript`, ContentView)

    /// A stroke the script started and has not lifted.
    private var scriptStroke = false

    /// `down`: a finger lands, as the first finger of a stroke does: the cursor carries on from the
    /// anchor, and the pad has a finger on it.
    func scriptDown() {
        guard !scriptStroke else { return }
        scriptStroke = true
        adoptAnchor()
        onFingers(1)
    }

    /// `pad DX,DY`: that finger moves DX, DY points (a stroke starts first if none is down), through
    /// the pad's own move path.
    func scriptMove(dx: CGFloat, dy: CGFloat) {
        scriptDown()
        moveCursor(dx: dx, dy: dy)
    }

    /// `lift`: the finger comes up.
    func scriptLift() {
        guard scriptStroke else { return }
        scriptStroke = false
        onFingers(0)
    }

    /// `click`: a tap on the pad, which clicks where the cursor is.
    func scriptClick() { click(down: .leftDown, up: .leftUp) }

    /// `padscroll DX,DY`: two fingers scroll DX, DY points on the pad in five steps and lift at
    /// 600 pt/s along it, so it coasts, through the pad's own scroll path (begin, deltas, end and
    /// coast, as `handlePan` gives them).
    func scriptScroll(dx: CGFloat, dy: CGFloat) {
        beginScroll()
        for _ in 1...5 { scroll(dx: dx / 5, dy: dy / 5) }
        let length = hypot(dx, dy)
        endScroll(momentumVelocity: length > 0 ? CGPoint(x: dx / length * 600, y: dy / length * 600) : .zero)
    }
    #endif
}

// MARK: - What lands on the pad over the picture

/// UIKit's names for what reaches the pad over the picture (TouchMode.Arrival, pure, in PointerPresence.swift).
fileprivate extension TouchMode.Arrival {
    /// A touch, by its kind: the Apple Pencil, iPadOS's pointer (a click of a connected trackpad or mouse), or
    /// otherwise a finger (a direct touch, or an indirect one, which no iPhone or iPad makes).
    init(touch type: UITouch.TouchType) {
        switch type {
        case .pencil: self = .pencil
        case .indirectPointer: self = .pointerClick
        default: self = .finger
        }
    }

    /// An event that carries no touch: the pointer or the Pencil hovering, a trackpad's or a wheel's scroll, a
    /// trackpad's pinch or rotation. Nil for touches, which their kind decides as each lands, and for what is never
    /// hit-tested (presses, motion, a remote's controls).
    init?(event type: UIEvent.EventType) {
        switch type {
        case .hover: self = .hover
        case .scroll: self = .scroll
        case .transform: self = .transform
        default: return nil
        }
    }
}

// MARK: - Finger counter

/// Counts the fingers on the pad for Q1's flip (`StreamClient.trackpadFingers`). The view's own
/// touch callbacks cannot: the pan and the taps cancel its touches as they recognize, after which it
/// never hears a finger lift. This recognizer sees every touch and never recognizes (it stays
/// possible, so UIKit ends it with the last finger), takes none from the view (`cancelsTouchesInView`
/// off) and delays none (`delaysTouchesEnded` off); the pad's delegate lets it run beside the rest.
/// It only watches (`WatchesTouchesOnly`), so it never waits for full screen's swipe in: the pad over
/// the picture in Trackpad mode is in the window while the swipe in listens, and a watcher made to
/// wait was never reset after the first stroke the swipe in held, nor the pad with it
/// (docs/full-screen-plan.md, the touch rig's finding of 2026-11-12, on the stroke observer).
private final class FingerCounter: UIGestureRecognizer, WatchesTouchesOnly {
    var onCount: ((Int) -> Void)?
    private var down = Set<UITouch>()

    override init(target: Any?, action: Selector?) {
        super.init(target: target, action: action)
        cancelsTouchesInView = false
        delaysTouchesBegan = false
        delaysTouchesEnded = false
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        down.formUnion(touches)
        onCount?(down.count)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        down.subtract(touches)
        onCount?(down.count)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        down.subtract(touches)
        onCount?(down.count)
    }

    override func reset() {
        super.reset()
        guard !down.isEmpty else { return }
        down.removeAll()
        onCount?(0)
    }
}

// MARK: - Finger tracker

/// A long press that begins at touch-down (`minimumPressDuration` 0) and never fails on travel
/// (`allowableMovement` unbounded): a one-finger tracker with no hysteresis. A pan recognizer holds
/// back ~10 pt before it begins, which on a trackpad is a dead patch at the start of every stroke
/// followed by a jump; this reports the finger from its first point of travel.
///
/// It also records whether a second finger landed while it was tracking. What UIKit's long press
/// does with a touch beyond `numberOfTouchesRequired` (adopt it, ignore it, end) is not specified,
/// so the count is taken here, from the view's own touches, before the superclass sees the new one.
private final class FingerTracker: UILongPressGestureRecognizer {
    private(set) var sawSecondFinger = false
    /// The pad over the picture (`TrackpadSurface.overPicture`): only the kinds of touch it takes count, so the
    /// Apple Pencil resting on the picture, which goes on to it, is no second finger.
    var fingersOnly = false

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        if let view,
           let down = event.touches(for: view)?.filter({ $0.phase != .ended && $0.phase != .cancelled
                                                          && (!fingersOnly || allowedTouchTypes.contains(NSNumber(value: $0.type.rawValue))) }),
           down.count >= 2 {
            sawSecondFinger = true
        }
        super.touchesBegan(touches, with: event)
    }

    override func reset() {
        super.reset()
        sawSecondFinger = false
    }
}

#if DEBUG

// MARK: - Input test (DEBUG)

/// DEBUG `-SillInputTest 1` (ContentView's contract): a scripted run through the key row's and the
/// trackpad's own code, once per launch, so a gate can see what they send without anything driving
/// the UI. Only for a session `-SillConnect` dialed on this Mac's loopback, and even there each
/// event reaches the Mac's host: a synthetic host counts it as `in.dry` and posts nothing, a real
/// one posts it on this Mac, so point it only at a synthetic host, or put a relay that drops kind 8
/// (input) in front of the host. The key row taps cmd, esc, shift and ctrl (KeyRow.runInputTest);
/// the trackpad then strokes, taps and scrolls (`TrackpadSurface.runInputTest`).
enum InputTest {
    static let enabled: Bool = {
        guard UserDefaults.standard.bool(forKey: "SillInputTest") else { return false }
        let host = (UserDefaults.standard.string(forKey: "SillConnect") ?? "").lowercased()
        guard host.hasPrefix("127.0.0.1:") || host.hasPrefix("[::1]:") || host.hasPrefix("::1:")
                || host.hasPrefix("localhost:") else {
            print("input test: not run: -SillInputTest needs a session -SillConnect dials on this Mac's loopback")
            return false
        }
        return true
    }()
    private static var claimed: Set<String> = []

    /// True the first time `part` asks, while the test is on.
    static func claim(_ part: String) -> Bool {
        guard enabled, !claimed.contains(part) else { return false }
        claimed.insert(part)
        return true
    }

    static func describe(_ m: KeyModifiers) -> String {
        let names = [(KeyModifiers.control, "ctrl"), (.option, "opt"), (.command, "cmd"), (.shift, "shift")]
            .filter { m.contains($0.0) }.map(\.1)
        return names.isEmpty ? "nothing" : names.joined(separator: "+")
    }
}

extension TrackpadSurface {
    /// The trackpad's half of `InputTest`, 2.6 s after the pad joins a window (after the key row's
    /// taps): a touch at the pad's centre is checked to land on the pad itself, then a stroke of 12
    /// moves (60 pt right and 40 down, through `moveCursor`, which the tracker and the pan call),
    /// a tap (`click`: the latched shift and ctrl go down around it and the latch is spent), and a
    /// two-finger scroll of five 8 pt steps down with its begin and end, no coast, through the pad's
    /// own scroll path (`scroll(dx:dy:)`, so Reverse Scrolling turns it around when it is on).
    fileprivate func runInputTest() {
        guard InputTest.claim("trackpad") else { return }
        let start = DispatchTime.now()
        func at(_ seconds: Double, _ step: @escaping () -> Void) {
            DispatchQueue.main.asyncAfter(deadline: start + seconds, execute: step)
        }
        at(2.6) { [weak self] in
            guard let self, let window = self.window else { return }
            let centre = self.convert(CGPoint(x: self.bounds.midX, y: self.bounds.midY), to: window)
            let hit = window.hitTest(centre, with: nil)
            let reached = hit === self ? "the pad" : hit.map { String(describing: type(of: $0)) } ?? "nothing"
            print("input test: the pad is " + String(format: "%.0f×%.0f pt", self.bounds.width, self.bounds.height)
                  + String(format: ", its vertical span %.1f pt; a touch at its centre reaches ", self.ySpan) + reached)
            for _ in 0..<12 { self.moveCursor(dx: 5, dy: 40.0 / 12) }
            print("input test: stroke done, the pointer at " + String(format: "(%.3f, %.3f)", self.cursor.x, self.cursor.y))
        }
        at(3.2) { [weak self] in
            guard let self else { return }
            print("input test: tap with " + InputTest.describe(self.latchedModifiers) + " latched")
            self.handleTap()
        }
        at(3.8) { [weak self] in
            guard let self else { return }
            self.beginScroll()
            for _ in 0..<5 { self.scroll(dx: 0, dy: 8) }
            self.endScroll(momentumVelocity: nil)
            print("input test: two-finger scroll done (5 steps of 8 pt down"
                  + (self.scrollFactor < 0 ? ", turned around by Reverse Scrolling)" : ")"))
        }
    }
}
#endif

// MARK: - Whether the Mac takes a pinch

/// Whether this session's Mac takes a two-finger pinch and turn (`StreamClient.hostPinch`, the window list's `pinch`;
/// PinchRouting), as the stream screen says it to every trackpad under it, the upright pad and Trackpad mode's over
/// the picture alike (`TrackpadView` hands it to its surface at each update). False without one.
private struct MacTakesPinchKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var macTakesPinch: Bool {
        get { self[MacTakesPinchKey.self] }
        set { self[MacTakesPinchKey.self] = newValue }
    }
}
