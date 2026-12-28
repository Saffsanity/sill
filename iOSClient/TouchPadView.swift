import SwiftUI
import UIKit
import StreamProtocol

/// The touch controller (TouchPadLayout's rules; docs/game-controller-plan.md §10): one view over the stream screen's
/// layouts, at the place TouchPadRoom.standing gives it: the trackpad's held upright (on a phone the key row's too while the
/// keyboard is down), the picture's pane held sideways, the same in and out of Full Screen, so it stays the same view, a
/// finger on it and all, while Sill's controls go and come around it. Shown while `shown` (StreamClient.touchPadShown: its
/// switch, a session, Sill in front, nothing over the stream), or in the DEBUG harness with `-SillTouchPad 1`
/// (`-SillTouchPadDemo 1`: a stick pushed and two buttons held, `2`: the D-pad up right and R3 held, `3`: a finger on the
/// trackpad, `4`: one just landed there, for photos).
struct TouchPadLayer: View {
    let shown: Bool
    /// Where it stands, in the stream screen's space, and what its controls keep clear of there.
    let standing: TouchPadRoom.Standing
    /// Why no game on the Mac has it now (StreamClient.controllersWaiting), said on it; nil while games have it.
    let waiting: String?
    /// The trackpad in its middle, Sill's own with everything it acts by, there while `standing.trackpad`.
    let trackpad: TrackpadView
    /// Each change of the controller's state, nil as its view goes (GamepadLink.touch). Main thread.
    let onState: (PadState?) -> Void
    /// Where the controls take touches, in the controller's own space (TouchPadView.onControls).
    @State private var controlRects: [CGRect] = []
    /// `waiting` once it has held a moment: right after connecting the Mac has not said anything yet.
    @State private var said: String?

    var body: some View {
        if TouchPadDebug.shows(shown) {
            GeometryReader { geo in
                let frame = geo.frame(in: .named(TourSpace.name))
                TouchPadOverlay(standing: standing, note: said, trackpad: trackpad, demo: TouchPadDebug.demo, onState: onState,
                                onControls: { rects in if rects != controlRects { controlRects = rects } })
                    // Stats for Nerds keeps off every control's touch (docs/stats-plan.md, "Wiring for the drafts").
                    .preference(key: StatsKeepOffKey.self, value: controlRects.map { $0.offsetBy(dx: frame.minX, dy: frame.minY) })
            }
            .frame(width: standing.rect.width, height: standing.rect.height)
            .position(x: standing.rect.midX, y: standing.rect.midY)
            .accessibilityLabel(GamepadPolicy.touchName)
            .accessibilityValue(said ?? "")
            .task(id: waiting) {
                if waiting != nil { try? await Task.sleep(for: .seconds(1)) }
                if !Task.isCancelled { said = waiting }
            }
        }
    }
}

private struct PictureTakesTouchesKey: EnvironmentKey {
    static let defaultValue = true
}

extension EnvironmentValues {
    /// Whether the picture takes touches (TouchPadRoom.pictureTakesTouches), as StreamScreen hands it to its layouts.
    var pictureTakesTouches: Bool {
        get { self[PictureTakesTouchesKey.self] }
        set { self[PictureTakesTouchesKey.self] = newValue }
    }
}

/// Over the picture's input in every layout: nothing while the picture takes touches, else the sink.
struct PictureTouchGate: View {
    @Environment(\.pictureTakesTouches) private var takes
    var body: some View {
        if !takes { PictureTouchSink() }
    }
}

/// While the touch controller lies over the picture, the picture takes no touch (TouchPadRoom.pictureTakesTouches): this
/// lies over the picture's input view and its Trackpad mode's view and keeps every touch, pointer, Pencil, hover and
/// scroll that lands on the picture from them. The window's own recognizers (full screen's swipe in) and the keyboard
/// (the input view keeps first responder) are not touched; nor is anything over the picture (the bar, a locked Mac's
/// cover, the link's line).
struct PictureTouchSink: UIViewRepresentable {
    func makeUIView(context: Context) -> Sink { Sink() }
    func updateUIView(_ view: Sink, context: Context) { view.movedPane = context.environment.movedPane }

    final class Sink: UIView {
        /// How far the picture's pane is moved up over the keyboard (TextFieldInView); nil upright.
        var movedPane: TextFieldLift.Moved?
        override init(frame: CGRect) {
            super.init(frame: frame)
            backgroundColor = .clear
            isMultipleTouchEnabled = true
            isAccessibilityElement = false
        }
        required init?(coder: NSCoder) { fatalError("not used") }
        // Taken and kept: never passed on to the next responder.
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {}
        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {}
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {}
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {}
        // Moved up with the picture over the keyboard (TextFieldInView), its first rows lie over the bar: nothing kept there.
        override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
            movedPane?.takesTouch(at: point.y) != false && super.point(inside: point, with: event)
        }
    }
}

/// DEBUG harness arguments (ContentView's contract): `-SillTouchPad 1`, `-SillTouchPadDemo 1`, `-SillTouchPadNote STATE`,
/// `-SillTouchPadSide row|stacked|lowest`, `-SillTouchPadClicks cap`, `-SillTouchPadPane drawn`.
enum TouchPadDebug {
    /// The harness's touch controller, whatever its switch (any value but 0).
    static var forced: Bool {
        #if DEBUG
        guard let v = UserDefaults.standard.string(forKey: "SillTouchPad") else { return false }
        return v != "0" && !v.isEmpty
        #else
        false
        #endif
    }
    /// Whether the touch controller shows: as StreamClient.touchPadShown says, or forced by the harness.
    static func shows(_ shown: Bool) -> Bool { shown || forced }
    /// The Mac's word the harness stands in for (PadStatus.State's, or `update` for a Mac before controllers): why no game
    /// has the controller.
    static var note: String? {
        #if DEBUG
        UserDefaults.standard.string(forKey: "SillTouchPadNote")
        #else
        nil
        #endif
    }
    /// What is held for a photo: 0 nothing, 1 a stick, A and RT, 2 the D-pad up right and R3, 3 the trackpad, 4 its light
    /// halfway out from a finger that just landed.
    static var demo: Int {
        #if DEBUG
        UserDefaults.standard.integer(forKey: "SillTouchPadDemo")
        #else
        0
        #endif
    }
    /// L3 and R3 as the sticks' caps alone, named on them, without buttons of their own: the other way to have them, drawn
    /// for Noah to choose from.
    static var capClicks: Bool {
        #if DEBUG
        UserDefaults.standard.string(forKey: "SillTouchPadClicks") == "cap"
        #else
        false
        #endif
    }
    /// `-SillTouchPadWay up|upright|right|downright|down|downleft|left|upleft`: that way of the D-pad held, for a photo.
    static var way: PadButtons? {
        #if DEBUG
        let names: [String: PadButtons] = ["up": .up, "upright": [.up, .right], "right": .right, "downright": [.down, .right], "down": .down,
                                           "downleft": [.down, .left], "left": .left, "upleft": [.up, .left]]
        return UserDefaults.standard.string(forKey: "SillTouchPadWay").flatMap { names[$0] }
        #else
        nil
        #endif
    }
    /// The trackpad's pane as iOS 17 to 25 have it, on an iOS with Liquid Glass (TouchPadPane): this Mac has no older simulator.
    static var drawnPane: Bool {
        #if DEBUG
        UserDefaults.standard.string(forKey: "SillTouchPadPane") == "drawn"
        #else
        false
        #endif
    }
    /// How low it goes on its side: Sill's own, or the other two drawn for Noah to choose from.
    static var side: TouchPadLayout.Side {
        #if DEBUG
        UserDefaults.standard.string(forKey: "SillTouchPadSide").flatMap(TouchPadLayout.Side.init(rawValue:)) ?? .row
        #else
        .row
        #endif
    }
}

struct TouchPadOverlay: UIViewRepresentable {
    var standing: TouchPadRoom.Standing
    var note: String?
    var trackpad: TrackpadView
    var demo = 0
    var onState: (PadState?) -> Void
    /// The controls' touch rectangles in the view's space, each time the arrangement changes (Stats for Nerds keeps off
    /// them). Main thread, after the layout pass.
    var onControls: ([CGRect]) -> Void = { _ in }

    func makeUIView(context: Context) -> TouchPadView { TouchPadView(standing: standing) }

    func updateUIView(_ view: TouchPadView, context: Context) {
        view.onState = onState
        view.onControls = onControls
        view.demo = demo
        if standing.trackpad { view.hand(trackpad, context.environment) }
        if view.standing != standing { view.standing = standing }
        if view.note != note { view.note = note }
    }

    static func dismantleUIView(_ view: TouchPadView, coordinator: ()) { view.gone() }
}

/// The touch controller's UIKit view: every finger tracked on its own (multi-touch), each change of the state handed on
/// at once from `touchesMoved` (no recognizer, no animation, nothing between the touch and GamepadLink). It takes only
/// the touches that land on a control or on its trackpad (TouchPadLayout.taker); a picture under it takes none
/// (PictureTouchSink), and upright, where it stands in the trackpad's place, the picture takes its own as ever.
///
/// The trackpad in the middle is Sill's own (TrackpadSurface, its recognizers, settings and all), a view in this one: a
/// touch belongs to the view it landed on until it lifts, so a thumb that slides off a stick over the trackpad still steers,
/// and a finger that slides off the trackpad presses nothing. Its pane of glass, there under a finger and where the controller is
/// clear of the picture, is TouchPadPane's.
final class TouchPadView: UIView, EdgeBandControl {
    /// Where it stands and what its controls keep clear of (TouchPadRoom.standing): nothing here asks the window.
    var standing: TouchPadRoom.Standing { didSet { setNeedsLayout() } }
    /// Why no game has it yet (GamepadPolicy.waiting), in the middle where there is room (TouchPadRoom.note).
    var note: String? { didSet { placeNote() } }
    private let noteLabel = NoteLabel()
    var demo = 0
    var onState: (PadState?) -> Void = { _ in }
    /// TouchPadOverlay.onControls.
    var onControls: ([CGRect]) -> Void = { _ in }
    private var controls: [TouchPadLayout.Control] = []
    private var tracker = TouchPadLayout.Tracker()
    private var last: PadState?
    private var lit: Set<Int> = []
    private var bases: [CAShapeLayer] = []
    private var knobs: [Int: CAShapeLayer] = [:]
    private var marks: [CALayer] = []
    private var cross: DpadLayer?
    private var ways: PadButtons = []
    private let tap = UIImpactFeedbackGenerator(style: .light)
    /// The trackpad's outline, nil with its switch off or no room for it; found once for each arrangement.
    private var pad: TouchPadTrackpad.Shape?
    private var surface: TrackpadSurface?
    private var hadTrackpad = false
    /// The trackpad's glass, and whether it hides until it is touched (TouchPadRoom.overPicture).
    private let pane = TouchPadPane(frame: .zero)
    private var hides = false

    init(standing: TouchPadRoom.Standing) {
        self.standing = standing
        super.init(frame: CGRect(origin: .zero, size: standing.rect.size))
        backgroundColor = .clear
        isMultipleTouchEnabled = true
        isAccessibilityElement = true
        accessibilityTraits = .allowsDirectInteraction
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    /// Gone from the screen: everything on the controller is let go. It stays plugged in on the Mac (GamepadLink.touch).
    func gone() {
        tracker.cancelAll()
        last = nil
        pane.gone()
        onState(nil)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        var now = standing.controls
        if TouchPadDebug.capClicks { now.removeAll { $0.kind == .button(.leftStick) || $0.kind == .button(.rightStick) } }
        let moved = now != controls, over = TouchPadRoom.overPicture(standing)
        guard moved || standing.trackpad != hadTrackpad || over != hides else { return }
        if moved || standing.trackpad != hadTrackpad { pad = standing.trackpad ? TouchPadTrackpad.shape(controls: now) : nil }
        (controls, hides) = (now, over)
        hadTrackpad = standing.trackpad
        placePad()
        if moved {
            tracker.cancelAll()
            rebuild()
            if demo > 0 || TouchPadDebug.way != nil { pose() }
            emit()
        } else {
            placeNote()
        }
        // Told after this layout pass, never inside SwiftUI's update.
        let rects = now.map(\.hit) + [pad?.bounds].compactMap { $0 }
        DispatchQueue.main.async { [weak self] in self?.onControls(rects) }
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        TouchPadLayout.taker(at: point, in: controls, pad: pad) != .nobody
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard super.hitTest(point, with: event) != nil else { return nil }
        return TouchPadLayout.taker(at: point, in: controls, pad: pad) == .trackpad ? surface : self
    }

    // MARK: The trackpad

    /// What its trackpad acts by, at each update.
    func hand(_ trackpad: TrackpadView, _ environment: EnvironmentValues) {
        var trackpad = trackpad
        // Its glass there while a finger is on it, the light where that is.
        let count = trackpad.onFingers
        trackpad.onFingers = { [weak self] n in
            self?.pane.touched(n)
            count(n)
        }
        let made = surface ?? trackpad.surface()
        surface = made
        made.onLead = { [weak self] point in self?.pane.follows(point) }
        trackpad.hand(to: made, environment)
    }

    /// The trackpad and its glass where `pad` is; gone with it. Both have the same frame, so a point of one is the other's.
    private func placePad() {
        guard let pad, let surface else {
            pane.place(nil, overPicture: hides)
            surface?.removeFromSuperview()
            return
        }
        surface.frame = pad.bounds
        if pane.superview == nil { insertSubview(pane, at: 0) }
        if surface.superview == nil { insertSubview(surface, aboveSubview: pane) }
        pane.place(pad, overPicture: hides)
        #if DEBUG
        if demo == 3 || demo == 4 { pane.pose(spreading: demo == 4) }
        #endif
    }

    // MARK: Touches

    // The trackpad's own come here too, up the responder chain: they are not the controller's.
    private func own(_ touches: Set<UITouch>) -> Set<UITouch> { touches.filter { $0.view === self } }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        let touches = own(touches)
        guard !touches.isEmpty else { return }
        for t in touches { _ = tracker.began(id(t), at: t.location(in: self), time: t.timestamp, controls: controls) }
        emit()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        let touches = own(touches)
        guard !touches.isEmpty else { return }
        for t in touches { tracker.moved(id(t), to: t.location(in: self), controls: controls) }
        emit()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { lift(own(touches)) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { lift(own(touches)) }

    private func lift(_ touches: Set<UITouch>) {
        guard !touches.isEmpty else { return }
        var clicked: PadButtons = []
        for t in touches { clicked.formUnion(tracker.ended(id(t), time: t.timestamp, controls: controls)) }
        if !clicked.isEmpty {
            // A quick tap on a stick: its click pressed and let go (the coalescer keeps it as a tap).
            var press = tracker.state(slot: 0, controls: controls)
            press.held.formUnion(clicked)
            onState(press)
            last = press
        }
        emit()
    }

    private func id(_ t: UITouch) -> Int { ObjectIdentifier(t).hashValue }

    /// The state the fingers make, handed on when it changed, and the controls lit and the knobs moved to match.
    private func emit() {
        let s = tracker.state(slot: 0, controls: controls)
        if s != last { last = s; onState(s) }
        let held = tracker.held(controls)
        let pressed = held.subtracting(lit).filter { if case .stick = controls[$0].kind { return false }; return true }
        // Each direction of the D-pad is felt, as the thumb comes to it.
        let directions = s.held.intersection([.up, .down, .left, .right])
        if !pressed.isEmpty { tap.impactOccurred() } else if directions != ways, !directions.isEmpty { tap.impactOccurred(intensity: 0.6) }
        ways = directions
        if held != lit || !tracker.touches.isEmpty || !knobs.isEmpty { redraw(held) }
        lit = held
    }

    /// DEBUG `-SillTouchPadDemo 1`: the left stick pushed up and right, A and the right trigger held; `2`: the D-pad up and
    /// right, and R3.
    private func pose() {
        #if DEBUG
        if demo >= 3 { DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in self?.sayTouches() } }
        #endif
        for (n, c) in controls.enumerated() {
            switch c.kind {
            case .stick(right: false) where demo == 1:
                _ = tracker.began(100 + n, at: c.center, time: 0, controls: controls)
                tracker.moved(100 + n, to: CGPoint(x: c.center.x + c.radius * 0.55, y: c.center.y - c.radius * 0.5), controls: controls)
            case .dpad where TouchPadDebug.way != nil:
                let way = TouchPadDebug.way!
                func share(_ more: PadButtons, _ less: PadButtons) -> CGFloat { way.contains(more) ? 0.5 : way.contains(less) ? -0.5 : 0 }
                _ = tracker.began(100 + n, at: CGPoint(x: c.center.x + c.radius * share(.right, .left), y: c.center.y + c.radius * share(.down, .up)),
                                  time: 0, controls: controls)
            case .dpad where demo == 2:
                _ = tracker.began(100 + n, at: CGPoint(x: c.center.x + c.radius * 0.5, y: c.center.y - c.radius * 0.5), time: 0, controls: controls)
            case .button(.rightStick) where demo == 2:
                _ = tracker.began(100 + n, at: c.center, time: 0, controls: controls)
            case .button(.south) where demo == 1, .trigger(right: true) where demo == 1:
                _ = tracker.began(100 + n, at: c.center, time: 0, controls: controls)
            default: break
            }
        }
    }

    #if DEBUG
    /// `-SillTouchPadDemo 3`: which view a touch in the middle of each control and at points of the trackpad reaches, through the
    /// window, everything over the controller included, on the console.
    private func sayTouches() {
        guard let window else { return }
        func reached(_ p: CGPoint) -> String {
            guard let hit = window.hitTest(convert(p, to: window), with: nil) else { return "nothing" }
            return hit === surface ? "the trackpad" : hit === self ? "the controls" : String(describing: type(of: hit))
        }
        print("touch pad: " + controls.map { "\($0.label): \(reached($0.center))" }.joined(separator: ", "))
        guard let pad else { print("touch pad: no trackpad"); return }
        let b = pad.bounds
        let at = [("its middle", CGPoint(x: b.midX, y: b.midY)), ("its top left", CGPoint(x: b.minX + 14, y: b.minY + 10)), ("its foot", CGPoint(x: b.midX, y: b.maxY - 3)),
                  ("past its foot's left corner", CGPoint(x: b.minX + 2, y: b.maxY - 2)), ("over it", CGPoint(x: b.midX, y: b.minY - 5))]
        print("touch pad: the trackpad \(Int(b.width.rounded()))x\(Int(b.height.rounded())), its travel \(standing.travel): " + at.map { "\($0.0): \(reached($0.1))" }.joined(separator: ", "))
    }
    #endif

    // MARK: Drawing

    private func rebuild() {
        noteLabel.removeFromSuperview()
        layer.sublayers?.forEach { if $0 !== pane.layer, $0 !== surface?.layer { $0.removeFromSuperlayer() } }
        bases = []; knobs = [:]; marks = []; cross = nil
        let scale = traitCollection.displayScale
        for (i, c) in controls.enumerated() {
            let base = CAShapeLayer()
            base.lineWidth = 1.5
            layer.addSublayer(base)
            bases.append(base)
            switch c.kind {
            case .stick(let right):
                let knob = CAShapeLayer()
                knob.fillColor = UIColor.white.withAlphaComponent(0.36).cgColor
                knob.strokeColor = UIColor.white.withAlphaComponent(0.5).cgColor
                knob.lineWidth = 1
                layer.addSublayer(knob)
                knobs[i] = knob
                if TouchPadDebug.capClicks {
                    let name = words(right ? "R3" : "L3", size: c.radius * 0.32)
                    name.frame.origin = CGPoint(x: c.radius * 0.45 - name.frame.width / 2, y: c.radius * 0.45 - name.frame.height / 2)
                    knob.addSublayer(name)
                }
            case .dpad:
                let dpad = DpadLayer(frame: c.frame)
                layer.addSublayer(dpad)
                cross = dpad
            case .button(let b) where b == .view || b == .menu:
                let symbol = UIImage(systemName: b == .view ? "rectangle.on.rectangle" : "line.3.horizontal",
                                     withConfiguration: UIImage.SymbolConfiguration(pointSize: c.radius * 0.8, weight: .semibold))?
                    .withTintColor(.white, renderingMode: .alwaysOriginal)
                let image = CALayer()
                if let symbol {
                    let size = symbol.size
                    image.frame = CGRect(x: c.frame.midX - size.width / 2, y: c.frame.midY - size.height / 2, width: size.width, height: size.height)
                    image.contents = UIGraphicsImageRenderer(size: size).image { _ in symbol.draw(at: .zero) }.cgImage
                    image.contentsScale = scale
                }
                image.opacity = 0.9
                layer.addSublayer(image)
                marks.append(image)
            default:
                let text = words(c.label, size: c.round ? c.radius * 0.85 : c.frame.height * 0.42)
                text.frame = CGRect(x: c.frame.minX, y: c.frame.midY - text.frame.height / 2, width: c.frame.width, height: text.frame.height)
                layer.addSublayer(text)
                marks.append(text)
            }
        }
        redraw([])
        placeNote()
    }

    /// A control's name in white.
    private func words(_ name: String, size: CGFloat) -> CATextLayer {
        let text = CATextLayer()
        text.string = NSAttributedString(string: name, attributes: [
            .font: UIFont.systemFont(ofSize: size, weight: .semibold),
            .foregroundColor: UIColor.white.withAlphaComponent(0.92)])
        text.alignmentMode = .center
        text.contentsScale = traitCollection.displayScale
        text.frame = CGRect(x: 0, y: 0, width: size * 2, height: size * 1.25)
        return text
    }

    /// The line that says why no game has the controller, under every control's touch; none where it has no room.
    private func placeNote() {
        guard let note, let rect = TouchPadRoom.note(controls: controls, pad: pad, fold: standing.fold, style: standing.style) else {
            noteLabel.removeFromSuperview()
            return
        }
        // Over the picture as low as it goes, just over the sticks, on a dark plate; in the trackpad, on its glass, and on the
        // plate too where that hides.
        noteLabel.say(note, in: rect, low: standing.style != .upright && pad == nil, plate: pad == nil || hides)
        if noteLabel.superview == nil { addSubview(noteLabel) }
    }

    private func redraw(_ held: Set<Int>) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let at = tracker.knobs(controls)
        for (i, c) in controls.enumerated() {
            let base = bases[i]
            // The D-pad lights the direction held, not its dish.
            let on = held.contains(i) && c.kind != .dpad
            let frame = c.frame
            base.path = c.round ? UIBezierPath(ovalIn: frame).cgPath
                : UIBezierPath(roundedRect: frame, cornerRadius: frame.height / 2).cgPath
            let fill: CGFloat = on ? 0.42 : 0.3
            base.fillColor = (on ? UIColor.white.withAlphaComponent(fill) : UIColor.black.withAlphaComponent(fill + 0.08)).cgColor
            base.strokeColor = UIColor.white.withAlphaComponent(0.45).cgColor
            if let knob = knobs[i] {
                let r = c.radius * TouchPadLayout.capShare
                let p = at[i] ?? CGPoint(x: frame.midX, y: frame.midY)
                knob.frame = CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)
                knob.path = UIBezierPath(ovalIn: knob.bounds).cgPath
            }
        }
        cross?.show(tracker.state(slot: 0, controls: controls).held)
        CATransaction.commit()
    }
}

/// The D-pad as an Xbox controller's is made (Noah, 2026-12-23: "make it shaped like an Xbox DPAD with 8 directions"): a
/// round dish with a cross raised in it, its four arms reaching for the rim, and between them the dish's four corners, which
/// are the diagonals. The direction held lights: an arm, or for a diagonal both its arms, as one shape that nowhere lies on
/// itself (TouchPadLayout.dpadLight), and the corner between them.
private final class DpadLayer: CALayer {
    private let light = CAShapeLayer()
    private let radius: CGFloat
    private var corners: [(PadButtons, CAShapeLayer)] = []

    init(frame: CGRect) {
        let r = min(frame.width, frame.height) / 2, c = CGPoint(x: r, y: r)
        radius = r
        super.init()
        self.frame = frame
        // The arms: 0.56 of the radius across, ending just inside the rim, their outer corners rounded.
        let half = r * TouchPadLayout.dpadHalf, reach = r * TouchPadLayout.dpadReach, round = r * TouchPadLayout.dpadRound
        func shape(_ path: CGPath, _ white: CGFloat) -> CAShapeLayer {
            let l = CAShapeLayer()
            l.path = path
            l.fillColor = UIColor.white.withAlphaComponent(white).cgColor
            addSublayer(l)
            return l
        }
        func turned(_ path: CGPath, _ quarters: Int) -> CGPath {
            var t = CGAffineTransform(translationX: c.x, y: c.y).rotated(by: CGFloat(quarters) * .pi / 2)
            return path.copy(using: &t) ?? path
        }
        // The four corners of the dish, up right first, clockwise: a wedge between two arms, short of both and of the rim.
        let gap = r * 0.07, inner = half + gap, rim = r * 0.9
        let from = asin(inner / rim)
        let wedge = CGMutablePath()
        wedge.move(to: CGPoint(x: inner, y: -inner))
        wedge.addLine(to: CGPoint(x: inner, y: -rim * cos(from)))
        wedge.addArc(center: .zero, radius: rim, startAngle: -.pi / 2 + from, endAngle: -from, clockwise: false)
        wedge.closeSubpath()
        for (i, way) in ([[.up, .right], [.down, .right], [.down, .left], [.up, .left]] as [PadButtons]).enumerated() {
            corners.append((way, shape(turned(wedge, i), 0.1)))
        }
        // The cross in one piece, then what is lit of it, then the arms' marks.
        let bar = CGPath(roundedRect: CGRect(x: -reach, y: -half, width: 2 * reach, height: 2 * half), cornerWidth: round, cornerHeight: round, transform: nil)
        let cross = shape(turned(bar, 0).union(turned(bar, 1)), 0.3)
        cross.strokeColor = UIColor.white.withAlphaComponent(0.55).cgColor
        cross.lineWidth = 1
        light.position = c
        light.fillColor = UIColor.white.withAlphaComponent(0.5).cgColor
        addSublayer(light)
        let point = CGMutablePath()
        let tip = r * 0.13
        point.addLines(between: [CGPoint(x: 0, y: -r * 0.76), CGPoint(x: tip, y: -r * 0.76 + tip * 1.3), CGPoint(x: -tip, y: -r * 0.76 + tip * 1.3)])
        point.closeSubpath()
        for i in 0..<4 { _ = shape(turned(point, i), 0.85) }
        show([])
    }

    override init(layer: Any) {
        radius = (layer as? DpadLayer)?.radius ?? 0
        super.init(layer: layer)
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    func show(_ held: PadButtons) {
        light.path = TouchPadLayout.dpadLight(held, radius: radius)
        for (way, corner) in corners { corner.fillColor = UIColor.white.withAlphaComponent(held.isSuperset(of: way) ? 0.5 : 0.1).cgColor }
    }
}

/// The touch controller's line: its text on a dark plate just large enough for it, so it reads over the picture too. The
/// largest of 13 points down to 10 that fits. No touch is its own (TouchPadView.point(inside:)), and VoiceOver hears it as
/// the controller's value.
private final class NoteLabel: UIView {
    private let label = UILabel()
    static let plate = UIColor.black.withAlphaComponent(0.55)

    override init(frame: CGRect) {
        super.init(frame: frame)
        layer.cornerRadius = 10
        layer.cornerCurve = .continuous
        isUserInteractionEnabled = false
        label.numberOfLines = 0
        label.textAlignment = .center
        label.textColor = UIColor.white.withAlphaComponent(0.85)
        addSubview(label)
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    /// `low`: at the foot of `rect`, else in its middle. `plate`: on a dark one; else the text alone.
    func say(_ text: String, in rect: CGRect, low: Bool, plate: Bool) {
        let pad = plate ? CGSize(width: 10, height: 6) : .zero
        backgroundColor = plate ? Self.plate : .clear
        label.text = text
        let room = CGSize(width: rect.width - 2 * pad.width, height: rect.height - 2 * pad.height)
        var size = CGSize.zero
        for points in stride(from: CGFloat(13), through: 10, by: -1) {
            label.font = .systemFont(ofSize: points, weight: .medium)
            size = label.sizeThatFits(CGSize(width: room.width, height: .greatestFiniteMagnitude))
            if size.height <= room.height { break }
        }
        size = CGSize(width: min(size.width.rounded(.up), room.width), height: min(size.height.rounded(.up), room.height))
        let height = size.height + 2 * pad.height
        frame = CGRect(x: rect.midX - size.width / 2 - pad.width, y: low ? rect.maxY - height : rect.midY - height / 2,
                       width: size.width + 2 * pad.width, height: height)
        label.frame = CGRect(origin: CGPoint(x: pad.width, y: pad.height), size: size)
    }
}
