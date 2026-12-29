import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass
import GameController
import StreamProtocol

/// What the stream's surfaces need of the client for an Apple Pencil (`StreamClient.penLink`).
struct PenLink {
    /// Whether a stroke that begins now goes to the Mac as a pen's (kind 45): the switch, and the Mac.
    var asPen: () -> Bool = { false }
    /// One Pencil message (`StreamClient.sendPen`).
    var send: (PenInput) -> Void = { _ in }
    /// The tip landed (`true`) or lifted, at a touch's time.
    var touching: (Bool, TimeInterval) -> Void = { _, _ in }
    /// Whether a finger stroke that began at this time says nothing: a palm resting while the Pencil
    /// draws (PenStrokes.Palm), while Ignore Fingers While Drawing is on.
    var fingersSilent: (TimeInterval) -> Bool = { _ in false }
    /// This device's Pencil switches, read as a stroke or a hover begins (PencilSettings).
    var settings: () -> PencilSettings = { PencilSettings() }
}

/// Kind 56 (DictatedBreaks.swift): what the stream's input view needs of the session for Dictated Line
/// Breaks across a chat box's lines (`SoftNewlines.Gate.asks`). `StreamClient.dictatedBreakLink`.
struct DictatedBreakLink {
    /// Whether the session's Mac answers kind 56 (`WindowList.dictatedBreaks` 1 or more), asked at each edit.
    var macAnswers: () -> Bool = { false }
    /// Whether it also takes a checked correction (SystemSuggestions.macChecks).
    var macChecks: () -> Bool = { false }
    /// One kind 56 message, behind the input already on its way.
    var send: (DictatedBreak) -> Void = { _ in }
    /// Where the Mac's answers and drops go: the input view's handler, on the main queue.
    var listen: (@escaping (DictatedBreak) -> Void) -> Void = { _ in }
}

/// The touch layer over the streamed video. Direct-touch model: where you touch is where the Mac's
/// pointer goes, and the Apple Pencil is the mouse. Everything leaves here as an `InputEvent` whose
/// position is a fraction of the *video frame*, not of this view — the video is drawn aspect-fit by
/// `HEVCDisplayView`, so the letterbox has to be taken out before normalizing.
///
/// It is also where the keyboard goes: keys and typed text reach the Mac only while this view is first
/// responder, which its `InputOverlayProxy` decides (HardwareKeyboardPolicy: by itself whenever a
/// hardware keyboard is attached, else with the Keyboard button), and a trackpad's or a mouse's
/// scrolling over the picture comes here too (docs/hardware-keyboard-plan.md). It is a text input, not
/// only a key input, so an input method's composition and dictation reach the Mac (#138,
/// `TextComposition`), in whichever keyboards and dictation languages the person set up in iOS
/// Settings; Scribble never writes into it, as the Pencil is the Mac's mouse here.
final class InputOverlayView: UIView, UITextInput, UIGestureRecognizerDelegate {
    /// Pixel size of the streamed frame. Zero until the host's parameter sets arrive; input is
    /// ignored until then, since there is nothing on screen to aim at.
    var videoSize: CGSize = .zero
    var send: (InputEvent) -> Void = { _ in }
    /// Who decides when this view holds the keyboard, told when it joins or leaves a window and when it
    /// becomes or resigns first responder (only the proxy's current view counts).
    weak var keyboardProxy: InputOverlayProxy?
    /// This view holds the keyboard for a hardware keyboard, not as the person's own: an empty input
    /// view, so iPadOS draws no keyboard and no shortcuts bar over the stream (`inputView`).
    private(set) var holdsForHardwareKeyboard = false
    /// What the proxy asked for (`take`), while UIKit makes this view first responder; nil when UIKit
    /// does it by itself.
    private var askedAutomatic: Bool?
    /// The input view while the hardware keyboard holds the keyboard: nothing, zero tall.
    private lazy var emptyInputView = UIView(frame: .zero)
    /// `-SillKeyboardHolder N` (KeyboardShowPath.holder, an experiment): the same, but N points tall and clear, so iOS
    /// keeps a keyboard placed at the screen's bottom while nothing is drawn.
    private lazy var holderInputView: UIView = {
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 0, height: KeyboardShowPath.holder))
        view.autoresizingMask = [.flexibleWidth]
        view.backgroundColor = .clear
        view.isOpaque = false
        view.isUserInteractionEnabled = false
        return view
    }()
    /// The assistant item's groups, put back when the person's own keyboard holds it.
    private var assistantGroups: (leading: [UIBarButtonItemGroup], trailing: [UIBarButtonItemGroup])?

    /// Modifiers the portrait key row is holding down for the next keystroke, while a key row is on
    /// screen to show them: empty on the device's side, in full screen and under the laptop pose's
    /// Keyboard toggle, whatever the row latched or locked before (ModifierLock.carried, #268).
    var latchedModifiers: KeyModifiers = []
    /// The part of `latchedModifiers` a use leaves latched: locked on the key row (ModifierLock).
    var lockedModifiers: KeyModifiers = []
    /// Fires once a latch has been spent, so the key row can un-highlight itself.
    var onModifiersConsumed: (() -> Void)?

    /// What iPadOS's text system sees: the composition in progress and what was typed since the Mac's
    /// caret last moved some other way.
    private var composition = TextComposition()
    /// Dictated Line Breaks (`SoftNewlines`, off unless turned on): which line breaks go as ⇧Return, a
    /// Return on its own from the text system held at most 45 ms (`pendingReturnTimer` sends it then).
    private var softNewlinesGate = SoftNewlines.Gate()
    /// Kind 56 (Dictated Line Breaks across a chat box's lines): the Mac's answers come back here.
    var dictatedBreaks = DictatedBreakLink() {
        didSet { dictatedBreaks.listen { [weak self] in self?.dictatedBreakReceived($0) } }
    }
    private var pendingReturnTimer: DispatchWorkItem?
    private var scheduledReturnAt: Double?
    /// A dictated line break's ⇧Return is going out: it is typing, not a move of the Mac's caret.
    private var sendingTyped = false
    /// A trim of what was typed waits for the next turn of the main queue (`typed`).
    private var trimQueued = false
    /// Autocorrect and Suggestions (SystemSuggestions, off unless turned on): what the keyboard is asked for now, this turn's
    /// edits, which go as one at its end (`turnQueued`), and what iOS is told stands before what was typed (SentenceLead).
    private(set) var keyTraits = SystemSuggestions.Traits.bare
    private var turn = SystemSuggestions.Turn()
    private var turnQueued = false
    private var lead = SentenceLead()
    /// The composition in progress, drawn over the picture: the Mac has none of it until it is chosen.
    private lazy var compositionLabel: UILabel = {
        let label = PaddedLabel()
        label.font = .preferredFont(forTextStyle: .title3)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = .label
        label.backgroundColor = .secondarySystemBackground.withAlphaComponent(0.92)
        label.layer.cornerRadius = 8
        label.layer.masksToBounds = true
        label.isHidden = true
        label.isUserInteractionEnabled = false
        addSubview(label)
        return label
    }()
    weak var inputDelegate: UITextInputDelegate?
    lazy var tokenizer: UITextInputTokenizer = UITextInputStringTokenizer(textInput: self)
    var markedTextStyle: [NSAttributedString.Key: Any]?

    /// Writes this device's own pointer and what drew it (`StreamClient.setOwnPointer`: a fraction of
    /// the video frame, nil for none). Only ever alongside what is sent anyway; it never sends
    /// anything itself. Everything here hands this device the pointer, and none of it shows an arrow
    /// by default (docs/pointer-visibility-plan.md, "What the device draws"): a finger is its own
    /// feedback and has just moved the Mac's cursor out from under it; the iPad's own trackpad or
    /// mouse has iPadOS's pointer; typing and keys stand in for the Mac hiding its cursor while you
    /// type. The Pencil's position is kept, from `.pencil`, and drawn only with Q2's flip
    /// (`PointerPresence.pencilShowsPointer`), in any layout, as a Pencil here is a mouse.
    var writeOwnPointer: (CGPoint?, PointerPresence.Origin) -> Void = { _, _ in }
    private func setOwnPointer(_ p: CGPoint?, _ origin: PointerPresence.Origin) {
        mouseShown = origin == .mouse && p != nil
        writeOwnPointer(p, origin)
    }
    /// Use the Mac's Pointer (MousePointer, issue #424): the sprite stands in for iPadOS's pointer now, which is hidden over
    /// the picture exactly as long (`pointerInteraction(_:regionFor:defaultRegion:)`). Whatever else takes the sprite away
    /// (typing, a finger, the picture's edge) brings iPadOS's back, so there is always one.
    private var mouseShown = false { didSet { if mouseShown != oldValue { pointerInteraction.invalidate() } } }
    private lazy var pointerInteraction = UIPointerInteraction(delegate: self)
    /// A button of the iPad's mouse or trackpad is down: a hover's end then is no leaving.
    private var mouseIsDown = false
    /// The Mac's picture can be seen: something streams, and no locked Mac's cover lies over it (MousePointer.standsIn). As
    /// that ends under a resting mouse, iPadOS's pointer comes back at once; Sill's again with the next move.
    var pictureSeen: (streaming: Bool, covered: Bool) = (true, false) {
        didSet { if mouseShown, !pictureSeen.streaming || pictureSeen.covered { setOwnPointer(nil, .none) } }
    }

    /// Pan translation already turned into scroll, so each callback sends only the new delta.
    private var lastPanTranslation: CGPoint = .zero
    /// The iPad's trackpad's or a wheel's scroll in progress: where the pointer was as it began, where all
    /// of it goes, and its readings added up (PointerScroll).
    private var pointerScroll = PointerScroll()
    /// True between the `.scrollGesture(.began)` this view sent and its `.ended`, so an end is
    /// never sent for a pan that could not begin (no video yet).
    private var scrollGestureOpen = false
    /// The scroll in progress has had a change since it began. A finger's pan that UIKit lets begin only as the
    /// finger lifts (full screen's swipe in held it while it judged a touch at the left edge with the controls
    /// hidden, and the lift said it was not one: EdgeRecognizers.releasedAtLift) begins and ends with no change
    /// between, and its end then sends the travel first, so none is lost. Every other pan is as before.
    private var scrollChanged = false
    /// -1 while Reverse Scrolling turns the scroll in progress around (a finger's drag; a connected
    /// trackpad's or wheel's never), else 1 (`ScrollDirection`): read as each scroll begins, so its
    /// deltas and the coast after its lift keep the direction it began with.
    private var scrollFactor = 1.0
    /// The coast after a flick.
    private let momentum = ScrollMomentum()
    /// True once the hover in progress has shown itself to be a Pencil. Sticky for the session so a
    /// Pencil reading zero for a moment at the bottom of its range does not flicker the pointer.
    private var hoverIsPencil = false
    /// Whether the session's Mac repeats a key held down (`StreamClient.hostKeyRepeat`, the window list's
    /// `keyRepeat`): a hardware keyboard's characters go to it as keys only then (KeyTyping), as a Mac that
    /// repeats none would type each once. Asked as each key goes down.
    var macRepeatsKeys: () -> Bool = { false }
    /// Whether the session's Mac has the ISO keyboards' two extra keys (ISOKeys.macHasThem, its window list's
    /// `keyRepeat` 2 or more): ⌥ with one of them goes to it as a key only then, and to a Mac before them
    /// through iPadOS's text system (ForwardedKeys.isoTyped). Asked as each key goes down.
    var macHasISOKeys: () -> Bool = { false }
    /// Whether the session's Mac has a JIS keyboard's Kana and Eisu (LanguageKeys.macHasThem, its window list's
    /// `keyRepeat` 3 or more, #480): they go to it as keys only then, while it types the characters
    /// (ForwardedKeys.goesAsKey). Asked as each key goes down.
    var macHasLanguageKeys: () -> Bool = { false }
    /// What the session's Mac says of its input source (`StreamClient.macSwitching`, issue #482): whether it takes a
    /// switch, and whether its own Caps Lock makes one. Asked as Caps Lock goes down and as the keyboard changes.
    var macSwitching: () -> HardwareKeyMap.Mac = { HardwareKeyMap.Mac() }
    /// A three- or four-finger gesture this view decided, for the Mac (`StreamClient.sendGesture`,
    /// which checks this device's switch and the Mac's `gestures`, and shows the Desktop first while
    /// a window streams). True when it went.
    var sendGesture: (TrackpadGestures.Gesture, Int) -> Bool = { _, _ in false }
    /// Every direct touch, for three-finger strokes: from the moment three fingers are down, nothing
    /// of the stroke reaches the Mac but its gesture (`strokes.silent`, each finger handler's first
    /// line).
    private let strokes = StrokeObserver()
    /// The Pencil as a pen (docs/pencil-pressure-plan.md §5.2): the client's side of it, and this
    /// view's stroke and hover (PenStrokes), which say what goes to the Mac as kind 45.
    var pen = PenLink()
    /// Native Touch (NativeTouchStroke): the fingers as fingers, for the Mac's touchscreen.
    var native = NativeTouchLink()
    private var nativeStroke = NativeTouchStroke()
    /// The fingers of the stroke under way, and whether it goes as fingers: settled as its first lands, and kept until the
    /// next stroke's first, so the recognizers' own ends (a tap, a pan) of a stroke that was fingers say nothing.
    private var strokeTouches: Set<Int> = []
    private var strokeIsNative = false
    /// While a finger is down: they go again, still or not (NativeTouch.repeats), so a Mac that hears nothing lifts them.
    private var nativeRepeat: Timer?
    #if DEBUG
    /// The touch under way, for its line (`noteTouch`).
    private var touchNote: (why: String?, at: (x: Double, y: Double)?, began: TimeInterval, lifted: Bool)?
    #endif
    private var penStrokes = PenStrokes()
    /// Smooth Pencil Lines' filter for the stroke under way (PenSmoothing), nil while it is off or between
    /// strokes.
    private var penSmoothing: PenSmoothing?
    /// A finger stroke that says nothing because the Pencil's tip is, or just was, on the glass: a
    /// resting palm must not click, right-click, scroll or make a gesture (each finger handler).
    private var palm: Bool { pen.fingersSilent(strokes.strokeBeganAt) }
    /// The finger pan, for where a scroll that a stroke's silence closes ends.
    private weak var scrollPan: UIPanGestureRecognizer?
    /// Whether this session's Mac takes a two-finger pinch and turn (`StreamClient.hostPinch`, the window
    /// list's `pinch`): Pinch's Zoom on ‹Mac› sends them only to a Mac that does (PinchRouting); on any other
    /// the picture zooms as before. Asked as each stroke begins and as a trackpad's pinch begins.
    var macTakesPinch: () -> Bool = { false }
    /// A trackpad connected to an iPad pinching and turning over the picture (iPadOS's transform events, at its
    /// pointer): the Mac's pinch and turn under Zoom on ‹Mac› (`handlePointerPinch`, `handlePointerRotation`).
    /// They take no touch at all (`gestureRecognizer(_:shouldReceive:)`), so a click of that trackpad and the
    /// Apple Pencil are never held back or cancelled by them. Fingers have no recognizer of their own for a
    /// pinch: the stroke rule decides them (StreamZoom.Stroke, `zoomTouch`).
    private weak var pointerPinch: UIPinchGestureRecognizer?
    private weak var pointerRotation: UIRotationGestureRecognizer?
    /// The Mac's pinch and turn this view has open, and where (a frame fraction): from a stroke of fingers
    /// (`stroke`, at the place the stroke rule gives) or a connected trackpad (`pointer`, where its pointer was
    /// as it began). Each gesture's began went out, its ended not yet.
    private var macPinch = MacPinchSent()
    /// The trackpad's pinch scale and turn at the last event sent, so each event carries only its own change.
    private var pointerPinchLast: CGFloat = 1
    private var pointerRotationLast: CGFloat = 0
    /// The iPad's trackpad (two fingers) or a Magic Mouse, and a mouse's wheel: scroll events over the
    /// picture, which carry no touch (`handleTrackpadScroll`, `handleWheel`).
    private weak var trackpadScroll: UIPanGestureRecognizer?
    private weak var wheelScroll: UIPanGestureRecognizer?
    /// The Pencil's hover and the iPad's pointer, which the pointer's scrolls recognize alongside.
    private weak var hover: UIHoverGestureRecognizer?
    /// The picture's zoom (StreamZoom, issue #65), whoever keeps it: the stream screen's, through these
    /// (InputOverlay), or this view alone (the touch rig). Read for every touch; written while two
    /// fingers pinch or move the picture.
    var readZoom: (() -> StreamZoom)?
    var writeZoom: ((StreamZoom) -> Void)?
    private var ownZoom = StreamZoom()
    var zoom: StreamZoom {
        get { readZoom?() ?? ownZoom }
        set { if let writeZoom { writeZoom(newValue) } else { ownZoom = newValue } }
    }
    /// Who the stroke on the picture belongs to, the Mac or the picture (StreamZoom.Stroke), from every
    /// direct touch the stroke observer sees.
    private var zoomStroke = StreamZoom.Stroke()
    /// The finger pan opened the Mac's scroll (its stroke was the Mac's when it began): its steps and its
    /// end go out. A pan whose stroke the picture took sends nothing at all.
    private var fingerScroll = false
    /// A finger held on the picture: with Hold, Then Drag on (the default), a right click at its lift or a
    /// left drag once it moves; off, a right click at once (TouchHold).
    private var hold = TouchHold()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        isMultipleTouchEnabled = true

        // Every finger recognizer is direct-touch only. Two reasons: a Pencil drag must never also
        // scroll, and a recognizer that does not track a touch does not cancel it, so Pencil touches
        // reach touchesBegan/Moved/Ended below intact.
        let directOnly = [NSNumber(value: UITouch.TouchType.direct.rawValue)]

        // One tap recognizer, no double-tap recognizer, and deliberately no `require(toFail:)`.
        // Requiring a double tap to fail first delays *every* click by UIKit's double-tap window
        // (~0.35 s), which is the worst thing you can do to the primary interaction of a remote
        // desktop. Instead each tap sends its own down/up immediately; two quick taps therefore
        // arrive as two quick down/up pairs and the host's own click timing turns them into a
        // double-click, exactly as it would for a real mouse.
        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
        tap.numberOfTapsRequired = 1
        tap.allowedTouchTypes = directOnly
        addGestureRecognizer(tap)

        let longPress = UILongPressGestureRecognizer(target: self, action: #selector(handleLongPress))
        longPress.minimumPressDuration = TouchHold.press
        longPress.allowedTouchTypes = directOnly
        addGestureRecognizer(longPress)

        // One or two fingers scroll; the Mac gets the content delta, not a drag.
        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan))
        pan.minimumNumberOfTouches = 1
        pan.maximumNumberOfTouches = 2
        pan.allowedTouchTypes = directOnly
        pan.delegate = self
        addGestureRecognizer(pan)

        // Pencil hover on the iPads that support it, and the trackpad/mouse pointer everywhere.
        let hover = UIHoverGestureRecognizer(target: self, action: #selector(handleHover))
        addGestureRecognizer(hover)
        self.hover = hover

        // The iPad's own trackpad and mouse scroll with scroll events, not touches, which only a pan
        // that allows them gets (#68): one for a trackpad's two fingers (continuous: a gesture with a
        // lift, then Sill's own coast, as a finger's), one for a wheel (discrete: plain deltas). Scroll
        // events only: no touch, so a click or a drag with the trackpad stays the pointer's
        // (`touchesBegan`), and a finger stays the finger pan's.
        let pointerOnly = [NSNumber(value: UITouch.TouchType.indirectPointer.rawValue)]
        for (mask, action) in [(UIScrollTypeMask.continuous, #selector(handleTrackpadScroll)),
                               (UIScrollTypeMask.discrete, #selector(handleWheel))] {
            let scroll = UIPanGestureRecognizer(target: self, action: action)
            scroll.allowedScrollTypesMask = mask
            scroll.maximumNumberOfTouches = 0
            scroll.allowedTouchTypes = pointerOnly
            scroll.delegate = self
            addGestureRecognizer(scroll)
            if mask == .continuous { trackpadScroll = scroll } else { wheelScroll = scroll }
        }

        // A trackpad connected to an iPad pinching or turning over the picture: the Mac's own pinch and turn,
        // at the pointer, under Pinch's Zoom on ‹Mac› (PinchRouting; Rotate on ‹Mac› for the turn), and nothing
        // otherwise, as before. iPadOS hands them over as transform events, which only a recognizer allowing
        // `.indirectPointer` gets; neither takes a touch (`gestureRecognizer(_:shouldReceive:)`), nor would
        // cancel or delay one it saw, so a click of that trackpad stays the pointer's (`touchesBegan`) and the
        // Pencil's touches reach this view whole, as "every finger recognizer is direct-touch only" keeps them.
        let pointerPinch = UIPinchGestureRecognizer(target: self, action: #selector(handlePointerPinch))
        let pointerRotation = UIRotationGestureRecognizer(target: self, action: #selector(handlePointerRotation))
        for recognizer in [pointerPinch, pointerRotation] as [UIGestureRecognizer] {
            recognizer.allowedTouchTypes = pointerOnly
            recognizer.cancelsTouchesInView = false
            recognizer.delaysTouchesBegan = false
            recognizer.delaysTouchesEnded = false
            recognizer.delegate = self
            addGestureRecognizer(recognizer)
        }
        self.pointerPinch = pointerPinch
        self.pointerRotation = pointerRotation

        // Three fingers or more: a gesture for the Mac, never a click, a right click or a scroll
        // (StrokeObserver, TrackpadGestures). It only watches: it takes no touch from the
        // recognizers above and delays none. Two fingers that pinch, and any two on a zoomed picture,
        // are the picture's (StreamZoom.Stroke, from the same touches): no recognizer of their own, so
        // nothing of theirs can begin, end or scroll the Mac behind the rule's back. Under Pinch's Zoom on
        // ‹Mac› the same rule makes them the Mac's own pinch, and its turn with Rotate on ‹Mac› (`zoomTouch`).
        scrollPan = pan
        strokes.onSilenced = { [weak self] in self?.strokeSilenced() }
        strokes.onGesture = { [weak self] gesture, fingers in
            guard let self else { return }
            guard !self.palm, !self.strokeIsNative else { self.noteNoFinger(); return }     // as fingers, the Mac's own gesture
            _ = self.sendGesture(gesture, fingers)
        }
        strokes.onTouch = { [weak self] touch in self?.zoomTouch(touch) }
        addGestureRecognizer(strokes)

        // The picture can have iPadOS's focus (PictureFocus), with no ring drawn round it.
        focusEffect = nil

        // iPadOS shows no input source switch while the hardware keyboard's hold draws nothing: the
        // composition label says it instead, for a moment.
        NotificationCenter.default.addObserver(self, selector: #selector(inputModeChanged),
                                               name: UITextInputMode.currentInputModeDidChangeNotification, object: nil)

        // Scribble writes into any editable text input, which this view is since #138, so without this
        // the Pencil's strokes over the picture, which are the Mac's clicks and drags, could become
        // handwriting typed on the Mac. It never starts here (`scribbleInteraction(_:shouldBeginAt:)`).
        addInteraction(UIScribbleInteraction(delegate: self))
        addInteraction(pointerInteraction)
        #if DEBUG
        // `-SillKeyboardTraits system` (ContentView's contract; keys-flash, 2026-12-21): the keyboard a plain text field
        // gets (corrections, predictions, capitals), to tell on a device whether Sill's keyboard without them is what
        // brings the letters over the picture. A test of one run: what it corrects goes to the Mac.
        if UserDefaults.standard.string(forKey: "SillKeyboardTraits") == "system" {
            autocorrectionType = .default
            autocapitalizationType = .sentences
            spellCheckingType = .default
            inlinePredictionType = .default
            smartQuotesType = .default
            smartDashesType = .default
            print("keyboard: -SillKeyboardTraits system: a text field's keyboard (corrections, predictions, capitals)")
        }
        #endif
    }

    required init?(coder: NSCoder) { fatalError() }

    /// Not an element for VoiceOver, as it was not before it became a text input (#138): to an assistive
    /// technology a text input reads as an unlabeled text field ("is editing") over the whole picture,
    /// the stream screen's first element (the simulator's accessibility tree, 2026-10-20). What an input
    /// method composes shows in a label of its own, an element while it shows.
    override var isAccessibilityElement: Bool {
        get { false }
        set {}
    }

    /// A composition on show keeps to the top middle of the picture when this view changes size.
    override func layoutSubviews() {
        super.layoutSubviews()
        if composition.isComposing { layoutCompositionLabel() }
    }

    /// How far the picture's pane is moved up so a text field shows over the keyboard (TextFieldInView); nil upright, where
    /// it never is. This view's first rows lie over the bar then, unseen: a touch there is not this view's
    /// (TextFieldLift.takesTouch), so the bar's buttons answer it.
    var movedPane: TextFieldLift.Moved?
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        if let movedPane, !movedPane.takesTouch(at: point.y) { return false }
        return super.point(inside: point, with: event)
    }

    // MARK: - Coordinates

    /// Where the layer actually draws the video inside this view (PictureFit: one for one where the picture is this
    /// pane's own pixels less a hairline, as the stream view's frame is then).
    private var videoRect: CGRect { HEVCDisplayView.videoRect(in: bounds, videoSize: videoSize, screenScale: screenScale) }

    /// This view's screen's pixels a point.
    private var screenScale: CGFloat? { window?.screen.scale ?? traitCollection.displayScale }

    /// A point in this view as a fraction of the video frame. Points in the letterbox are clamped to
    /// the video's edge when `clamped` (moves and drags should keep working past the edge) and
    /// rejected otherwise (a tap on the black bars is not a click on the Mac).
    private func normalized(_ point: CGPoint, clamped: Bool) -> (x: Double, y: Double)? {
        let rect = videoRect
        guard rect.width > 0, rect.height > 0 else { return nil }
        let u = zoom.unzoomedPoint(point, in: bounds.size)
        let x = (u.x - rect.minX) / rect.width
        let y = (u.y - rect.minY) / rect.height
        if x < 0 || x > 1 || y < 0 || y > 1 {
            guard clamped else { return nil }
            return (Double(min(max(x, 0), 1)), Double(min(max(y, 0), 1)))
        }
        return (Double(x), Double(y))
    }

    /// Sends `action` at `point` and returns the frame fraction it went out at, or nil when the point
    /// was rejected (the letterbox, or no video yet) and nothing was sent.
    @discardableResult
    private func sendPointer(_ action: PointerAction, at point: CGPoint, clamped: Bool) -> CGPoint? {
        guard let p = normalized(point, clamped: clamped) else { return nil }
        send(.pointer(action, x: p.x, y: p.y))
        return CGPoint(x: p.x, y: p.y)
    }

    // MARK: - Finger gestures

    /// A tap, a hold or a scroll that is none, for a Debug build's console; one Native Touch has went as fingers.
    private func noteNoFinger() {
        if !strokeIsNative { UnsentInput.note(.notAFinger) }
    }

    /// Single tap: put the pointer there first, then click. The move matters — the Mac's cursor is
    /// wherever the last event left it, and hover state (menus, tooltips) follows it.
    @objc private func handleTap(_ gesture: UITapGestureRecognizer) {
        guard !strokes.silent, !palm, !strokeIsNative else { noteNoFinger(); return }
        tap(at: gesture.location(in: self))
    }

    /// A finger's tap at `point`, in this view: the pointer goes there, then clicks. What is being
    /// composed goes to the Mac between the two, and what was typed is forgotten (`forgetTyped`), only
    /// once the tap is one: a tap on the letterbox, or before the first frame, sends nothing and keeps the
    /// composition on the device, as `touchesBegan` does.
    private func tap(at point: CGPoint) {
        setOwnPointer(nil, .none)
        guard sendPointer(.move, at: point, clamped: false) != nil else { UnsentInput.note(.offPicture); return }
        forgetTyped()
        sendPointer(.leftDown, at: point, clamped: false)
        sendPointer(.leftUp, at: point, clamped: false)
    }

    /// Long press: the right button, since there is no second finger to spare for it. With this device's
    /// Hold, Then Drag on (the default since Noah's 2026-11-20; TouchHold, read as each hold begins), at the
    /// lift if it lifts where it was pressed, and moved on, a drag with the left button instead; off, at
    /// once, as before #178. The pointer goes there as the hold begins; what is composed goes, and what was
    /// typed is forgotten, only past the letterbox's guard, as for a tap.
    @objc private func handleLongPress(_ gesture: UILongPressGestureRecognizer) {
        let point = gesture.location(in: self)
        switch gesture.state {
        case .began:
            // A palm's hold says nothing; one begun ends as it began.
            guard !strokes.silent, !palm, !strokeIsNative else { noteNoFinger(); return }
            setOwnPointer(nil, .none)
            guard sendPointer(.move, at: point, clamped: false) != nil else { UnsentInput.note(.offPicture); return }
            forgetTyped()
            sendHeld(hold.began(at: point, drags: StreamClient.holdThenDragOn))
        case .changed: sendHeld(hold.moved(to: point))
        case .ended: sendHeld(hold.ended(at: point))
        case .cancelled, .failed: sendHeld(hold.cancelled())
        default: break
        }
    }

    private func sendHeld(_ held: [TouchHold.Send]) {
        for s in held {
            switch s {
            case .leftDown(let p): sendPointer(.leftDown, at: p, clamped: true)
            case .move(let p): sendPointer(.move, at: p, clamped: true)
            case .leftUp(let p): sendPointer(.leftUp, at: p, clamped: true)
            case .rightClick(let p):
                sendPointer(.rightDown, at: p, clamped: false)
                sendPointer(.rightUp, at: p, clamped: false)
            }
        }
    }

    /// Finger pan: scrolling, not dragging, shaped like a Mac trackpad gesture so the Mac
    /// rubber-bands at the edges and coasts after a flick:
    /// `.began` → one `.scroll` per callback → `.ended`, then maybe momentum (`startMomentum`).
    /// Deltas are fractions of the video rect, natural sign (finger down = content down =
    /// positive dy), turned around while this device's Reverse Scrolling is on (`ScrollDirection`).
    ///
    /// Only a stroke that is the Mac's when the pan begins scrolls it: two fingers that pinch, and any
    /// two on a zoomed picture, are the picture's (StreamZoom.Stroke), and their pan sends nothing,
    /// to its end, even after one of them lifts.
    @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
        guard !strokes.silent, !strokeIsNative else { noteNoFinger(); return }
        // The Pencil landed during this scroll, or the scroll is a palm's: it ends here, with no
        // coast, as a stroke that goes silent ends one.
        if palm { UnsentInput.note(.notAFinger); strokeSilenced(); return }
        if gesture.state == .began {
            zoomStroke.panBegan()
            sendMacSteps()
            fingerScroll = zoomStroke.scrollsMac
        } else if gesture.state == .ended, !fingerScroll, !scrollGestureOpen, EdgeRecognizers.releasedAtLift(in: window) {
            // UIKit let the pan go only at the lift (full screen's swipe in held it there,
            // EdgeRecognizers.releasedAtLift) and ended it without a begin: it begins here, so its end carries the
            // travel (`scrollChanged`).
            zoomStroke.panBegan()
            sendMacSteps()
            fingerScroll = zoomStroke.scrollsMac
            if fingerScroll {
                scroll(.began, at: gesture.location(in: self), translation: .zero, velocity: .zero, from: .finger)
                carryHeldTravel(gesture)
            }
        }
        guard fingerScroll else { return }
        if gesture.state == .ended || gesture.state == .cancelled { fingerScroll = false }
        scroll(gesture, .finger)
        if gesture.state == .began { carryHeldTravel(gesture) }
    }

    /// A finger's pan full screen's swipe in held while it judged a stroke at the left edge, the controls hidden
    /// (EdgeRecognizers.heldLanding): UIKit begins it only as the swipe in lets the stroke go and counts its
    /// translation from there, where on its own it counts from 10 pt past the landing
    /// (EdgeRecognizers.panHysteresis). The next delta carries the difference, so the Mac scrolls what the same
    /// stroke scrolls anywhere else. A pan that began on its own, as the swipe in let go, needs nothing: its
    /// translation's origin is already there.
    private func carryHeldTravel(_ gesture: UIPanGestureRecognizer) {
        guard gesture.numberOfTouches <= 1, let window, let held = EdgeRecognizers.heldLanding(in: window) else { return }
        let landing = convert(held, from: window)
        let location = gesture.location(in: self)
        let t = gesture.translation(in: self)
        let d = CGPoint(x: location.x - landing.x, y: location.y - landing.y)
        let length = hypot(d.x, d.y)
        let h = EdgeRecognizers.panHysteresis
        guard length > h else { return }
        let own = CGPoint(x: landing.x + d.x / length * h, y: landing.y + d.y / length * h)
        let now = CGPoint(x: location.x - t.x, y: location.y - t.y)
        lastPanTranslation = CGPoint(x: own.x - now.x, y: own.y - now.y)
    }

    /// Every direct touch on the picture, from the stroke observer: who the stroke belongs to, and while
    /// it is the picture's, its pinch, in this view's points (StreamZoom.Stroke). Before there is a
    /// picture the stroke is judged as ever but nothing zooms. Under Pinch's Zoom on ‹Mac›, for a Mac that
    /// takes it (PinchRouting, read as the stroke's first finger lands), a pinch is the Mac's instead, by
    /// the same rule: its steps go out as the Mac's pinch and turn (`sendMacSteps`), and nothing zooms.
    private func zoomTouch(_ touch: StrokeObserver.Touch) {
        #if DEBUG
        defer { noteTouch(touch) }
        #endif
        if nativeTouch(touch) { return }
        var z = zoom
        var changed = false
        switch touch {
        case .down(let id, let point):
            zoomStroke.down(id, at: point, zoom: z, target: fingerTarget())
        case .moved(let moves):
            if videoRect.isEmpty {
                var scratch = z
                zoomStroke.moved(moves, zoom: &scratch, in: bounds.size)
            } else {
                changed = zoomStroke.moved(moves, zoom: &z, in: bounds.size)
            }
        case .up(let id), .cancelled(let id):
            changed = zoomStroke.up(id, zoom: &z)
        }
        if changed { zoom = z }
        sendMacSteps()
    }

    /// Native Touch: a finger as a finger, whatever it does (NativeTouchStroke). False for a stroke that is Direct Touch's,
    /// which goes on as ever; asked once, as the stroke's first finger lands. A palm beside the Pencil's tip is no finger.
    private func nativeTouch(_ touch: StrokeObserver.Touch) -> Bool {
        switch touch {
        case .down(let id, _):
            if strokeTouches.isEmpty { strokeIsNative = native.begins() && !palm }
            strokeTouches.insert(id)
        case .moved: break
        case .up(let id), .cancelled(let id): strokeTouches.remove(id)
        }
        guard strokeIsNative else { return false }
        let first = nativeStroke.isEmpty
        switch touch {
        case .down(let id, let point):
            if let fingers = nativeStroke.landed(id, at: normalized(point, clamped: false)) {
                if first { setOwnPointer(nil, .none); forgetTyped() }
                native.send(fingers, false)
            } else {
                UnsentInput.note(normalized(point, clamped: false) == nil ? .offPicture : .tooManyFingers)
            }
        case .moved(let moves):
            if let fingers = nativeStroke.moved(moves.compactMapValues { normalized($0, clamped: true) }) { native.send(fingers, true) }
        case .up(let id): if let fingers = nativeStroke.left(id, cancelled: false) { native.send(fingers, false) }
        case .cancelled(let id): if let fingers = nativeStroke.left(id, cancelled: true) { native.send(fingers, false) }
        }
        if nativeStroke.isEmpty {
            nativeRepeat?.invalidate()
            nativeRepeat = nil
        } else if nativeRepeat == nil {
            nativeRepeat = Timer.scheduledTimer(withTimeInterval: NativeTouch.repeats, repeats: true) { [weak self] timer in
                guard let self else { timer.invalidate(); return }
                self.native.send(self.nativeStroke.fingers, true)
            }
        }
        return true
    }

    #if DEBUG
    /// One line for each touch on the picture, once its last finger has left (NativeTouchStroke.line). A palm beside the
    /// Pencil says so. After `nativeTouch`, which has settled whether the stroke is one of Native Touch.
    private func noteTouch(_ touch: StrokeObserver.Touch) {
        switch touch {
        case .down(_, let point):
            guard strokeTouches.count == 1 else { return }
            let why = strokeIsNative ? nil : native.whyNot() ?? "the Pencil's tip is on the glass"
            touchNote = (why, normalized(point, clamped: false), ProcessInfo.processInfo.systemUptime, false)
        case .moved: return
        case .up: touchNote?.lifted = true
        case .cancelled: break
        }
        guard strokeTouches.isEmpty, let n = touchNote else { return }
        touchNote = nil
        print(NativeTouchStroke.line(whyNot: n.why, at: n.at, cancelled: !n.lifted, seconds: ProcessInfo.processInfo.systemUptime - n.began,
                                     keyboard: KeyboardFrameMonitor.shared.frame != nil, top: Double(convert(CGPoint.zero, to: nil).y)))
    }
    #endif

    /// What a stroke's pinch is for, as its first finger lands: the picture's zoom, or under Zoom on ‹Mac› for a
    /// Mac that takes it, the Mac's own pinch, and its turn with Rotate on ‹Mac› (PinchRouting).
    private func fingerTarget() -> StreamZoom.Stroke.Target {
        let zoomOnMac = PinchRouting.zoomOnMacStored, takes = macTakesPinch()
        guard PinchRouting.owner(.fingers, zoomOnMac: zoomOnMac, macTakesPinch: takes) == .mac else { return .picture }
        return .mac(turns: PinchRouting.turns(.fingers, zoomOnMac: zoomOnMac, rotate: PinchRouting.rotateStored, macTakesPinch: takes))
    }

    /// The Mac's pinch and turn from the stroke's last step (StreamZoom.Stroke.macSteps), at the stroke's place:
    /// the point where the fingers landed, as a frame fraction fixed as the first gesture opens. Before there is
    /// a picture nothing goes, and an end goes only for a gesture whose began did.
    private func sendMacSteps() {
        for step in zoomStroke.macSteps {
            switch step {
            case .magnify(let phase, let amount): sendMac(.magnify, phase, amount, from: .stroke)
            case .rotate(let phase, let degrees): sendMac(.rotate, phase, degrees, from: .stroke)
            }
        }
    }

    /// One event of the Mac's pinch or turn, from a stroke of fingers or a connected trackpad, through
    /// `macPinch` (MacPinchSent.event): a began only with a place on the picture (the stroke's, or the pointer's
    /// `point`), a change or an end only while its began is out, every event of one gesture at its began's place.
    /// The first to begin stops a coasting flick and hands this device the pointer, as a scroll does.
    private func sendMac(_ kind: MacPinchSent.Kind, _ phase: StreamZoom.Stroke.MacStep.Phase, _ value: Double,
                         from source: MacPinchSent.Source, at point: CGPoint? = nil) {
        // Only to a Mac that takes the pinch (the window list's `pinch`): one that stopped taking it (another
        // session) is sent nothing more of what was open.
        guard macTakesPinch() else { UnsentInput.note(.noPinch); macPinch.forget(); return }
        let wasOpen = macPinch.isOpen
        guard let event = macPinch.event(kind, phase, value, from: source, at: { [self] in
            (point ?? zoomStroke.macAt).flatMap { normalized($0, clamped: true) }
        }) else { UnsentInput.note(.noPinch); return }
        if phase == .began, !wasOpen {
            momentum.stop()
            if source == .stroke || !mouseShown { setOwnPointer(nil, .none) }
        }
        send(event)
    }

    /// The iPad's trackpad (two fingers) or a Magic Mouse over the picture: the finger pan's path, at
    /// the pointer, with its lift's coast. iPadOS hands a pan no momentum of its own (a scroll view
    /// decelerates by itself; in the simulator, scroll events marked as momentum after a scroll's end
    /// never reached a pan), so the coast is Sill's alone, as a finger's.
    @objc private func handleTrackpadScroll(_ gesture: UIPanGestureRecognizer) { scroll(gesture, .trackpad) }

    /// A mouse's wheel over the picture: plain deltas at the pointer, no gesture around them and no
    /// coast, which the Mac posts as a wheel's.
    @objc private func handleWheel(_ gesture: UIPanGestureRecognizer) { scroll(gesture, .wheel) }

    /// Where a scroll on the picture comes from: a finger, the iPad's trackpad, or a wheel.
    enum ScrollSource: String {
        case finger, trackpad, wheel
        /// A gesture with phases around its deltas (the Mac rubber-bands and springs back), and a
        /// lift that coasts: a finger and a trackpad. A wheel's deltas are plain.
        var phased: Bool { self != .wheel }
        /// The same source for Reverse Scrolling's rule, which turns only a finger's around: a
        /// trackpad's and a wheel's scroll events come already turned the way iPadOS's own Natural
        /// Scrolling says.
        var direction: ScrollDirection.Source {
            switch self {
            case .finger: return .finger
            case .trackpad: return .trackpad
            case .wheel: return .wheel
            }
        }
    }

    private func scroll(_ gesture: UIPanGestureRecognizer, _ source: ScrollSource) {
        let velocity = gesture.state == .ended ? gesture.velocity(in: self) : .zero
        guard source != .finger else {
            scroll(gesture.state, at: gesture.location(in: self), translation: gesture.translation(in: self),
                   velocity: velocity, from: source)
            return
        }
        // The iPad's trackpad or a wheel: no finger moves, and the pan's location runs on with its
        // translation while the pointer stays put, so the whole scroll goes where the pointer was as it
        // began; each reading is taken and the translation zeroed, so it is what moved since the last
        // one however UIKit counts (PointerScroll, #130).
        let reading = gesture.translation(in: self)
        gesture.setTranslation(.zero, in: self)
        if gesture.state == .began {
            pointerScroll.began(at: gesture.location(in: self), reading: reading)
        } else {
            pointerScroll.moved(reading)
        }
        #if DEBUG
        if gesture.state == .ended || gesture.state == .cancelled {
            // One line a scroll (a trackpad's gesture, a wheel's notches): how far, where, and how far UIKit's
            // own location for the pan had run from there, for a device to show what the simulator did.
            let own = gesture.location(in: self), at = pointerScroll.at, total = pointerScroll.total
            print(String(format: "scroll: %@ %@ by %.1f,%.1f pt at %.1f,%.1f; the pan's own location ended %.1f,%.1f pt from it",
                         source.rawValue, gesture.state == .ended ? "ended" : "cancelled", total.x, total.y,
                         at.x, at.y, own.x - at.x, own.y - at.y))
        }
        #endif
        scroll(gesture.state, at: pointerScroll.at, translation: pointerScroll.total, velocity: velocity, from: source)
    }

    /// Every scroll on the picture, finger, trackpad or wheel: `state`, where it is (the finger, or the
    /// pointer), its translation since it began and, at its end, its velocity (points per second).
    func scroll(_ state: UIGestureRecognizer.State, at location: CGPoint, translation: CGPoint,
                velocity: CGPoint, from source: ScrollSource) {
        switch state {
        case .began:
            if source == .finger || !mouseShown { setOwnPointer(nil, .none) }
            lastPanTranslation = .zero
            scrollChanged = false
            // A new pan while the last flick is still coasting ends the coast first, so the Mac
            // sees momentumEnded before this gesture's began. (touchesBegan has usually done it.)
            momentum.stop()
            scrollFactor = ScrollDirection.factor(source.direction, reversed: StreamClient.reverseScrollOn)
            guard let p = normalized(location, clamped: true) else { UnsentInput.note(.noPicture); return }
            if source.phased {
                send(.scrollGesture(.began, x: p.x, y: p.y, reversed: ScrollDirection.reversedMark(factor: scrollFactor)))
                scrollGestureOpen = true
            }
            // A trackpad's or a wheel's first scroll event begins the pan with its delta already in the
            // translation, and a wheel's single notch has no change after it (measured in the iOS 27
            // simulator: began at 3 pt, ended 0.2 s later at 3 pt): sent here. A finger's pan begins
            // once it has moved, and its first change carries that, as always.
            if source != .finger { scrolled(to: translation, at: location) }
        case .changed:
            scrollChanged = true
            scrolled(to: translation, at: location)
        case .ended, .cancelled:
            // What a trackpad's or a wheel's last event moved, if its change never came; and a finger's whole
            // travel when its pan began only at the lift (`scrollChanged`).
            if source != .finger, state == .ended { scrolled(to: translation, at: location) }
            if source == .finger, state == .ended, !scrollChanged, scrollGestureOpen, EdgeRecognizers.releasedAtLift(in: window) {
                scrolled(to: translation, at: location)
            }
            lastPanTranslation = .zero
            // A wheel never opened a gesture: nothing to close, and no coast.
            guard scrollGestureOpen else { return }
            scrollGestureOpen = false
            let p = normalized(location, clamped: true) ?? (x: 0.5, y: 0.5)
            send(.scrollGesture(.ended, x: p.x, y: p.y))
            // Only a real lift coasts. A cancel means the system took the touch (an alert, a
            // system gesture), and flinging the Mac's content then would be a surprise.
            if state == .ended { startMomentum(velocity: velocity, at: p) }
        default:
            lastPanTranslation = .zero
        }
    }

    /// The scroll from the last translation sent to `translation`, as fractions of the picture, at
    /// `location`: nothing when it has not moved, or before there is a picture.
    private func scrolled(to translation: CGPoint, at location: CGPoint) {
        let rect = videoRect
        guard rect.width > 0, rect.height > 0 else { UnsentInput.note(.noPicture); return }
        let rawDelta = CGPoint(x: translation.x - lastPanTranslation.x, y: translation.y - lastPanTranslation.y)
        let scaled = zoom.unzoomedDelta(rawDelta)
        let dx = scaled.x / rect.width
        let dy = scaled.y / rect.height
        lastPanTranslation = translation
        guard dx != 0 || dy != 0, let p = normalized(location, clamped: true) else { return }
        send(.scroll(x: p.x, y: p.y, dx: Double(dx) * scrollFactor, dy: Double(dy) * scrollFactor))
    }

    // MARK: A connected trackpad's pinch and turn

    /// A trackpad connected to an iPad pinching over the picture: under Zoom on ‹Mac›, for a Mac that takes it
    /// (`gestureRecognizerShouldBegin`), the Mac's own pinch where iPadOS's pointer is as it begins, each event
    /// the scale's change since the last. Its end, or a cancel, ends it.
    @objc private func handlePointerPinch(_ gesture: UIPinchGestureRecognizer) {
        switch gesture.state {
        case .began:
            pointerPinchLast = gesture.scale
            sendMac(.magnify, .began, 0, from: .pointer, at: gesture.location(in: self))
        case .changed:
            let scale = gesture.scale
            guard scale > 0, pointerPinchLast > 0, scale.isFinite else { return }
            let amount = Double(scale / pointerPinchLast - 1)
            pointerPinchLast = scale
            guard amount != 0 else { return }
            sendMac(.magnify, .changed, amount, from: .pointer)
        default:
            sendMac(.magnify, .ended, 0, from: .pointer)
        }
    }

    /// The same trackpad turning, with Rotate on ‹Mac› as well: the Mac's turn, counterclockwise positive as the
    /// Mac shows it (UIKit's rotation grows clockwise on screen).
    @objc private func handlePointerRotation(_ gesture: UIRotationGestureRecognizer) {
        switch gesture.state {
        case .began:
            pointerRotationLast = gesture.rotation
            sendMac(.rotate, .began, 0, from: .pointer, at: gesture.location(in: self))
        case .changed:
            let rotation = gesture.rotation
            guard rotation.isFinite else { return }
            let turn = rotation - pointerRotationLast
            pointerRotationLast = rotation
            guard turn != 0 else { return }
            sendMac(.rotate, .changed, StreamZoom.Stroke.macDegrees(turn), from: .pointer)
        default:
            sendMac(.rotate, .ended, 0, from: .pointer)
        }
    }

    // MARK: Which recognizer may scroll

    /// One scroll at a time: none of the finger pan, the trackpad's and the wheel's begins while
    /// another's gesture is open, so the Mac never gets two gestures' phases interleaved. Nothing else
    /// changes for the finger pan: no other scroll was ever open before these.
    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer === scrollPan || gestureRecognizer === trackpadScroll || gestureRecognizer === wheelScroll {
            if scrollGestureOpen { UnsentInput.note(.scrollOpen) }
            return !scrollGestureOpen
        }
        // A connected trackpad's pinch and turn: the Mac's under Zoom on ‹Mac› (Rotate on ‹Mac› for the turn), for a
        // Mac that takes them, and never while a scroll is open (a trackpad's two fingers scroll or pinch, as on a
        // Mac). Under Zoom Picture they go nowhere, as before (PinchRouting).
        if gestureRecognizer === pointerPinch || gestureRecognizer === pointerRotation {
            let zoomOnMac = PinchRouting.zoomOnMacStored, takes = macTakesPinch()
            let mine = gestureRecognizer === pointerPinch
                ? PinchRouting.owner(.pointer, zoomOnMac: zoomOnMac, macTakesPinch: takes) == .mac
                : PinchRouting.turns(.pointer, zoomOnMac: zoomOnMac, rotate: PinchRouting.rotateStored, macTakesPinch: takes)
            if mine, scrollGestureOpen { UnsentInput.note(.scrollOpen) }
            return mine && !scrollGestureOpen
        }
        return super.gestureRecognizerShouldBegin(gestureRecognizer)
    }

    /// The pointer's scrolls take scroll events only, and a connected trackpad's pinch and turn transform events
    /// only: no touch at all (UIKit asks this for touches, not for those events).
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        !(gestureRecognizer === trackpadScroll || gestureRecognizer === wheelScroll
          || gestureRecognizer === pointerPinch || gestureRecognizer === pointerRotation)
    }

    /// The pointer's scrolls and its hover run together: the pointer rests over the picture while two
    /// fingers scroll.
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        let scrolls = [trackpadScroll, wheelScroll].compactMap { $0 }
        // A connected trackpad's pinch and turn run together, one hand's gesture, with the pointer's hover too.
        let transforms = [pointerPinch, pointerRotation].compactMap { $0 } as [UIGestureRecognizer]
        if transforms.contains(where: { $0 === gestureRecognizer }) {
            return transforms.contains { $0 === other } || other === hover
        }
        if transforms.contains(where: { $0 === other }) { return gestureRecognizer === hover }
        return (scrolls.contains { $0 === gestureRecognizer } && other === hover)
            || (scrolls.contains { $0 === other } && gestureRecognizer === hover)
    }

    /// A stroke just went silent (TrackpadGestures: three fingers down): a scroll it had begun (a first
    /// finger that slid before the others landed) ends here, with no coast; the Mac got deltas of less
    /// than `chordTravel`. Nothing else of the stroke goes out but its gesture, and a picture its first
    /// two fingers had pinched goes back to how the stroke found it (StreamZoom.Stroke).
    private func strokeSilenced() {
        lastPanTranslation = .zero
        fingerScroll = false
        sendHeld(hold.cancelled())
        var z = zoom
        if zoomStroke.silenced(zoom: &z) { zoom = z }
        sendMacSteps()
        guard scrollGestureOpen else { return }
        scrollGestureOpen = false
        let p = scrollPan.flatMap { normalized($0.location(in: self), clamped: true) } ?? (x: 0.5, y: 0.5)
        send(.scrollGesture(.ended, x: p.x, y: p.y))
    }

    /// The coast after a flick, at the point the finger lifted. Steps are converted to fractions
    /// of the video rect exactly as live pan deltas are, so the coast continues at the speed the
    /// content was moving under the finger, and in its direction (`scrollFactor`).
    private func startMomentum(velocity: CGPoint, at p: (x: Double, y: Double)) {
        // Begin and end capture the send closure rather than self, so the end still goes out if
        // this view is torn down mid-coast.
        let send = self.send
        let reversed = ScrollDirection.reversedMark(factor: scrollFactor)
        momentum.start(
            velocity: CGPoint(x: velocity.x * scrollFactor, y: velocity.y * scrollFactor), rate: FrameClock.steps(in: window),
            onBegin: { send(.scrollGesture(.momentumBegan, x: p.x, y: p.y, reversed: reversed)) },
            onStep: { [weak self] step in
                guard let self else { return }
                let rect = self.videoRect
                guard rect.width > 0, rect.height > 0 else { return }
                let scaled = self.zoom.unzoomedDelta(step)
                self.send(.scroll(x: p.x, y: p.y,
                                  dx: Double(scaled.x / rect.width), dy: Double(scaled.y / rect.height)))
            },
            onEnd: { send(.scrollGesture(.momentumEnded, x: p.x, y: p.y)) })
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            momentum.stop(); releaseForwardedKeys(); commitComposition("left its window")
            if penStrokes.gone() { pen.send(PenInput(phase: PenInput.leave)) }   // the Mac's pen is no longer here
        }
        // A session's start, a rotation's other layout, a reconnect's new screen: the proxy takes the
        // keyboard for a hardware keyboard (on the next turn, once this view is settled in the window).
        if window != nil { keyboardProxy?.joined(self) } else { keyboardProxy?.left(self) }
        #if DEBUG
        if window != nil {
            InputScript.overlay = self
            runInputTest()
        } else if InputScript.overlay === self {
            InputScript.overlay = nil
        }
        #endif
    }

    #if DEBUG
    /// A finger landed somewhere in the window (FullRate's watch, which hears of every touch): over the picture, on a view
    /// that is not this one (the touch controller, a sheet, the trackpad in Trackpad mode).
    static func landed(_ touch: UITouch) {
        guard let v = InputScript.overlay, let over = touch.view, over !== v, touch.window === v.window,
              v.bounds.contains(touch.location(in: v)) else { return }
        UnsentInput.note(.covered, by: String(describing: type(of: over)))
    }

    /// `-SillInputScript`'s `tap X,Y` (ContentView): a finger's tap at that fraction of the video
    /// frame, through the tap's own path.
    /// The frame's point is where the picture's zoom shows it, so the tap lands on it whatever the zoom
    /// (a frame point zoomed off the pane is tapped where it would be, which is outside the view).
    func scriptTap(x: Double, y: Double) {
        let rect = videoRect
        guard rect.width > 0, rect.height > 0 else { return }
        tap(at: zoom.zoomedPoint(CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height), in: bounds.size))
    }

    /// `touch X,Y`: a finger's tap at that fraction of the picture's pane on screen, through the tap's
    /// own path, whatever the zoom shows there; returns the fraction of the frame it went out at (nil:
    /// the letterbox, or no picture).
    func scriptTouch(x: Double, y: Double) -> CGPoint? {
        let point = CGPoint(x: x * bounds.width, y: y * bounds.height)
        let at = normalized(point, clamped: false)
        tap(at: point)
        return at.map { CGPoint(x: $0.x, y: $0.y) }
    }

    /// `pinch FACTOR[@X,Y]`: two fingers landing 60 pt apart about that fraction of the pane (its middle
    /// without one), their spacing times FACTOR in eight steps, then lifted, through the stroke rule's
    /// own path (who owns the stroke, the pinch's steps, the settle at the lift) as the stroke observer
    /// feeds it; no pan begins, as none would for fingers moving apart about a still midpoint. Returns
    /// the zoom after.
    func scriptPinch(factor: Double, x: Double, y: Double) -> StreamZoom {
        let c = CGPoint(x: x * bounds.width, y: y * bounds.height)
        let ids = [1_000_000, 1_000_001]   // numbers no observer hands out
        func fingers(_ spacing: Double) -> [CGPoint] {
            [CGPoint(x: c.x - spacing / 2, y: c.y), CGPoint(x: c.x + spacing / 2, y: c.y)]
        }
        let start = fingers(60)
        for (id, p) in zip(ids, start) { zoomTouch(.down(id, p)) }
        for step in 1...8 {
            zoomTouch(.moved(Dictionary(uniqueKeysWithValues: zip(ids, fingers(60 * pow(max(factor, 0.01), Double(step) / 8))))))
        }
        for id in ids { zoomTouch(.up(id)) }
        return zoom
    }

    /// `pen hover|down|move|up|away X,Y[,P[,ALT,AZ]]`: a Pencil at that fraction of the video frame,
    /// through the Pencil's own path below the touch callbacks, as a pen's or, when the stroke is the
    /// mouse's (the switch off, a Mac that takes no pen), as the mouse events those callbacks send.
    /// Says which.
    func scriptPen(_ what: String, x: Double, y: Double, pressure: Double?, altitude: Double?, azimuth: Double?) -> String {
        let now = ProcessInfo.processInfo.systemUptime
        let reading = PenStrokes.Reading(x: x, y: y, pressure: pressure ?? 0.5, altitude: altitude, azimuth: azimuth, time: now)
        switch what {
        case "hover":
            switch penStrokes.hover(isPencil: true, penMode: pen.asPen()) {
            case .ignore: return "ignored: the tip is down"
            case .pen: pencilHover((x, y), altitude: altitude ?? .pi / 2, azimuth: azimuth ?? 0); return "a pen's"
            case .mouse: send(.pointer(.move, x: x, y: y))
            }
        case "down":
            if pencilDown(reading, at: now) { return "a pen's" }
            send(.pointer(.move, x: x, y: y)); send(.pointer(.leftDown, x: x, y: y))
        case "move":
            if pencilMoved([reading]) { return "a pen's" }
            send(.pointer(.move, x: x, y: y))
        case "up":
            if pencilUp(reading, at: now, as: PenInput.up) { return "a pen's" }
            send(.pointer(.leftUp, x: x, y: y))
        case "away":
            pencilHoverEnded()
            return "the hover ended"
        default:
            return "not a pen step"
        }
        return "the mouse's"
    }

    /// `key USAGE`: a hardware key, down and up with no modifier, as `pressesBegan` and
    /// `pressesEnded` send a raw key: this device's pointer hides.
    func scriptKey(_ usage: UInt16) {
        setOwnPointer(nil, .none)
        send(.key(hidUsage: usage, down: true, modifiers: 0))
        send(.key(hidUsage: usage, down: false, modifiers: 0))
    }

    /// `type TEXT`: the on-screen keyboard's typing, as it hands this view its text (`insertText`): typed
    /// text for the Mac whoever types a hardware keyboard's characters (KeyTyping is for presses only).
    func scriptType(_ text: String) {
        insertText(text)
    }

    /// `esc [MODS]`: Esc as its key command reaches this view, only while it takes Esc (it holds the
    /// keyboard and no EscapeKey is on screen in its window). False when it does not.
    func scriptEscape(_ modifiers: UIKeyModifierFlags) -> Bool {
        guard takesEscape, let command = Self.escapeCommands.first(where: { $0.modifierFlags == modifiers }) else { return false }
        escapeKeyCommand(command)
        return true
    }

    /// `drag DX,DY`, `scroll DX,DY` and `wheel DX,DY`: a finger dragged over the picture or the iPad's
    /// trackpad (a gesture of five steps to DX, DY points at the picture's middle, lifted at 600 pt/s
    /// along it, so it coasts) or a wheel (plain deltas), through the scroll path the recognizers take.
    func scriptScroll(dx: Double, dy: Double, from source: ScrollSource) {
        let rect = videoRect
        guard rect.width > 0, rect.height > 0 else { return }
        let at = CGPoint(x: rect.midX, y: rect.midY)
        scroll(.began, at: at, translation: .zero, velocity: .zero, from: source)
        for step in 1...5 {
            scroll(.changed, at: at, translation: CGPoint(x: dx * Double(step) / 5, y: dy * Double(step) / 5),
                   velocity: .zero, from: source)
        }
        let length = hypot(dx, dy)
        let velocity = length > 0 ? CGPoint(x: dx / length * 600, y: dy / length * 600) : .zero
        scroll(.ended, at: at, translation: CGPoint(x: dx, y: dy), velocity: velocity, from: source)
    }

    /// `-SillInputTest 1`'s third part (InputTest), in every layout, 4.4 s after the overlay joins a
    /// window (after the portrait key row's and trackpad's): Esc and ⇧Esc through the key command's own
    /// action, each only while this view takes Esc; at 5 s a trackpad's two-finger scroll of 40 pt down
    /// with its lift's coast; at 7.2 s a wheel's 30 pt up, plain deltas.
    private func runInputTest() {
        guard InputTest.claim("overlay") else { return }
        let start = DispatchTime.now()
        func at(_ seconds: Double, _ step: @escaping () -> Void) {
            DispatchQueue.main.asyncAfter(deadline: start + seconds, execute: step)
        }
        at(4.4) { [weak self] in
            guard let self else { return }
            for flags: UIKeyModifierFlags in [[], .shift] {
                let name = flags.isEmpty ? "Esc" : "⇧Esc"
                print("input test: \(name) " + (self.scriptEscape(flags) ? "through the key command"
                    : "not taken: " + (self.isFirstResponder ? "an EscapeKey is on screen in its window" : "this view does not hold the keyboard")))
            }
        }
        at(5.0) { [weak self] in
            self?.scriptScroll(dx: 0, dy: 40, from: .trackpad)
            print("input test: a trackpad's two-finger scroll done (40 pt down in five steps, lifted at 600 pt/s: it coasts)")
        }
        at(7.2) { [weak self] in
            self?.scriptScroll(dx: 0, dy: -30, from: .wheel)
            print("input test: a wheel's scroll done (30 pt up in five steps, plain deltas, no coast)")
        }
    }
    #endif

    /// Pencil hover (and a trackpad pointer): cursor only, no buttons.
    ///
    /// Both send the same moves; they differ only in what drew this device's pointer: the Pencil's
    /// position is kept (drawn only with Q2's flip), the iPad's own pointer keeps none, as iPadOS
    /// draws it. Only a Pencil reports a height or a tilt (a trackpad or mouse pointer reads 0 for
    /// both), which is how the two are told apart here.
    @objc private func handleHover(_ gesture: UIHoverGestureRecognizer) {
        switch gesture.state {
        case .began, .changed:
            if gesture.state == .began { hoverIsPencil = false }
            if gesture.zOffset > 0 || gesture.altitudeAngle > 0 { hoverIsPencil = true }
            switch penStrokes.hover(isPencil: hoverIsPencil, penMode: pen.asPen()) {
            case .ignore:
                return   // stale: the Pencil's tip is on the glass (PenStrokes.hover)
            case .pen:
                // As a pen (kind 45): the hover with the Pencil's angles, so the Mac's app sees a pen
                // in range, leaning as it leans.
                pencilHover(normalized(gesture.location(in: self), clamped: true),
                            altitude: Double(gesture.altitudeAngle), azimuth: Double(gesture.azimuthAngle(in: self)))
                return
            case .mouse:
                break
            }
            let point = gesture.location(in: self)
            let at = sendPointer(.move, at: point, clamped: true)
            if hoverIsPencil { setOwnPointer(at, .pencil) } else { mousePointer(at, over: point) }
        default:
            // The tip landed, or the Pencil left: which, a moment later (`leaveCheck`).
            if hoverIsPencil { pencilHoverEnded() } else if mouseShown, !mouseIsDown { setOwnPointer(nil, .none) }
            hoverIsPencil = false
        }
    }

    // MARK: - The Pencil as a pen
    //
    // What the touch and hover callbacks below do with a Pencil in pen mode, apart from reading the
    // touch: each returns true when it took the event as a pen's (kind 45), and false when the
    // stroke is the mouse's and the callback goes on as before. DEBUG's `-SillInputScript` calls
    // them too, with readings of its own.

    /// A pen's hover at `p` (nil with no picture to place it in), with its angles, once
    /// `PenStrokes.hover` has said it is one. The arrow shows where it hovers, in the Mac cursor's
    /// shape (`.penHover`: a drawing app's brush outline), until the tip lands.
    private func pencilHover(_ p: (x: Double, y: Double)?, altitude: Double, azimuth: Double) {
        guard let p else { return }
        pen.send(PenStrokes.message(PenInput.hover, PenStrokes.Reading(x: p.x, y: p.y, pressure: nil, altitude: altitude, azimuth: azimuth,
                                                                      time: ProcessInfo.processInfo.systemUptime)))
        // The brush outline only with its switch (Brush Outline While Hovering); else nothing under the
        // hovering Pencil, as under one that is the mouse.
        setOwnPointer(CGPoint(x: p.x, y: p.y), pen.settings().showsOutline(penMode: true) ? .penHover : .pencil)
    }

    /// The hover ended: the tip landed, or the Pencil left. Which, a moment later (`leaveCheck`).
    private func pencilHoverEnded() {
        penStrokes.hoverEnded(now: ProcessInfo.processInfo.systemUptime)
        leaveCheck()
    }

    /// The Pencil's tip landed, at `time`: fingers say nothing from here (a resting palm), whichever
    /// way the stroke goes. As a pen: the down with its pressure and tilt. A down off the picture
    /// (no `reading`) is no down, as for the mouse; the Mac then takes the stroke's moves as a
    /// hover's.
    private func pencilDown(_ reading: PenStrokes.Reading?, at time: TimeInterval) -> Bool {
        pen.touching(true, time)
        guard penStrokes.touchBegan(penMode: pen.asPen(), at: time) == .pen else { return false }
        // Smooth Pencil Lines, read as the stroke begins: its moves through the filter, never its down or up.
        penSmoothing = pen.settings().smooths(penMode: true)
            ? PenSmoothing(aspect: videoSize.width > 0 ? Double(videoSize.height / videoSize.width) : 1) : nil
        guard let reading else { UnsentInput.note(.offPicture); return true }
        penSmoothing?.begin(reading)
        pen.send(PenStrokes.message(PenInput.down, reading))
        setOwnPointer(CGPoint(x: reading.x, y: reading.y), .pencil)
        return true
    }

    /// The tip moved: every reading since the last callback (the Pencil reports 240 a second, a
    /// callback comes once a frame), oldest first, so a stroke loses none.
    private func pencilMoved(_ readings: [PenStrokes.Reading]) -> Bool {
        guard penStrokes.stroke == .pen else { return false }
        let sent = penSmoothing == nil ? readings : readings.map { penSmoothing!.smooth($0) }
        for message in PenStrokes.moves(sent, since: penStrokes.strokeBegan) { pen.send(message) }
        if let last = readings.last { setOwnPointer(CGPoint(x: last.x, y: last.y), .pencil) }
        return true
    }

    /// The tip lifted (`PenInput.up`) or the stroke was taken away (`PenInput.cancel`), at `time`. As
    /// a pen: its end where the tip was, without pressure; with no picture to place it in, a cancel
    /// alone, which lets the button up where the Mac's pointer is.
    private func pencilUp(_ reading: PenStrokes.Reading?, at time: TimeInterval, as phase: String) -> Bool {
        pen.touching(false, time)
        let began = penStrokes.strokeBegan
        guard penStrokes.touchEnded(now: time) == .pen else { return false }
        penSmoothing = nil
        if var reading {
            reading.pressure = nil
            pen.send(PenStrokes.message(phase, reading, since: began))
            setOwnPointer(CGPoint(x: reading.x, y: reading.y), .pencil)
        } else {
            pen.send(PenInput(phase: PenInput.cancel))
        }
        leaveCheck()
        return true
    }

    /// `PenStrokes.leaveDelay` after the Pencil stopped touching or hovering: tells the Mac it left,
    /// unless it is doing either again by then (a hover ends as the tip lands and begins as it lifts).
    private func leaveCheck() {
        DispatchQueue.main.asyncAfter(deadline: .now() + PenStrokes.leaveDelay + 0.01) { [weak self] in
            guard let self, self.penStrokes.leaveDue(now: ProcessInfo.processInfo.systemUptime) else { return }
            self.pen.send(PenInput(phase: PenInput.leave))
        }
    }

    /// One reading of a Pencil touch: where its tip is in the frame (nil off the picture when not
    /// `clamped`, as a tap there is no click), its force and its angles.
    private func reading(of touch: UITouch, clamped: Bool) -> PenStrokes.Reading? {
        guard let p = normalized(touch.preciseLocation(in: self), clamped: clamped) else { return nil }
        return PenStrokes.Reading(x: p.x, y: p.y,
                                  pressure: PenStrokes.pressure(force: Double(touch.force), maximum: Double(touch.maximumPossibleForce)),
                                  altitude: Double(touch.altitudeAngle), azimuth: Double(touch.azimuthAngle(in: self)),
                                  time: touch.timestamp)
    }

    // MARK: - Pencil

    // The Pencil is the left mouse button held down: touch down clicks, moving drags, lifting
    // releases. It bypasses the gesture recognizers entirely (they are direct-touch only), so the
    // events are built straight from the touches.

    /// Pencil and iPad trackpad/mouse touches are handled here as a pointer: move, then a click.
    /// Finger touches stay with the gesture recognizers above (tap, long-press, pan).
    private static func pointerTouch(in touches: Set<UITouch>) -> UITouch? {
        touches.first { $0.type == .pencil || $0.type == .indirectPointer }
    }

    /// This device's own pointer after a pointer touch at `at`: the Pencil's position, from
    /// `.pencil`; the iPad's own trackpad's or mouse's as `mousePointer` has it.
    private func ownPointer(_ at: CGPoint?, for touch: UITouch) {
        if touch.type == .pencil { setOwnPointer(at, .pencil) } else { mousePointer(at, over: touch.location(in: self)) }
    }

    /// The iPad's own trackpad or mouse is at `point`, sent to the Mac as `at`: with Use the Mac's Pointer on and over the
    /// picture, the sprite in the Mac's shape; else none, as iPadOS draws its own.
    private func mousePointer(_ at: CGPoint?, over point: CGPoint) {
        let shows = at != nil && MousePointer.standsIn(on: UserDefaults.standard.bool(forKey: MousePointer.key),
                                                       overPicture: normalized(point, clamped: false) != nil,
                                                       streaming: pictureSeen.streaming, covered: pictureSeen.covered)
        setOwnPointer(shows ? at : nil, shows ? .mouse : .none)
    }
    /// Which button the current pointer press holds down, so the up matches the down.
    private var pointerButtonIsSecondary = false

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        // Any new touch stops a coasting flick, the way touching a moving list does on iOS (and
        // before the Pencil clicks on content that is still sliding).
        momentum.stop()
        takeFocus()             // the keyboard's keys go where the person is (PictureFocus)
        guard let touch = Self.pointerTouch(in: touches) else {
            super.touchesBegan(touches, with: event); return
        }
        pointerBegan(touch, with: event)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = Self.pointerTouch(in: touches) else {
            super.touchesMoved(touches, with: event); return
        }
        pointerMoved(touch, with: event)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = Self.pointerTouch(in: touches) else {
            super.touchesEnded(touches, with: event); return
        }
        pointerEnded(touch)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = Self.pointerTouch(in: touches) else {
            super.touchesCancelled(touches, with: event); return
        }
        pointerCancelled(touch)
    }

    /// Trackpad mode (TouchMode, #178): the trackpad over the picture hands on the Apple Pencil's touches and a
    /// connected trackpad's or mouse's clicks, which land on it and not here (`TrackpadSurface.pointerTouch`). They
    /// are the pointer's here as in Direct Touch: the Pencil clicks and drags where it touches, a trackpad's click
    /// where iPadOS's pointer is (TouchMode.taker), each through the path of this view's own touches below.
    func takePointerTouch(_ phase: UITouch.Phase, _ touch: UITouch, with event: UIEvent?) {
        guard touch.type == .pencil || touch.type == .indirectPointer else { return }
        switch phase {
        case .began:
            momentum.stop()
            takeFocus()
            pointerBegan(touch, with: event)
        case .moved: pointerMoved(touch, with: event)
        case .ended: pointerEnded(touch)
        case .cancelled: pointerCancelled(touch)
        default: break
        }
    }

    private func pointerBegan(_ touch: UITouch, with event: UIEvent?) {
        if touch.type == .pencil, pencilDown(reading(of: touch, clamped: false), at: touch.timestamp) { return }
        let point = touch.location(in: self)
        guard let at = sendPointer(.move, at: point, clamped: false) else { UnsentInput.note(.offPicture); return }
        mouseIsDown = touch.type == .indirectPointer
        ownPointer(at, for: touch)
        forgetTyped()
        // A trackpad's secondary click (two fingers, or right button) is a right click on the Mac.
        pointerButtonIsSecondary = touch.type == .indirectPointer && (event?.buttonMask.contains(.secondary) ?? false)
        sendPointer(pointerButtonIsSecondary ? .rightDown : .leftDown, at: point, clamped: false)
    }

    private func pointerMoved(_ touch: UITouch, with event: UIEvent?) {
        if touch.type == .pencil,
           pencilMoved((event?.coalescedTouches(for: touch) ?? [touch]).compactMap({ reading(of: $0, clamped: true) })) { return }
        // A move while the button is down is a drag on the host's side.
        if let at = sendPointer(.move, at: touch.location(in: self), clamped: true) { ownPointer(at, for: touch) }
    }

    private func pointerEnded(_ touch: UITouch) {
        if touch.type == .pencil, pencilUp(reading(of: touch, clamped: true), at: touch.timestamp, as: PenInput.up) { return }
        mouseIsDown = false
        if let at = sendPointer(pointerButtonIsSecondary ? .rightUp : .leftUp, at: touch.location(in: self), clamped: true) { ownPointer(at, for: touch) }
        pointerButtonIsSecondary = false
    }

    private func pointerCancelled(_ touch: UITouch) {
        if touch.type == .pencil, pencilUp(reading(of: touch, clamped: true), at: touch.timestamp, as: PenInput.cancel) { return }
        mouseIsDown = false
        // Never leave the button stuck down.
        if let at = sendPointer(pointerButtonIsSecondary ? .rightUp : .leftUp, at: touch.location(in: self), clamped: true) { ownPointer(at, for: touch) }
        pointerButtonIsSecondary = false
    }

    // MARK: - Keyboard

    override var canBecomeFirstResponder: Bool { true }

    // iPadOS's own focus, which gets a hardware keyboard's keys before the first responder (PictureFocus, #471).
    override var canBecomeFocused: Bool { PictureFocus.takes(holdsKeyboard: isFirstResponder) }

    /// Asks iPadOS for the focus while this view holds the keyboard and has not got it: as it takes the keyboard, as a
    /// hardware one is attached and as the picture is touched. Nothing on an iPhone, which has none.
    func takeFocus() {
        guard PictureFocus.asks(holdsKeyboard: isFirstResponder, hasIt: isFocused) else { return }
        UIFocusSystem.focusSystem(for: self)?.requestFocusUpdate(to: self)
    }

    #if DEBUG
    override func didUpdateFocus(in context: UIFocusUpdateContext, with coordinator: UIFocusAnimationCoordinator) {
        super.didUpdateFocus(in: context, with: coordinator)
        if context.nextFocusedItem === self { print("keyboard: iPadOS's focus is on the picture") }
        if context.previouslyFocusedItem === self {
            print("keyboard: iPadOS's focus left the picture for " + (context.nextFocusedItem.map { "\(type(of: $0))" } ?? "nothing"))
        }
    }
    #endif

    /// None of iPadOS's three-finger editing gestures (undo and redo, copy, cut and paste, the edit
    /// bar): three fingers here are the Mac's (docs/trackpad-gestures-plan.md §6.5). This view is the
    /// one responder Sill makes first, in every layout, and holds no text of its own; the Mac's undo
    /// is ⌘Z.
    override var editingInteractionConfiguration: UIEditingInteractionConfiguration { .none }

    @objc var keyboardType: UIKeyboardType = .default
    @objc var autocorrectionType: UITextAutocorrectionType = .no
    @objc var autocapitalizationType: UITextAutocapitalizationType = .none
    @objc var smartQuotesType: UITextSmartQuotesType = .no
    @objc var smartDashesType: UITextSmartDashesType = .no
    @objc var spellCheckingType: UITextSpellCheckingType = .no
    @objc var inlinePredictionType: UITextInlinePredictionType = .no
    var isSecureTextEntry = false
    // Autocorrect and Suggestions changes three of these (`applyKeyTraits`): the corrections, the capitals, the password
    // keyboard. The rest stay as they are: this view draws no text, so nothing could underline a word or show one in gray, and
    // quotes and dashes are the Mac app's own.
    // Nor any of iPadOS's newer helpers that rewrite text already typed: what this view remembers is the
    // Mac's (TextComposition), and a rewrite of it would go out as backspaces and retyping there. Only an
    // input method, dictation or, with that switch on, iOS's own correction (SystemSuggestions.Turn) revises it.
    @available(iOS 18.0, *)
    @objc var writingToolsBehavior: UIWritingToolsBehavior { get { .none } set {} }
    @available(iOS 18.0, *)
    @objc var mathExpressionCompletionType: UITextMathExpressionCompletionType { get { .no } set {} }
    @available(iOS 27.0, *)
    @objc var grammarCheckingType: UITextGrammarCheckingType { get { .no } set {} }

    /// Always true: there is text on the Mac, and the delete key has to keep working even though
    /// this view holds no text of its own.
    var hasText: Bool { true }

    // The latched-modifier rule, which decides which of the two keyboard paths a character takes:
    //
    //   • Shift is Shift held down. The software keyboard knows nothing of the row's shift, so what it
    //     types arrives unshifted, and the row's is added here (RowTyping, 2026-12-22: until then only
    //     return and tab had it, and "abc" typed with the row's shift locked stayed "abc"): a letter
    //     goes as its capital, as text, right on every layout of the Mac's; a digit, a mark, a space,
    //     return and tab go as their keys with Shift, so the Mac's layout says what they type (1 is
    //     "!"); a word that comes whole (dictation, a swiped word, an input method's pick) has its
    //     letters capitalized. (On the arrows and on clicks it rides along in the modifier bits.)
    //
    //   • Control, option and command never produce characters on a Mac — they make shortcuts —
    //     and the software keyboard has no way to express them. While one of them is latched a
    //     typed character therefore goes out as a raw `.key` down/up carrying the latched bits
    //     (⌘S), not as `.text`, which is the same split the hardware-key path makes below.
    //
    // Either way the latch is spent afterwards: it is a one-shot, like a sticky key, but for what is
    // locked on the key row (Hold to Lock Modifiers, ModifierLock), which stays for every key after.

    func insertText(_ text: String) {
        note("insertText", text: text)
        insert(text, dictated: false)
    }

    /// Dictation's own call, which it makes instead of `insertText` when the view has it (UITextInput.h:
    /// "If they do not implement this method, dictation will just insert the most likely interpretation of
    /// what was spoken via -insertText:"), and which no key ever reaches: with Dictated Line Breaks on, every
    /// line break in it goes as ⇧Return (`SoftNewlines.Gate.insertDictated`). The phrases' likeliest text, as
    /// `insertText` would have had it; with the switch off, exactly that.
    func insertDictationResult(_ dictationResult: [UIDictationPhrase]) {
        let text = dictationResult.map(\.text).joined()
        note("insertDictationResult \(dictationResult.count) phrases", text: text)
        insert(text, dictated: true)
    }

    /// The text system's text with others it might have been (dictation's or a keyboard's), as `insertText`.
    func insertText(_ text: String, alternatives: [String], style: UITextAlternativeStyle) {
        note("insertText with \(alternatives.count) alternatives, style \(style.rawValue)", text: text)
        insert(text, dictated: false)
    }

    /// Dictation stopped listening; its last results may still come. Only noted (DEBUG).
    func dictationRecordingDidEnd() { note("dictationRecordingDidEnd") }
    /// Dictation heard nothing it could use. Only noted (DEBUG).
    func dictationRecognitionFailed() { note("dictationRecognitionFailed") }

    private func insert(_ text: String, dictated: Bool) {
        #if DEBUG
        KeyboardTrap.shared.count(dictated ? "dictated" : "typed")
        #endif
        Self.textinput((dictated ? "insertDictationResult " : "insertText ") + text.debugDescription + (composition.isComposing ? " over the composition" : "")
                       + (composition.retype.isEmpty ? "" : ", after a deletion that left \(composition.retype.debugDescription) before the fence"))
        setOwnPointer(nil, .none)
        if typedInSwitch(text) { return }
        if !composition.isComposing, !latchedModifiers.isDisjoint(with: .shortcutMakers), text.count == 1,
           let character = text.first, HIDKey.usage(for: character) != nil, let events = RowTyping.events(for: text, row: latchedModifiers) {
            sendLatched(events)
            return
        }
        // The key row's shift latched, then a return or tab from the text system (the software
        // keyboard's, or a hardware one's without shift): ⇧Return and ⇧Tab as keys, as a hardware
        // keyboard sends them with shift held (ForwardedKeys.shiftedKeyUsages), since "\n" and "\t"
        // as text carry no shift. Not while an input method composes: what it hands over then
        // replaces its composition, and its Return is its own.
        if !composition.isComposing, latchedModifiers.contains(.shift), SoftNewlines.takesLatchedShift(text),
           let character = text.first, let usage = HIDKey.usage(for: character),
           ForwardedKeys.shiftedKeyUsages.contains(usage) {
            sendLatched(usage)
            return
        }
        // Whatever else the row's modifiers make a key of (RowTyping): with its shift a digit, a mark or a
        // space, and with its ⌘, ⌃ or ⌥ a mark that is typed with Shift itself (⌘+, ⌘?). Nothing dictated: that is
        // words, and so is the space iOS types before them (what dictation took back is still waiting).
        if !composition.isComposing, !dictated, softNewlinesGate.takenBackAt == nil, let events = RowTyping.events(for: text, row: latchedModifiers) {
            sendLatched(events)
            return
        }
        refreshGate()
        let now = ProcessInfo.processInfo.systemUptime
        typedActions(dictated ? softNewlinesGate.insertDictated(text, into: &composition, at: now)
                              : softNewlinesGate.insert(text, into: &composition, at: now),
                     capitals: RowTyping.capitals(latched: latchedModifiers, locked: lockedModifiers))
        syncSoftNewlinesTimer()
        consumeLatch()
    }

    /// The gate reads this device's switch and whether the Mac answers kind 56 at each edit.
    private func refreshGate() {
        softNewlinesGate.enabled = SoftNewlines.isEnabled()
        softNewlinesGate.asks = dictatedBreaks.macAnswers()
    }

    /// Kind 56 from the Mac: an answer opens the line breaks it asked about where the field is a chat box
    /// (`SoftNewlines.Gate.answered`); a guarded edit dropped (the field no longer has the keyboard) forgets
    /// what was typed, as a move of the Mac's caret does.
    private func dictatedBreakReceived(_ message: DictatedBreak) {
        if let ask = message.answer {
            note(message.field == nil ? "Mac: no new line there" : "Mac: a chat box")
            softNewlinesGate.answered(ask, field: message.field, in: &composition)
        } else if message.dropped != nil {
            note("Mac: correction dropped")
            Self.textinput("the Mac typed no " + (message.dropped == DictatedBreak.checkedDropped ? "correction, as something else stands there now"
                                                  : "correction across a dictated line break") + ": forgetting what was typed")
            forgetTyped()
        }
    }

    /// DEBUG, while Dictated Line Breaks is on: one call's shape in Settings' dictation record (`DictationRecord`),
    /// never its text. Nothing in a Release build.
    private func note(_ call: @autoclosure () -> String, text: String? = nil, range: Int? = nil) {
        #if DEBUG
        guard SoftNewlines.isEnabled() else { return }
        DictationRecord.note(call(), text: text, range: range, mode: textInputMode?.primaryLanguage,
                             expected: UITextInputContext.current().isDictationInputExpected,
                             at: ProcessInfo.processInfo.systemUptime)
        #endif
    }

    /// DEBUG, as `note`: what went to the Mac, so the record says when a line goes a second time.
    private func tally(_ text: String, erased: Int = 0) {
        #if DEBUG
        guard SoftNewlines.isEnabled(),
              let letters = DictationRecord.sent(text, erased: erased, at: ProcessInfo.processInfo.systemUptime) else { return }
        note("A LINE SENT AGAIN, letters and digits", range: letters)
        #endif
    }

    private func syncSoftNewlinesTimer() {
        guard let due = softNewlinesGate.due else {
            pendingReturnTimer?.cancel()
            pendingReturnTimer = nil
            scheduledReturnAt = nil
            return
        }
        guard scheduledReturnAt != due else { return }
        pendingReturnTimer?.cancel()
        scheduledReturnAt = due
        let remaining = max(due - ProcessInfo.processInfo.systemUptime, 0.001)
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.softNewlinesGate.due == due else { return }
            self.pendingReturnTimer = nil
            self.scheduledReturnAt = nil
            guard self.softNewlinesGate.hasPendingReturn else {
                // What dictation took back goes from the Mac: the document has been without it since.
                self.typedActions(self.softNewlinesGate.flushPendingAsHard(in: &self.composition))
                return
            }
            self.inputDelegate?.selectionWillChange(self)
            self.inputDelegate?.textWillChange(self)
            self.typedActions(self.softNewlinesGate.flushPendingAsHard(in: &self.composition))
            self.inputDelegate?.textDidChange(self)
            self.inputDelegate?.selectionDidChange(self)
        }
        pendingReturnTimer = work
        DispatchQueue.main.asyncAfter(deadline: .now() + remaining, execute: work)
    }

    func deleteBackward() {
        #if DEBUG
        KeyboardTrap.shared.count("typed")
        #endif
        note("deleteBackward")
        Self.textinput("deleteBackward" + (composition.isComposing ? " in the composition" : ""))
        switchWait.dealt(composes: false)
        setOwnPointer(nil, .none)
        refreshGate()
        if !composition.isComposing, !latchedModifiers.isDisjoint(with: .shortcutMakers) {
            sendLatched(HIDKey.deleteBackward)
            return
        }
        typedActions(softNewlinesGate.deleteBackward(in: &composition))
        syncSoftNewlinesTimer()
        if !composition.retype.isEmpty {
            Self.textinput("what it selected before the last Return or Tab typed stays: \(composition.retype.debugDescription)")
        }
        consumeLatch()
    }

    /// One key, down and up, carrying the latched modifier bits, then the latch is spent.
    private func sendLatched(_ usage: UInt16) { sendLatched(KeyChord.press(usage, with: latchedModifiers)) }

    /// What a character becomes with the row's modifiers (RowTyping.events), which have the latch in it, spent then.
    private func sendLatched(_ events: [InputEvent]) {
        forgetTyped()
        events.forEach(send)
        consumeLatch()
    }

    /// What the text system's edit leaves for the Mac: text, and a backspace for each character to
    /// delete (as the keyboard's own backspace goes); the composition label follows. A Return or a Tab
    /// among the text has made what came before it final (`TextComposition.fence`): what was typed is
    /// kept, as are the text system's positions, and no later edit reaches back across it. A tail grown
    /// past `TextComposition.limit` is trimmed at the next turn, outside the text system's call.
    private func typed(_ outputs: [TextComposition.Output]) {
        typedActions(SoftNewlines.actions(for: outputs, soft: false))
    }

    /// As `typed`, with a dictated line break (`.softNewline`) sent as ⇧Return: what came before it is final
    /// (`TextComposition.fence`), as before a Return, and what was typed is kept. `capitals`: what the key row's
    /// shift makes of the letters on their way out (RowTyping; nil: a shift locked there, as in every edit but the
    /// one a latch is spent on); the text system's document keeps its own.
    private func typedActions(_ actions: [SoftNewlines.Action], capitals: RowTyping.Capitals? = nil) {
        var capitals = capitals ?? RowTyping.capitals(latched: [], locked: lockedModifiers)
        let gathers = SystemSuggestions.gathers(keyTraits, language: textInputMode?.primaryLanguage,
                                                dictating: UITextInputContext.current().isDictationInputExpected)
        if !actions.isEmpty { keyboardProxy?.suggestions.typed() }
        for action in actions {
            if gathers, gather(action, &capitals) { continue }
            sendTurn()      // in order: what this turn typed before it
            follow(action)
            switch action {
            case .text(let typed):
                let text = capitals.taken(by: typed, language: textInputMode?.primaryLanguage)
                if TextInputRules.carriesReturnOrTab(text) { note("sent text with Return or Tab", text: text) }
                Self.textinput("sent \(text.debugDescription)" + (TextInputRules.carriesReturnOrTab(text)
                    ? "; what was typed up to its last Return or Tab is final: \(composition.fence) of \(composition.sent.utf16.count) units" : ""))
                send(.text(text))
                tally(text)
            case .backspaces(let count):
                Self.textinput("sent \(count) backspace" + (count == 1 ? "" : "s"))
                for _ in 0..<count { send(.text("\u{8}")) }
                tally("", erased: count)
            case .softNewline:
                Self.textinput("sent a dictated line break (⇧Return); what was typed up to it is final: \(composition.fence) of \(composition.sent.utf16.count) units")
                note("sent ⇧Return")
                sendingTyped = true
                KeyChord.press(0x28, with: .shift).forEach(send)
                sendingTyped = false
                tally("\n")
            case .ask(let ask):
                Self.textinput("asked the Mac whether ⇧Return is a new line there (ask \(ask))")
                note("asked the Mac whether ⇧Return is a new line there")
                dictatedBreaks.send(DictatedBreak(ask: ask))
            case .guarded(let field, let backspaces, let text):
                Self.textinput("sent a correction across a dictated line break, for field \(field) alone: \(backspaces) backspaces, \(text.debugDescription)")
                note("sent a correction across a line break", text: text, range: backspaces)
                dictatedBreaks.send(DictatedBreak(field: field, backspaces: backspaces,
                                                  text: capitals.taken(by: text, language: textInputMode?.primaryLanguage)))
                tally(text, erased: backspaces)
            }
        }
        showComposition()
        if keyTraits.secure, !actions.isEmpty {
            // A password field: nothing typed is kept, not to the next key.
            DispatchQueue.main.async { [weak self] in if self?.keyTraits.secure == true { self?.forgetTyped() } }
        }
        if composition.wantsTrim, !trimQueued {
            trimQueued = true
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.trimQueued = false
                guard self.composition.wantsTrim else { return }
                Self.textinput("what was typed trimmed to its last \(TextComposition.keep) characters")
                self.changeUnasked { $0.trim(); return [] }
            }
        }
    }

    // MARK: Autocorrect and Suggestions (SystemSuggestions)

    /// Text or a backspace of this turn, kept for its end (`sendTurn`); false for anything else, which goes by itself.
    private func gather(_ action: SoftNewlines.Action, _ capitals: inout RowTyping.Capitals) -> Bool {
        switch action {
        case .text(let typed): turn.take(.text(capitals.taken(by: typed, language: textInputMode?.primaryLanguage)))
        case .backspaces(let count): turn.take(.backspaces(count))
        case .softNewline, .ask, .guarded: return false
        }
        if !turnQueued {
            turnQueued = true
            DispatchQueue.main.async { [weak self] in self?.sendTurn() }
        }
        return true
    }

    /// An edit that goes by itself, dictation's say: what a later correction is compared with has it too.
    private func follow(_ action: SoftNewlines.Action) {
        guard keyTraits.corrects else { return }
        switch action {
        case .text(let text): turn.went(backspaces: 0, text: text)
        case .backspaces(let count): turn.went(backspaces: count, text: "")
        case .softNewline: turn.went(backspaces: 0, text: "\n")
        case .guarded(_, let backspaces, let text): turn.went(backspaces: backspaces, text: text)
        case .ask: break
        }
    }

    /// This turn's edits go to the Mac, a correction of iOS's as one (SystemSuggestions.Turn): at the turn's end, and before
    /// anything else of this view's or that moves the Mac's caret.
    private func sendTurn() {
        turnQueued = false
        guard let sent = turn.flush(checks: dictatedBreaks.macChecks(), allowed: keyboardProxy?.suggestions.wanted.corrects ?? keyTraits.corrects) else { return }
        switch sent {
        case .text(let text):
            Self.textinput("sent \(text.debugDescription)")
            send(.text(text))
        case .backspaces(let count):
            Self.textinput("sent \(count) backspace" + (count == 1 ? "" : "s"))
            for _ in 0..<count { send(.text("\u{8}")) }
        case .rewrite(let backspaces, let text):
            Self.textinput("sent a correction: \(backspaces) backspaces, \(text.debugDescription)")
            for _ in 0..<backspaces { send(.text("\u{8}")) }
            if !text.isEmpty { send(.text(text)) }
        case .checked(let after, let backspaces, let text, let otherwise):
            Self.textinput("sent a correction for after \(after.debugDescription) alone: \(backspaces) backspaces, \(text.debugDescription); else \(otherwise.debugDescription)")
            dictatedBreaks.send(DictatedBreak(backspaces: backspaces, text: text, after: after, otherwise: otherwise.isEmpty ? nil : otherwise))
        case .refused(let otherwise):
            Self.textinput("a correction not sent: the place takes none now")
            if !otherwise.isEmpty { send(.text(otherwise)) }
            forgetTyped()
        }
    }

    /// The person's own keyboard is on screen: a change of what it is asked for has to be read by iOS (KeyboardFrameMonitor).
    var showsOwnKeyboard: Bool { isFirstResponder && !holdsForHardwareKeyboard }
    /// Something is being composed or dictated, which reading the input views again would end.
    var isMidInput: Bool { composition.isComposing || UITextInputContext.current().isDictationInputExpected }

    /// What the keyboard is asked for, as the place wants it now; iOS reads it as this view takes the keyboard or its input
    /// views are read again. True when it changed.
    @discardableResult
    func applyKeyTraits() -> Bool {
        let want = keyboardProxy?.suggestions.wanted ?? .bare
        #if DEBUG
        if UserDefaults.standard.string(forKey: "SillKeyboardTraits") != nil { return false }
        #endif
        KeyboardFrameMonitor.shared.traitsHeight = want.height
        guard want != keyTraits else { return false }
        sendTurn()
        keyTraits = want
        turn = SystemSuggestions.Turn(onMac: composition.sent)
        autocorrectionType = want.corrects ? .default : .no
        autocapitalizationType = want.capitals ? .sentences : .none
        isSecureTextEntry = want.secure
        #if DEBUG
        let line = "the keyboard is asked for " + (want.secure ? "passwords" : want.corrects ? "corrections and suggestions" : "Sill's own traits")
        print("keyboard: " + line)
        KeyboardRecorder.note(line)
        #endif
        if want.secure { forgetTyped() }
        leadChanged()
        return true
    }

    /// Whether iOS is to take what is typed next for a sentence's start: settled where this side's text begins, never inside it.
    func leadChanged() {
        let want = SentenceLead.wanted(keyTraits, empty: keyboardProxy?.suggestions.empty ?? false)
        guard want != lead.on, composition.length == 0 else { return }
        changeUnasked { _ in self.lead.on = want; return [] }
    }

    /// The Mac's caret is about to move some other way than typing (a click, an arrow, a shortcut, a pick,
    /// from this view or from anywhere else: `InputOverlayProxy.caretMayHaveMoved`, called before what
    /// moves it goes out): what an input method is still composing goes to the Mac first, as it stands,
    /// where the caret still is (`TextComposition.forget`), as a tap in a text field keeps a composition;
    /// then what was typed, which can no longer be revised there, is forgotten, and the text system is
    /// told. A composition kept on the device across it was lost: the input method, told the document
    /// changed, dropped it at the next key (Zhuyin in the simulator, 2026-10-20). A Return or a Tab this
    /// view types is no such move: what was typed is kept, what came before it final
    /// (`TextComposition.fence`), so dictation's "new line" said mid-utterance loses none of its words.
    /// A dictated line break's ⇧Return (`sendingTyped`) is typing: it forgets nothing.
    func forgetTyped() {
        guard !sendingTyped else { return }
        refreshGate()
        if softNewlinesGate.due != nil {
            typedActions(softNewlinesGate.flushPendingAsHard(in: &composition))
            syncSoftNewlinesTimer()
        }
        sendTurn()
        defer {
            if keyTraits != .bare { sendTurn(); turn = SystemSuggestions.Turn(); leadChanged() }
        }
        guard !composition.sent.isEmpty || composition.isComposing else { return }
        if let marked = composition.marked {
            Self.textinput("the composition \(marked.debugDescription) goes to the Mac first, as it stands: its caret may move")
        }
        Self.textinput("forgot the \(composition.sent.count) characters typed: the Mac's caret may have moved")
        changeUnaskedActions { softNewlinesGate.forget(in: &$0) }
    }

    /// Text typed while a keyboard switch was waited for, or by a key given to the text system then (KeyboardSwitchWait):
    /// a letter typed as it is says that the switch went to a Latin keyboard, and while its key is still down it goes to
    /// the Mac as that key in place of its text, so a held one repeats there from its first repeat on. True when that is all
    /// there is to send of it. The text system has typed it all the same: it is forgotten here, with the text system told,
    /// as at every key that goes to the Mac, which also leaves iPadOS no letter before the caret to show accents for.
    private func typedInSwitch(_ text: String) -> Bool {
        guard !composition.isComposing, composition.selection == nil, composition.retype.isEmpty, latchedModifiers.isEmpty else { return false }
        let now = ProcessInfo.processInfo.systemUptime, known = switchWait.latin
        let what = switchWait.typed(text, at: now)
        if switchWait.latin, !known, (textInputMode?.primaryLanguage).map(KeyTyping.typesOnMac) != true {
            // From another script's keyboard: the Mac's input source follows ahead of the first key, before iPadOS says so.
            followSwitch(to: UITextInputMode.activeInputModes.compactMap(\.primaryLanguage).first(where: KeyTyping.typesOnMac), at: now)
        }
        if what == .text { return false }
        _ = composition.insert(text)
        forgetTyped()
        if case .key(let usage) = what, case .send(let event) = forwarded.pressed(usage, modifiers: 0, at: now, typing: .keys) {
            send(event)
            Self.hwkey(usage, down: true, via: "insertText", to: "to the Mac, in place of its text", note: typingNote(.keys))
        }
        return true
    }

    /// A change to the document the text system did not ask for (a forget, a trim), with it told before
    /// and after: every offset it holds moves. What the change sends goes to the Mac in between.
    private func changeUnasked(_ change: (inout TextComposition) -> [TextComposition.Output]) {
        #if DEBUG
        KeyboardTrap.shared.count("the text system told that the document changed")
        #endif
        inputDelegate?.selectionWillChange(self)
        inputDelegate?.textWillChange(self)
        typed(change(&composition))
        inputDelegate?.textDidChange(self)
        inputDelegate?.selectionDidChange(self)
    }

    private func changeUnaskedActions(_ change: (inout TextComposition) -> [SoftNewlines.Action]) {
        #if DEBUG
        KeyboardTrap.shared.count("the text system told that the document changed")
        #endif
        inputDelegate?.selectionWillChange(self)
        inputDelegate?.textWillChange(self)
        typedActions(change(&composition))
        inputDelegate?.textDidChange(self)
        inputDelegate?.selectionDidChange(self)
    }

    /// What an input method or dictation left composed when this view stops being the text system's
    /// (it resigns, or leaves its window) goes to the Mac as it stands, as a text field on iPadOS keeps
    /// it: it would otherwise stay over the picture, never sent, and every hardware key after it would
    /// go to an input method that no longer composes it (`pressesBegan`).
    /// With Dictated Line Breaks on, line breaks within the composition go to the Mac as ⇧Return.
    private func commitComposition(_ why: String) {
        refreshGate()
        if softNewlinesGate.due != nil {
            typedActions(softNewlinesGate.flushPendingAsHard(in: &composition))
            syncSoftNewlinesTimer()
        }
        guard let marked = composition.marked else { return }
        Self.textinput("\(why): the composition \(marked.debugDescription) goes to the Mac as it stands")
        typedActions(softNewlinesGate.commitComposition(in: &composition))
    }

    private func consumeLatch() {
        guard let left = ModifierLock.used(latched: latchedModifiers, locked: lockedModifiers) else { return }
        latchedModifiers = left
        onModifiersConsumed?()
    }

    // MARK: Who holds the keyboard (InputOverlayProxy, HardwareKeyboardPolicy)

    /// The proxy's `take`: first responder, for the hardware keyboard (`automatic`) or as the person's.
    func take(automatic: Bool) {
        #if DEBUG
        if !automatic, KeyboardShowPath.askDelay > 0 {
            // An experiment: the ask itself later, nothing held (KeyboardShowPath).
            print("keyboard: -SillKeyboardAskDelay: asking \(KeyboardShowPath.askDelay) ms later")
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(KeyboardShowPath.askDelay) / 1000) { [weak self] in
                guard let self, self.window != nil, !self.isFirstResponder else { return }
                self.askedAutomatic = false
                _ = self.becomeFirstResponder()
                self.askedAutomatic = nil
            }
            return
        }
        #endif
        askedAutomatic = automatic
        _ = becomeFirstResponder()
        askedAutomatic = nil
    }

    /// The proxy's `makeOwn` and `makeAutomatic`: the same first responder, now the person's (the
    /// system keyboard: the software one, or with a hardware keyboard iPadOS's own small bar) or the
    /// hardware keyboard's (no keyboard drawn).
    func setHoldsForHardwareKeyboard(_ automatic: Bool) {
        guard automatic != holdsForHardwareKeyboard else { return }
        applyInputViews(automatic: automatic)
        applyKeyTraits()
        #if DEBUG
        if isFirstResponder { KeyboardTrap.shared.asked("the input views reloaded, for " + (automatic ? "nothing drawn" : "the person's keyboard")) }
        #endif
        if isFirstResponder { reloadInputViews() }
        #if DEBUG
        if isFirstResponder, !automatic { KeyboardGhostProbe.shared.watch(window, why: "the input views swapped to the system keyboard") }
        #endif
    }

    override func becomeFirstResponder() -> Bool {
        // Before UIKit reads `inputView`: what this holding is, asked or (UIKit's own) as the rule says.
        let automatic = askedAutomatic ?? (keyboardProxy?.unpromptedKindIsAutomatic(for: self) ?? false)
        let before = holdsForHardwareKeyboard
        applyInputViews(automatic: automatic)
        applyKeyTraits()
        #if DEBUG
        if !automatic, KeyboardShowPath.stallBefore > 0 {
            print("keyboard: -SillKeyboardStallBefore: the main thread held \(KeyboardShowPath.stallBefore) ms before the ask")
            Thread.sleep(forTimeInterval: Double(KeyboardShowPath.stallBefore) / 1000)
        }
        #endif
        if !automatic { KeyboardShowPath.asked() }
        #if DEBUG
        KeyboardTrap.shared.asked("first responder, " + (automatic ? "with nothing drawn" : "for the person's keyboard"))
        #endif
        let became = super.becomeFirstResponder()
        if became {
            #if DEBUG
            // `-SillKeyboardStall <ms>` (keys-flash, an experiment): the main thread held this long right after the
            // person's keyboard is asked for, to see whether a busy main thread at that moment is what lets the
            // keyboard's letters show at the top of the screen.
            if !automatic {
                let stall = UserDefaults.standard.integer(forKey: "SillKeyboardStall")
                if stall > 0 { print("keyboard: -SillKeyboardStall: the main thread held \(stall) ms after the ask"); Thread.sleep(forTimeInterval: Double(stall) / 1000) }
            }
            #endif
            #if DEBUG
            // A second later, when the keyboard is up: the Debug build asks iOS for its keyboards (its input modes) nowhere
            // near the moment it asks for the keyboard, as the Release build never does (keys-flash, 2026-12-21).
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
                guard let self, self.isFirstResponder else { return }
                Self.textinput("first responder; the keyboards set up: "
                               + UITextInputMode.activeInputModes.compactMap(\.primaryLanguage).joined(separator: ", ")
                               + "; this one " + (self.textInputMode?.primaryLanguage ?? "unknown")
                               + "; a hardware keyboard's characters: " + self.typingNote(self.keyTyping))
            }
            #endif
            follow.took(textInputMode?.primaryLanguage, at: ProcessInfo.processInfo.systemUptime)
            keyboardProxy?.became(self, automatic: askedAutomatic)
            KeyboardFrameMonitor.shared.holds(self, true)
            #if DEBUG
            if KeyboardShowPath.lateModeRead, !automatic {
                print("keyboard: -SillKeyboardModeRead late: the input mode read 0.6 s after the ask")
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
                    guard let self, self.isFirstResponder else { return }
                    KeyboardFrameMonitor.shared.modeChanged(to: self.textInputMode?.primaryLanguage)
                }
            } else {
                KeyboardFrameMonitor.shared.modeChanged(to: textInputMode?.primaryLanguage)
            }
            #else
            KeyboardFrameMonitor.shared.modeChanged(to: textInputMode?.primaryLanguage)
            #endif
            takeFocus()
            #if DEBUG
            if !holdsForHardwareKeyboard { KeyboardGhostProbe.shared.watch(window, why: "first responder") }
            #endif
        } else {
            applyInputViews(automatic: before)
        }
        return became
    }

    override func resignFirstResponder() -> Bool {
        #if DEBUG
        KeyboardTrap.shared.asked("first responder given up")
        #endif
        let resigned = super.resignFirstResponder()
        if resigned {
            releaseForwardedKeys()
            follow.letGo()
            commitComposition("resigned")
            sendTurn()
            keyboardProxy?.resigned(self)
            KeyboardFrameMonitor.shared.holds(self, false)
            if isFocused { setNeedsFocusUpdate() }      // the focus goes with the keyboard (PictureFocus)
        }
        return resigned
    }

    /// Nothing drawn while the hardware keyboard holds the keyboard: an empty input view (iPadOS then
    /// shows no software keyboard, even for a keyboard it counts as gone a moment before GameController
    /// does) and no assistant groups; the system keyboard and its groups for the person's own.
    override var inputView: UIView? { holdsForHardwareKeyboard ? (KeyboardShowPath.holder > 0 ? holderInputView : emptyInputView) : nil }
    /// The keyboard is held with nothing drawn, by the holder: its reports are no keyboard (KeyboardFrameMonitor).
    var holdsWithHolder: Bool { KeyboardShowPath.holder > 0 && holdsForHardwareKeyboard && isFirstResponder }

    #if DEBUG
    /// `-SillTallKeyboard N` (the harness's; ContentView's contract): a band N pt tall over the software
    /// keyboard, as this view's input accessory view, so UIKit's keyboard is N pt taller and its reports say
    /// so, as a third-party keyboard with a bar of its own would be (a simulator installs none): a phone's
    /// rows then have a taller keyboard to stay above (PhoneKeyboardLift). It says it is a stand-in, for the
    /// photos. Never while the hardware keyboard holds the keyboard (nothing is drawn then).
    private lazy var tallKeyboardStandIn: UIView? = {
        let height = UserDefaults.standard.double(forKey: "SillTallKeyboard")
        guard height > 0 else { return nil }
        let band = UIView(frame: CGRect(x: 0, y: 0, width: 0, height: height))
        band.autoresizingMask = [.flexibleWidth]
        band.backgroundColor = .systemGray3
        let label = UILabel(frame: band.bounds)
        label.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        label.text = "Stand-in: a keyboard \(Int(height)) pt taller"
        label.font = .systemFont(ofSize: 13, weight: .medium)
        label.textColor = .label
        label.textAlignment = .center
        band.addSubview(label)
        return band
    }()

    override var inputAccessoryView: UIView? { holdsForHardwareKeyboard ? nil : tallKeyboardStandIn }
    #endif

    /// An input method is composing here (marked text): KeyboardFrameMonitor reloads no input views then.
    var isComposingText: Bool { composition.isComposing }



    private func applyInputViews(automatic: Bool) {
        holdsForHardwareKeyboard = automatic
        let item = inputAssistantItem
        if automatic {
            if assistantGroups == nil { assistantGroups = (item.leadingBarButtonGroups, item.trailingBarButtonGroups) }
            item.leadingBarButtonGroups = []
            item.trailingBarButtonGroups = []
        } else if let groups = assistantGroups {
            item.leadingBarButtonGroups = groups.leading
            item.trailingBarButtonGroups = groups.trailing
        }
    }

    // MARK: Esc (#67)

    /// Esc with each of the sixteen combinations of ⌃, ⌥, ⇧ and ⌘, asking for priority over the focus
    /// and text-editing systems, which iPadOS can let take a hardware Escape before pressesBegan. No
    /// title: listed in neither iPadOS's shortcut overlay nor the menu bar. In the iOS 27 simulator a
    /// virtual keyboard's Esc reaches pressesBegan, which keeps it, and the command never fires; a device
    /// that keeps it from pressesBegan fires the command instead (ForwardedKeys: one key press, sent
    /// once, whichever comes).
    private static let escapeCommands: [UIKeyCommand] = (0..<16).map { mask in
        var flags = UIKeyModifierFlags()
        for (bit, flag) in [UIKeyModifierFlags.shift, .control, .alternate, .command].enumerated() where mask & (1 << bit) != 0 {
            flags.insert(flag)
        }
        let command = UIKeyCommand(input: UIKeyCommand.inputEscape, modifierFlags: flags,
                                   action: #selector(InputOverlayView.escapeKeyCommand(_:)))
        command.wantsPriorityOverSystemBehavior = true
        return command
    }

    /// Key commands for the `⌘` shortcuts of `ForwardedKeys.shortcutCommandKeys` (`⌘W`, `⌘C`, `⌘V`, `⌘X`,
    /// `⌘Z`, `⌘A`, `⌘F`, `⌘,` and the rest), each with the eight combinations of ⇧, ⌃ and ⌥, asking for
    /// priority over the focus and text-editing systems: on a Mac running the iPad app, whose own menu bar
    /// may take them before `pressesBegan` (issue #129; `claimsShortcuts`). Sent once through
    /// `ForwardedKeys.commanded`, whichever channel delivers the press. No title: in no menu and no list
    /// of shortcuts. No automatic localization or mirroring: a command fires only for the character it
    /// names, the one `shortcutCommandKeys` gives a key for, never for another key UIKit would move it to
    /// on a layout without that character.
    private static let shortcutCommands: [UIKeyCommand] = ForwardedKeys.shortcutCommandKeys.flatMap { entry in
        (0..<8).map { mask in
            var flags: UIKeyModifierFlags = [.command]
            for (bit, flag) in [UIKeyModifierFlags.shift, .control, .alternate].enumerated() where mask & (1 << bit) != 0 {
                flags.insert(flag)
            }
            let command = UIKeyCommand(input: entry.input, modifierFlags: flags,
                                       action: #selector(InputOverlayView.shortcutKeyCommand(_:)))
            command.wantsPriorityOverSystemBehavior = true
            command.allowsAutomaticLocalization = false
            command.allowsAutomaticMirroring = false
            return command
        }
    }

    /// Whether this view claims the `⌘` shortcuts with key commands (`shortcutCommands`): on a Mac running
    /// the iPad app with Send ⌘ Shortcuts to ‹Mac› on (MacKeyCommands, Settings › This iPad › Keys, on unless
    /// turned off), read at each ask, so the switch acts at once. On an iPad they reach `pressesBegan` as they
    /// are (docs/menu-bar-plan.md, "Why the device never registers the Mac's shortcuts as key commands"), which
    /// keeps the key pressed and the Mac's own repeat for a held one. DEBUG `-SillMacKeyCommands 0|1` says so
    /// for a run instead, over the switch and on an iPad too, so a Mac can show which channel takes each
    /// shortcut with them and without them (the `hwkey:` lines); the console says which at the first ask and
    /// at each change.
    private static var claimsShortcuts: Bool {
        let claims = MacKeyCommands.claims(isiOSAppOnMac: ProcessInfo.processInfo.isiOSAppOnMac,
                                           switchOn: MacKeyCommands.on(stored: UserDefaults.standard.object(forKey: MacKeyCommands.key)),
                                           override: keyCommandsSaid)
        #if DEBUG
        if claims != claimsSaid {
            claimsSaid = claims
            print("keyboard: the ⌘ shortcuts' key commands " + (claims ? "on" : "off")
                  + (ProcessInfo.processInfo.isiOSAppOnMac ? " (a Mac running the iPad app)" : " (not a Mac)")
                  + (keyCommandsSaid != nil ? ", as -SillMacKeyCommands says" : ProcessInfo.processInfo.isiOSAppOnMac
                     ? ", as Send ⌘ Shortcuts says" : ""))
        }
        #endif
        return claims
    }

    #if DEBUG
    /// DEBUG `-SillMacKeyCommands 0|1`, read at each ask: the commands off or on for a run, whatever the switch says.
    private static var keyCommandsSaid: Bool? { UserDefaults.standard.string(forKey: "SillMacKeyCommands").map { $0 == "1" } }
    /// What the console last said of `claimsShortcuts`, so it speaks at the first ask and at each change only.
    private static var claimsSaid: Bool?
    #else
    private static var keyCommandsSaid: Bool? { nil }
    #endif

    /// This view takes Esc and priority `⌘` shortcuts: it is first responder (it holds the keyboard), and
    /// no EscapeKey is on screen in its window (the tour, the pairing overlay, the Settings panel, whose
    /// Esc closes them). Only its own window's: Settings open in another Sill window, behind this one,
    /// never sees a key pressed here. A leaf view is in the responder chain only while it is first
    /// responder, so this says again what the chain does.
    private var takesEscape: Bool { isFirstResponder && !composition.isComposing && !EscapeKey.onScreen(in: window) }

    override var keyCommands: [UIKeyCommand]? {
        guard takesEscape else { return super.keyCommands }
        return (super.keyCommands ?? []) + Self.escapeCommands + (Self.claimsShortcuts ? Self.shortcutCommands : [])
    }

    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        if action == #selector(InputOverlayView.escapeKeyCommand(_:)) { return takesEscape }
        // A ⌘ shortcut's command only while the commands are claimed: Send ⌘ Shortcuts turned off acts at once,
        // even on a command UIKit still holds from before.
        if action == #selector(InputOverlayView.shortcutKeyCommand(_:)) { return takesEscape && Self.claimsShortcuts }
        return super.canPerformAction(action, withSender: sender)
    }

    /// Esc to the Mac, down and up at once with the command's modifiers, through `ForwardedKeys` as a
    /// pressed key goes; nothing when its press came first (its own up follows).
    @objc private func escapeKeyCommand(_ command: UIKeyCommand) {
        sendKeyCommand(usage: HIDKey.escape, modifiers: UInt64(command.modifierFlags.rawValue))
    }

    /// A `⌘` shortcut to the Mac (#129), down and up at once with the command's modifiers, as the key a US
    /// keyboard types its character with (`ForwardedKeys.shortcutCommandKeys`), through `ForwardedKeys` as
    /// a pressed key goes; nothing when its press came first (its own key, and its own up, follow).
    @objc private func shortcutKeyCommand(_ command: UIKeyCommand) {
        guard let usage = ForwardedKeys.shortcutUsage(forInput: command.input) else { return }
        sendKeyCommand(usage: usage, modifiers: UInt64(command.modifierFlags.rawValue),
                       via: "keyCommand \"\(command.input ?? "")\"")
    }

    /// A key command's key to the Mac, down and up at once; `via`, the channel the `hwkey:` line names.
    private func sendKeyCommand(usage: UInt16, modifiers: UInt64, via channel: String = "keyCommand") {
        guard takesEscape else { return }
        // The modifiers a keyboard holds, as this device maps them, and those waiting on the key row.
        let modifiers = keyMap.flags(modifiers, option: Self.optionAsCommand, role: { capsLockRole(keyTyping) }) | latchedModifiers.rawValue
        let events = forwarded.commanded(usage, modifiers: modifiers, at: ProcessInfo.processInfo.systemUptime)
        Self.hwkey(usage, down: true, via: channel, modifiers: modifiers,
                   to: events.isEmpty ? "already down through pressesBegan" : "to the Mac")
        guard !events.isEmpty else { return }
        setOwnPointer(nil, .none)
        forgetTyped()
        events.forEach(send)
        consumeLatch()
    }

    /// DEBUG: every hardware key this view sees, and which way it went ("hwkey: usage 41 down via
    /// keyCommand (shift): to the Mac"), so a device shows which channel delivered Esc; `note`, what more
    /// the line says (who types, the keys a switch let go), is made only in a Debug build.
    static func hwkey(_ usage: UInt16, down: Bool, via channel: String, modifiers: UInt64? = nil, to outcome: String? = nil,
                      note: @autoclosure () -> String? = nil) {
        #if DEBUG
        var line = "hwkey: usage \(usage) \(down ? "down" : "up") via \(channel)"
        if let modifiers { line += " (" + InputOverlayView.modifierNames(modifiers) + ")" }
        if let outcome { line += ": " + outcome }
        if let note = note() { line += "; " + note }
        print(line)
        #endif
    }

    /// DEBUG: each call iPadOS's text system makes here and what went to the Mac ("textinput:
    /// setMarkedText "ㄋㄧˇ" (3,0)", "textinput: sent "你""), so a device shows what an input method or
    /// dictation did (#138). Nothing in a Release build.
    static func textinput(_ line: @autoclosure () -> String) {
        #if DEBUG
        print("textinput: " + line())
        #endif
    }

    #if DEBUG
    static func modifierNames(_ modifiers: UInt64) -> String {
        let names = [(KeyModifiers.capsLock, "caps lock"), (.control, "control"), (.option, "option"), (.shift, "shift"),
                     (.command, "command")]
            .filter { modifiers & $0.0.rawValue != 0 }.map(\.1)
        return names.isEmpty ? "none" : names.joined(separator: "+")
    }
    #endif

    // MARK: - Hardware keys

    // The split between the two keyboard paths, which must not overlap or everything is typed twice:
    //
    //   • Raw path (`.key`): the keys go to the Mac as keys, down and up, as from a keyboard plugged
    //     into it, so it repeats a held one at its own Delay Until Repeat and Key Repeat Rate (KeyRepeat,
    //     on the host) and its own layout and dead keys make the characters. Always: what the text path
    //     never delivers, the arrows, escape, the function keys, home/end/page up/down, forward delete, ⌘,
    //     ⌃ and ⌥ themselves, *any* key while command, control or option is held, because those
    //     combinations are shortcuts (⌘S, ⌃A, ⌥←) and never reach `insertText` (but for ⌥ with an ISO
    //     keyboard's extra key to a Mac without them, below: ForwardedKeys.isoTyped), and return and tab with
    //     shift, which the text path would hand over as a bare "\n" and "\t" (⇧Return a plain Return on
    //     the Mac). And while the Mac types the characters (`KeyTyping.keys`: it says it repeats held keys,
    //     the keyboard selected on the iPad types the Latin alphabet directly, nothing is composed and no
    //     modifier is latched), every key that types one too: the letters, digits, punctuation, Space,
    //     Delete, Return, Tab and Shift (ForwardedKeys.characterUsages), which iPadOS's text system then
    //     never sees (#162: it typed a held letter once and gave it its accent popover, and repeated Delete
    //     and Space at its own timing, each repeat a separate press on the Mac).
    //
    //   • Text path (`insertText` / `deleteBackward`, and an input method's and dictation's marked text
    //     and corrections: `TextComposition`) owns the rest: every key that produces characters while
    //     iPadOS's text system types them (`KeyTyping.text`: a Mac from before key repeat, a keyboard in
    //     another script, an input method's, while the key row has a modifier latched), with or without
    //     shift, and return and tab without it, and the few character keys no Sill for Mac has (the
    //     keypad, the ISO keyboards' extra keys) and Caps Lock whoever types (but where Settings › Caps Lock
    //     makes it the Mac's switch or the Hyper key: HardwareKeyMap), and ⌥ with those ISO keys for
    //     a Mac that has not said it has them (`macHasISOKeys`: a Spanish keyboard's ⌥º, the backslash,
    //     which a Mac before them dropped as a key). Those arrive already
    //     composed — shifted, dead-keyed, chosen from an input method's candidates, dictated — which is
    //     exactly what we want to send as `.text`, as iPadOS types it: the Mac never repeats a key the
    //     text system takes (iPadOS types a held letter once, and repeats Delete and Space itself). While
    //     an input method composes, every key is the text path's (`KeyTyping.composing`, `pressesBegan`).
    //
    // Which path a key takes is decided when it goes down (ForwardedKeys.goesAsKey), and its up takes the
    // same one whatever the flags or the keyboard say by then (ForwardedKeys): ⌘'s own release and a key
    // let go after ⌘ reach the Mac, a letter held while the keyboard switches comes up where it went down,
    // and a key the text system took never sends a stray up. Presses we do not take are handed to super
    // so the text input system still sees them.

    /// The hardware keys down on the Mac, so each one's up follows its down.
    private var forwarded = ForwardedKeys()

    /// A keyboard switch (⌃Space, Caps Lock) gone down that iPadOS has not yet said arrived: until something tells what it
    /// did, `textInputMode` may be the keyboard before, so the text system types (KeyboardSwitchWait).
    private var switchWait = KeyboardSwitchWait()

    /// What the keyboard's ⌥ and Caps Lock are to the Mac (HardwareKeyMap, issues #549 and #482), and whether a change
    /// of the iPad's keyboard is the Mac's to follow (`inputModeChanged`).
    private var keyMap = HardwareKeyMap()
    private var follow = InputSourceFollow()

    /// Use Option as ⌘ and Caps Lock (Settings › This iPad › Keys), read as each key goes down.
    private static var optionAsCommand: OptionAsCommand { .stored(UserDefaults.standard.string(forKey: OptionAsCommand.key)) }
    private static var capsLockUse: CapsLockUse {
        .acting(.stored(UserDefaults.standard.string(forKey: CapsLockUse.key)), isiOSAppOnMac: ProcessInfo.processInfo.isiOSAppOnMac)
    }

    /// What Caps Lock is now (HardwareKeyMap.role), with who types the characters.
    private func capsLockRole(_ typing: KeyTyping) -> HardwareKeyMap.Role {
        HardwareKeyMap.role(Self.capsLockUse, mac: macSwitching(), macTypes: typing == .keys,
                            deviceSwitches: KeyboardSwitchWait.maySwitch(usage: HardwareKeyMap.capsLock, modifiers: 0,
                                                                         keyboards: UITextInputMode.activeInputModes.compactMap(\.primaryLanguage)))
    }

    /// The Mac types all the hardware keyboard does (CapsLockUse.mac): the iPad's own keyboards are left out.
    private var macTypesAll: Bool { HardwareKeyMap.macTypesAll(Self.capsLockUse, mac: macSwitching()) }

    /// A hardware key as the Mac is to have it (HardwareKeyMap), sending first what goes before it: the Mac's input
    /// source switched, the Hyper key's four. Nil when nothing more comes of it: Caps Lock where it is one of those,
    /// which iPadOS's text system is not given either, so it switches no keyboard of the iPad's.
    private func macKey(for usage: UInt16, modifiers: UInt64, down: Bool, at time: Double, via channel: String, typing: KeyTyping,
                        cancelled: Bool) -> HardwareKeyMap.Change.Key? {
        let change = down ? keyMap.pressed(usage, modifiers: modifiers, at: time, option: Self.optionAsCommand, role: { capsLockRole(typing) })
                          : keyMap.released(usage, at: time, cancelled: cancelled)
        if change.switchesMac {
            send(.inputSource(language: nil))
            Self.hwkey(HardwareKeyMap.capsLock, down: down, via: channel, to: "the Mac's input source switches")
        }
        if let hyper = change.hyper {
            if hyper { forgetTyped() }
            forwarded.hyper(HardwareKeyMap.hyper, down: hyper).forEach(send)
            Self.hwkey(usage, down: down, via: channel, to: "to the Mac as the Hyper key, ⌃⇧⌥⌘")
        } else if change.key == nil {
            Self.hwkey(usage, down: down, via: channel, modifiers: modifiers, to: "Caps Lock, kept from iPadOS's keyboards")
        } else if let key = change.key, key.usage != usage {
            Self.hwkey(usage, down: down, via: channel, to: "to the Mac as usage \(key.usage): Use Option as ⌘")
        }
        return change.key
    }

    /// Each press to the Mac as a key (`send`) or back to the text system (returned, for super), by
    /// ForwardedKeys: a key going down by `typing` (who types the characters now), a key coming up the way
    /// its down went.
    private func forward(_ presses: Set<UIPress>, down: Bool, via channel: String, typing: KeyTyping = .text,
                         cancelled: Bool = false) -> Set<UIPress> {
        var unhandled: Set<UIPress> = []
        let macTypesAll = down && self.macTypesAll
        for press in presses {
            guard let key = press.key else { unhandled.insert(press); continue }
            // ⌥ as ⌘, and Caps Lock where it is the Mac's or Hyper (HardwareKeyMap): what follows goes by the key the
            // Mac is to have.
            guard let mapped = macKey(for: UInt16(key.keyCode.rawValue), modifiers: UInt64(key.modifierFlags.rawValue), down: down,
                                      at: press.timestamp, via: channel, typing: typing, cancelled: cancelled) else { continue }
            let usage = mapped.usage
            let modifiers = mapped.modifiers
            #if DEBUG
            // `-SillEscViaCommand 1`: this view leaves Esc to the text system, as a device that keeps it
            // from pressesBegan does, so the simulator's Esc fires the key command instead.
            if usage == HIDKey.escape, Self.escViaCommand {
                Self.hwkey(usage, down: down, via: channel, modifiers: modifiers, to: "handed on (-SillEscViaCommand)")
                unhandled.insert(press)
                continue
            }
            #endif
            // ⌃Space with keyboards in two languages or more set up in iOS Settings: iPadOS's switch
            // between them (to Zhuyin, say), never the Mac's; with one, the Mac's shortcut, as before
            // (TextInputRules.isKeyboardSwitch, #138). At the press only: its release follows it, to the
            // text system unless the press went to the Mac (`forwarded`). The Mac never hears this Space go
            // down, which on a Mac stops the key repeating before it: the keys held down on the Mac but
            // the modifiers come up now (ForwardedKeys.keyboardSwitch), or a letter held across the switch
            // went on repeating there, as ⌃P while ⌃ was down.
            // Not while the Mac types all the keyboard does (`macTypesAll`): its own shortcut then, as from its keyboard.
            if down, !macTypesAll, TextInputRules.isKeyboardSwitch(usage: usage, modifiers: modifiers,
                                                     keyboards: UITextInputMode.activeInputModes.compactMap(\.primaryLanguage)) {
                switchWait.pressed(at: press.timestamp, capsLock: false)
                let ups = forwarded.keyboardSwitch()
                ups.forEach(send)
                Self.hwkey(usage, down: down, via: channel, modifiers: modifiers, to: "iPadOS's keyboard switch",
                           note: ups.isEmpty ? nil : "let go on the Mac: " + ups.map { event -> String in
                               if case .key(let u, _, _) = event { return "usage \(u)" } else { return "\(event)" } }.joined(separator: ", "))
                unhandled.insert(press)
                continue
            }
            // A press that may switch keyboards (Caps Lock too, which stays the text system's): the keys
            // after it go to the text system until something says what it did (KeyboardSwitchWait).
            if down, !macTypesAll, KeyboardSwitchWait.maySwitch(usage: usage, modifiers: modifiers,
                                                  keyboards: UITextInputMode.activeInputModes.compactMap(\.primaryLanguage)) {
                switchWait.pressed(at: press.timestamp, capsLock: usage == KeyboardSwitchWait.capsLock)
            }
            // A letter typed right after a switch, which the text system had first and the Mac has as a key now
            // (`typedInSwitch`): both hear it come up.
            let shared = !down && switchWait.released(usage, at: press.timestamp)
            let isoKeys = down && macHasISOKeys()
            let outcome = down ? forwarded.pressed(usage, modifiers: modifiers, at: press.timestamp, typing: typing, macHasISOKeys: isoKeys,
                                                   macHasLanguageKeys: macHasLanguageKeys())
                               : forwarded.released(usage)
            switch RowTyping.carrying(latchedModifiers, outcome) {
            case .send(let event):
                if down { forgetTyped(); if KeyModifiers.flag(forKey: usage) == nil { consumeLatch() } }
                send(event)
                if shared { unhandled.insert(press) }
                Self.hwkey(usage, down: down, via: channel, modifiers: modifiers, to: "to the Mac" + (shared ? " and the text system" : ""),
                           note: down ? typingNote(typing) : nil)
            case .text:
                // Only the switch waited for keeps this key from the Mac: what the text system types of it may say more.
                let now = ProcessInfo.processInfo.systemUptime
                if down, macRepeatsKeys(), latchedModifiers.isEmpty, switchWait.waiting(at: now) {
                    switchWait.gave(usage, characters: key.characters, modifiers: modifiers, at: now,
                                    keyboards: UITextInputMode.activeInputModes.compactMap(\.primaryLanguage))
                }
                unhandled.insert(press)
                Self.hwkey(usage, down: down, via: channel, modifiers: modifiers, to: "the text system's",
                           note: !down ? nil : ForwardedKeys.isoTyped(usage, modifiers: modifiers, macHasISOKeys: isoKeys)
                               ? "iPadOS types it: this Mac has no key for it (keyRepeat under 2)" : typingNote(typing))
            case .swallow:
                Self.hwkey(usage, down: down, via: channel, modifiers: modifiers, to: "the key command sent it")
            }
        }
        return unhandled
    }

    #if DEBUG
    private static let escViaCommand = UserDefaults.standard.bool(forKey: "SillEscViaCommand")
    #endif

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        // A hardware key hides this device's pointer, as typing does (`setOwnPointer`).
        if presses.contains(where: { $0.key != nil }) { setOwnPointer(nil, .none) }
        // Capitals turned since the key before Caps Lock: that press switched no keyboard, and none is waited for.
        for press in presses {
            guard let key = press.key else { continue }
            switchWait.key(UInt16(key.keyCode.rawValue), modifiers: UInt64(key.modifierFlags.rawValue), at: press.timestamp)
        }
        // Who types the characters, as these keys go down (KeyTyping). While an input method composes,
        // every key is its own: the arrows move through its candidates, Return chooses, Esc does what that
        // input method does with it. None reaches the Mac until the composition is chosen.
        let typing = keyTyping
        if typing == .composing {
            #if DEBUG
            for press in presses {
                guard let key = press.key else { continue }
                Self.hwkey(UInt16(key.keyCode.rawValue), down: true, via: "pressesBegan", modifiers: UInt64(key.modifierFlags.rawValue),
                           to: "the text system's", note: typingNote(typing))
            }
            #endif
            super.pressesBegan(presses, with: event)
            return
        }
        let unhandled = forward(presses, down: true, via: "pressesBegan", typing: typing)
        // A Return pressed that the text system types is the person's: with Dictated Line Breaks on, the
        // Return it hands over goes at once as Return (`SoftNewlines.Gate.expectsHandReturn`).
        if unhandled.contains(where: { $0.key.map { SoftNewlines.isReturnKey(UInt16($0.keyCode.rawValue)) } ?? false }) {
            softNewlinesGate.expectsHandReturn = true
        }
        if !unhandled.isEmpty { super.pressesBegan(unhandled, with: event) }
    }

    /// Who types a hardware keyboard's characters as a key goes down now (KeyTyping): the Mac, as keys,
    /// while it repeats held keys, the keyboard selected on the iPad types the Latin alphabet directly and
    /// nothing is composed or latched on the key row; else iPadOS's text system, or the input method
    /// composing.
    private var keyTyping: KeyTyping {
        // As a Latin keyboard's, whichever is selected, while the Mac types all the keyboard does, and from the first letter
        // that says a switch went to one (KeyboardSwitchWait.typed) until iPadOS says so.
        let all = macTypesAll, now = ProcessInfo.processInfo.systemUptime
        return KeyTyping.of(inputMode: all || switchWait.inLatin(at: now) ? "en" : textInputMode?.primaryLanguage,
                            keyboards: UITextInputMode.activeInputModes.compactMap(\.primaryLanguage),
                            composing: composition.isComposing, latched: !latchedModifiers.isEmpty, macRepeats: macRepeatsKeys(),
                            switching: !all && switchWait.waiting(at: now))
    }

    #if DEBUG
    /// DEBUG: who types and why, for the hwkey line of a key going down ("the Mac types: en-US").
    private func typingNote(_ typing: KeyTyping) -> String {
        let keyboard = textInputMode?.primaryLanguage ?? "no keyboard selected"
        switch typing {
        case .keys: return "the Mac types: " + (macTypesAll ? "all of it, whatever keyboard is selected (Caps Lock switches the Mac only)"
                                                : switchWait.inLatin(at: ProcessInfo.processInfo.systemUptime) ? "a letter said the switch went to a Latin keyboard (was \(keyboard))" : keyboard)
        case .text:
            if !macRepeatsKeys() { return "iPadOS types: the Mac repeats no key (a Sill for Mac before key repeat)" }
            if !latchedModifiers.isEmpty { return "iPadOS types: a modifier latched on the key row" }
            if switchWait.waiting(at: ProcessInfo.processInfo.systemUptime) { return "iPadOS types: a keyboard switch not yet arrived (was " + keyboard + ")" }
            return "iPadOS types: " + keyboard
        case .composing: return "the input method composes"
        }
    }
    #else
    private func typingNote(_ typing: KeyTyping) -> String { "" }
    #endif

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        let unhandled = forward(presses, down: false, via: "pressesEnded")
        if !unhandled.isEmpty { super.pressesEnded(unhandled, with: event) }
    }

    /// A press cancelled (the app going to the background, the keyboard disconnected): its key comes
    /// up on the Mac as if released, so neither it nor a modifier stays down there.
    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        let unhandled = forward(presses, down: false, via: "pressesCancelled", cancelled: true)
        if !unhandled.isEmpty { super.pressesCancelled(unhandled, with: event) }
    }

    /// Every hardware key still down on the Mac comes up: this view no longer takes keys (the Settings
    /// panel took the keyboard, the tour showed) or is leaving the screen, and UIKit sends it no
    /// release for them.
    private func releaseForwardedKeys() {
        for up in forwarded.releaseAll() { send(up) }
        keyMap.letGo()
        switchWait.letGo()
    }
}

// MARK: - Text input (#138)

/// What iPadOS's text system edits (`TextComposition`): an input method's composition, shown over the
/// picture and sent once chosen, and dictation's text and corrections. The caret is always at the end;
/// the Mac's own caret is wherever it is there.
extension InputOverlayView {
    /// An offset into the document, and the document it was taken in (`TextComposition.generation`):
    /// one taken before a forget or a trim is stale, whatever its offset.
    final class Position: UITextPosition {
        let offset: Int
        let generation: Int
        init(_ offset: Int, _ generation: Int) { self.offset = offset; self.generation = generation }
    }

    final class Range: UITextRange {
        let range: NSRange
        let generation: Int
        init(_ range: NSRange, _ generation: Int) { self.range = range; self.generation = generation }
        override var start: UITextPosition { Position(range.location, generation) }
        override var end: UITextPosition { Position(range.location + range.length, generation) }
        override var isEmpty: Bool { range.length == 0 }
    }

    /// The offsets `range` spans, lower first, as the text system holds them, and the oldest document
    /// either end was taken in: an older one than now when it took them before what was typed was
    /// forgotten (`forgetTyped`) or trimmed, which `TextComposition.replace` judges.
    private func offsets(_ range: UITextRange) -> (range: NSRange, generation: Int)? {
        guard let start = range.start as? Position, let end = range.end as? Position else { return nil }
        let lower = max(min(start.offset, end.offset), 0), upper = max(start.offset, end.offset, 0)
        return (NSRange(location: lower, length: upper - lower), min(start.generation, end.generation))
    }

    func text(in range: UITextRange) -> String? {
        guard let range = offsets(range)?.range else { return nil }
        note("read", range: range.length)
        let length = lead.length + composition.length
        let lower = min(range.location, length), upper = min(range.location + range.length, length)
        return (lead.shown + composition.document as NSString).substring(with: NSRange(location: lower, length: upper - lower))
    }

    func replace(_ range: UITextRange, withText text: String) {
        guard let (asked, taken) = offsets(range) else { return }
        // Of the characters iOS was told stand before what was typed (SentenceLead) nothing is the Mac's.
        if lead.isBackspace(asked, with: text) { return deleteBackward() }
        let range = lead.fromSystem(asked), text = lead.own(text, for: asked)
        note("replace", text: text, range: range.length)
        refreshGate()
        Self.textinput("replace (\(range.location),\(range.length)) with \(text.debugDescription)"
                       + (composition.refusal(range, with: text, taken: taken).map {
                            ", \($0.rawValue): " + (softNewlinesGate.enabled && $0 == .final ? "those lines stay" : "nothing sent") } ?? ""))
        setOwnPointer(nil, .none)
        let now = ProcessInfo.processInfo.systemUptime
        typedActions(softNewlinesGate.replace(range, with: text, taken: taken, in: &composition, at: now))
        syncSoftNewlinesTimer()
    }

    var selectedTextRange: UITextRange? {
        get { Range(lead.toSystem(composition.selectedRange), composition.generation) }
        set {
            // What the text system selects of what was typed is kept for its next edit, which replaces it
            // (Korean's syllables built again, a backspace's character: TextComposition.selection); a caret
            // moved without a selection stays at the end, as the Mac's caret cannot be moved from here. A
            // range taken before a forget or a trim points at nothing now.
            guard let (told, taken) = newValue.flatMap(offsets) else { return }
            let asked = lead.fromSystem(told)
            note("select", range: asked.length)
            if softNewlinesGate.hasPendingReturn {
                typedActions(softNewlinesGate.willSelect(in: &composition))
                syncSoftNewlinesTimer()
            }
            guard taken == composition.generation else {
                Self.textinput("selectedTextRange (\(asked.location),\(asked.length)) asked for, taken before a forget: not taken")
                return
            }
            composition.select(asked)
            if asked != composition.selectedRange {
                Self.textinput("selectedTextRange (\(asked.location),\(asked.length)) asked for, not taken: "
                               + (composition.isComposing ? "the input method composes"
                                  : asked.length > 0 && asked.location + asked.length <= composition.fence
                                    ? "it is all before a Return or a Tab typed, the caret stays at the end"
                                    : "the caret stays at the end"))
            } else if composition.selection != nil {
                Self.textinput("selected (\(asked.location),\(asked.length)) of what was typed, for the next edit")
            }
        }
    }

    var markedTextRange: UITextRange? { composition.markedRange.map { Range(lead.toSystem($0), composition.generation) } }

    func setMarkedText(_ markedText: String?, selectedRange: NSRange) {
        note("setMarkedText", text: markedText ?? "")
        Self.textinput("setMarkedText \(markedText?.debugDescription ?? "nil") (\(selectedRange.location),\(selectedRange.length))")
        switchWait.dealt(composes: true)
        setOwnPointer(nil, .none)
        refreshGate()
        let now = ProcessInfo.processInfo.systemUptime
        typedActions(softNewlinesGate.setMarked(markedText, selected: selectedRange, in: &composition, at: now))
        syncSoftNewlinesTimer()
    }

    func unmarkText() {
        note("unmarkText")
        Self.textinput("unmarkText" + (composition.isComposing ? "" : ", nothing composed"))
        refreshGate()
        let now = ProcessInfo.processInfo.systemUptime
        typedActions(softNewlinesGate.unmark(in: &composition, at: now))
        syncSoftNewlinesTimer()
    }

    var beginningOfDocument: UITextPosition { Position(0, composition.generation) }
    var endOfDocument: UITextPosition { Position(lead.length + composition.length, composition.generation) }

    func textRange(from fromPosition: UITextPosition, to toPosition: UITextPosition) -> UITextRange? {
        guard let from = fromPosition as? Position, let to = toPosition as? Position else { return nil }
        return Range(NSRange(location: min(from.offset, to.offset), length: abs(to.offset - from.offset)),
                     min(from.generation, to.generation))
    }

    func position(from position: UITextPosition, offset: Int) -> UITextPosition? {
        guard let position = position as? Position else { return nil }
        let new = position.offset + offset
        return (0...lead.length + composition.length).contains(new) ? Position(new, position.generation) : nil
    }

    func position(from position: UITextPosition, in direction: UITextLayoutDirection, offset: Int) -> UITextPosition? {
        self.position(from: position, offset: direction == .left || direction == .up ? -offset : offset)
    }

    func compare(_ position: UITextPosition, to other: UITextPosition) -> ComparisonResult {
        let a = (position as? Position)?.offset ?? 0, b = (other as? Position)?.offset ?? 0
        return a < b ? .orderedAscending : a > b ? .orderedDescending : .orderedSame
    }

    func offset(from: UITextPosition, to toPosition: UITextPosition) -> Int {
        ((toPosition as? Position)?.offset ?? 0) - ((from as? Position)?.offset ?? 0)
    }

    func position(within range: UITextRange, farthestIn direction: UITextLayoutDirection) -> UITextPosition? {
        direction == .left || direction == .up ? range.start : range.end
    }

    func characterRange(byExtending position: UITextPosition, in direction: UITextLayoutDirection) -> UITextRange? {
        direction == .left || direction == .up ? textRange(from: beginningOfDocument, to: position)
            : textRange(from: position, to: endOfDocument)
    }

    func baseWritingDirection(for position: UITextPosition, in direction: UITextStorageDirection) -> NSWritingDirection { .natural }
    func setBaseWritingDirection(_ writingDirection: NSWritingDirection, for range: UITextRange) {}

    /// Where an input method's candidates go with a hardware keyboard: beside the composition label.
    func firstRect(for range: UITextRange) -> CGRect { compositionLabel.isHidden ? caretRect(for: endOfDocument) : compositionLabel.frame }
    func caretRect(for position: UITextPosition) -> CGRect {
        let anchor = compositionLabel.isHidden ? compositionAnchor : compositionLabel.frame
        return CGRect(x: anchor.maxX, y: anchor.minY, width: 2, height: max(anchor.height, 24))
    }
    func selectionRects(for range: UITextRange) -> [UITextSelectionRect] { [] }
    func closestPosition(to point: CGPoint) -> UITextPosition? { endOfDocument }
    func closestPosition(to point: CGPoint, within range: UITextRange) -> UITextPosition? { range.end }
    func characterRange(at point: CGPoint) -> UITextRange? { nil }

    /// The top middle of the picture, where the composition shows.
    private var compositionAnchor: CGRect {
        let rect = videoRect
        let area = rect.width > 0 ? rect : bounds
        return CGRect(x: area.midX, y: area.minY + 16, width: 0, height: 0)
    }

    /// A switch made with the hardware keyboard, now to `selected`: the Mac's input source follows it (issue #482), before
    /// anything typed with the new keyboard, whose keys wait for this too (KeyboardSwitchWait).
    private func followSwitch(to selected: String?, at now: Double) {
        guard let language = follow.changed(to: selected, at: now, pressed: switchWait.recent(at: now), hardware: holdsForHardwareKeyboard),
              isFirstResponder, Self.capsLockUse.macFollows, macSwitching().takesInputSource else { return }
        send(.inputSource(language: language))
        Self.textinput("the Mac's input source follows: \(language)")
    }

    /// The keyboard just switched (⌃Space, the Globe key): its name, for a second. Not Emoji's or
    /// dictation's, which are no keyboard typed with (TextInputRules.isKeyboard).
    @objc func inputModeChanged() {
        followSwitch(to: textInputMode?.primaryLanguage, at: ProcessInfo.processInfo.systemUptime)
        // The switch arrived: `textInputMode` is the new keyboard, which decides again who types.
        switchWait.changed()
        // A switch while the keyboard is up, the emoji key's too (its input mode unchanged): the keyboard is
        // read again (KeyboardFrameMonitor).
        if isFirstResponder { KeyboardFrameMonitor.shared.modeChanged(to: textInputMode?.primaryLanguage) }
        Self.textinput("the keyboard is now " + (textInputMode?.primaryLanguage ?? "unknown") + (isFirstResponder ? "" : " (not first responder)")
                       + "; a hardware keyboard's characters: " + typingNote(keyTyping))
        guard isFirstResponder, !composition.isComposing, let language = textInputMode?.primaryLanguage,
              TextInputRules.isKeyboard(language) else { return }
        place(Locale.current.localizedString(forIdentifier: language) ?? language)
        let shown = compositionLabel.text
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            guard let self, !self.composition.isComposing, self.compositionLabel.text == shown else { return }
            self.compositionLabel.isHidden = true
        }
    }

    /// The composition label: the marked text while an input method composes, hidden otherwise.
    func showComposition() {
        guard let marked = composition.marked else { compositionLabel.isHidden = true; return }
        place(marked)
    }

    /// The composition label, showing `text` at the top middle of the picture.
    private func place(_ text: String) {
        compositionLabel.text = text
        layoutCompositionLabel()
        compositionLabel.isHidden = false
        bringSubviewToFront(compositionLabel)
    }

    /// The composition label's frame for its text, at the top middle of the picture.
    private func layoutCompositionLabel() {
        let size = compositionLabel.sizeThatFits(CGSize(width: bounds.width - 32, height: .greatestFiniteMagnitude))
        let anchor = compositionAnchor
        let width = min(size.width, bounds.width - 32)
        compositionLabel.frame = CGRect(x: min(max(anchor.minX - width / 2, 16), bounds.width - 16 - width),
                                        y: anchor.minY, width: width, height: size.height)
    }
}

extension InputOverlayView: UIPointerInteractionDelegate {
    /// iPadOS's pointer is hidden where the sprite stands in for it (`mouseShown`), and is its own everywhere else.
    func pointerInteraction(_ interaction: UIPointerInteraction, regionFor request: UIPointerRegionRequest, defaultRegion: UIPointerRegion) -> UIPointerRegion? {
        mouseShown && normalized(request.location, clamped: false) != nil ? defaultRegion : nil
    }

    func pointerInteraction(_ interaction: UIPointerInteraction, styleFor region: UIPointerRegion) -> UIPointerStyle? { .hidden() }
}

/// Scribble never writes here: the Apple Pencil is the Mac's mouse over the picture (`touchesBegan`),
/// and its strokes are clicks and drags, never handwriting.
extension InputOverlayView: UIScribbleInteractionDelegate {
    func scribbleInteraction(_ interaction: UIScribbleInteraction, shouldBeginAt location: CGPoint) -> Bool { false }
}

/// A label with room around its text.
private final class PaddedLabel: UILabel {
    private let insets = UIEdgeInsets(top: 6, left: 12, bottom: 6, right: 12)
    override func drawText(in rect: CGRect) { super.drawText(in: rect.inset(by: insets)) }
    override func sizeThatFits(_ size: CGSize) -> CGSize {
        let fits = super.sizeThatFits(CGSize(width: size.width - insets.left - insets.right, height: size.height))
        return CGSize(width: fits.width + insets.left + insets.right, height: fits.height + insets.top + insets.bottom)
    }
}

/// Who holds the keyboard on the stream screen: the stream screen's Keyboard button, the Settings
/// panel, the tour and the pairing overlay reach the overlay's first responder through this, and it
/// takes the keyboard by itself while a hardware keyboard is attached (HardwareKeyboardPolicy, which it
/// owns; docs/hardware-keyboard-plan.md §2). One per stream screen, so it outlives a rotation (whose
/// other layout's input view becomes `view`); a new session's screen makes a new one.
final class InputOverlayProxy {
    /// The current input view: the one the layout on screen made last. Another's events (a rotation's
    /// old view resigning on its way out) change nothing here.
    weak var view: InputOverlayView?
    /// The rule, and what it was told.
    private(set) var policy = HardwareKeyboardPolicy(attached: HardwareKeyboardMonitor.shared.attached,
                                                     standing: KeyboardShowPath.standing)
    /// The person's own keyboard came up or went: the Keyboard button lights, the tour counts it.
    /// The hardware keyboard's holding never calls it.
    var onOwnChange: ((Bool) -> Void)?

    /// Keyboard for Text Fields: when the person's keyboard comes up and goes away by itself (TextFieldKeyboard). Told of
    /// every change of it, and who made it (`mover`).
    private(set) lazy var textFields = TextFieldKeyboardLink(self)
    private var mover = TextFieldKeyboard.Cause.person
    /// Autocorrect and Suggestions: what the person's keyboard is asked for where the Mac's keyboard is now.
    private(set) lazy var suggestions = SystemSuggestionsLink(self)

    /// The Keyboard button (and the portrait key row's keyboard cap).
    func toggleKeyboard() { change("the Keyboard button") { $0.toggled() } }
    /// Full Screen takes the person's keyboard down with the controls, and brings it back with them (`setKeyboard`).
    func putKeyboardAside() { change("put aside with the controls", by: .aside) { $0.isOwn ? $0.toggled() : [] } }
    /// Keyboard for Text Fields' own steps, as the Keyboard button's.
    func byItself(up: Bool) {
        change(up ? "a text field on the Mac" : "the cursor left the text field", by: .rule) { up ? $0.shown(true) : $0.isOwn ? $0.toggled() : [] }
    }
    /// Takes the keyboard down or puts the person's back, and with it hardware-key forwarding to the
    /// Mac: the overlay forwards keys only while it is first responder. The Settings panel takes it
    /// down while open, so Esc reaches its Done button instead of the Mac, and puts the person's back
    /// after (a hardware keyboard's hold comes back by itself, `takers`).
    func setKeyboard(shown: Bool) {
        if shown, !textFields.rule.comesBack { return }     // it was a text field's, and the cursor left it meanwhile
        if shown, textFields.ownKeyboard { return }         // folded meanwhile: Laptop Keyboard is the keyboard now
        change(shown ? "the person's keyboard back" : "taken down", by: .aside) { $0.shown(shown) }
    }
    /// Laptop Keyboard has the lower half from now on: a keyboard of iOS's that is up goes (LaptopKeyboardPlace).
    func makeWay() { change("Laptop Keyboard's place", by: .rule) { $0.madeWay() } }
    /// A hardware keyboard attached or the last one went (HardwareKeyboardMonitor).
    func update(attached: Bool) {
        change(attached ? "a keyboard attached" : "the keyboard went") { $0.keyboard(attached: attached) }
        suggestions.follow()
        if attached { view?.takeFocus() }       // held already (the standing hold, or the person's own): iPadOS has a focus to give now
    }
    /// What is open over the stream that takes the keyboard (StreamScreen).
    func update(takers: Set<HardwareKeyboardPolicy.Taker>) {
        change(takers.isEmpty ? "nothing open" : takers.map(\.rawValue).sorted().joined(separator: ", ") + " open") { $0.takers(takers) }
    }
    /// Something that may move the Mac's caret is going to the Mac, from anywhere on the stream screen
    /// (StreamClient.onCaretMayMove, before it goes out: the portrait trackpad's clicks, the key row's
    /// keys, a pick, a menu item, a gesture, and the input view's own clicks and keys), or the streamed
    /// source changed: what an input method is still composing goes to the Mac first, as it stands, and
    /// the input view forgets what it remembers of what was typed (#138, `forgetTyped`), so a correction
    /// dictation makes later never backspaces where the caret is now.
    func caretMayHaveMoved() { view?.forgetTyped() }

    // From the view (only the current one counts)

    func joined(_ view: InputOverlayView) {
        guard view === self.view else { return }
        // A turn later: SwiftUI is still placing the view, and a first responder taken mid-update can
        // be lost to the old layout's teardown.
        DispatchQueue.main.async { [weak self, weak view] in
            guard let self, let view, view === self.view, view.window != nil else { return }
            self.change("an input view in a window") { $0.joined() }
        }
    }

    func left(_ view: InputOverlayView) {
        guard view === self.view else { return }
        change("the input view left its window") { $0.left(); return [] }
    }

    func unpromptedKindIsAutomatic(for view: InputOverlayView) -> Bool {
        view === self.view && policy.unpromptedKind == .automatic
    }

    func became(_ view: InputOverlayView, automatic: Bool?) {
        guard view === self.view else { return }
        change(automatic == nil ? "UIKit gave the keyboard back" : "took the keyboard") { $0.became(automatic: automatic) }
    }

    func resigned(_ view: InputOverlayView) {
        guard view === self.view else { return }
        change("let go of the keyboard") { $0.resigned(); return [] }
    }

    /// What `onOwnChange` last said.
    private var reportedOwn = false

    /// One event: the rule's answer done in order, and the person's own keyboard reported when that
    /// changed. Re-entrant: the view's first responder changes report back here as they happen.
    private func change(_ event: String, by cause: TextFieldKeyboard.Cause? = nil,
                        _ step: (inout HardwareKeyboardPolicy) -> [HardwareKeyboardPolicy.Action]) {
        let outer = mover
        if let cause { mover = cause }      // and of the first responder's own changes on the way, which come back here
        defer { mover = outer }
        let before = policy.hold
        let actions = step(&policy)
        #if DEBUG
        if !actions.isEmpty || before != policy.hold {
            let line = "\(event): \(before.rawValue) → \(policy.hold.rawValue)"
                + (actions.isEmpty ? "" : "; " + actions.map(\.description).joined(separator: ", "))
            print("keyboard: " + line)
            KeyboardRecorder.note(line)
        }
        #endif
        for action in actions {
            switch action {
            case .take(let automatic): view?.take(automatic: automatic)
            case .makeOwn: view?.setHoldsForHardwareKeyboard(false)
            case .makeAutomatic: view?.setHoldsForHardwareKeyboard(true)
            case .letGo: if view?.isFirstResponder == true { _ = view?.resignFirstResponder() }
            case .makeOwnWhenPlaced:
                // The view is first responder with nothing drawn; the system keyboard is swapped in once iOS has
                // placed that (HardwareKeyboardPolicy.placementWait), if the hold is still the person's.
                DispatchQueue.main.asyncAfter(deadline: .now() + HardwareKeyboardPolicy.placementWait) { [weak self, weak view] in
                    guard let self, let view, view === self.view, self.policy.hold == .own, view.isFirstResponder else { return }
                    #if DEBUG
                    KeyboardRecorder.note("swap: the person's keyboard, \(Int(HardwareKeyboardPolicy.placementWait * 1000)) ms after the view took the keyboard with nothing drawn")
                    #endif
                    view.setHoldsForHardwareKeyboard(false)
                }
            }
        }
        textFields.keyboard(up: policy.isOwn, by: mover)
        if policy.isOwn != reportedOwn {
            reportedOwn = policy.isOwn
            if reportedOwn, KeyboardShowPath.quiet {
                // The person's keyboard was asked for: the stream screen hears of it only once iOS has placed the
                // keyboard (KeyboardShowPath), so nothing of Sill's is laid out between the ask and that.
                let item = DispatchWorkItem { [weak self] in self?.deliverOwn() }
                ownPending?.cancel()
                ownPending = item
                KeyboardFrameMonitor.shared.afterPlacement(item)
                DispatchQueue.main.asyncAfter(deadline: .now() + KeyboardShowPath.longestWait, execute: item)
            } else {
                deliverOwn()
            }
        }
    }

    /// What `onOwnChange` was last told, and a "shown" on its way (KeyboardShowPath).
    private var deliveredOwn = false
    private var ownPending: DispatchWorkItem?

    private func deliverOwn() {
        ownPending?.cancel()
        ownPending = nil
        guard deliveredOwn != reportedOwn else { return }
        deliveredOwn = reportedOwn
        onOwnChange?(deliveredOwn)
    }
}

/// Whether a hardware keyboard is attached: GameController's coalesced keyboard, and its connect and
/// disconnect notifications (all keyboards count as one). DEBUG `-SillHardwareKeyboard 1|0` says so
/// instead for a run (the harness, the gates), and `-SillKeyProbe 1` prints every key GameController
/// sees ("hwkey: usage 41 down via GameController"), beside UIKit's own channels. Main thread.
final class HardwareKeyboardMonitor: ObservableObject {
    static let shared = HardwareKeyboardMonitor()
    @Published private(set) var attached: Bool

    private init() {
        attached = HardwareKeyboardPolicy.isAttached(coalesced: GCKeyboard.coalesced != nil,
                                                     isiOSAppOnMac: ProcessInfo.processInfo.isiOSAppOnMac,
                                                     override: Self.override)
        let center = NotificationCenter.default
        center.addObserver(forName: .GCKeyboardDidConnect, object: nil, queue: .main) { [weak self] _ in self?.connected(true) }
        center.addObserver(forName: .GCKeyboardDidDisconnect, object: nil, queue: .main) { [weak self] _ in self?.connected(false) }
        #if DEBUG
        installProbe()
        #endif
    }

    private func connected(_ now: Bool) {
        #if DEBUG
        print("keyboard: GameController says a keyboard is \(now ? "attached" : "gone")"
              + (Self.override.map { " (-SillHardwareKeyboard \($0 ? 1 : 0) keeps it \($0 ? "attached" : "gone"))" } ?? ""))
        if now { installProbe() }
        #endif
        let effective = HardwareKeyboardPolicy.isAttached(coalesced: now,
                                                          isiOSAppOnMac: ProcessInfo.processInfo.isiOSAppOnMac,
                                                          override: Self.override)
        guard effective != attached else { return }
        attached = effective
    }

    private static var override: Bool? {
        #if DEBUG
        if let raw = UserDefaults.standard.string(forKey: "SillHardwareKeyboard") { return raw == "1" }
        #endif
        return nil
    }

    #if DEBUG
    /// `-SillInputScript`'s `keyboard attach|detach`: as GameController's notifications would say.
    func scriptSet(attached now: Bool) {
        print("keyboard: the input script says a keyboard is \(now ? "attached" : "gone")")
        attached = now
    }

    private func installProbe() {
        guard UserDefaults.standard.bool(forKey: "SillKeyProbe") else { return }
        GCKeyboard.coalesced?.keyboardInput?.keyChangedHandler = { _, _, code, pressed in
            InputOverlayView.hwkey(UInt16(truncatingIfNeeded: code.rawValue), down: pressed, via: "GameController")
        }
    }
    #endif
}

/// Where the software keyboard is: as UIKit reports it (`frame`, the end frame of its notifications, in
/// the screen's coordinates, the stream screen's window filling its screen; nil while none is up), and as
/// Sill read it (`read`). The inner display's stand-in for the rows follows the glass (#215,
/// DuoPosture.keyboardStandIn). In the laptop pose iOS 27.1 reports every keyboard as the whole lower page
/// (0, 455.5, 669×495.5 on the Duo), whatever it draws at the foot (English from 555, emoji and Pinyin from
/// 506). Two ways to read where it is drawn (the iOS 27.1 simulator, 2026-11-11):
/// - A look (DuoPosture.keyboardLook): the keyboard's own views in the scene's other window (a container
///   and the remote keyboard's placeholder, found by geometry, never by class) sit where the keyboard is,
///   updated as UIKit posts each show and switch, so a look inside that report decides as fast as the report
///   (a show inside its own animation; a switch 55–190 ms after UITextInputMode's notification). It costs
///   nothing and changes nothing, so the emoji search stays open. Undocumented structure: checked for
///   geometry, and replaced by a reload where it tells nothing or is off.
/// - A reload (`reloadInputViews`, nothing else changed): UIKit then reports the keyboard up as its begin
///   frame, exactly, with no animation and no hide (DuoPosture.keyboardReportIsReading). But it closes the
///   emoji search if that is open, and from then on UIKit posts no report of its own at a switch and the
///   keyboard's views are the page too (looks tell nothing until the keyboard goes): so only when a look
///   tells nothing (something else reloaded the input views: Sill's own hold for a hardware keyboard, say),
///   when a switch brings no report within DuoPosture.keyboardSwitchReportWait (the emoji search left, two
///   keyboards of one height), or when looks are off (a switch's report put the keyboard left elsewhere than
///   the last look did: around the emoji search; or the screen folded) and the look leaves the row room,
///   which the emoji search never does. Reloads follow DuoPosture.keyboardReadDelays.
/// Until the keyboard is first put away after Sill opens, looks tell; after that (and after any reload) iOS
/// posts no report of its own at a switch and the views are the page, and only reloads tell (the iOS 27.1
/// simulator, 2026-11-11: this is what left the toggle over the English keyboard in 4e9f412, which waited
/// for that report). So Sill also assumes at once what its last readings say (DuoPosture.KeyboardHints,
/// kept across launches, filled only by readings): at a show the mode's letters keyboard; at a switch to
/// another input mode its letters keyboard; within one mode the other keyboard from the letters one and the
/// letters keyboard from anything else; and the reloads that follow correct it. After a fold the reload's
/// report goes on giving the other pose's keyboard for about a second (DuoPosture.keyboardReadingIsStale):
/// those readings are skipped, and nothing stands in until a true one.
/// The reading is kept until another differs (a reading equal to what is on screen changes nothing on
/// screen); it is forgotten only when the keyboard goes. Only while the stream screen wants readings
/// (`setWantsReadings`: the Duo's inner display in the laptop pose with the person's keyboard up), never a
/// reload while an input method composes, at most `reloadsPer10s` reloads; off the Duo nothing changes.
/// Every notification counts, the will and the did: on fresh simulators a will-change went unheard now and
/// then. A change of `frame`, and a look made with it, are published inside the keyboard's own animation,
/// so what follows them moves with it. Started by the first stream screen (`StreamScreen`), so it outlives a
/// rotation. Main thread.
final class KeyboardFrameMonitor: ObservableObject {
    static let shared = KeyboardFrameMonitor()
    @Published private(set) var frame: CGRect? = nil
    /// The keyboard as Sill last read it (a look or a reload's report), until the keyboard goes.
    @Published private(set) var read: CGRect? = nil
    /// No reading yet and one on its way (a reload, after a show where looks tell nothing): from the change
    /// until the reading or DuoPosture.keyboardSettle, nothing stands in, so the toggle does not flash.
    @Published private(set) var settling = false
    /// The height of the last keyboard UIKit reported as itself on the Duo open flat and upright (DuoPane.flatHeight; the
    /// stream screen says): what its next keyboard is taken for while UIKit reports the laptop pose's page there.
    var lastFlat: CGFloat? {
        get { DuoPane.assumedFlat(flats, height: traitsHeight) }
        set { flats[traitsHeight] = newValue }
    }
    private var flats: [String: CGFloat] = [:]
    /// Which height of a language's keyboard is asked for (SystemSuggestions.Traits.height; "" Sill's own, as with
    /// Autocorrect and Suggestions off): each is remembered by itself.
    var traitsHeight = ""
    /// The same under a phone's rows, on the Duo's cover or an iPhone held upright (DuoPane.phoneHeight).
    var lastPhone: CGFloat? = nil
    /// What the person's keyboard is taken for while iOS reports it with no place (DuoPane.unplaced; the stream screen says,
    /// DuoPane.unplacedFrame or unplacedPhoneFrame, on the screen; nil where nothing stands in).
    var unplaced: CGRect? = nil {
        didSet { if placeless, let unplaced, frame != nil, frame != unplaced { frame = unplaced } }
    }
    /// `frame` is that stand-in, not a report. iOS then answers a look or a reload no better, so none is made: the glass in the
    /// laptop pose is the one the last readings say (`assume`).
    private var placeless = false
    /// Readings are wanted (the laptop pose with the person's keyboard up), as the stream screen last said:
    /// until it says so, its first render there counts as settling.
    @Published private(set) var readingsWanted = false
    /// After a fold: the frame UIKit reported before it, which its reports go on giving for a while.
    private var staleFrame: CGRect? = nil
    private var staleUntil: Double = 0
    /// The stream's input view while it holds the keyboard (first responder): the one a reload reloads.
    private weak var holder: InputOverlayView?
    private var wantsReadings = false
    /// They are wanted open flat, for the laptop pose's page reported there (DuoPane.reportsLaptopPage): the keyboards the
    /// hints know are the laptop pose's, taller, so nothing is assumed from them and nothing learned (DuoPane.glass has
    /// its own).
    private var openFlat = false
    /// Where the stream screen's controls begin on the screen: whether a look leaves the row room.
    private var controlsTop: CGFloat = 0
    /// What is scheduled after the last change: looks, reloads, the wait for a switch's own report.
    private var scheduled: [DispatchWorkItem] = []
    private var reloadsStarted = false
    /// The reload readings since the last change (one per reload answered), and the reading before it.
    private var readings: [CGRect] = []
    private var before: CGRect? = nil
    private var reloadedAt: Double? = nil
    private var reloadAnswered = false
    /// When the keyboard's last animation UIKit reported (a show, a hide, a switch) ends: no reload before it
    /// (DuoPosture.keyboardReloadWait).
    private var animationEnds: Double? = nil
    private var settleEnd: DispatchWorkItem? = nil
    /// The last look that told where the keyboard is, and whether looks are off this time the keyboard is up.
    private var lastLook: CGRect? = nil
    private var looksOff = false
    /// UITextInputMode's notification came, and no report of the switch yet.
    private var switchAwaitingReport = false
    /// The input mode, and what came before the next reading (what it teaches, what to assume): a show, a
    /// switch to another mode or within it; with the height read before it.
    private var mode: String? = nil
    private var cause: DuoPosture.KeyboardCause = .other
    private var causeBefore: Double? = nil
    /// The last readings of each keyboard (DuoPosture.KeyboardHints), kept across launches.
    private var hints: DuoPosture.KeyboardHints = KeyboardFrameMonitor.loadHints()
    private static let hintsKey = "Sill.keyboardHints"
    /// The reading on screen is an assumption from the hints, until a reading replaces it.
    private var predicted = false
    private var changedAt: Double = 0
    private var changeWhy = ""
    /// The reloads of the last ten seconds: never more than `reloadsPer10s`, whatever the reports do (a
    /// switch while only reloads tell makes up to eight).
    private var recentReloads: [Double] = []
    private static let reloadsPer10s = 40
    /// `reloadsPer10s`; DEBUG `-SillKeyboardReloadCap N` another for a test (dense reloads under typing).
    private static let reloadCap: Int = {
        #if DEBUG
        let cap = UserDefaults.standard.integer(forKey: "SillKeyboardReloadCap")
        if cap > 0 { return cap }
        #endif
        return reloadsPer10s
    }()

    private static let hides: Set<Notification.Name> = [UIResponder.keyboardWillHideNotification, UIResponder.keyboardDidHideNotification]

    private init() {
        let center = NotificationCenter.default
        for name in [UIResponder.keyboardWillShowNotification, UIResponder.keyboardDidShowNotification,
                     UIResponder.keyboardWillChangeFrameNotification, UIResponder.keyboardDidChangeFrameNotification]
                    + Array(Self.hides) {
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in self?.changed(note) }
        }
        center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            self?.change("back to the front")
        }
        #if DEBUG
        // The keyboard trap, which runs only while Debug Mode is on (KeyboardTrap): a turn later, once this monitor is made.
        DispatchQueue.main.async { KeyboardTrap.shared.start() }
        #endif
    }

    private static func now() -> Double { CACurrentMediaTime() }

    private static func log(_ line: @autoclosure () -> String) {
        #if DEBUG
        print(line())
        #endif
    }

    /// The stream's input view took the keyboard (first responder) or let it go.
    func holds(_ view: InputOverlayView, _ holding: Bool) {
        if holding { holder = view } else if holder === view { holder = nil }
    }

    /// The stream screen wants readings (the Duo's inner display in the laptop pose, the person's keyboard
    /// up; `openFlat`, or open flat with that pose's page reported), with its controls' top on the screen, or no longer
    /// does.
    func setWantsReadings(_ wants: Bool, controlsTop: CGFloat, openFlat: Bool = false) {
        self.controlsTop = controlsTop
        self.openFlat = openFlat
        guard wants != wantsReadings else { return }
        wantsReadings = wants
        if readingsWanted != wants { readingsWanted = wants }
        if wants { change("the laptop pose with the keyboard up") } else { forget() }
    }

    /// The stream screen's fold changed while it shows (a fold or an unfold): looks may be stale.
    func poseChanged() {
        if read != nil { looksOff = true }
        staleFrame = frame
        staleUntil = Self.now() + 2
        change("a fold", kind: .fold)
    }

    /// UITextInputMode's notification: a switch while the keyboard is up (the 😀 key, ABC, the Globe key, the
    /// emoji search), its input mode the same or not; also as the input view becomes first responder.
    func modeChanged(to newMode: String?) {
        if frame != nil {
            cause = newMode != mode ? .modeChange : .sameMode
            causeBefore = read.map { Double($0.height) }
        }
        mode = newMode
        switchAwaitingReport = frame != nil
        change("a switch (\(newMode ?? "no input mode"))", predict: frame != nil)
    }

    /// What the keyboard is asked for changed (Autocorrect and Suggestions: another kind of place, a switch): iOS reads it as
    /// the input views are read again, and the keyboard grows or shrinks by its suggestions. As every reload of Sill's, never
    /// inside the keyboard's own animation, nor while something is composed or dictated: then a moment later, for what is
    /// wanted by then. Its new height is a change like a switch of keyboards.
    func follow(_ view: InputOverlayView) {
        traitsWork?.cancel()
        traitsWork = nil
        guard view.showsOwnKeyboard else { view.applyKeyTraits(); return }
        let wait = max(DuoPosture.keyboardReloadWait(now: Self.now(), animationEnds: animationEnds), view.isMidInput ? Self.midInputWait : 0)
        if wait > 0 {
            let work = DispatchWorkItem { [weak self, weak view] in
                guard let self, let view else { return }
                self.follow(view)
            }
            traitsWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + wait, execute: work)
            return
        }
        guard view.applyKeyTraits() else { return }
        if frame != nil {
            cause = .modeChange
            causeBefore = read.map { Double($0.height) }
        }
        #if DEBUG
        KeyboardTrap.shared.asked("the input views reloaded, for the kind of place")
        #endif
        view.reloadInputViews()
        change("another kind of place", predict: frame != nil)
    }
    private var traitsWork: DispatchWorkItem?
    private static let midInputWait = 0.3

    /// After a change: look now and a few times after; reload where looks cannot tell.
    private func change(_ why: String, up: Bool? = nil, kind: DuoPosture.KeyboardChange = .other, predict: Bool = false) {
        scheduled.forEach { $0.cancel() }
        scheduled = []
        reloadsStarted = false
        readings = []
        // The glass before the change: the last reading, never an assumption on screen.
        if !predicted { before = read }
        reloadedAt = nil
        changeWhy = why
        changedAt = Self.now()
        guard wantsReadings, up ?? (frame != nil) else { stopSettling(); return }
        let told = look()
        if !told {
            // Nothing to look at: assume at once what the last readings say (a show, a switch), and read.
            if predict || (placeless && read == nil) { assume(why) }
            startReloads(kind)
        }
        for delay in DuoPosture.keyboardLookDelays {
            let item = DispatchWorkItem { [weak self] in
                guard let self, !self.look() else { return }
                self.startReloads(.other)
            }
            scheduled.append(item)
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
        }
        if switchAwaitingReport {
            let wait = DispatchWorkItem { [weak self] in
                guard let self, self.switchAwaitingReport else { return }
                self.switchAwaitingReport = false
                #if DEBUG
                print("keyboard: no report of the switch in \(DuoPosture.keyboardSwitchReportWait) s: reading by reloads")
                #endif
                self.startReloads(.other, now: true)
            }
            scheduled.append(wait)
            DispatchQueue.main.asyncAfter(deadline: .now() + DuoPosture.keyboardSwitchReportWait, execute: wait)
        }
        #if DEBUG
        print("keyboard: change: \(why)")
        #endif
    }

    /// The keyboard's own views (DuoPosture.keyboardLook): true when they tell where it is; published unless
    /// looks are off and this one leaves the row room (then reloads check it).
    @discardableResult
    private func look() -> Bool {
        guard wantsReadings, frame != nil, !placeless else { return false }
        guard let screen = holder?.window?.screen.bounds,
              let look = DuoPosture.keyboardLook(Self.keyboardViewFrames(holder?.window), reported: frame, screen: screen.size) else {
            #if DEBUG
            if UserDefaults.standard.bool(forKey: "SillKeyboardProbe"), let screen = holder?.window?.screen.bounds {
                let wide = Self.keyboardViewFrames(holder?.window).filter { abs($0.width - screen.width) <= 1 && $0.height > 1 }
                print("keyboard probe: a look told nothing; the views as wide as the screen: " + wide.map { Self.describe($0) }.joined(separator: "; "))
            }
            #endif
            return false
        }
        if looksOff, DuoPosture.keyboardRowFits(glassTop: look.minY, controlsTop: controlsTop) {
            if !reloadsStarted {
                #if DEBUG
                print("keyboard: a look \(Self.describe(look)) leaves the row room but looks are off: reading by reloads")
                #endif
                startReloads(.other, now: true)
            }
            return true
        }
        lastLook = look
        learn(look)
        if read != look {
            read = look
            #if DEBUG
            print(String(format: "keyboard: looked: %@ (%.3f s after %@)", Self.describe(look), Self.now() - changedAt, changeWhy))
            #endif
        }
        stopSettling()
        return true
    }

    /// The keyboard the hints say a show or a switch brings, on screen at once until it is read
    /// (DuoPosture.keyboardPrediction).
    private func assume(_ why: String) {
        guard !openFlat, let screen = holder?.window?.screen.bounds,
              let height = DuoPosture.keyboardPrediction(cause: cause, current: read.map { Double($0.height) }, hints: hints,
                                                          key: DuoPosture.keyboardHintKey(mode: mode, width: screen.width, height: traitsHeight),
                                                          widthKey: DuoPosture.keyboardWidthKey(screen.width)) else { return }
        let assumed = CGRect(x: 0, y: screen.height - CGFloat(height), width: screen.width, height: CGFloat(height))
        predicted = true
        if read != assumed { read = assumed }
        stopSettling()
        #if DEBUG
        print("keyboard: assumed \(Self.describe(assumed)) from the last readings (\(why))")
        #endif
    }

    /// A reading (a look or a reload's report) teaches the hints what the keyboard after `cause` is.
    private func learn(_ reading: CGRect) {
        predicted = false
        guard !openFlat, let width = holder?.window?.screen.bounds.width, cause != .other else { return }
        let learned = DuoPosture.keyboardHints(hints, after: Double(reading.height), cause: cause, before: causeBefore,
                                               key: DuoPosture.keyboardHintKey(mode: mode, width: width, height: traitsHeight),
                                               widthKey: DuoPosture.keyboardWidthKey(width))
        if cause != .sameMode || !DuoPosture.sameKeyboard(Double(reading.height), causeBefore) { cause = .other }
        guard learned != hints else { return }
        hints = learned
        if let data = try? JSONEncoder().encode(hints) { UserDefaults.standard.set(data, forKey: Self.hintsKey) }
        #if DEBUG
        print("keyboard: remembered: letters \(hints.letters), other \(hints.other)")
        #endif
    }

    private static func loadHints() -> DuoPosture.KeyboardHints {
        guard let data = UserDefaults.standard.data(forKey: hintsKey),
              let hints = try? JSONDecoder().decode(DuoPosture.KeyboardHints.self, from: data) else { return DuoPosture.KeyboardHints() }
        return hints
    }

    /// The frames, on the screen, of the views of the scene's windows other than `window` (the keyboard's),
    /// outermost first; public properties only.
    private static func keyboardViewFrames(_ window: UIWindow?) -> [CGRect] {
        guard let window, let scene = window.windowScene else { return [] }
        var frames: [CGRect] = []
        for other in scene.windows where other !== window && !other.isHidden {
            var level: [UIView] = other.subviews
            for _ in 0..<6 {
                var next: [UIView] = []
                for view in level where !view.isHidden && view.alpha > 0 {
                    frames.append(view.convert(view.bounds, to: nil))
                    next.append(contentsOf: view.subviews)
                }
                level = next
            }
        }
        return frames
    }

    private func startReloads(_ kind: DuoPosture.KeyboardChange, now: Bool = false) {
        guard !reloadsStarted, wantsReadings, frame != nil, !placeless else { return }
        reloadsStarted = true
        if read == nil, !settling {
            settling = true
            let end = DispatchWorkItem { [weak self] in self?.stopSettling() }
            settleEnd = end
            DispatchQueue.main.asyncAfter(deadline: .now() + DuoPosture.keyboardSettle(after: kind), execute: end)
        }
        let delays = Self.readDelays(kind)
        let offset = now ? (delays.first ?? 0) : 0
        for delay in delays {
            let item = DispatchWorkItem { [weak self] in self?.reload(late: delay >= DuoPosture.keyboardLateRead) }
            scheduled.append(item)
            DispatchQueue.main.asyncAfter(deadline: .now() + max(0, delay - offset), execute: item)
        }
    }

    private func forget() {
        scheduled.forEach { $0.cancel() }
        scheduled = []
        reloadsStarted = false
        readings = []
        reloadedAt = nil
        lastLook = nil
        looksOff = false
        switchAwaitingReport = false
        predicted = false
        before = nil
        if read != nil { read = nil }
        stopSettling()
    }

    private func stopSettling() {
        settleEnd?.cancel()
        settleEnd = nil
        if settling { settling = false }
    }

    /// A reading by reload: UIKit reports the keyboard up now (`changed`). Early ones until a reading differs
    /// from the glass before the change and one more confirms it (DuoPosture.keyboardReadsAgain); late ones
    /// always.
    private func reload(late: Bool) {
        guard wantsReadings, frame != nil, let holder, holder.isFirstResponder else { return }
        guard late || DuoPosture.keyboardReadsAgain(readings, before: before) else { return }
        // Never inside the keyboard's own animation: after it (DuoPosture.keyboardReloadWait). A change cancels it.
        let wait = DuoPosture.keyboardReloadWait(now: Self.now(), animationEnds: animationEnds)
        if wait > 0 {
            let item = DispatchWorkItem { [weak self] in self?.reload(late: late) }
            scheduled.append(item)
            DispatchQueue.main.asyncAfter(deadline: .now() + wait, execute: item)
            Self.log(String(format: "keyboard: a reload waits %.0f ms for the keyboard's animation to end (%@)", wait * 1000, changeWhy))
            return
        }
        if holder.isComposingText {
            #if DEBUG
            print("keyboard: not reading while an input method composes")
            #endif
            return
        }
        let now = Self.now()
        recentReloads = recentReloads.filter { now - $0 < 10 }
        guard recentReloads.count < Self.reloadCap else {
            #if DEBUG
            print("keyboard: not reading: \(Self.reloadCap) reloads in ten seconds already")
            #endif
            return
        }
        recentReloads.append(now)
        reloadedAt = now
        reloadAnswered = false
        #if DEBUG
        print(String(format: "keyboard: reload %.3f s after %@", now - changedAt, changeWhy))
        KeyboardTrap.shared.asked("the input views reloaded, to read where the keyboard is")
        #endif
        holder.reloadInputViews()
    }

    /// DuoPosture.keyboardReadDelays; DEBUG `-SillKeyboardReadDelays '1.5,3'` sets others for a test.
    private static func readDelays(_ change: DuoPosture.KeyboardChange) -> [Double] {
        #if DEBUG
        if let list = UserDefaults.standard.string(forKey: "SillKeyboardReadDelays") {
            return list.split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
        }
        #endif
        return DuoPosture.keyboardReadDelays(after: change)
    }

    private func changed(_ note: Notification) {
        let info = note.userInfo ?? [:]
        // Another app's keyboard (beside Sill on an iPad) covers none of Sill's screen.
        if let local = info[UIResponder.keyboardIsLocalUserInfoKey] as? Bool, !local { return }
        // The holder (`-SillKeyboardHolder`): iOS reports its few clear points as a keyboard shown; to Sill it is none.
        let hiding = Self.hides.contains(note.name) || holder?.holdsWithHolder == true
        var begin = info[UIResponder.keyboardFrameBeginUserInfoKey] as? CGRect
        var end = info[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect
        #if DEBUG
        // `-SillKeyboardNoPlace 1`: every report as iOS sent them on Noah's Duo after Picture in Picture (DuoPane.unplaced),
        // which no simulator does.
        if UserDefaults.standard.bool(forKey: "SillKeyboardNoPlace") { begin = CGRect(x: 0, y: 408, width: 653, height: 0); end = begin }
        #endif
        let standIn = DuoPane.unplaced(end, hiding: hiding, personsUp: personsKeyboardUp,
                                       screen: holder?.window?.screen.bounds.size ?? .zero, standIn: unplaced)
        let now: CGRect? = standIn ?? (hiding ? nil : end.flatMap { $0.height > 0 && !$0.isNull ? $0 : nil })
        let at = Self.now()
        let duration = (info[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double) ?? 0
        if duration > 0, note.name == UIResponder.keyboardWillShowNotification || note.name == UIResponder.keyboardWillHideNotification
            || note.name == UIResponder.keyboardWillChangeFrameNotification {
            animationEnds = max(animationEnds ?? 0, at + duration)
        }
        let reading = DuoPosture.keyboardReportIsReading(at: at, reloadedAt: reloadedAt, hiding: hiding, animated: duration > 0,
                                                         begin: begin)
        #if DEBUG
        KeyboardRecorder.report(note.name, begin: begin, end: end, duration: duration, hiding: hiding)
        #endif
        #if DEBUG
        // `-SillKeyboardProbe 1`: every notification as UIKit sends it (how the inner display's numbers
        // were measured).
        if UserDefaults.standard.bool(forKey: "SillKeyboardProbe") {
            print(String(format: "keyboard probe %.3f: ", at) + "\(note.name.rawValue): begin \(Self.describe(begin)), "
                  + "end \(Self.describe(end)); " + (reading ? "a reading" : "a change"))
        }
        #endif
        if reading {
            guard let begin, wantsReadings else { return }
            if DuoPosture.keyboardReadingIsStale(begin, staleFrame: staleFrame, at: at, staleUntil: staleUntil) {
                #if DEBUG
                if !reloadAnswered { print("keyboard: a stale reading \(Self.describe(begin)) (the pose before the fold): reading on") }
                #endif
                reloadAnswered = true
                return
            }
            if !reloadAnswered {
                reloadAnswered = true
                readings.append(begin)
                #if DEBUG
                print(String(format: "keyboard: read %@ (%.3f s after %@, %.0f ms after the reload)", Self.describe(begin),
                             at - changedAt, changeWhy, (at - (reloadedAt ?? at)) * 1000))
                #endif
            }
            learn(begin)
            if read != begin { read = begin }
            stopSettling()
            return
        }
        // The same again (four come with each show): the layout has it already.
        if standIn != nil, placeless, frame == now { return }
        placeless = standIn != nil
        if hiding {
            forget()
        } else if switchAwaitingReport {
            switchAwaitingReport = false
            if DuoPosture.keyboardLookIsOff(lastLook: lastLook, begin: begin) {
                looksOff = true
                #if DEBUG
                print("keyboard: looks are off: UIKit put the keyboard left at \(Self.describe(begin)), the last look at \(Self.describe(lastLook))")
                #endif
            }
        }
        let wasUp = frame != nil
        let update = {
            if now != self.frame { self.frame = now }
            if !hiding {
                let did = note.name == UIResponder.keyboardDidShowNotification || note.name == UIResponder.keyboardDidChangeFrameNotification
                let kind: DuoPosture.KeyboardChange = duration > 0 ? (did ? .animated : .animating(duration)) : .other
                let coming = !wasUp
                if coming { self.cause = .show; self.causeBefore = nil }
                self.change(coming ? "the keyboard coming" : "a report Sill did not provoke", up: now != nil, kind: kind,
                            predict: coming)
            }
        }
        #if DEBUG
        if now != frame { print("keyboard frame: " + (now.map { "top \(Self.points($0.minY)), \(Self.points($0.height)) pt tall" } ?? "none")
                                  + (placeless ? " (iOS gave it no place, \(Self.describe(end)): taken for this)" : "")) }
        #endif
        // Inside the keyboard's own animation: its frame, and a look made with it (the row comes with the keyboard).
        let publish = {
            if duration > 0 {
                withAnimation(.easeOut(duration: duration)) { update() }
            } else {
                update()
            }
        }
        if hiding || !KeyboardShowPath.quiet {
            if !hiding { KeyboardShowPath.reported(); DispatchQueue.main.async { KeyboardShowPath.placed() } }
            publish()
        } else {
            // A keyboard coming or changing: a run-loop turn after this report, so the turn in which iOS places the
            // keyboard ends with nothing of Sill's laid out in it (KeyboardShowPath). Then whoever waits for the placement.
            KeyboardShowPath.reported()
            let waiting = placementWaiters
            placementWaiters = []
            DispatchQueue.main.async {
                KeyboardShowPath.placed()
                publish()
                waiting.forEach { $0.perform() }
            }
        }
    }

    /// Sill's input view holds the person's own keyboard, one drawn on the screen: no hardware keyboard is attached.
    private var personsKeyboardUp: Bool {
        guard let holder, holder.isFirstResponder, !holder.holdsForHardwareKeyboard else { return false }
        return !HardwareKeyboardMonitor.shared.attached
    }

    /// Run once iOS has next placed a keyboard (the turn after its report); the caller keeps its own time limit.
    private var placementWaiters: [DispatchWorkItem] = []
    func afterPlacement(_ item: DispatchWorkItem) { placementWaiters.append(item) }

    #if DEBUG
    private static func points(_ value: CGFloat) -> String {
        abs(value - value.rounded()) < 0.01 ? "\(Int(value.rounded()))" : String(format: "%.1f", value)
    }

    static func describe(_ rect: CGRect?) -> String {
        guard let rect else { return "none" }
        return "\(points(rect.minX)),\(points(rect.minY)) \(points(rect.width))×\(points(rect.height))"
    }
    #endif
}

/// How Sill behaves around the moment it asks iOS for the person's keyboard (keys-flash, 2026-12-21). After a keyboard
/// has gone, the next show's report begins at 0,0 0×0: until Sill's process has placed the keyboard and committed,
/// the keyboard's own process can already be drawing, at the screen's top (its letters over the picture for a few
/// frames, on Noah's iPhone Duo, never on the first show and never in Notes). So Sill does nothing of its own between
/// the ask and that placement: the stream screen hears "the keyboard is shown" (which lays the whole screen out
/// again) only a turn after iOS's report, or after `longestWait` where no report comes (a hardware keyboard), and
/// KeyboardFrameMonitor publishes a coming keyboard's frame a turn after the report instead of inside it. HIS DUO SAID
/// NO (2026-12-21: almost every show still flashed), so this is off: DEBUG `-SillKeyboardShowPath quiet` turns it on
/// for a test, `-SillKeyboardStall <ms>` holds the main thread after the ask (300 ms: 0 of 34 flashed), and each show
/// prints its timings.
enum KeyboardShowPath {
    /// Nothing of Sill's between the ask and the placement. False only with DEBUG `-SillKeyboardShowPath old`.
    static let quiet: Bool = {
        #if DEBUG
        if UserDefaults.standard.string(forKey: "SillKeyboardShowPath") == "quiet" { return true }
        #endif
        return false
    }()
    #if DEBUG
    /// Experiments for his Duo (keys-flash; counted there on 2026-12-21: the way before 10 of 16 shows flashed, with
    /// `-SillKeyboardStall 300` 0 of 34, with `quiet` almost every one): `-SillKeyboardModeRead late` reads the
    /// keyboard's input mode 0.6 s after the ask instead of at once; `-SillKeyboardStallBefore <ms>` holds the main
    /// thread BEFORE the ask; `-SillKeyboardAskDelay <ms>` asks that much later without holding anything.
    static let lateModeRead = UserDefaults.standard.string(forKey: "SillKeyboardModeRead") == "late"
    static let stallBefore = UserDefaults.standard.integer(forKey: "SillKeyboardStallBefore")
    static let askDelay = UserDefaults.standard.integer(forKey: "SillKeyboardAskDelay")
    #endif
    /// How long the stream screen waits to hear the keyboard is shown when iOS reports no keyboard.
    static let longestWait: Double = 0.25
    /// The input view holds the keyboard for the whole session and the Keyboard button swaps its input views
    /// (HardwareKeyboardPolicy's `standing`): the cure counted on his Duo on 2026-12-22 (8 of 20 shows flashed the
    /// first-responder way, 0 of 41 the swap way). `-SillKeyboardStanding 0` goes back for a run, in any build.
    static let standing: Bool = UserDefaults.standard.object(forKey: "SillKeyboardStanding").map { "\($0)" != "0" } ?? true
    /// `-SillKeyboardHolder N` (keys-flash, 2026-12-23; an experiment, 0 and off unless asked, in any build): while the
    /// view holds the keyboard with nothing drawn, its input view is N points tall and clear instead of empty. Why: the
    /// recorder on his Duo (12-23, standing hold on) showed that a swap to the person's keyboard begins at the screen's
    /// bottom only within about 0.4 s of the last hide, while the keyboard that went is still there; 22 of 38 swaps
    /// came 0.5 s or more after it and began at 0,0 0×0, as after a keyboard that has gone, which is where its letters
    /// can show at the top. With something of a height held, iOS has a keyboard placed at the bottom to begin from.
    /// NOT yet tried on a device: the recorder's begin frames say whether it does that.
    static let holder: CGFloat = CGFloat(max(0, min(8, UserDefaults.standard.double(forKey: "SillKeyboardHolder"))))

    #if DEBUG
    private static var askedAt: Double?
    private static var reportedAt: Double?
    private static var shows = 0
    #endif
    /// The person's keyboard is being asked for, now.
    static func asked() {
        #if DEBUG
        shows += 1
        let n = shows
        let at = CACurrentMediaTime()
        askedAt = at
        reportedAt = nil
        DispatchQueue.main.async { print(String(format: "keyboard timing: show %d (%@): the ask's turn ended %.1f ms after the ask", n, quiet ? "quiet" : "old", (CACurrentMediaTime() - at) * 1000)) }
        #endif
    }
    /// iOS reported a keyboard coming (the first report after an ask).
    static func reported() {
        #if DEBUG
        guard let askedAt, reportedAt == nil else { return }
        reportedAt = CACurrentMediaTime()
        print(String(format: "keyboard timing: show %d: iOS's report came %.1f ms after the ask", shows, (CACurrentMediaTime() - askedAt) * 1000))
        #endif
    }
    /// The turn of that report has ended (its transaction is committed).
    static func placed() {
        #if DEBUG
        guard let at = reportedAt, askedAt != nil else { return }
        print(String(format: "keyboard timing: show %d: the report's turn ended %.1f ms after the report", shows, (CACurrentMediaTime() - at) * 1000))
        askedAt = nil
        #endif
    }
}

#if DEBUG
/// A record of every keyboard report and every change of who holds the keyboard, kept in the app's Documents
/// (`keyboard-flash.log`, read from the device with `devicectl device copy from`), so what happened in ordinary use
/// can be read afterwards without a console (keys-flash, 2026-12-22). A keyboard that comes after one has gone
/// begins at the screen's top (its report's begin frame 0,0 0×0, or a frame near the top), where the keyboard's own
/// process can draw its letters over the picture for a few frames: such a report is marked `FROM THE TOP`. One that
/// begins at the screen's bottom, as a swap of a held view's input views does, is not. DEBUG only; at most 400 KB.
enum KeyboardRecorder {
    private static let url: URL? = SillDocuments.keyboardLog
    private static let queue = DispatchQueue(label: "me.saffer.sill.keyboard-recorder")
    private static let stamp: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "MM-dd HH:mm:ss.SSS"
        return f
    }()
    private static var began = false
    private(set) static var fromTheTop = 0

    static func note(_ line: String) {
        guard let url else { return }
        let text = stamp.string(from: Date()) + " " + line + "\n"
        queue.async {
            if !began {
                began = true
                if let size = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? Int, size > 400_000 {
                    // Over 400 KB as Sill opens: not the whole file any more, the seconds round each mark and the newest lines stay.
                    KeyboardTrap.trim(url)
                }
                let version = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
                append("==== Sill opened, build \(version), standing hold \(KeyboardShowPath.standing ? "on" : "off"), holder \(Int(KeyboardShowPath.holder)) pt\n", to: url)
            }
            append(text, to: url)
        }
    }

    private static func append(_ text: String, to url: URL) {
        guard let data = text.data(using: .utf8) else { return }
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile()
            handle.write(data)
            try? handle.close()
        } else {
            try? data.write(to: url)
        }
    }

    /// Lines that carry their own times (the keyboard trap's refreshes and the console's lines), written as they are, after
    /// whatever was noted before them. The launch's first line is `note`'s: the trap notes one before it writes any.
    static func raw(_ text: String) {
        guard let url else { return }
        queue.async { append(text, to: url) }
    }

    private static func describe(_ rect: CGRect?) -> String {
        guard let rect else { return "none" }
        return "\(Int(rect.minX.rounded())),\(Int(rect.minY.rounded())) \(Int(rect.width.rounded()))×\(Int(rect.height.rounded()))"
    }

    /// One keyboard report (KeyboardFrameMonitor): where the keyboard begins and ends.
    static func report(_ name: Notification.Name, begin: CGRect?, end: CGRect?, duration: Double, hiding: Bool) {
        let short = name.rawValue.replacingOccurrences(of: "UIKeyboard", with: "").replacingOccurrences(of: "Notification", with: "")
        var line = "report \(short): begin \(describe(begin)), end \(describe(end)), \(Int(duration * 1000)) ms"
        // A keyboard with a height coming (not going), whose begin frame is empty or lies above where it ends by more
        // than its own height: it starts at the top of the screen, not from below it.
        if !hiding, let end, end.height > 1, name == UIResponder.keyboardWillShowNotification || name == UIResponder.keyboardWillChangeFrameNotification {
            let top = begin.map { $0.height < 1 || $0.minY < end.minY - end.height } ?? true
            if top {
                fromTheTop += 1
                line += "  FROM THE TOP (\(fromTheTop) this run)"
            }
        }
        print("keyboard " + line)
        note(line)
    }
}

/// Each time the person's keyboard is asked for (keys-flash, 2026-12-21: on the Duo its letters were drawn over the
/// picture for 2 to 4 frames as it came up, on every show soon after a hide and not on the first): the console's
/// `keyboard: show 3 (first responder), 0.78 s after the last hide`, which path asked for it and when. With
/// `-SillKeyboardGhostProbe 1` (ContentView's contract) also, every frame for 0.6 s from each show, the layers of the
/// scene's other windows (the keyboard's) that draw something in the top 40% of the screen, where no keyboard ever is:
/// `keyboard ghost: show 2 frame 1: …`, and each show's summary in a label on the stream's window (for the harness's
/// photo, and on a device). Public properties only; changes nothing it looks at. DEBUG only.
final class KeyboardGhostProbe: NSObject {
    static let shared = KeyboardGhostProbe()
    static let on = UserDefaults.standard.bool(forKey: "SillKeyboardGhostProbe")
    private weak var window: UIWindow?
    private var link: CADisplayLink?
    private var started: Double = 0
    private var shows = 0
    private var frame = 0
    private var ghostFrames: [Int] = []
    private var ghostWhat = ""
    private var lastHide: Double? = nil
    private var lines: [String] = []
    private var label: UILabel?

    override private init() {
        super.init()
        let center = NotificationCenter.default
        center.addObserver(forName: UIResponder.keyboardWillHideNotification, object: nil, queue: .main) { [weak self] _ in
            self?.lastHide = CACurrentMediaTime()
        }
        for name in [UIResponder.keyboardWillShowNotification, UIResponder.keyboardWillChangeFrameNotification] where Self.on {
            center.addObserver(forName: name, object: nil, queue: .main) { note in
                let info = note.userInfo ?? [:]
                let begin = info[UIResponder.keyboardFrameBeginUserInfoKey] as? CGRect
                let end = info[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect
                print(String(format: "keyboard ghost: %.3f %@: begin %@, end %@", CACurrentMediaTime(), note.name.rawValue,
                             KeyboardFrameMonitor.describe(begin), KeyboardFrameMonitor.describe(end)))
            }
        }
    }

    /// The input view took the keyboard (`becomeFirstResponder`, or the reload that swaps its input view).
    func watch(_ window: UIWindow?, why: String) {
        guard let window else { return }
        finish()
        shows += 1
        started = CACurrentMediaTime()
        let since = lastHide.map { String(format: "%.2f s after the last hide", started - $0) } ?? "the first since Sill opened"
        print("keyboard: show \(shows) (\(why)), \(since)")
        guard Self.on else { return }
        self.window = window
        frame = 0
        ghostFrames = []
        ghostWhat = ""
        print("keyboard ghost: show \(shows): windows " + Self.windowsLine(window))
        let link = CADisplayLink(target: self, selector: #selector(tick))
        link.add(to: .main, forMode: .common)
        self.link = link
        tick()
    }

    @objc private func tick() {
        guard let window, let scene = window.windowScene else { finish(); return }
        frame += 1
        let screen = window.screen.bounds
        var found: [String] = []
        for other in scene.windows where other !== window && !other.isHidden {
            guard let root = other.layer.presentation() ?? Optional(other.layer) else { continue }
            Self.walk(other.layer, depth: 0) { layer in
                let shown = layer.presentation() ?? layer
                guard !shown.isHidden, shown.opacity > 0.01 else { return false }
                let inWindow = shown.convert(shown.bounds, to: root)
                let rect = other.convert(inWindow, to: nil as UIWindow?)
                let draws = layer.contents != nil || layer is CATextLayer || layer is CAShapeLayer
                    || String(describing: type(of: layer)).contains("Portal") || String(describing: type(of: layer)).contains("Host")
                if draws, rect.width > 2, rect.height > 2, rect.minY < screen.height * 0.4, rect.maxY > 0,
                   rect.intersects(screen) {
                    found.append("\(type(of: layer)) \(KeyboardFrameMonitor.describe(rect)) in \(type(of: other))")
                }
                return true
            }
        }
        if !found.isEmpty {
            ghostFrames.append(frame)
            if ghostWhat.isEmpty { ghostWhat = "\(found.count) layer(s), first " + found[0] }
            if ghostFrames.count <= 3 {
                print("keyboard ghost: show \(shows) frame \(frame): " + found.prefix(6).joined(separator: "; "))
            }
        }
        if CACurrentMediaTime() - started > 0.6 * SlowMotion.factor { finish() }
    }

    /// Each layer under `layer` (6 deep at most below its window... deeper for the keyboard's keys), `visit`
    /// saying whether to go under it.
    private static func walk(_ layer: CALayer, depth: Int, _ visit: (CALayer) -> Bool) {
        guard depth < 24, visit(layer) else { return }
        for sub in layer.sublayers ?? [] { walk(sub, depth: depth + 1, visit) }
    }

    private static func windowsLine(_ window: UIWindow) -> String {
        guard let scene = window.windowScene else { return "none" }
        return scene.windows.map { w in
            "\(type(of: w)) \(KeyboardFrameMonitor.describe(w.frame)) level \(Int(w.windowLevel.rawValue))"
                + (w.isHidden ? " hidden" : "") + (w === window ? " (Sill's)" : "")
        }.joined(separator: "; ")
    }

    private func finish() {
        guard let link else { return }
        link.invalidate()
        self.link = nil
        let line = "show \(shows): " + (ghostFrames.isEmpty ? "nothing above the keyboard in \(frame) frames"
            : "frames \(ghostFrames.map(String.init).joined(separator: ",")) of \(frame): \(ghostWhat)")
        print("keyboard ghost: " + line)
        lines.append(line)
        guard let window else { return }
        let label = self.label ?? UILabel()
        if self.label == nil {
            label.numberOfLines = 0
            label.font = .monospacedSystemFont(ofSize: 9, weight: .regular)
            label.textColor = .yellow
            label.backgroundColor = UIColor.black.withAlphaComponent(0.8)
            window.addSubview(label)
            self.label = label
        }
        label.text = lines.suffix(8).joined(separator: "\n")
        let width = window.bounds.width - 16
        let size = label.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        label.frame = CGRect(x: 8, y: window.bounds.height * 0.42, width: width, height: size.height)
        window.bringSubviewToFront(label)
    }
}
#endif

private struct MovedPaneKey: EnvironmentKey { static let defaultValue: TextFieldLift.Moved? = nil }

extension EnvironmentValues {
    /// How far the pane a view is in is moved up over the keyboard (TextFieldInView gives its own); nil in a layout that never moves.
    var movedPane: TextFieldLift.Moved? {
        get { self[MovedPaneKey.self] }
        set { self[MovedPaneKey.self] = newValue }
    }
}

struct InputOverlay: UIViewRepresentable {
    let videoSize: CGSize
    let send: (InputEvent) -> Void
    /// `StreamClient.setOwnPointer`; see `InputOverlayView.setOwnPointer`.
    let setOwnPointer: (CGPoint?, PointerPresence.Origin) -> Void
    let proxy: InputOverlayProxy
    /// The person's own keyboard is up (the proxy's `onOwnChange`): never the hardware keyboard's hold.
    @Binding var isKeyboardShown: Bool
    var latchedModifiers: KeyModifiers = []
    var lockedModifiers: KeyModifiers = []
    var onModifiersConsumed: () -> Void = {}
    /// `StreamClient.sendGesture`; see `InputOverlayView.sendGesture`.
    var sendGesture: (TrackpadGestures.Gesture, Int) -> Bool = { _, _ in false }
    /// `StreamClient.penLink`; see `InputOverlayView.pen`.
    var pen = PenLink()
    /// `StreamClient.dictatedBreakLink`; see `InputOverlayView.dictatedBreaks`.
    var dictatedBreaks = DictatedBreakLink()
    /// Whether the session's Mac repeats a held key (`StreamClient.hostKeyRepeat`); see
    /// `InputOverlayView.macRepeatsKeys`.
    var macRepeatsKeys: () -> Bool = { false }
    /// Whether the session's Mac takes a two-finger pinch and turn (`StreamClient.hostPinch`); see
    /// `InputOverlayView.macTakesPinch`. Before `readZoom`, so the stream screens' calls end as they did.
    var macTakesPinch: () -> Bool = { false }
    /// Whether the session's Mac has the ISO keyboards' two extra keys (ISOKeys.macHasThem of
    /// `StreamClient.hostKeyRepeat`); see `InputOverlayView.macHasISOKeys`.
    var macHasISOKeys: () -> Bool = { false }
    /// Whether the session's Mac has Kana and Eisu (LanguageKeys.macHasThem of `StreamClient.hostKeyRepeat`);
    /// see `InputOverlayView.macHasLanguageKeys`.
    var macHasLanguageKeys: () -> Bool = { false }
    /// What the session's Mac says of its input source (`StreamClient.macSwitching`); see
    /// `InputOverlayView.macSwitching`.
    var macSwitching: () -> HardwareKeyMap.Mac = { HardwareKeyMap.Mac() }
    /// The picture's zoom, kept by the stream screen (its StreamZoomModel, which ZoomedStreamView draws):
    /// read for every touch, written while two fingers pinch or move the picture. Nil keeps it in the
    /// view.
    var readZoom: (() -> StreamZoom)? = nil
    var writeZoom: ((StreamZoom) -> Void)? = nil
    /// `StreamClient.nativeTouchLink`; see `InputOverlayView.native`.
    var native = NativeTouchLink()
    /// See `InputOverlayView.pictureSeen`.
    var pictureSeen: (streaming: Bool, covered: Bool) = (true, false)

    func makeUIView(context: Context) -> InputOverlayView {
        #if DEBUG
        KeyboardTrap.shared.count("an input view made")
        #endif
        let view = InputOverlayView(frame: .zero)
        view.keyboardProxy = proxy
        proxy.view = view
        return view
    }

    func updateUIView(_ uiView: InputOverlayView, context: Context) {
        uiView.videoSize = videoSize
        uiView.send = send
        uiView.writeOwnPointer = setOwnPointer
        uiView.pictureSeen = pictureSeen
        uiView.lockedModifiers = lockedModifiers
        uiView.latchedModifiers = latchedModifiers
        uiView.sendGesture = sendGesture
        uiView.pen = pen
        uiView.native = native
        uiView.dictatedBreaks = dictatedBreaks
        uiView.macRepeatsKeys = macRepeatsKeys
        uiView.macHasISOKeys = macHasISOKeys
        uiView.macHasLanguageKeys = macHasLanguageKeys
        uiView.macSwitching = macSwitching
        uiView.readZoom = readZoom
        uiView.writeZoom = writeZoom
        uiView.macTakesPinch = macTakesPinch
        uiView.movedPane = context.environment.movedPane
        // Called straight from a UIKit text-input callback, never from inside a SwiftUI update,
        // so writing the binding here needs no hop.
        uiView.onModifiersConsumed = onModifiersConsumed
        proxy.onOwnChange = { shown in
            // Hops to the next runloop turn: resigning can happen inside a SwiftUI update
            // (a teardown, say), and writing the binding there is a "modifying state during
            // view update" warning waiting to happen.
            DispatchQueue.main.async { isKeyboardShown = shown }
        }
    }
}

// MARK: - The Mac's pinch and turn, as they go out

extension MacPinchSent {
    /// One step of the Mac's pinch or turn from `source` (PinchRouting's MacPinchSent, which keeps what is open), as
    /// the wire's event (`InputEvent.magnify`, `.rotate`), or nil when nothing goes: a began needs a place (a frame
    /// fraction, from `place`: nil when there is nowhere, and then nothing goes) unless `source` has a gesture open,
    /// whose place it joins; a change or an end goes only while its began is out, at its place. For the picture's
    /// input view and for a trackpad of Sill's own alike.
    mutating func event(_ kind: Kind, _ phase: StreamZoom.Stroke.MacStep.Phase, _ value: Double, from source: Source,
                        at place: () -> (x: Double, y: Double)?) -> InputEvent? {
        let at: (x: Double, y: Double)
        switch phase {
        case .began:
            guard let p = self.place(source) ?? place() else { return nil }
            at = p
            began(kind, source, at: p)
        case .changed:
            guard let p = self.at(kind, source) else { return nil }
            at = p
        case .ended:
            guard let p = self.at(kind, source) else { return nil }
            at = p
            ended(kind)
        }
        let wire: PinchPhase = phase == .began ? .began : phase == .changed ? .changed : .ended
        switch kind {
        case .magnify: return .magnify(wire, x: at.x, y: at.y, amount: value)
        case .rotate: return .rotate(wire, x: at.x, y: at.y, degrees: value)
        }
    }
}

// MARK: - Stroke observer

/// Feeds a surface's `TrackpadGestures` with every direct touch, so a stroke that has three fingers
/// down before any has moved sends the Mac nothing but its gesture, if it makes one
/// (docs/trackpad-gestures-plan.md §6.2). One on each glass surface: the portrait trackpad and the
/// stream. The stream's also hands each touch on (`onTouch`), for who two fingers belong to: the Mac's
/// scroll or the picture's zoom (StreamZoom.Stroke).
///
/// An observer, not the view's own touch callbacks: the pans, taps and long presses cancel the
/// view's touches as they recognize, after which the view hears no more of the stroke. This one sees
/// every direct touch and never recognizes (it stays possible, so UIKit ends it with the last
/// finger), takes none (`cancelsTouchesInView` off), delays none, can neither prevent another
/// recognizer nor be prevented by one, and is its own delegate so it runs beside all of them.
/// Only direct touches are fingers: a Pencil is the mouse, and a Magic Keyboard trackpad's click is
/// one indirect touch. Those only end a finished stroke's silence (`otherTouch`), since the
/// portrait trackpad's recognizers take them too.
final class StrokeObserver: UIGestureRecognizer, UIGestureRecognizerDelegate, WatchesTouchesOnly {
    private var strokes = TrackpadGestures()
    /// From three fingers down until the next stroke's first touch: the surface sends nothing.
    var silent: Bool { strokes.silent }
    /// A button the surface pressed is held (the trackpad's press-and-hold drag); asked as each
    /// finger lands, and no stroke goes silent while it is (its button must still come up).
    var holding: () -> Bool = { false }
    /// The stroke just went silent: close what it had opened (a scroll).
    var onSilenced: () -> Void = {}
    /// The decision, at the first lift of a finger that armed the stroke: the gesture and its
    /// fingers, 3 or 4.
    var onGesture: (TrackpadGestures.Gesture, Int) -> Void = { _, _ in }
    /// When the first finger of the finger stroke under way, or the last one, landed (a touch's
    /// clock): what a resting palm is judged by (PenStrokes.Palm).
    private(set) var strokeBeganAt: TimeInterval = 0
    /// A direct touch of the stroke, by its number, in the view's points: after the gestures' own look
    /// at it (and after `onSilenced`, for the finger that silences the stroke). The picture's zoom
    /// decides who a stroke belongs to from these (InputOverlayView, StreamZoom.Stroke).
    enum Touch {
        /// A touch event's moves together, each touch's number to where it is now.
        case down(Int, CGPoint), moved([Int: CGPoint]), up(Int), cancelled(Int)
    }
    var onTouch: (Touch) -> Void = { _ in }
    /// Each touch of the stroke, numbered as it lands.
    private var ids: [ObjectIdentifier: Int] = [:]
    private var nextID = 0

    init() {
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false
        delaysTouchesBegan = false
        delaysTouchesEnded = false
        delegate = self
    }

    override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool { false }
    override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool { false }
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

    /// Several touches of one event in a fixed order (by where they are), so the same touches always
    /// make the same stroke.
    private func ordered(_ touches: Set<UITouch>) -> [UITouch] {
        touches.sorted { a, b in
            let p = a.location(in: view), q = b.location(in: view)
            return p.x != q.x ? p.x < q.x : p.y < q.y
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        for touch in ordered(touches) {
            guard touch.type == .direct else { strokes.otherTouch(); continue }
            if ids.isEmpty { strokeBeganAt = touch.timestamp }
            let id = nextID
            nextID += 1
            ids[ObjectIdentifier(touch)] = id
            let point = touch.location(in: view)
            if strokes.down(id, at: point, time: touch.timestamp, holding: holding()) == .silenced { onSilenced() }
            onTouch(.down(id, point))
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        var moves: [Int: CGPoint] = [:]
        for touch in ordered(touches) {
            guard let id = ids[ObjectIdentifier(touch)] else { continue }
            let point = touch.location(in: view)
            strokes.moved(id, to: point, time: touch.timestamp)
            moves[id] = point
        }
        if !moves.isEmpty { onTouch(.moved(moves)) }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        for touch in ordered(touches) {
            guard let id = ids.removeValue(forKey: ObjectIdentifier(touch)) else { continue }
            if case .gesture(let gesture, let fingers) = strokes.up(id, at: touch.location(in: view), time: touch.timestamp) {
                onGesture(gesture, fingers)
            }
            onTouch(.up(id))
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        for touch in ordered(touches) {
            guard let id = ids.removeValue(forKey: ObjectIdentifier(touch)) else { continue }
            strokes.cancelled(id)
            onTouch(.cancelled(id))
        }
    }

    /// UIKit ends the observer with the stroke's last finger, after its touches have ended. A touch
    /// it never heard end (the observer ended early) counts as cancelled, so the next stroke starts
    /// clean and this one decides nothing more.
    override func reset() {
        super.reset()
        forget()
    }

    /// The touches it has are over for it, as if each were cancelled (hands at rest under Sill's own keyboard: TypingPalms).
    func forget() {
        for id in ids.values.sorted() {
            strokes.cancelled(id)
            onTouch(.cancelled(id))
        }
        ids.removeAll()
    }
}

// MARK: - Scroll momentum

/// The coast after a flicked scroll, generated here because the Mac will not make one: macOS adds
/// momentum in its trackpad driver, below the point where injected CGEvents enter, so a synthetic
/// gesture that ends simply stops. After a fast enough lift this emits one delta per display frame,
/// starting at the lift-off velocity and decaying exponentially, until the step is too small to
/// matter or `stop()` is called (a new touch).
///
/// Steps are in the owner's view points; the owner converts them to frame fractions exactly as it
/// does live pan deltas and brackets the run with `.momentumBegan` / `.momentumEnded` via the
/// callbacks. One run at a time: `start` stops any run still going (firing its end) first, and
/// `stop` always fires the end of a run that was going, so the host never sees an unclosed coast.
///
/// Main thread only (display link and gesture callbacks).
final class ScrollMomentum: NSObject {
    /// Lift-off speed, in points per second, below which a pan just stops. Anything slower is a
    /// placement, not a flick — roughly where UIScrollView's own coast stops being noticeable.
    private static let minimumSpeed: CGFloat = 150
    /// The rate the decay is defined at. The steps come at this rate too on a stream of 60 or less, where more of them
    /// would only be more messages; on a faster one at the screen's (`start`'s `rate`), or a coast shows 60 pictures a
    /// second on a stream of 120 (docs/frame-pace-plan.md).
    private static let tickRate: Double = 60
    /// Velocity kept per 1/60 s tick. At 0.96 a coast travels ≈ 0.42 s × lift-off speed, and a
    /// typical 1000–3000 pt/s flick coasts for ~1.6–2.1 s before `stopBelow` (a gentle 300 pt/s
    /// one for ~1.1 s), inside the 1.5–2.5 s tail of a Mac trackpad. By the same arithmetic 0.95
    /// gives ~1.3–1.7 s, short of it, and 0.97 ~2.2–2.8 s, past it. Tune here after trying it.
    private static let decayPerTick: Double = 0.96
    /// Stop once a tick would move less than this many points: past here the tail is invisible,
    /// and still sending it would only hold the Mac's gesture open.
    private static let stopBelow: Double = 0.3

    private var link: CADisplayLink?
    /// Points per second, decaying.
    private var velocity = CGPoint.zero
    private var lastTimestamp: CFTimeInterval = 0
    private var onStep: ((CGPoint) -> Void)?
    private var onEnd: (() -> Void)?

    /// Starts a coast if `velocity` (points per second, from the pan recognizer) is a flick, and
    /// does nothing otherwise. `onBegin` and the first step fire straight away, so the momentum
    /// follows the gesture's end without waiting a frame, as a real trackpad's does. `rate`: steps a second
    /// (FrameClock.steps); the coast goes as far and as long at any.
    func start(velocity: CGPoint, rate: Int, onBegin: () -> Void,
               onStep: @escaping (CGPoint) -> Void, onEnd: @escaping () -> Void) {
        stop()
        guard hypot(velocity.x, velocity.y) > Self.minimumSpeed else { return }
        self.velocity = velocity
        self.onStep = onStep
        self.onEnd = onEnd
        onBegin()
        let tick = 1 / Double(rate)
        onStep(CGPoint(x: velocity.x * tick, y: velocity.y * tick))

        // The link retains this object until it is invalidated, which `stop` always does, and a
        // run always ends on its own within a few seconds.
        let link = CADisplayLink(target: self, selector: #selector(advance))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: Float(min(rate, FramePace.least)), maximum: Float(rate), preferred: Float(rate))
        link.add(to: .main, forMode: .common)
        self.link = link
        lastTimestamp = CACurrentMediaTime()
    }

    /// Ends the run in progress, if any, firing its `onEnd`. Safe to call at any time.
    func stop() {
        guard let link else { return }
        link.invalidate()
        self.link = nil
        let end = onEnd
        onStep = nil
        onEnd = nil
        end?()
    }

    @objc private func advance(_ link: CADisplayLink) {
        // Real elapsed time rather than an assumed 1/60 s, so a skipped frame does not slow the
        // coast; clamped so a long stall (the app switcher) cannot turn into one big jump.
        let now = link.targetTimestamp
        let dt = min(now - lastTimestamp, 0.1)
        guard dt > 0 else { return }
        lastTimestamp = now

        let decay = CGFloat(pow(Self.decayPerTick, dt * Self.tickRate))
        velocity.x *= decay
        velocity.y *= decay
        // The stop rule is per 60 Hz tick whatever the actual frame interval was.
        guard Double(hypot(velocity.x, velocity.y)) / Self.tickRate >= Self.stopBelow else {
            stop()
            return
        }
        onStep?(CGPoint(x: velocity.x * dt, y: velocity.y * dt))
    }
}
