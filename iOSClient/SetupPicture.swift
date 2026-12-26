import SwiftUI
import UIKit

// The first-time setup's pictures (SetupPolicy; docs/first-run-setup-plan.md): each choice drawn as the thing itself, a finger
// that taps a Mac's window, the keyboard that comes up, the icon that lands. Drawn in code, on the mockup's own grid of 360
// by 240 points, as Core Animation layers whose animations the render server runs at the screen's full rate (ScreenPace.full):
// each plays `plays` times when its page comes or a choice is picked, then its animations are over and gone, and the picture
// stands on its last moment. None at all under Reduce Motion or in Low Power Mode, which show that moment at once.

/// What a picture shows. Another one is another view: the one before fades as it comes.
enum SetupScene: Hashable {
    case welcome, direct, native, trackpad, keyboardUp, keyboardWaits
    /// The Mac always plays; the device (an iPad with `pad`) plays too, or is quiet.
    case sound(plays: Bool, pad: Bool)
    case icon(AppIconChoice)
    /// The top of an iPhone, the style round its Dynamic Island.
    case camera(CameraCorner.Style)
    /// On the closed Duo the style plays round the real camera: the picture is the Mac's alone.
    case cover
    case find(pad: Bool)
    /// A camera style's tile among the choices, still.
    case tile(CameraCorner.Style)

    /// The grid it is drawn on.
    var grid: CGSize {
        switch self {
        case .welcome: return CGSize(width: 360, height: 330)
        case .tile: return CGSize(width: 44, height: 30)
        default: return CGSize(width: 360, height: 240)
        }
    }

    /// The moment a harness photo shows it at, as the mockup's stills do.
    var photo: Double {
        switch self {
        case .welcome: return 4.2
        case .direct: return 1.25
        case .trackpad: return 1.15
        case .native: return 1.75
        case .keyboardUp, .keyboardWaits: return 2.4
        case .sound: return 0.6
        case .icon: return 2
        case .camera: return 0.7
        case .find: return 5.2
        case .cover, .tile: return 0
        }
    }
}

/// What the Welcome picture's Mac and iPhone stand on: Noah's to pick, one constant (`SetupArt.ground`).
enum SetupGroundKind { case shadow, glow, mirror }

struct SetupPicture: UIViewRepresentable {
    let scene: SetupScene
    var tint: UIColor = .white
    /// The words' colour on the page: dark in the light look.
    var ink: UIColor = .white
    /// It may move: not under Reduce Motion, nor in Low Power Mode.
    var moves = true
    /// Another number, played again.
    var turn = 0

    func makeUIView(context: Context) -> SetupPictureView {
        let view = SetupPictureView()
        view.isUserInteractionEnabled = false
        view.show(self)
        return view
    }

    func updateUIView(_ view: SetupPictureView, context: Context) { view.show(self) }
    static func dismantleUIView(_ view: SetupPictureView, coordinator: ()) { view.clear() }
}

final class SetupPictureView: UIView {
    private var shown: SetupPicture?
    private var drawn = CGSize.zero
    private var started = false

    func show(_ picture: SetupPicture) {
        let old = shown
        shown = picture
        guard let old else { setNeedsLayout(); return }
        if old.scene != picture.scene || old.tint != picture.tint || old.ink != picture.ink || old.moves != picture.moves || old.turn != picture.turn {
            started = false
            draw()
        }
    }

    func clear() {
        shown = nil
        layer.sublayers?.forEach { $0.removeFromSuperlayer() }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if bounds.size != drawn { draw() }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil, !started { draw() }
    }

    /// Everything anew at this size. A size that changed while it played (a turn, a fold) leaves it on its last moment.
    private func draw() {
        guard let shown, bounds.width > 1, bounds.height > 1, window != nil else { return }
        let plays = !started && shown.moves
        started = true
        drawn = bounds.size
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.sublayers?.forEach { $0.removeFromSuperlayer() }
        let root = CALayer()
        root.frame = bounds
        layer.addSublayer(root)
        let art = SetupArt(root: root, grid: shown.scene.grid, tint: shown.tint, ink: shown.ink,
                           scale: traitCollection.displayScale > 0 ? traitCollection.displayScale : 3,
                           time: SetupHarness.moment(shown.scene).map(SetupArt.Time.held) ?? (plays ? .plays : .over))
        art.draw(shown.scene)
        CATransaction.commit()
    }
}

/// The drawing: the mockup's shapes and timings on its own grid, one layer a shape.
final class SetupArt {
    /// What the Welcome picture stands on: the reflection (Noah, 2026-12-26: "I think I like the reflection the best.").
    static let ground = SetupGroundKind.mirror
    /// How often a picture plays before it rests.
    static let plays = 2

    enum Time {
        case plays, over
        /// Stopped at this many seconds (a harness photo).
        case held(Double)
    }

    private let k: CGFloat, origin: CGPoint
    private let tint: UIColor, ink: UIColor
    private let scale: CGFloat
    private let time: Time
    private var into: CALayer
    private let epoch: Double

    init(root: CALayer, grid: CGSize, tint: UIColor, ink: UIColor, scale: CGFloat, time: Time) {
        k = min(root.bounds.width / grid.width, root.bounds.height / grid.height)
        origin = CGPoint(x: (root.bounds.width - grid.width * k) / 2, y: (root.bounds.height - grid.height * k) / 2)
        (self.tint, self.ink, self.scale, self.time) = (tint, ink, scale, time)
        into = root
        switch time {
        case .held(let at):
            // A layer that stands still: its own clock says `at`, and every animation begins at its first moment.
            root.speed = 0
            root.timeOffset = at + 0.001
            epoch = 0.001
        case .plays, .over:
            epoch = root.convertTime(CACurrentMediaTime(), from: nil) + 0.15
        }
    }

    // MARK: Shapes

    private func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
        CGRect(x: origin.x + x * k, y: origin.y + y * k, width: w * k, height: h * k)
    }
    private func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: origin.x + x * k, y: origin.y + y * k) }
    private static func hex(_ v: UInt32, _ alpha: CGFloat = 1) -> UIColor {
        UIColor(red: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: alpha)
    }
    private static let white = UIColor.white, black = UIColor.black, blue = hex(0x3B6CF0), periwinkle = hex(0x9BB7FF)

    /// A layer that covers `r` and whose own space is the picture's, so what goes into it is placed as anywhere else and it
    /// moves about its middle.
    private func place(_ layer: CALayer, _ r: CGRect) {
        layer.bounds = r
        layer.position = CGPoint(x: r.midX, y: r.midY)
        layer.contentsScale = scale
        layer.allowsEdgeAntialiasing = true
        into.addSublayer(layer)
    }

    @discardableResult private func path(_ path: CGPath, _ r: CGRect, fill: UIColor? = nil, stroke: UIColor? = nil, width: CGFloat = 1,
                                         dash: [CGFloat]? = nil, cap: CAShapeLayerLineCap = .round) -> CAShapeLayer {
        let layer = CAShapeLayer()
        layer.path = path
        layer.fillColor = fill?.cgColor
        layer.strokeColor = stroke?.cgColor
        layer.lineWidth = width * k
        layer.lineCap = cap
        layer.lineJoin = .round
        layer.lineDashPattern = dash?.map { NSNumber(value: Double($0 * k)) }
        place(layer, r)
        return layer
    }

    @discardableResult private func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, r: CGFloat = 0, _ fill: UIColor?,
                                         stroke: UIColor? = nil, width: CGFloat = 1, dash: [CGFloat]? = nil) -> CAShapeLayer {
        let b = box(x, y, w, h), radius = min(r * k, b.width / 2, b.height / 2)
        return path(CGPath(roundedRect: b, cornerWidth: radius, cornerHeight: radius, transform: nil), b, fill: fill, stroke: stroke, width: width, dash: dash)
    }

    @discardableResult private func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ fill: UIColor?, stroke: UIColor? = nil, width: CGFloat = 1) -> CAShapeLayer {
        let b = box(x - r, y - r, 2 * r, 2 * r)
        return path(CGPath(ellipseIn: b, transform: nil), b, fill: fill, stroke: stroke, width: width)
    }

    private func ellipse(_ x: CGFloat, _ y: CGFloat, _ rx: CGFloat, _ ry: CGFloat, _ fill: UIColor) {
        let b = box(x - rx, y - ry, 2 * rx, 2 * ry)
        path(CGPath(ellipseIn: b, transform: nil), b, fill: fill)
    }

    @discardableResult private func gradient(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, r: CGFloat = 0, _ stops: [(CGFloat, UIColor)],
                                             to end: CGPoint = CGPoint(x: 1, y: 1)) -> CAGradientLayer {
        let layer = CAGradientLayer()
        layer.colors = stops.map(\.1.cgColor)
        layer.locations = stops.map { NSNumber(value: Double($0.0)) }
        layer.startPoint = .zero
        layer.endPoint = end
        layer.cornerRadius = r * k
        place(layer, box(x, y, w, h))
        return layer
    }
    private static let wallpaper: [(CGFloat, UIColor)] = [(0, hex(0x3F73E0)), (0.55, hex(0x7D5FD0)), (1, hex(0xD0707E))]
    private static let metal: [(CGFloat, UIColor)] = [(0, hex(0x878A93)), (1, hex(0x4C4E56))]
    private static let sky: [(CGFloat, UIColor)] = [(0, hex(0x8FD3FF)), (1, hex(0xE9F6FF))]

    @discardableResult private func line(_ points: [(CGFloat, CGFloat)], _ stroke: UIColor, width: CGFloat, dash: [CGFloat]? = nil) -> CAShapeLayer {
        let p = CGMutablePath()
        p.addLines(between: points.map { at($0.0, $0.1) })
        return path(p, p.boundingBox, stroke: stroke, width: width, dash: dash)
    }

    /// An arc of `r` round (x, y), degrees from the right going down.
    @discardableResult private func arc(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, from: CGFloat, to: CGFloat, _ stroke: UIColor, width: CGFloat) -> CAShapeLayer {
        let p = CGMutablePath()
        p.addArc(center: at(x, y), radius: r * k, startAngle: from * .pi / 180, endAngle: to * .pi / 180, clockwise: false)
        return path(p, p.boundingBox, stroke: stroke, width: width)
    }

    private func text(_ words: String, _ x: CGFloat, _ y: CGFloat, size: CGFloat, _ colour: UIColor, weight: UIFont.Weight) {
        let font = UIFont.systemFont(ofSize: size * k, weight: weight)
        let s = NSAttributedString(string: words, attributes: [.font: font, .foregroundColor: colour])
        let w = ceil(s.size().width) + 2, base = at(x, y)
        let layer = CATextLayer()
        layer.string = s
        layer.alignmentMode = .center
        place(layer, CGRect(x: base.x - w / 2, y: base.y - font.ascender, width: w, height: ceil(font.lineHeight)))
        layer.bounds.origin = .zero         // a text layer draws from its own corner
    }

    /// What `draw` adds is one: it moves, fades and turns together, about the middle of `r`.
    @discardableResult private func group(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, clip radius: CGFloat? = nil, _ draw: () -> Void) -> CALayer {
        let layer = CALayer()
        place(layer, box(x, y, w, h))
        if let radius {
            layer.masksToBounds = true
            layer.cornerRadius = radius * k
        }
        let outer = into
        into = layer
        draw()
        into = outer
        return layer
    }

    /// A shape's soft shadow, or its light, alone.
    private func blur(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, r: CGFloat, by deviation: CGFloat, _ colour: UIColor, _ opacity: Float) {
        let layer = CALayer(), b = box(x, y, w, h), radius = min(r * k, b.height / 2)
        place(layer, b)
        layer.shadowPath = CGPath(roundedRect: b, cornerWidth: radius, cornerHeight: radius, transform: nil)
        layer.shadowColor = colour.cgColor
        layer.shadowOffset = .zero
        layer.shadowRadius = deviation * k
        layer.shadowOpacity = opacity
    }

    // MARK: Motion

    /// Where something is: moved, then scaled and turned about its own middle.
    private func pose(_ dx: CGFloat = 0, _ dy: CGFloat = 0, _ s: CGFloat = 1, turn: CGFloat = 0) -> CATransform3D {
        let turned = CATransform3DConcat(CATransform3DMakeScale(s, s, 1), CATransform3DMakeRotation(turn * .pi / 180, 0, 0, 1))
        return CATransform3DConcat(turned, CATransform3DMakeTranslation(dx * k, dy * k, 0))
    }

    private enum Curve {
        case steady, ease, out, both, glide, land, pop, rise, wipe
        var function: CAMediaTimingFunction {
            switch self {
            case .steady: return CAMediaTimingFunction(name: .linear)
            case .ease: return CAMediaTimingFunction(name: .default)
            case .out: return CAMediaTimingFunction(name: .easeOut)
            case .both: return CAMediaTimingFunction(name: .easeInEaseOut)
            case .glide: return CAMediaTimingFunction(controlPoints: 0.4, 0, 0.2, 1)
            case .land: return CAMediaTimingFunction(controlPoints: 0.45, 0, 0.2, 1)
            case .pop: return CAMediaTimingFunction(controlPoints: 0.3, 1.5, 0.5, 1)
            case .rise: return CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.3, 1)
            case .wipe: return CAMediaTimingFunction(controlPoints: 0.3, 1.4, 0.5, 1)
            }
        }
    }

    /// `layer`'s `key` through `frames` (a part of `seconds` and its value), each step on `curve`, `times` over; it rests on the
    /// last frame, which is what the layer holds from the start, so nothing is left to run.
    private func move(_ layer: CALayer, _ key: String, _ frames: [(Double, Any)], _ seconds: Double, times: Int = SetupArt.plays,
                      after delay: Double = 0, _ curve: Curve = .ease) {
        guard let last = frames.last else { return }
        layer.setValue(last.1, forKeyPath: key)
        if case .over = time { return }
        let animation = CAKeyframeAnimation(keyPath: key)
        animation.values = frames.map(\.1)
        animation.keyTimes = frames.map { NSNumber(value: $0.0) }
        animation.timingFunctions = Array(repeating: curve.function, count: max(0, frames.count - 1))
        animation.duration = seconds
        animation.repeatCount = Float(max(1, times))
        animation.beginTime = epoch + delay
        animation.fillMode = .backwards
        animation.preferredFrameRateRange = ScreenPace.full
        layer.add(animation, forKey: key)
    }

    // MARK: Parts

    /// A Mac window as Sill's icon has it: white, with the periwinkle title bar.
    private func window(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ body: () -> Void = {}) {
        rect(x - 2, y + 3, w + 4, h + 3, r: 11, Self.black.withAlphaComponent(0.16))
        rect(x, y, w, h, r: 9, Self.white)
        let p = CGMutablePath(), b = box(x, y, w, 20), r = 9 * k
        p.move(to: CGPoint(x: b.minX, y: b.maxY))
        p.addArc(tangent1End: CGPoint(x: b.minX, y: b.minY), tangent2End: CGPoint(x: b.maxX, y: b.minY), radius: r)
        p.addArc(tangent1End: CGPoint(x: b.maxX, y: b.minY), tangent2End: CGPoint(x: b.maxX, y: b.maxY), radius: r)
        p.addLine(to: CGPoint(x: b.maxX, y: b.maxY))
        p.closeSubpath()
        path(p, b, fill: Self.periwinkle)
        for (i, alpha) in [0.85, 0.6, 0.42].enumerated() { circle(x + 13 + 10 * CGFloat(i), y + 10, 3, Self.white.withAlphaComponent(alpha)) }
        body()
    }

    private func lines(_ x: CGFloat, _ y: CGFloat, _ s: CGFloat = 1) {
        for (i, (w, alpha)) in [(96, 0.85), (132, 0.5), (70, 0.5)].enumerated() {
            rect(x, y + 15 * CGFloat(i), CGFloat(w) * s, 7, r: 3.5, Self.hex(0x5A5F6B, alpha))
        }
    }

    /// The streamed picture, a Mac's desktop in a rounded pane: `inside` cut to it, `over` on top of it (fingers).
    private func screen(_ inside: () -> Void, over: () -> Void = {}) {
        ellipse(180, 215, 128, 10, tint.withAlphaComponent(0.2))
        group(30, 14, 300, 188, clip: 18) {
            gradient(30, 14, 300, 188, Self.wallpaper)
            rect(30, 14, 300, 10, Self.white.withAlphaComponent(0.16))
            rect(121, 178, 118, 17, r: 6, Self.white.withAlphaComponent(0.24))
            for (i, c) in [0x3B7BE8, 0x5B5FE6, 0x2E9E5B, 0x9A7B1E, 0xB8506E, 0x2C8FA8].enumerated() {
                rect(129 + CGFloat(i) * 18, 180.5, 12, 12, r: 3.2, Self.hex(UInt32(c)))
            }
            inside()
        }
        rect(30.5, 14.5, 299, 187, r: 17.5, nil, stroke: Self.white.withAlphaComponent(0.3))
        over()
    }

    private func finger(_ x: CGFloat, _ y: CGFloat, press: (CALayer) -> Void = { _ in }) -> CALayer {
        group(x - 17, y - 17, 34, 34) {
            press(group(x - 17, y - 17, 34, 34) {
                circle(x, y, 17, Self.white.withAlphaComponent(0.24))
                circle(x, y, 12, Self.white.withAlphaComponent(0.55), stroke: Self.white, width: 1.6)
            })
        }
    }

    /// A finger comes, taps and goes.
    private func tap(_ x: CGFloat, _ y: CGFloat) {
        let ring = circle(x, y, 13, nil, stroke: Self.white, width: 2.2)
        move(ring, "transform", [(0, pose(0, 0, 0.4)), (0.17, pose(0, 0, 0.4)), (0.42, pose(0, 0, 2.6)), (1, pose(0, 0, 2.6))], 4, .out)
        move(ring, "opacity", [(0, 0), (0.17, 0), (0.19, 0.9), (0.42, 0), (1, 0)], 4, .out)
        let hand = finger(x, y) { move($0, "transform", [(0, pose()), (0.14, pose()), (0.19, pose(0, 0, 0.76)), (0.27, pose()), (1, pose())], 4) }
        move(hand, "transform", [(0, pose(42, 50)), (0.12, pose()), (0.40, pose()), (0.54, pose(30, 38)), (1, pose(30, 38))], 4, .glide)
        move(hand, "opacity", [(0, 0), (0.12, 1), (0.40, 1), (0.54, 0), (1, 0)], 4, .glide)
    }

    /// The window's two buttons; the right one takes the click at `at` (a part of the 4 s) and shows that it did.
    private func buttons(click at: Double) {
        rect(112, 128, 56, 22, r: 11, Self.hex(0xE8EAF0))
        let button = rect(176, 128, 56, 22, r: 11, Self.blue)
        let green = Self.hex(0x22B864).cgColor
        move(button, "fillColor", [(0, Self.blue.cgColor), (at, Self.blue.cgColor), (at + 0.04, Self.hex(0x2A50C4).cgColor), (at + 0.12, green), (1, green)], 4)
        let check = line([(197, 139), (202, 144), (211, 134)], Self.white, width: 2.6)
        move(check, "opacity", [(0, 0), (at + 0.08, 0), (at + 0.16, 1), (1, 1)], 4)
        move(check, "transform", [(0, pose(0, 0, 0.3)), (at + 0.08, pose(0, 0, 0.3)), (at + 0.16, pose()), (1, pose())], 4, .pop)
    }

    private func speaker(_ x: CGFloat, _ y: CGFloat, on: Bool) {
        let colour = Self.white.withAlphaComponent(on ? 1 : 0.55)
        let p = CGMutablePath()
        p.addLines(between: [(0, 8), (6, 8), (14, 1), (14, 23), (6, 16), (0, 16)].map { at(x + $0.0, y + $0.1) })
        p.closeSubpath()
        path(p, p.boundingBox, fill: colour)
        if on {
            for (i, (cx, r)) in [(14.1, 7.0), (14.1, 12.7), (13.9, 18.4)].enumerated() {
                let half = [45.6, 45.1, 45][i]
                let wave = arc(x + cx, y + 12, r, from: -half, to: half, Self.white, width: 2.4)
                move(wave, "opacity", [(0, 1), (0.4, 0.3), (1, 1)], 1.4, times: 6, after: 0.18 * Double(i), .both)
            }
        } else {
            line([(x - 3, y - 2), (x + 27, y + 25)], colour, width: 2.6)
        }
    }

    private func bars(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ gap: CGFloat, _ heights: [CGFloat]) {
        for (i, h) in heights.enumerated() {
            let bar = rect(x + CGFloat(i) * (w + gap), y - h, w, h, r: w / 2, Self.blue)
            bar.anchorPoint = CGPoint(x: 0.5, y: 1)
            bar.position.y += bar.bounds.height / 2
            move(bar, "transform.scale.y", [(0, 1.0), (0.5, 0.5), (1, 1.0)], 0.9, times: 9, after: 0.13 * Double(i), .both)
        }
    }

    /// A Mac's screen on its stand: the frame, the wallpaper, the neck and the foot.
    private func mac(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, r: CGFloat, chin: CGFloat, inset: CGFloat, neck: CGRect, foot: CGRect) {
        gradient(x, y, w, h, r: r, Self.metal)
        gradient(x + inset, y + inset, w - 2 * inset, h - inset - chin, r: r - inset + 1.5, Self.wallpaper).masksToBounds = true
        gradient(neck.minX, neck.minY, neck.width, neck.height, Self.metal)
        gradient(foot.minX, foot.minY, foot.width, foot.height, r: foot.height / 2, Self.metal)
    }

    // MARK: Around the camera

    /// The points every `step` along a pill grown by `off`, and which way is out at each.
    private static func around(_ p: CGRect, _ off: CGFloat, _ step: CGFloat) -> [(CGPoint, CGVector)] {
        let g = p.insetBy(dx: -off, dy: -off), r = min(g.width, g.height) / 2
        let a = CGPoint(x: g.minX + r, y: g.minY + r), b = CGPoint(x: g.maxX - r, y: g.maxY - r)
        let sx = b.x - a.x, sy = b.y - a.y, total = 2 * (sx + sy) + 2 * .pi * r
        func turn(_ c: CGPoint, _ angle: CGFloat) -> (CGPoint, CGVector) {
            (CGPoint(x: c.x + r * cos(angle), y: c.y + r * sin(angle)), CGVector(dx: cos(angle), dy: sin(angle)))
        }
        let q = CGFloat.pi / 2, corner = q * r, count = max(1, Int((total / step).rounded()))
        return (0..<count).map { i in
            var d = CGFloat(i) * total / CGFloat(count)
            if d <= sx { return (CGPoint(x: a.x + d, y: g.minY), CGVector(dx: 0, dy: -1)) }; d -= sx
            if d <= corner { return turn(CGPoint(x: b.x, y: a.y), -q + d / r) }; d -= corner
            if d <= sy { return (CGPoint(x: g.maxX, y: a.y + d), CGVector(dx: 1, dy: 0)) }; d -= sy
            if d <= corner { return turn(b, d / r) }; d -= corner
            if d <= sx { return (CGPoint(x: b.x - d, y: g.maxY), CGVector(dx: 0, dy: 1)) }; d -= sx
            if d <= corner { return turn(CGPoint(x: a.x, y: b.y), q + d / r) }; d -= corner
            if d <= sy { return (CGPoint(x: g.minX, y: b.y - d), CGVector(dx: -1, dy: 0)) }; d -= sy
            return turn(a, 2 * q + d / r)
        }
    }

    /// The app's styles round a pill, `s` of their size: what each looks like, not the cover's own layers.
    private func halo(_ style: CameraCorner.Style, _ p: CGRect, _ s: CGFloat = 1) {
        // Several of one phase are one layer: fewer to draw.
        func pulse(_ layer: CALayer, _ low: Double, _ seconds: Double, _ times: Int, after: Double) {
            move(layer, "opacity", [(0, 1), (0.5, low), (1, 1)], seconds, times: times, after: after, .both)
        }
        let r = min(p.width, p.height) / 2
        switch style {
        case .none: break
        case .ripples:
            for i in 1...4 {
                let o = CGFloat(i) * 4.2 * s
                let ring = rect(p.minX - o, p.minY - o, p.width + 2 * o, p.height + 2 * o, r: r + o, nil,
                                stroke: Self.periwinkle.withAlphaComponent(1.05 - CGFloat(i) * 0.2), width: 1.6 * s)
                pulse(ring, 0.25, 2, 4, after: 0.16 * Double(i))
            }
        case .dots:
            for (j, (o, step, radius, alpha)) in [(5.5, 6.4, 1.8, 0.95), (11.5, 6.8, 1.35, 0.7), (17, 7.2, 0.95, 0.42)].enumerated() {
                var phases = [Int: CGMutablePath]()
                for (i, (c, _)) in Self.around(p, o * s, step * s).enumerated() {
                    let phase = (i * 7 + j * 3) % 8, dots = phases[phase] ?? CGMutablePath()
                    dots.addEllipse(in: box(c.x - radius * s, c.y - radius * s, 2 * radius * s, 2 * radius * s))
                    phases[phase] = dots
                }
                for (phase, dots) in phases.sorted(by: { $0.key < $1.key }) {
                    pulse(path(dots, dots.boundingBox, fill: Self.periwinkle.withAlphaComponent(alpha)), 0.35, 1.6, 5, after: 0.2 * Double(phase))
                }
            }
        case .sunRays:
            var kinds = [Int: CGMutablePath]()
            for (i, (c, out)) in Self.around(p, 4 * s, 8.4 * s).enumerated() {
                let l = (i % 2 == 0 ? 9 : 5) * s, kind = i % 2 + (i % 3 == 0 ? 2 : 0), ray = kinds[kind] ?? CGMutablePath()
                ray.move(to: at(c.x, c.y))
                ray.addLine(to: at(c.x + out.dx * l, c.y + out.dy * l))
                kinds[kind] = ray
            }
            for (kind, rays) in kinds.sorted(by: { $0.key < $1.key }) {
                pulse(path(rays, rays.boundingBox, stroke: Self.hex(kind < 2 ? 0xFFB340 : 0xFF8A3C), width: 1.7 * s), 0.4, 2, 4, after: Double(kind % 2))
            }
        case .macBattery:
            let o = 5.5 * s, g = p.insetBy(dx: -o, dy: -o), q = CGMutablePath(), a = at(g.minX, g.minY), radius = (r + o) * k
            let b = CGRect(x: a.x, y: a.y, width: g.width * k, height: g.height * k)
            q.move(to: CGPoint(x: b.midX, y: b.minY))
            q.addArc(tangent1End: CGPoint(x: b.maxX, y: b.minY), tangent2End: CGPoint(x: b.maxX, y: b.maxY), radius: radius)
            q.addArc(tangent1End: CGPoint(x: b.maxX, y: b.maxY), tangent2End: CGPoint(x: b.minX, y: b.maxY), radius: radius)
            q.addArc(tangent1End: CGPoint(x: b.minX, y: b.maxY), tangent2End: CGPoint(x: b.minX, y: b.minY), radius: radius)
            q.addArc(tangent1End: CGPoint(x: b.minX, y: b.minY), tangent2End: CGPoint(x: b.maxX, y: b.minY), radius: radius)
            q.closeSubpath()
            path(q, b, stroke: Self.hex(0x2B2E35), width: 4 * s)
            path(q, b, stroke: Self.hex(0x30D158), width: 4 * s).strokeEnd = 0.76
        }
    }

    // MARK: The pictures

    func draw(_ scene: SetupScene) {
        switch scene {
        case .welcome: welcome()
        case .direct:
            screen({ window(64, 36, 180, 122) { lines(78, 68); buttons(click: 0.18) } }, over: { tap(204, 139) })
        case .trackpad: trackpad()
        case .native: native()
        case .keyboardUp: keyboard(comes: true)
        case .keyboardWaits: keyboard(comes: false)
        case .sound(let plays, let pad): sound(plays, pad: pad)
        case .icon(let icon): self.icon(icon)
        case .camera(let style): camera(style)
        case .cover: screen({ window(64, 36, 180, 122) { lines(78, 68) } })
        case .find(let pad): find(pad: pad)
        case .tile(let style):
            let p = CGRect(x: 12, y: 10, width: 20, height: 10)
            halo(style, p, 0.5)
            rect(p.minX, p.minY, p.width, p.height, r: 5, Self.black, stroke: Self.white.withAlphaComponent(0.4), width: 0.8)
        }
    }

    /// The window leaves the Mac and lands on the device: the two end as Sill's icon has them.
    private func welcome() {
        func stand() {
            gradient(125, 174, 22, 20, Self.metal)
            gradient(92, 192, 88, 12, r: 6, Self.metal)
        }
        func device() {
            rect(164, 166, 188, 138, r: 22, Self.hex(0x2A2F3A), stroke: Self.white.withAlphaComponent(0.8), width: 1.4)
            rect(174, 176, 168, 118, r: 13, Self.hex(0xF7F8FA))
        }
        func turned(_ draw: () -> Void) { group(164, 166, 188, 138, draw).transform = pose(turn: -5) }
        /// `draw` upside down under the line `y`, fading out by `end`.
        func mirrored(_ x: CGFloat, _ w: CGFloat, _ y: CGFloat, _ end: CGFloat, height: CGFloat, _ draw: () -> Void) {
            let holder = group(x, y, w, height) {
                let flipped = group(x, y - height, w, 2 * height, draw)
                flipped.transform = CATransform3DMakeScale(1, -1, 1)
                flipped.opacity = 0.34
            }
            let fade = CAGradientLayer()
            fade.colors = [Self.white.cgColor, Self.white.withAlphaComponent(0).cgColor]
            fade.locations = [0, NSNumber(value: Double((end - y) / height))]
            fade.frame = holder.bounds
            holder.mask = fade
        }
        switch Self.ground {
        case .shadow:
            blur(96, 199, 80, 9, r: 4.5, by: 4.5, Self.black, 0.62)
            blur(78, 198, 116, 16, r: 8, by: 13, Self.black, 0.3)
        case .glow:
            blur(62, 198, 148, 18, r: 9, by: 13, tint, 0.5)
            blur(138, 299, 240, 30, r: 15, by: 13, Self.periwinkle, 0.55)
        case .mirror:
            mirrored(60, 160, 205, 236, height: 45, stand)
            mirrored(120, 260, 318, 366, height: 152) { turned(device) }
        }
        gradient(16, 10, 240, 164, r: 18, Self.metal)
        rect(26, 20, 220, 126, r: 11, Self.hex(0x07080A))
        stand()
        rect(56, 38, 160, 90, r: 11, nil, stroke: Self.white.withAlphaComponent(0.3), dash: [6, 6])
        switch Self.ground {
        case .shadow:
            turned {
                blur(172, 180, 172, 132, r: 22, by: 4.5, Self.black, 0.6)
                blur(160, 184, 196, 146, r: 30, by: 13, Self.black, 0.36)
            }
        case .glow: turned { blur(160, 162, 196, 146, r: 26, by: 13, Self.periwinkle, 0.3) }
        case .mirror: break
        }
        turned(device)
        let its = group(54, 38, 164, 96) { window(56, 38, 160, 90) { lines(72, 70, 0.8) } }
        move(its, "transform", [(0, pose()), (0.18, pose()), (0.30, pose(0, -8, 1.05)), (0.62, pose(120, 152, 0.94, turn: -5)),
                                (0.70, pose(120, 152, 0.87, turn: -5)), (0.78, pose(120, 152, 0.9, turn: -5)), (1, pose(120, 152, 0.9, turn: -5))], 5, .land)
        move(its, "opacity", [(0, 0), (0.06, 1), (1, 1)], 5, .land)
    }

    /// The finger strokes in one place, the Mac's pointer travels in another, and a tap clicks where the pointer is.
    private func trackpad() {
        func ring(_ x: CGFloat, _ y: CGFloat, _ colour: UIColor) {
            let ring = circle(x, y, 13, nil, stroke: colour, width: 2.2)
            move(ring, "transform", [(0, pose(0, 0, 0.4)), (0.49, pose(0, 0, 0.4)), (0.72, pose(0, 0, 2.6)), (1, pose(0, 0, 2.6))], 4, .out)
            move(ring, "opacity", [(0, 0), (0.49, 0), (0.51, 0.9), (0.72, 0), (1, 0)], 4, .out)
        }
        screen({
            window(64, 36, 180, 122) { lines(78, 68); buttons(click: 0.5) }
            ring(204, 139, Self.blue)
            let p = CGMutablePath()
            p.addLines(between: [(0, 0), (0, 17), (4.6, 13.2), (7.8, 20.5), (10.8, 19.2), (7.6, 12), (13.6, 12)].map { at(200 + $0.0, 136 + $0.1) })
            p.closeSubpath()
            let arrow = path(p, p.boundingBox, fill: Self.hex(0x111111), stroke: Self.white, width: 1.4)
            move(arrow, "transform", [(0, pose(-104, -18)), (0.12, pose(-104, -18)), (0.27, pose(-50, -24)), (0.42, pose()), (1, pose())], 4, .glide)
        }, over: {
            ring(292, 166, Self.white)
            let hand = finger(292, 166) { move($0, "transform", [(0, pose()), (0.46, pose()), (0.50, pose(0, 0, 0.76)), (0.56, pose()), (1, pose())], 4) }
            move(hand, "transform", [(0, pose(-48, -4)), (0.12, pose(-48, -4)), (0.27, pose(-23, -10)), (0.42, pose()), (0.72, pose()), (0.84, pose(8, 10)),
                                     (1, pose(8, 10))], 4, .glide)
            move(hand, "opacity", [(0, 0), (0.08, 1), (0.72, 1), (0.84, 0), (1, 0)], 4, .glide)
        })
    }

    /// Two fingers spread and the app itself answers: its photo grows inside the window.
    private func native() {
        func hill(_ points: [(CGFloat, CGFloat)], _ colour: UInt32) {
            let p = CGMutablePath()
            p.addLines(between: points.map { at($0.0, $0.1) })
            p.closeSubpath()
            path(p, p.boundingBox, fill: Self.hex(colour))
        }
        screen({
            window(64, 36, 180, 122) {
                group(76, 64, 156, 86, clip: 7) {
                    let photo = group(76, 64, 156, 86) {
                        gradient(76, 64, 156, 86, Self.sky, to: CGPoint(x: 0, y: 1))
                        circle(198, 84, 10, Self.hex(0xFFD45C))
                        hill([(76, 150), (118, 102), (144, 130), (164, 112), (232, 150)], 0x3AA56D)
                        hill([(76, 150), (134, 122), (164, 138), (232, 114), (232, 150)], 0x2C8A57)
                    }
                    move(photo, "transform", [(0, pose()), (0.14, pose()), (0.5, pose(0, 0, 1.75)), (1, pose(0, 0, 1.75))], 4, .glide)
                }
            }
        }, over: {
            for (x, y) in [(142.0, 112.0), (170, 92)] {
                let ring = circle(x, y, 13, nil, stroke: Self.white, width: 2.2)
                move(ring, "transform", [(0, pose(0, 0, 0.4)), (0.07, pose(0, 0, 0.4)), (0.30, pose(0, 0, 2.3)), (1, pose(0, 0, 2.3))], 4, .out)
                move(ring, "opacity", [(0, 0), (0.07, 0), (0.09, 0.8), (0.30, 0), (1, 0)], 4, .out)
            }
            for (x, y, dx, dy) in [(116.0, 126.0, 26.0, -14.0), (196, 78, -26, 14)] {
                let hand = finger(x, y), away = pose(dx < 0 ? 8 : -8, dx < 0 ? -6 : 6)
                move(hand, "transform", [(0, pose(dx, dy)), (0.14, pose(dx, dy)), (0.5, pose()), (0.64, pose()), (0.76, away), (1, away)], 4, .glide)
                move(hand, "opacity", [(0, 0), (0.08, 1), (0.64, 1), (0.76, 0), (1, 0)], 4, .glide)
            }
        })
    }

    /// A tap in a text field: the keyboard rises and the picture lifts so that the field stays in view, or it waits for its button.
    private func keyboard(comes: Bool) {
        screen({
            let its = group(62, 34, 184, 116) {
                window(64, 34, 180, 110) {
                    rect(78, 64, 92, 15, r: 7.5, Self.hex(0xE9EBF1))
                    rect(138, 86, 94, 15, r: 7.5, Self.periwinkle)
                    rect(76, 114, 156, 22, r: 11, Self.hex(0xF1F3F7), stroke: Self.hex(0xCFD4DE))
                    move(rect(88, 119, 2, 12, r: 1, Self.blue), "opacity", [(0, 0), (0.2, 0), (0.22, 1), (1, 1)], 4, .steady)
                }
            }
            if comes { move(its, "transform", [(0, pose()), (0.26, pose()), (0.48, pose(0, -34)), (1, pose(0, -34))], 4, .rise) }
            // Sill's Keyboard button, as in its bar; ringed where it is the way to the keyboard.
            rect(284, 30, 38, 30, r: 9, Self.hex(0x16181C, 0.92))
            let ink = Self.hex(0xEEF0F3)
            rect(293, 39, 20, 12, r: 3, nil, stroke: ink, width: 1.5)
            for x in [297, 301, 305, 309] as [CGFloat] { line([(x, 43), (x + 1, 43)], ink, width: 1.4) }
            line([(298.5, 47), (307.5, 47)], ink, width: 1.4)
            guard comes else {
                let ring = rect(281.5, 27.5, 43, 35, r: 11.5, nil, stroke: tint, width: 2.6)
                move(ring, "opacity", [(0, 0), (0.46, 0), (0.58, 1), (0.70, 0.3), (0.84, 1), (1, 1)], 4)
                return
            }
            let keys = group(30, 112, 300, 92) {
                rect(30, 112, 300, 92, Self.hex(0x1B1D24, 0.96))
                rect(30, 112, 300, 1, Self.white.withAlphaComponent(0.22))
                let p = CGMutablePath()
                func key(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) { p.addRoundedRect(in: box(x, y, w, h), cornerWidth: 4 * k, cornerHeight: 4 * k) }
                for (n, x, y) in [(10, 37.5, 121.0), (9, 52, 142), (7, 81, 163)] { for i in 0..<n { key(x + CGFloat(i) * 29, y, 24, 16) } }
                for (x, y, w, h) in [(37.5, 163.0, 36.0, 16.0), (286.5, 163, 36, 16), (37.5, 184, 64, 15), (108, 184, 144, 15), (258.5, 184, 64, 15)] { key(x, y, w, h) }
                path(p, box(30, 112, 300, 92), fill: Self.white.withAlphaComponent(0.2))
            }
            move(keys, "transform", [(0, pose(0, 96)), (0.26, pose(0, 96)), (0.48, pose()), (1, pose())], 4, .rise)
        }, over: { tap(150, 125) })
    }

    private func sound(_ on: Bool, pad: Bool) {
        let d = pad ? CGRect(x: 206, y: 34, width: 140, height: 172) : CGRect(x: 238, y: 18, width: 96, height: 196), r: CGFloat = pad ? 15 : 21
        let pw = d.width - 22, px = d.minX + 11, py = d.minY + 28, ph = (pw * 0.62).rounded(), s = pw / 74, well = pad ? d.maxY - 10 : d.maxY - 48
        ellipse(180, 228, 150, 9, tint.withAlphaComponent(0.18))
        mac(26, 34, 150, 104, r: 12, chin: 19, inset: 7, neck: CGRect(x: 93, y: 138, width: 16, height: 13), foot: CGRect(x: 70, y: 150, width: 62, height: 9))
        window(52, 52, 98, 56) { bars(72, 100, 8, 5, [22, 14, 26, 18, 10]) }
        speaker(84, 176, on: true)
        let dots = line([(184, 86), (d.minX - 6, 86)], Self.white.withAlphaComponent(0.85), width: 3.2, dash: [0.1, 9])
        move(dots, "lineDashPhase", [(0, 0), (1, -9.1 * k)], 0.5, times: 16, .steady)
        rect(d.minX, d.minY, d.width, d.height, r: r, Self.hex(0x14161C), stroke: Self.white.withAlphaComponent(0.4))
        rect(d.minX + 5, d.minY + 5, d.width - 10, d.height - 10, r: r - 4.5, Self.hex(0x07080B))
        gradient(px, py, pw, ph, r: 6, Self.wallpaper).masksToBounds = true
        let w = CGRect(x: px + 10 * s, y: py + 8 * s, width: pw - 20 * s, height: ph - 16 * s)
        group(w.minX, w.minY, w.width, w.height, clip: 4) {
            rect(w.minX, w.minY, w.width, w.height, Self.white)
            rect(w.minX, w.minY, w.width, 4 + 4 * s, Self.periwinkle)
        }
        bars(px + 21 * s, py + ph - 11 * s, 5 * s, 3 * s, [12, 8, 15, 10, 6].map { $0 * s })
        for i in 0..<5 { rect(px + CGFloat(i) * (pw - 12) / 4, py + ph + 6, 12, 11, r: 3, Self.hex(0x23262C)) }
        if !pad { rect(px, well, pw, 36, r: 7, Self.hex(0x101215)) }
        speaker(d.midX - 15, (py + ph + 17 + well) / 2 - 11, on: on)
    }

    /// The picked icon lands on the Home Screen: the app's own picture of it.
    private func icon(_ icon: AppIconChoice) {
        circle(180, 86, 92, tint.withAlphaComponent(0.16))
        for x in [12, 264] as [CGFloat] {
            rect(x, 56, 84, 84, r: 20, ink.withAlphaComponent(0.07), stroke: ink.withAlphaComponent(0.14))
            rect(x + 24, 152, 36, 6, r: 3, ink.withAlphaComponent(0.14))
        }
        let hue = SetupHue.icon(icon), sparks = [hue.a1, hue.a2, hue.tint]
        for i in 0..<8 {
            let a = CGFloat(i) * .pi / 4 + 0.35, spark = circle(180, 86, i % 2 == 0 ? 5 : 3.5, sparks[i % 3])
            move(spark, "transform", [(0, pose()), (1, pose(cos(a) * 100, sin(a) * 84))], 0.85, times: 1, .out)
            move(spark, "opacity", [(0, 0), (0.12, 1), (1, 0)], 0.85, times: 1, .out)
        }
        let its = CALayer()
        its.contents = UIImage(named: icon.previewImageName)?.cgImage
        its.contentsGravity = .resizeAspect
        its.minificationFilter = .trilinear
        place(its, box(116, 22, 128, 128))
        move(its, "transform", [(0, pose(0, 0, 0.5, turn: -12)), (1, pose())], 0.6, times: 1, .wipe)
        move(its, "opacity", [(0, 0), (1, 1)], 0.6, times: 1, .out)
        text("Sill", 180, 174, size: 14, ink, weight: .medium)
    }

    private func camera(_ style: CameraCorner.Style) {
        let island = CGRect(x: 122.5, y: 28, width: 115, height: 34)
        let holder = group(0, 0, 360, 270) {
            // The phone's top, going on below the picture's end.
            group(0, 17, 360, 253, clip: 0) {
                rect(0.8, 18, 358.4, 400, r: 50, Self.black, stroke: Self.hex(0x3A3E48), width: 1.6)
                group(7, 74, 346, 196, clip: 0) {
                    group(7, 74, 346, 220, clip: 13) {
                        gradient(7, 74, 346, 200, Self.wallpaper)
                        rect(7, 74, 346, 10, Self.white.withAlphaComponent(0.14))
                    }
                }
                window(84, 100, 192, 80) { lines(102, 132, 0.9) }
            }
            text("9:41", 62, 51, size: 15.5, Self.white, weight: .semibold)
            arc(297, 48.2, 9.9, from: -135, to: -45, Self.white, width: 1.8)
            arc(297, 48.2, 5.8, from: -135, to: -45, Self.white, width: 1.8)
            circle(297, 50.6, 1.4, Self.white)
            rect(312.4, 40.2, 24.6, 12.3, r: 3.6, nil, stroke: Self.white.withAlphaComponent(0.5), width: 1.1)
            rect(314.2, 42, 16.8, 8.7, r: 2, Self.white)
        }
        let fade = CAGradientLayer()
        fade.colors = [Self.white.cgColor, Self.white.withAlphaComponent(0).cgColor]
        fade.locations = [NSNumber(value: 180.0 / 270), NSNumber(value: 242.0 / 270)]
        fade.frame = holder.bounds
        holder.mask = fade
        halo(style, island, 0.92)
        rect(island.minX, island.minY, island.width, island.height, r: 17, Self.black)
    }

    /// Rings go out from this device, and the Mac answers.
    private func find(pad: Bool) {
        let d = pad ? CGRect(x: 60, y: 62, width: 88, height: 112) : CGRect(x: 74, y: 56, width: 60, height: 124), r: CGFloat = pad ? 12 : 14
        ellipse(190, 222, 150, 9, tint.withAlphaComponent(0.18))
        for delay in [0, 0.66, 1.33] {
            let ring = circle(d.midX, 118, 34, nil, stroke: tint, width: 2)
            move(ring, "transform", [(0, pose()), (1, pose(0, 0, 4.4))], 2, times: 3, after: delay, .out)
            move(ring, "opacity", [(0, 0.8), (1, 0)], 2, times: 3, after: delay, .out)
        }
        rect(d.minX, d.minY, d.width, d.height, r: r, Self.hex(0x14161C), stroke: Self.white.withAlphaComponent(0.45))
        rect(d.minX + 4.5, d.minY + 4.5, d.width - 9, d.height - 9, r: r - 4, Self.hex(0x07080B))
        arc(d.midX, 128, 22.6, from: -135, to: -45, Self.white, width: 3)
        arc(d.midX, 128.7, 13.5, from: -135, to: -45, Self.white, width: 3)
        circle(d.midX, 126.5, 3, Self.white)
        let link = line([(d.maxX + 12, 118), (216, 118)], Self.white, width: 2.6, dash: [1, 8])
        move(link, "opacity", [(0, 0), (0.56, 0), (0.70, 0.9), (1, 0.9)], 6, times: 1)
        let its = group(226, 68, 112, 95) {
            mac(226, 68, 112, 78, r: 9, chin: 14.5, inset: 5.5, neck: CGRect(x: 275, y: 146, width: 14, height: 11), foot: CGRect(x: 258, y: 156, width: 48, height: 7))
        }
        move(its, "opacity", [(0, 0.22), (0.48, 0.22), (0.60, 1), (1, 1)], 6, times: 1)
        move(its, "transform", [(0, pose(0, 0, 0.96)), (0.48, pose(0, 0, 0.96)), (0.60, pose()), (1, pose())], 6, times: 1)
        let badge = group(324.5, 58.5, 23, 23) {
            circle(336, 70, 11.5, Self.hex(0x30D158))
            line([(330.5, 70), (334.5, 74), (341, 66.5)], Self.white, width: 2.4)
        }
        move(badge, "transform", [(0, pose(0, 0, 0.001)), (0.68, pose(0, 0, 0.001)), (0.80, pose()), (1, pose())], 6, times: 1, .pop)
    }
}

// MARK: - The colours

/// The page's three lights and its tint, by the page and the choice picked on it.
struct SetupHue: Equatable {
    let a1: UIColor, a2: UIColor, a3: UIColor, tint: UIColor

    private init(_ a1: UInt32, _ a2: UInt32, _ a3: UInt32, _ tint: UInt32) {
        func colour(_ v: UInt32) -> UIColor { UIColor(red: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1) }
        (self.a1, self.a2, self.a3, self.tint) = (colour(a1), colour(a2), colour(a3), colour(tint))
    }

    static func of(_ page: SetupPage, _ picks: SetupPicks) -> SetupHue {
        switch page {
        case .welcome: return SetupHue(0x2B5CF0, 0x9BB7FF, 0x7A5CF0, 0x9BB7FF)
        case .touch:
            switch picks.touch {
            case .direct: return SetupHue(0x2F6BFF, 0x9BB7FF, 0x3A8FFF, 0x9BB7FF)
            case .native: return SetupHue(0x0F9F8C, 0x5FE3C0, 0x2C7BE0, 0x6FE8C8)
            case .trackpad: return SetupHue(0x6A4DF0, 0xB9A8FF, 0xC05A9A, 0xB9A8FF)
            }
        case .keyboard: return picks.keyboardByItself ? SetupHue(0xFF6A3D, 0xFFC46B, 0xFF2F7E, 0xFFB46B) : SetupHue(0xC2367E, 0xFF8FA8, 0x6A4DF0, 0xFF9DB4)
        case .sound: return picks.muted ? SetupHue(0x2B6F8F, 0x7FD0E0, 0x3A4FA0, 0x8FDCEA) : SetupHue(0xF29A16, 0xFFE38A, 0xFF6A4D, 0xFFD86B)
        case .icon: return icon(picks.icon)
        case .camera:
            switch picks.camera {
            case .none: return SetupHue(0x2A2E3A, 0x6A7080, 0x1C2C7A, 0xD5D9E0)
            case .ripples, .dots: return SetupHue(0x1C2C7A, 0x9BB7FF, 0x3B2A8A, 0x9BB7FF)
            case .sunRays: return SetupHue(0x8A3F12, 0xFFB340, 0x3B2A8A, 0xFFC46B)
            case .macBattery: return SetupHue(0x0F5A3A, 0x5FE38A, 0x1C2C7A, 0x6FE89A)
            }
        case .find: return SetupHue(0x1F7BFF, 0x46C8FF, 0x2350E6, 0x7CC4FF)
        }
    }

    static func icon(_ icon: AppIconChoice) -> SetupHue {
        switch icon {
        case .original: return SetupHue(0x33406E, 0x9BB7FF, 0x4A4F5C, 0x9BB7FF)
        case .community: return SetupHue(0x1F6BFF, 0x6FB0FF, 0xFF7A52, 0x8FC0FF)
        case .community2: return SetupHue(0x1F5FE8, 0x7FA8FF, 0xFF7A52, 0x9BB7FF)
        case .windowsill: return SetupHue(0x1F7A2A, 0x78FF4F, 0x0F3A1A, 0x8DFF68)
        case .ipadDesktop: return SetupHue(0x2F9FFF, 0x46C8FF, 0xB56FDA, 0x7FD4FF)
        case .laptopFold: return SetupHue(0x2C3A8A, 0x9BB7FF, 0x3B2A8A, 0xA9BCFF)
        case .glassPhone: return SetupHue(0x12A08F, 0x5FE3C0, 0x1F6FB0, 0x6FE8C8)
        case .retroBlue: return SetupHue(0x4A5FC8, 0xB9C8FF, 0x2A2F6A, 0xB9C8FF)
        case .retroSunshine: return SetupHue(0xE89A12, 0xFFE38A, 0xFF6A4D, 0xFFD86B)
        case .houseplant: return SetupHue(0x4558E8, 0xB3A4FF, 0x2BB05E, 0xB9ACFF)
        case .pointAndTouch: return SetupHue(0xFF7A2F, 0xFFB86B, 0xFF1F78, 0xFFAB7A)
        }
    }
}

// MARK: - The colour behind it all

/// The page's colour over the whole screen: the page's own hue from the top (from the picture's side where the two stand side
/// by side), three soft lights, the page's ground towards the words. Another page or pick changes it over about a second,
/// and the lights drift for a few seconds; then all of it stands still.
struct SetupGround: UIViewRepresentable {
    let hue: SetupHue
    let page: UIColor
    /// The picture is beside the words, not over them.
    let sideways: Bool
    let moves: Bool
    let turn: Int

    func makeUIView(context: Context) -> SetupGroundView {
        let view = SetupGroundView()
        view.isUserInteractionEnabled = false
        view.show(self)
        return view
    }

    func updateUIView(_ view: SetupGroundView, context: Context) { view.show(self) }
}

final class SetupGroundView: UIView {
    static let change = 0.9
    static let drift = 6.0
    private var shown: SetupGround?
    private let base = CAGradientLayer(), veil = CAGradientLayer()
    private let lights = [CAGradientLayer(), CAGradientLayer(), CAGradientLayer()]
    /// The lights are where their drift takes them, or where they began.
    private var away = false
    /// The first drift waits for the first layout: how far a light goes is a part of its size.
    private var owesDrift = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true
        for layer in [base] + lights + [veil] { layer.actions = ["colors": NSNull(), "transform": NSNull()]; self.layer.addSublayer(layer) }
        for light in lights {
            light.type = .radial
            light.startPoint = CGPoint(x: 0.5, y: 0.5)
            light.endPoint = CGPoint(x: 1, y: 1)
            light.locations = [0, 0.72]
        }
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        base.frame = bounds
        veil.frame = bounds
        let w = bounds.width
        for (light, (side, x, y)) in zip(lights, [(1.2, -0.46, -0.52), (1.04, 0.4, -0.16), (1.2, -0.44, 0.58)]) {
            light.bounds = CGRect(x: 0, y: 0, width: side * w, height: side * w)
            light.position = CGPoint(x: (x + side / 2) * w, y: (y + side / 2) * w)
        }
        if owesDrift, w > 1 {
            owesDrift = false
            driftOn()
        }
        CATransaction.commit()
    }

    private static func mix(_ a: UIColor, _ part: CGFloat, _ b: UIColor) -> UIColor {
        var (r, g, bl, al) = (CGFloat(0), CGFloat(0), CGFloat(0), CGFloat(0)), (r2, g2, b2, a2) = (CGFloat(0), CGFloat(0), CGFloat(0), CGFloat(0))
        a.getRed(&r, green: &g, blue: &bl, alpha: &al)
        b.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return UIColor(red: r * part + r2 * (1 - part), green: g * part + g2 * (1 - part), blue: bl * part + b2 * (1 - part), alpha: 1)
    }

    func show(_ ground: SetupGround) {
        let old = shown
        guard old?.hue != ground.hue || old?.page != ground.page || old?.sideways != ground.sideways || old?.turn != ground.turn || old?.moves != ground.moves else { return }
        shown = ground
        let page = ground.page, hue = ground.hue
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        base.startPoint = ground.sideways ? CGPoint(x: 0, y: 0.45) : CGPoint(x: 0.5, y: 0)
        base.endPoint = ground.sideways ? CGPoint(x: 1, y: 0.55) : CGPoint(x: 0.5, y: 1)
        base.locations = ground.sideways ? [0, 0.28, 0.5, 0.72] : [0, 0.3, 0.56, 0.8]
        veil.startPoint = ground.sideways ? CGPoint(x: 0, y: 0.5) : CGPoint(x: 0.5, y: 0)
        veil.endPoint = ground.sideways ? CGPoint(x: 1, y: 0.5) : CGPoint(x: 0.5, y: 1)
        veil.locations = ground.sideways ? [0.34, 0.52, 0.7, 1] : [0.34, 0.56, 0.78, 1]
        let fades = old != nil && old?.hue != hue && ground.moves
        colour(base, [Self.mix(hue.a1, 0.8, page), Self.mix(hue.a1, ground.sideways ? 0.46 : 0.48, page), Self.mix(hue.a3, 0.24, page), page], fades)
        for (light, (c, alpha)) in zip(lights, [(hue.a1, 1), (hue.a2, 0.78), (hue.a3, 0.6)]) {
            colour(light, [c.withAlphaComponent(alpha), c.withAlphaComponent(0)], fades)
        }
        veil.colors = [page.withAlphaComponent(0), page.withAlphaComponent(0.58), page.withAlphaComponent(0.92), page].map(\.cgColor)
        if ground.moves, old == nil || old?.turn != ground.turn || old?.hue != hue { driftOn() }
        if !ground.moves { lights.forEach { $0.removeAllAnimations() } }
        CATransaction.commit()
    }

    private func colour(_ layer: CAGradientLayer, _ colours: [UIColor], _ fades: Bool) {
        let from = layer.presentation()?.colors ?? layer.colors
        layer.colors = colours.map(\.cgColor)
        if fades, let from { ease(layer, "colors", from: from, to: layer.colors as Any, Self.change) }
    }

    /// The lights go to their other place, over a few seconds, and stand there.
    private func driftOn() {
        guard bounds.width > 1 else { owesDrift = true; return }
        away.toggle()
        for (light, (x, y, s)) in zip(lights, [(0.1, 0.07, 1.08), (-0.13, 0.09, 0.93), (0.09, -0.09, 1.1)]) {
            let from = light.presentation()?.transform ?? light.transform
            let side = light.bounds.width
            let to = away ? CATransform3DConcat(CATransform3DMakeScale(s, s, 1), CATransform3DMakeTranslation(x * side, y * side, 0)) : CATransform3DIdentity
            light.transform = to
            ease(light, "transform", from: from, to: to, Self.drift)
        }
    }

    private func ease(_ layer: CALayer, _ key: String, from: Any, to: Any, _ seconds: Double) {
        let animation = CABasicAnimation(keyPath: key)
        animation.fromValue = from
        animation.toValue = to
        animation.duration = seconds
        animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        animation.preferredFrameRateRange = ScreenPace.full
        layer.add(animation, forKey: key)
    }
}
