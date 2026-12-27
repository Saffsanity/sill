import SwiftUI
import UIKit

// The first-time setup's pictures (SetupPolicy; docs/first-run-setup-plan.md): each choice drawn as the thing itself, a finger
// that taps a Mac's window, the keyboard that comes up, the icon that lands. Drawn in code, on the mockup's own grid of 360
// by 240 points, as Core Animation layers whose animations the render server runs at the screen's full rate (ScreenPace.full):
// each plays `plays` times when its page comes or a choice is picked, then its animations are over and gone, and the picture
// stands on its last moment. None at all under Reduce Motion or in Low Power Mode, which show that moment at once.

/// What a picture shows. Another one is another view: the one before fades as it comes. The device in it is the one the setup
/// runs on (SetupDevice). Around the camera's picture is the app's own drawing (SetupCameraPicture), not one of these.
enum SetupScene: Hashable {
    case welcome(SetupDevice), direct, native, trackpad, keyboardUp, keyboardWaits
    /// The Mac always plays; the device plays too, or is quiet.
    case sound(plays: Bool, on: SetupDevice)
    /// A desktop of its own comes up beside the Mac's screen (`own`), or the Mac's own screen is made small on the device.
    case desktop(own: Bool, on: SetupDevice)
    case icon(AppIconChoice)
    case find(SetupDevice)

    /// The grid it is drawn on.
    var grid: CGSize {
        switch self {
        case .welcome: return CGSize(width: 360, height: 330)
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
        case .desktop: return 3
        case .find: return 5.2
        }
    }
}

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
    /// How often a picture plays before it rests.
    static let plays = 2

    enum Time {
        case plays, over
        /// Stopped at this many seconds (a harness photo).
        case held(Double)
    }

    /// The scale and the corner of what is drawn now: the grid's, or a part's own (`scaled`).
    private var k: CGFloat, origin: CGPoint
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

    /// What `draw` adds is cut to `outline`, on the picture's grid.
    @discardableResult private func cut(_ r: CGRect, to outline: CGPath, _ draw: () -> Void) -> CALayer {
        let layer = group(r.minX, r.minY, r.width, r.height, draw), mask = CAShapeLayer()
        mask.path = outline
        mask.bounds = layer.bounds
        mask.position = layer.position
        layer.mask = mask
        return layer
    }
    /// `path` of what is drawn now, on the picture's grid.
    private func mine(_ path: CGPath) -> CGPath {
        var t = CGAffineTransform(a: k, b: 0, c: 0, d: k, tx: origin.x, ty: origin.y)
        return path.copy(using: &t) ?? path
    }

    /// What `draw` adds is in points of its own, `s` of the grid's, from (x, y) on.
    private func scaled(_ x: CGFloat, _ y: CGFloat, _ s: CGFloat, _ draw: () -> Void) {
        let (k0, origin0) = (k, origin)
        origin = at(x, y)
        k *= s
        draw()
        (k, origin) = (k0, origin0)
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
    private func window(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, bar: UIColor = SetupArt.periwinkle, _ body: () -> Void = {}) {
        rect(x - 2, y + 3, w + 4, h + 3, r: 11, Self.black.withAlphaComponent(0.16))
        rect(x, y, w, h, r: 9, Self.white)
        let p = CGMutablePath(), b = box(x, y, w, 20), r = 9 * k
        p.move(to: CGPoint(x: b.minX, y: b.maxY))
        p.addArc(tangent1End: CGPoint(x: b.minX, y: b.minY), tangent2End: CGPoint(x: b.maxX, y: b.minY), radius: r)
        p.addArc(tangent1End: CGPoint(x: b.maxX, y: b.minY), tangent2End: CGPoint(x: b.maxX, y: b.maxY), radius: r)
        p.addLine(to: CGPoint(x: b.maxX, y: b.maxY))
        p.closeSubpath()
        path(p, b, fill: bar)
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

    // MARK: The Mac and the device

    /// A window of a small desktop, drawn `s` of its size.
    private func smallWindow(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ s: CGFloat, bar: UInt32) {
        scaled(x, y, s) { window(0, 0, w / s, h / s, bar: Self.hex(bar)) { lines(16, 34, 0.8) } }
    }

    /// The Mac's desktop with two windows and the Dock, in 136 by 78.
    private func macDesktop() {
        group(0, 0, 136, 78, clip: 7) {
            gradient(0, 0, 136, 78, Self.wallpaper)
            rect(0, 0, 136, 5, Self.white.withAlphaComponent(0.28))
            smallWindow(12, 11, 58, 38, 0.36, bar: 0x9BB7FF)
            smallWindow(62, 25, 58, 38, 0.36, bar: 0xFFB38A)
            rect(43, 68, 50, 7.5, r: 2.2, Self.white.withAlphaComponent(0.28))
            for (i, c) in [0x3B7BE8, 0x2E9E5B, 0x9A7B1E, 0xB8506E, 0x2C8FA8, 0x5B5FE6].enumerated() {
                rect(44.2 + CGFloat(i) * 8.13, 69.2, 5.1, 5.1, r: 1.5, Self.hex(UInt32(c)))
            }
        }
    }

    /// A desktop of `size`, the shape of the device's picture, with one window on it.
    private func ownDesktop(_ size: CGSize) {
        let (w, h) = (size.width, size.height)
        group(0, 0, w, h, clip: 6) {
            gradient(0, 0, w, h, Self.wallpaper)
            rect(0, 0, w, min(7, h * 0.1), Self.white.withAlphaComponent(0.28))
            // As small as its three lines need where the desktop is low.
            smallWindow(w * 0.1, h * 0.19, w * 0.8, h * 0.66, min(0.56, h * 0.66 / 80), bar: 0xFF9AD0)
        }
    }

    /// The Mac, its screen on its stand, in 150 by 125 (SetupDevice.macSize); `screen` draws what it shows, in 136 by 78.
    private func mac(ringed: Bool = false, _ screen: () -> Void) {
        let its = SetupDevice.macScreen
        gradient(0, 0, 150, 104, r: 12, Self.metal)
        gradient(67, 104, 16, 13, Self.metal)
        gradient(44, 116, 62, 9, r: 4.5, Self.metal)
        scaled(its.minX, its.minY, 1, screen)
        if ringed { rect(5, 5, 140, 82, r: 8.5, nil, stroke: tint, width: 2.4) }
    }

    /// The device the setup runs on where `s` has it, Sill on its screen: `picture` draws the Mac's picture on a sheet of `size`
    /// (`comes`: it comes late in the play); the Desktop button lit with `lit`. With `empty` nothing is on its screen: it still looks for a Mac.
    private func device(_ s: SetupDevice.Stand, size: CGSize = CGSize(width: 1, height: 1), lit: Bool = false, comes: Bool = false, empty: Bool = false, picture: () -> Void = {}) {
        typealias Face = SetupDevice.Face
        let face = s.device.face, w = face.screen.width, h = face.screen.height, b = face.border, thin = 1 / s.scale
        let edge = Self.white.withAlphaComponent(0.55), shell = Self.hex(0x1F232C), glass = Self.hex(0x07080B)
        func cell(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ corner: CGFloat, _ fill: UIColor) {
            guard face.bent, y > Face.fold else { rect(x, y, width, height, r: corner, fill); return }
            // On a laptop's lower half.
            let p = CGPath(roundedRect: CGRect(x: x, y: y, width: width, height: height), cornerWidth: corner, cornerHeight: corner, transform: nil).bent(face.seen)
            path(mine(p), mine(p).boundingBox, fill: fill)
        }
        /// Sill on its screen, and its camera.
        func shows() {
            if !empty {
                let p = face.picture, fit = min(p.width / size.width, p.height / size.height)
                rect(p.minX, p.minY, p.width, p.height, r: 12, Self.black)
                let its = group(p.minX, p.minY, p.width, p.height, clip: 12) {
                    scaled(p.midX - size.width * fit / 2, p.midY - size.height * fit / 2, fit, picture)
                }
                if comes { move(its, "opacity", [(0, 0), (0.34, 0), (0.52, 1), (1, 1)], 4) }
                for (r, row) in face.rows.enumerated() {
                    for (c, one) in row.cells.enumerated() {
                        cell(one.x, row.y, one.width, row.height, 13, lit && face.desktop == (r, c) ? tint : Self.hex(0x2B2F38))
                    }
                }
                if let pad = face.trackpad { cell(pad.minX, pad.minY, pad.width, pad.height, 24, Self.hex(0x15181E)) }
            }
            hardware(face, thin: thin, shell: shell, edge: edge)
        }
        scaled(s.origin.x, s.origin.y, s.scale) {
            let all = CGRect(x: 0, y: 0, width: w, height: h)
            guard let duo = face.duo else {
                rect(-b - face.sideChin, -b - face.chin, w + 2 * (b + face.sideChin), h + 2 * (b + face.chin), r: face.corner + (face.corner > 10 ? b * 0.9 : 34), shell, stroke: edge, width: 1.3 * thin)
                rect(0, 0, w, h, r: face.corner, glass)
                // On its side the picture reaches the screen's own corners.
                group(0, 0, w, h, clip: face.corner, shows)
                return
            }
            for part in face.body {
                let p = mine(part.path)
                path(p, p.boundingBox, fill: Self.hex(part.colour), stroke: part.edged ? edge : nil, width: 1.3 * thin)
            }
            for p in face.glass.map(mine) { path(p, p.boundingBox, fill: Self.black) }
            // No light between the two halves.
            if face.leaves { rect(Face.fold - 2, 0, 4, h, Self.black) } else if face.bent { rect(0, Face.fold - 2, w, 4, Self.black) }
            if face.leaves {
                // In a layer of their own, which is flat: what comes after is in front of both.
                group(0, 0, w, h) { for left in [true, false] { leaf(left, h) { cut(all, to: mine(duo.glassPath), shows) } } }
            } else if face.bent {
                let its = CGMutablePath()
                face.glass.forEach { its.addPath(mine($0)) }
                cut(all.insetBy(dx: -w * Face.spread, dy: 0), to: its, shows)
            } else {
                cut(all, to: mine(duo.glassPath), shows)
            }
            crease(face)
        }
    }

    /// Half of an open Duo's screen, turned to you round the fold: what `draw` draws of the whole, cut there (Face.leaf, in one layer).
    private func leaf(_ left: Bool, _ h: CGFloat, _ draw: () -> Void) {
        typealias Face = SetupDevice.Face
        let layer = group(left ? 0 : Face.fold, 0, Face.fold, h, clip: 0, draw)
        layer.anchorPoint = CGPoint(x: left ? 1 : 0, y: 0.5)
        layer.position = at(Face.fold, h / 2)
        var from = CATransform3DIdentity
        from.m34 = -1 / (Face.leafFrom * k)
        layer.transform = CATransform3DConcat(CATransform3DMakeRotation(left ? Face.leafTurn : -Face.leafTurn, 0, 1, 0), from)
    }

    /// An open Duo's fold: a soft shade on the screen, a line where it is half open.
    private func crease(_ face: SetupDevice.Face) {
        guard face.duo?.spine == nil else { return }
        let (w, h) = (face.screen.width, face.screen.height), clear = Self.black.withAlphaComponent(0), dark = Self.black.withAlphaComponent(face.bent || face.leaves ? 0.6 : 0.4)
        if w > h {
            gradient(w / 2 - 14, 0, 28, h, [(0, clear), (0.5, dark), (1, clear)], to: CGPoint(x: 1, y: 0))
        } else {
            gradient(0, h / 2 - 14, w, 28, [(0, clear), (0.5, dark), (1, clear)], to: CGPoint(x: 0, y: 1))
        }
    }

    /// The camera, the notch or the Home button, in the device's own points.
    private func hardware(_ face: SetupDevice.Face, thin: CGFloat, shell: UIColor, edge: UIColor) {
        let (w, h) = (face.screen.width, face.screen.height), rim = Self.white.withAlphaComponent(0.42), side = face.sideways
        func pill(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) { rect(x, y, width, height, r: min(width, height) / 2, Self.black, stroke: rim, width: 0.8 * thin) }
        switch face.cut {
        case .none: break
        case .island: side ? pill(14, h / 2 - 62.7, 36.7, 125.4) : pill(w / 2 - 62.7, 14, 125.4, 36.7)
        case .notch:
            // One with the frame, whose inside it begins in.
            if side {
                rect(-9, h / 2 - 80, 22, 160, shell)
                rect(-4, h / 2 - 80, 34, 160, r: 17, shell)
            } else {
                rect(w / 2 - 80, -9, 160, 22, shell)
                rect(w / 2 - 80, -4, 160, 34, r: 17, shell)
            }
        case .home:
            let slot = Self.hex(0x3A3F4A), button = Self.hex(0x0C0D11)
            circle(side ? w + 37 : w / 2, side ? h / 2 : h + 37, 25, button, stroke: edge, width: 1.3 * thin)
            side ? rect(-42, h / 2 - 30, 9, 60, r: 4.5, slot) : rect(w / 2 - 30, -42, 60, 9, r: 4.5, slot)
        case .lensAndPill:
            pill(391, 21, 54, 143)
            circle(418, 48, 13, Self.hex(0x1D2430))
        case .lens:
            guard let lens = face.duo?.lens else { break }
            circle(lens.midX, lens.midY, 21, Self.black, stroke: rim, width: 0.8 * thin)
            circle(lens.midX, lens.midY, 11, Self.hex(0x1D2430))
        }
    }

    private func shade() { ellipse(180, 228, 150, 9, tint.withAlphaComponent(0.18)) }

    /// Dots that run from the Mac to the device.
    private func dots(from x1: CGFloat, to x2: CGFloat, _ y: CGFloat) {
        guard x2 - x1 > 6 else { return }
        let dots = line([(x1, y), (x2, y)], Self.white.withAlphaComponent(0.85), width: 3.2, dash: [0.1, 9])
        move(dots, "lineDashPhase", [(0, 0), (1, -9.1 * k)], 0.5, times: 16, .steady)
    }

    // MARK: The pictures

    func draw(_ scene: SetupScene) {
        switch scene {
        case .welcome(let device): welcome(device)
        case .direct:
            screen({ window(64, 36, 180, 122) { lines(78, 68); buttons(click: 0.18) } }, over: { tap(204, 139) })
        case .trackpad: trackpad()
        case .native: native()
        case .keyboardUp: keyboard(comes: true)
        case .keyboardWaits: keyboard(comes: false)
        case .sound(let plays, let device): sound(plays, device)
        case .desktop(let own, let device): desktop(own: own, device)
        case .icon(let icon): self.icon(icon)
        case .find(let device): find(device)
        }
    }

    /// The window leaves the Mac and lands on the device in the hand. The two stand on a faint reflection of themselves (Noah,
    /// 2026-12-26: "I like the reflection the best").
    private func welcome(_ kind: SetupDevice) {
        let (its, turn) = kind.welcome
        func stand() {
            gradient(125, 174, 22, 20, Self.metal)
            gradient(92, 192, 88, 12, r: 6, Self.metal)
        }
        func turned() {
            let b = its.bounds
            group(b.minX, b.minY, b.width, b.height) {
                let sheet = CGSize(width: 100, height: 100 * kind.face.picture.height / kind.face.picture.width)
                device(its, size: sheet) { gradient(0, 0, sheet.width, sheet.height, Self.wallpaper) }
            }.transform = pose(turn: turn)
        }
        /// `draw` upside down under the line `y`, fading out by `end`.
        func mirrored(_ x: CGFloat, _ w: CGFloat, _ y: CGFloat, _ end: CGFloat, height: CGFloat, _ opacity: Float, _ draw: () -> Void) {
            let holder = group(x, y, w, height) {
                let flipped = group(x, y - height, w, 2 * height, draw)
                flipped.transform = CATransform3DMakeScale(1, -1, 1)
                flipped.opacity = opacity
            }
            let fade = CAGradientLayer()
            fade.colors = [Self.white.cgColor, Self.white.withAlphaComponent(0).cgColor]
            fade.locations = [0, NSNumber(value: Double((end - y) / height))]
            fade.frame = holder.bounds
            holder.mask = fade
        }
        mirrored(60, 160, 205, 236, height: 45, 0.34, stand)
        mirrored(100, 280, 316, 366, height: 152, 0.42, turned)
        gradient(16, 10, 240, 164, r: 18, Self.metal)
        rect(26, 20, 220, 126, r: 11, Self.hex(0x07080A))
        stand()
        rect(56, 38, 160, 90, r: 11, nil, stroke: Self.white.withAlphaComponent(0.3), dash: [6, 6])
        turned()
        // Where the picture's middle is on the turned device, and how large the window is there.
        let a = turn * .pi / 180, p = its.picture, dx = p.midX - its.bounds.midX, dy = p.midY - its.bounds.midY
        let x = its.bounds.midX + dx * cos(a) - dy * sin(a) - 136, y = its.bounds.midY + dx * sin(a) + dy * cos(a) - 83
        let size = min(p.width * 0.84 / 160, p.height * 0.8 / 90)
        let window = group(54, 38, 164, 96) {
            self.window(56, 38, 160, 90) { lines(72, 70, 0.8) }
            // Landed on an open Duo's fold, it has the fold too.
            guard kind == .open || kind == .book else { return }
            let clear = Self.black.withAlphaComponent(0), fold = gradient(133, 38, 6, 90, [(0, clear), (0.5, Self.black.withAlphaComponent(0.35)), (1, clear)], to: CGPoint(x: 1, y: 0))
            move(fold, "opacity", [(0, 0), (0.62, 0), (0.78, 1), (1, 1)], 5, .land)
        }
        move(window, "transform", [(0, pose()), (0.18, pose()), (0.30, pose(0, -8, 1.05)), (0.62, pose(x, y, size * 1.05, turn: turn)),
                                   (0.70, pose(x, y, size * 0.96, turn: turn)), (0.78, pose(x, y, size, turn: turn)), (1, pose(x, y, size, turn: turn))], 5, .land)
        move(window, "opacity", [(0, 0), (0.06, 1), (1, 1)], 5, .land)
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

    /// The Mac plays, and the device plays along or shows a muted speaker.
    private func sound(_ on: Bool, _ kind: SetupDevice) {
        let (its, at, m) = kind.besideMac, p = kind.face.picture, sheet = CGSize(width: 50 * p.width / p.height, height: 50), w = sheet.width
        shade()
        scaled(at.x, at.y, m) {
            mac {
                gradient(0, 0, 136, 78, r: 7, Self.wallpaper).masksToBounds = true
                window(19, 11, 98, 56) { bars(39, 59, 8, 5, [22, 14, 26, 18, 10]) }
            }
        }
        speaker(at.x + 75 * m - 17, at.y + 142 * m, on: true)
        dots(from: at.x + 150 * m + 8, to: its.bounds.minX - 6, at.y + 52 * m)
        device(its, size: sheet) {
            gradient(0, 0, w, 50, Self.wallpaper)
            group(w * 0.12, 7, w * 0.76, 36, clip: 4) {
                rect(w * 0.12, 7, w * 0.76, 36, Self.white)
                rect(w * 0.12, 7, w * 0.76, 8, Self.periwinkle)
            }
            bars(w / 2 - 18.5, 39, 5, 3, [14, 9, 18, 12, 7])
        }
        let place = its.trackpad ?? CGPoint(x: its.bounds.midX, y: min(its.bounds.maxY + 20, 222))
        speaker(place.x - 15, place.y - 11, on: on)
    }

    /// Which desktop: one of this device's own shape comes up beside the Mac's screen, or the Mac's screen is made small on the device.
    private func desktop(own: Bool, _ kind: SetupDevice) {
        let (its, at, m) = kind.besideMac, size = kind.ownDesktop, screen = SetupDevice.macScreen.size
        shade()
        let mac = group(at.x, at.y, 150 * m, 125 * m) { scaled(at.x, at.y, m) { self.mac(ringed: !own) { macDesktop() } } }
        if own {
            mac.opacity = 0.42
            let s = min(1, 74 / size.height), w = size.width * s, h = size.height * s, x = min(84, its.bounds.minX - 28 - w), y: CGFloat = 90
            let extra = group(x - 4, y - 4, w + 8, h + 8) {
                rect(x - 4, y - 4, w + 8, h + 8, r: 11, Self.hex(0x0B0C10, 0.5))
                scaled(x, y, s) { ownDesktop(size) }
                rect(x - 3, y - 3, w + 6, h + 6, r: 9, nil, stroke: Self.white, width: 1.8, dash: [6, 5])
            }
            move(extra, "transform", [(0, pose(0, 0, 0.5)), (0.08, pose(0, 0, 0.5)), (0.26, pose()), (1, pose())], 4, .wipe)
            move(extra, "opacity", [(0, 0), (0.08, 0), (0.26, 1), (1, 1)], 4, .out)
            dots(from: x + w + 10, to: its.bounds.minX - 5, 126)
        } else {
            dots(from: at.x + 150 * m + 8, to: its.bounds.minX - 6, at.y + 52 * m)
        }
        device(its, size: own ? size : screen, lit: true, comes: true) { own ? ownDesktop(size) : macDesktop() }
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

    /// Rings go out from this device, and the Mac answers.
    private func find(_ kind: SetupDevice) {
        let its = kind.looking, x = its.middle.x, down = its.middle.y - 118
        ellipse(190, 222, 150, 9, tint.withAlphaComponent(0.18))
        for delay in [0, 0.66, 1.33] {
            let ring = circle(x, 118, 34, nil, stroke: tint, width: 2)
            move(ring, "transform", [(0, pose()), (1, pose(0, 0, 4.4))], 2, times: 3, after: delay, .out)
            move(ring, "opacity", [(0, 0.8), (1, 0)], 2, times: 3, after: delay, .out)
        }
        device(its, empty: true)
        arc(x, 128 + down, 22.6, from: -135, to: -45, Self.white, width: 3)
        arc(x, 128.7 + down, 13.5, from: -135, to: -45, Self.white, width: 3)
        circle(x, 126.5 + down, 3, Self.white)
        let link = line([(its.bounds.maxX + 12, 118), (216, 118)], Self.white, width: 2.6, dash: [1, 8])
        move(link, "opacity", [(0, 0), (0.56, 0), (0.70, 0.9), (1, 0.9)], 6, times: 1)
        let mac = group(226, 68, 112, 95) {
            gradient(226, 68, 112, 78, r: 9, Self.metal)
            gradient(231.5, 73.5, 101, 58, r: 5, Self.wallpaper).masksToBounds = true
            gradient(275, 146, 14, 11, Self.metal)
            gradient(258, 156, 48, 7, r: 3.5, Self.metal)
        }
        move(mac, "opacity", [(0, 0.22), (0.48, 0.22), (0.60, 1), (1, 1)], 6, times: 1)
        move(mac, "transform", [(0, pose(0, 0, 0.96)), (0.48, pose(0, 0, 0.96)), (0.60, pose()), (1, pose())], 6, times: 1)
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
        case .desktop: return picks.ownDesktop ? SetupHue(0xC02FA0, 0xFF8A5C, 0x6A2BD0, 0xFF9AD0) : SetupHue(0x2B4FC0, 0x7FB0FF, 0x6A3BB0, 0xA9C1FF)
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
