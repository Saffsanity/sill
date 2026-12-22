import SwiftUI
import UIKit
import StreamProtocol

/// The touch controller (TouchPadLayout's rules; docs/game-controller-plan.md §10), where the stream screens put it: in
/// the trackpad's place held upright (on a phone the key row's too while the keyboard is down), over the picture's pane
/// held sideways and in full screen. Shown while `shown` (StreamClient.touchPadShown: its switch, a session, Sill in
/// front, nothing over the stream), or in the DEBUG harness with `-SillTouchPad 1` (`-SillTouchPadDemo 1`: a stick
/// pushed and two buttons held, for photos). The Duo's fold, read from the stream screen's space (TourSpace), keeps
/// View and Menu either side of it and everything else off it.
struct TouchPadLayer: View {
    let shown: Bool
    /// Each change of the controller's state, nil as its view goes (GamepadLink.touch). Main thread.
    let onState: (PadState?) -> Void
    @Environment(\.duoFold) private var duoFold
    /// Where the controls take touches, in the controller's own space (TouchPadView.onControls).
    @State private var controlRects: [CGRect] = []

    var body: some View {
        if TouchPadDebug.shows(shown) {
            GeometryReader { geo in
                let frame = geo.frame(in: .named(TourSpace.name))
                TouchPadOverlay(fold: duoFold.verticalBand.map { $0.offsetBy(dx: -frame.minX, dy: -frame.minY) },
                                demo: TouchPadDebug.demo, onState: onState,
                                onControls: { rects in if rects != controlRects { controlRects = rects } })
                    // Stats for Nerds keeps off every control's touch (docs/stats-plan.md, "Wiring for the drafts").
                    .preference(key: StatsKeepOffKey.self, value: controlRects.map { $0.offsetBy(dx: frame.minX, dy: frame.minY) })
            }
            .accessibilityLabel(GamepadPolicy.touchName)
        }
    }
}

/// While the touch controller is on, the picture takes no touch (TouchPadLayout.Placement.pictureTakesTouches): this
/// lies over the picture's input view and its Trackpad mode's view and keeps every touch, pointer, Pencil, hover and
/// scroll that lands on the picture from them. The window's own recognizers (full screen's swipe in) and the keyboard
/// (the input view keeps first responder) are not touched; nor is anything over the picture (the bar, a locked Mac's
/// cover, the link's line).
struct PictureTouchSink: UIViewRepresentable {
    func makeUIView(context: Context) -> Sink { Sink() }
    func updateUIView(_ view: Sink, context: Context) {}

    final class Sink: UIView {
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
    }
}

/// DEBUG harness arguments (ContentView's contract): `-SillTouchPad 1`, `-SillTouchPadDemo 1`.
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
    static var demo: Bool {
        #if DEBUG
        UserDefaults.standard.bool(forKey: "SillTouchPadDemo")
        #else
        false
        #endif
    }
}

struct TouchPadOverlay: UIViewRepresentable {
    var fold: CGRect?
    var demo = false
    var onState: (PadState?) -> Void
    /// The controls' touch rectangles in the view's space, each time the arrangement changes (Stats for Nerds keeps off
    /// them). Main thread, after the layout pass.
    var onControls: ([CGRect]) -> Void = { _ in }

    func makeUIView(context: Context) -> TouchPadView { TouchPadView() }

    func updateUIView(_ view: TouchPadView, context: Context) {
        view.onState = onState
        view.onControls = onControls
        view.demo = demo
        if view.fold != fold { view.fold = fold }
    }

    static func dismantleUIView(_ view: TouchPadView, coordinator: ()) { view.gone() }
}

/// The touch controller's UIKit view: every finger tracked on its own (multi-touch), each change of the state handed on
/// at once from `touchesMoved` (no recognizer, no animation, nothing between the touch and GamepadLink). It takes only
/// the touches that land on a control (`point(inside:)`); under it the picture takes none (PictureTouchSink) and upright
/// it stands in the trackpad's place.
final class TouchPadView: UIView {
    /// The Duo's fold down the middle (the book pose), in this view's space.
    var fold: CGRect? { didSet { setNeedsLayout() } }
    var demo = false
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
    private let tap = UIImpactFeedbackGenerator(style: .light)

    override init(frame: CGRect) {
        super.init(frame: frame)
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
        onState(nil)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let now = TouchPadLayout.controls(size: bounds.size, insets: keptClear(), fold: fold)
        guard now != controls else { return }
        controls = now
        tracker.cancelAll()
        rebuild()
        if demo { pose() }
        emit()
        // Told after this layout pass, never inside SwiftUI's update.
        let rects = now.map(\.hit)
        DispatchQueue.main.async { [weak self] in self?.onControls(rects) }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        setNeedsLayout()
    }

    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        setNeedsLayout()
    }

    /// What the controls keep clear of, in this view's space: the window's safe area where it reaches into this view
    /// (the camera's pill and its column on the Duo's cover, the Dynamic Island, the home indicator), whichever is more,
    /// it or this view's own; and the band at the window's left edge where full screen's swipe in begins
    /// (EdgeSwipe.reach), so a press on the D-pad never brings the controls back.
    private func keptClear() -> TouchPadLayout.Insets {
        var kept = TouchPadLayout.Insets(top: safeAreaInsets.top, left: safeAreaInsets.left,
                                         bottom: safeAreaInsets.bottom, right: safeAreaInsets.right)
        guard let window else { return kept }
        let mine = convert(bounds, to: window)
        let safe = window.bounds.inset(by: window.safeAreaInsets)
        kept.top = max(kept.top, safe.minY - mine.minY)
        kept.left = max(kept.left, safe.minX - mine.minX)
        kept.bottom = max(kept.bottom, mine.maxY - safe.maxY)
        kept.right = max(kept.right, mine.maxX - safe.maxX)
        let band = CGFloat(EdgeSwipe.reach(leftInset: Double(window.safeAreaInsets.left)))
        kept.left = max(kept.left, band - mine.minX - TouchPadLayout.tightMargin)
        return TouchPadLayout.Insets(top: max(0, kept.top), left: max(0, kept.left), bottom: max(0, kept.bottom), right: max(0, kept.right))
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        TouchPadLayout.control(at: point, in: controls) != nil
    }

    // MARK: Touches

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches { _ = tracker.began(id(t), at: t.location(in: self), time: t.timestamp, controls: controls) }
        emit()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches { tracker.moved(id(t), to: t.location(in: self)) }
        emit()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { lift(touches) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { lift(touches) }

    private func lift(_ touches: Set<UITouch>) {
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
        if !pressed.isEmpty { tap.impactOccurred() }
        if held != lit || !tracker.touches.isEmpty || !knobs.isEmpty { redraw(held) }
        lit = held
    }

    /// DEBUG `-SillTouchPadDemo 1`: the left stick pushed up and right, A and the right trigger held.
    private func pose() {
        for (n, c) in controls.enumerated() {
            switch c.kind {
            case .stick(right: false):
                _ = tracker.began(100 + n, at: c.center, time: 0, controls: controls)
                tracker.moved(100 + n, to: CGPoint(x: c.center.x + c.radius * 0.55, y: c.center.y - c.radius * 0.5))
            case .button(.south), .trigger(right: true):
                _ = tracker.began(100 + n, at: c.center, time: 0, controls: controls)
            default: break
            }
        }
    }

    // MARK: Drawing

    private func rebuild() {
        layer.sublayers?.forEach { $0.removeFromSuperlayer() }
        bases = []; knobs = [:]; marks = []
        let scale = traitCollection.displayScale
        for (i, c) in controls.enumerated() {
            let base = CAShapeLayer()
            base.lineWidth = 1.5
            layer.addSublayer(base)
            bases.append(base)
            switch c.kind {
            case .stick:
                let knob = CAShapeLayer()
                knob.fillColor = UIColor.white.withAlphaComponent(0.36).cgColor
                knob.strokeColor = UIColor.white.withAlphaComponent(0.5).cgColor
                knob.lineWidth = 1
                layer.addSublayer(knob)
                knobs[i] = knob
            case .dpad:
                let cross = CAShapeLayer()
                cross.fillColor = UIColor.white.withAlphaComponent(0.4).cgColor
                cross.path = Self.cross(in: c.frame).cgPath
                layer.addSublayer(cross)
                marks.append(cross)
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
                let text = CATextLayer()
                let size = c.round ? c.radius * 0.85 : c.frame.height * 0.42
                text.string = NSAttributedString(string: c.label, attributes: [
                    .font: UIFont.systemFont(ofSize: size, weight: .semibold),
                    .foregroundColor: UIColor.white.withAlphaComponent(0.92)])
                text.alignmentMode = .center
                text.contentsScale = scale
                let h = size * 1.25
                text.frame = CGRect(x: c.frame.minX, y: c.frame.midY - h / 2, width: c.frame.width, height: h)
                layer.addSublayer(text)
                marks.append(text)
            }
        }
        redraw([])
    }

    private func redraw(_ held: Set<Int>) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let at = tracker.knobs(controls)
        for (i, c) in controls.enumerated() {
            let base = bases[i]
            let on = held.contains(i)
            let frame = c.frame
            base.path = c.round ? UIBezierPath(ovalIn: frame).cgPath
                : UIBezierPath(roundedRect: frame, cornerRadius: frame.height / 2).cgPath
            let fill: CGFloat = on ? 0.42 : 0.3
            base.fillColor = (on ? UIColor.white.withAlphaComponent(fill) : UIColor.black.withAlphaComponent(fill + 0.08)).cgColor
            base.strokeColor = UIColor.white.withAlphaComponent(0.45).cgColor
            if let knob = knobs[i] {
                let r = c.radius * 0.45
                let p = at[i] ?? CGPoint(x: frame.midX, y: frame.midY)
                knob.path = UIBezierPath(ovalIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)).cgPath
            }
        }
        CATransaction.commit()
    }

    /// The D-pad's cross: four arms a third of its width wide, rounded at the ends.
    private static func cross(in r: CGRect) -> UIBezierPath {
        let arm = r.width * 0.3, reach = r.width * 0.36
        let c = CGPoint(x: r.midX, y: r.midY)
        let path = UIBezierPath(roundedRect: CGRect(x: c.x - reach, y: c.y - arm / 2, width: reach * 2, height: arm), cornerRadius: arm * 0.25)
        path.append(UIBezierPath(roundedRect: CGRect(x: c.x - arm / 2, y: c.y - reach, width: arm, height: reach * 2), cornerRadius: arm * 0.25))
        return path
    }
}
