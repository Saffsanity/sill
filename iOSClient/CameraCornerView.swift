import SwiftUI
import UIKit
import StreamProtocol

// The iPhone Duo's cover, closed: Sill's style around the camera (CameraCorner.swift, the rules; Noah, 2026-12-20). The
// stream screen puts it over its layouts and under its panels, in the two closed poses only.
//
// Efficiency first (Noah: "I want them to run as efficiently as possible"): a moving style is Core Animation layers with
// repeating animations, which the render server runs at a low frame rate (CameraCorner.frameRate); the app builds them
// once and touches them again only when the style, the place or whether they move changes. No Canvas, TimelineView,
// display link or timer. The Mac Battery is drawn once and again only when the Mac's word changes. Animations exist only
// while the stream screen is in front, never with Reduce Motion or in Low Power Mode (then the style is still).

/// The column's style, placed from what iOS reports (DuoPosture.occlusions) over the whole window: nothing at all off
/// the closed poses, or when nothing can be read.
struct CameraCornerLayer: View {
    /// The Mac's battery as its window list says it (`WindowList.macBattery`); nil from a Mac that says nothing.
    let battery: MacBattery?
    /// The stream screen is in front: no Settings, tour or pairing overlay over it.
    let front: Bool

    @Environment(\.duoEnvironment) private var duoEnvironment
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(CameraCorner.key) private var storedRaw = CameraCorner.defaultStyle.rawValue
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    /// A style's name, for a moment after a swipe (CameraCorner.nameSeconds).
    @State private var flashed: String?
    @State private var flashTask: Task<Void, Never>?

    var body: some View {
        GeometryReader { geo in
            let posture = DuoPosture.read(geo, duoEnvironment)
            if let place = CameraCorner.placement(closed: posture.hinge == .closed,
                                                  occlusions: DuoPosture.occlusions(geo, duoEnvironment), screen: geo.size) {
                let style = CameraCorner.shown(CameraCorner.stored(storedRaw), battery: battery)
                if style != .none {
                    corner(style, place)
                        .frame(width: place.area.width, height: place.area.height)
                        .clipped()
                        .contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance: 10).onEnded { drag in
                            if let by = CameraCorner.swipeStep(dx: drag.translation.width, dy: drag.translation.height) { step(by) }
                        })
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(CameraCorner.Copy.label)
                        .accessibilityValue(CameraCorner.Copy.value(style, battery: battery))
                        .accessibilityAdjustableAction { direction in
                            switch direction {
                            case .increment: step(1)
                            case .decrement: step(-1)
                            @unknown default: break
                            }
                        }
                        .position(x: place.area.midX, y: place.area.midY)
                }
            }
        }
        .ignoresSafeArea()
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)) { _ in
            let now = ProcessInfo.processInfo.isLowPowerModeEnabled
            Task { @MainActor in lowPower = now }
        }
    }

    @ViewBuilder private func corner(_ style: CameraCorner.Style, _ place: CameraCorner.Placement) -> some View {
        let animates = CameraCorner.animates(style, front: front && scenePhase == .active, reduceMotion: reduceMotion,
                                             lowPower: lowPower)
        ZStack(alignment: .topLeading) {
            Color.black
            if style == .macBattery, let percent = battery?.percent {
                BatteryRing(percent: percent, place: place)
            } else if style.moves {
                CornerAnimation(config: .init(style: style, size: place.area.size, centre: place.centre,
                                              lensRadius: place.lensRadius, animates: animates))
            }
            words(style, place)
        }
    }

    /// The percent (the Mac Battery) or, for a moment after a swipe, the style's name, in the area's corner for words.
    @ViewBuilder private func words(_ style: CameraCorner.Style, _ place: CameraCorner.Placement) -> some View {
        let alignment: Alignment = switch place.corner {
        case .topLeading: .topLeading
        case .topTrailing: .topTrailing
        case .bottomLeading: .bottomLeading
        case .bottomTrailing: .bottomTrailing
        }
        Group {
            if let flashed {
                Text(flashed)
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.white)
                    .shadow(color: .black, radius: 1)
                    .transition(.opacity)
            } else if style == .macBattery, let percent = battery?.percent {
                HStack(spacing: 1) {
                    Text(CameraCorner.Copy.percent(percent))
                        .font(.system(size: 9, weight: .medium))
                        .monospacedDigit()
                    if battery?.charging == true {
                        Image(systemName: "bolt.fill").font(.system(size: 7, weight: .bold))
                    }
                }
                .foregroundStyle(.white)
            }
        }
        .lineLimit(1)
        .fixedSize()
        .padding(3)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
        .accessibilityHidden(true)
    }

    private func step(_ by: Int) {
        let now = CameraCorner.step(CameraCorner.stored(storedRaw), by: by, battery: battery)
        storedRaw = now.rawValue
        flashTask?.cancel()
        withAnimation(.easeOut(duration: 0.15)) { flashed = now.name }
        flashTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(CameraCorner.nameSeconds))
            guard !Task.isCancelled else { return }
            withAnimation(.easeIn(duration: 0.3)) { flashed = nil }
        }
        #if DEBUG
        print("camera corner: swiped to \(now.rawValue)")
        #endif
    }
}

/// The Mac Battery: still, drawn again only when the percent changes. The ring is the level, from the top clockwise, in
/// its tint (CameraCorner.tint), over a faint full ring.
private struct BatteryRing: View, Equatable {
    let percent: Int
    let place: CameraCorner.Placement

    var body: some View {
        let r = CameraCorner.ringRadius(lensRadius: place.lensRadius)
        ZStack {
            Circle().stroke(Color.white.opacity(0.13), lineWidth: CameraCorner.ringWidth)
            Circle()
                .trim(from: 0, to: CameraCorner.fill(percent))
                .stroke(colour, style: StrokeStyle(lineWidth: CameraCorner.ringWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: 2 * r, height: 2 * r)
        .position(place.centre)
        .frame(width: place.area.width, height: place.area.height)
    }

    private var colour: Color {
        switch CameraCorner.tint(percent) {
        case .green: return Color(red: 76 / 255, green: 217 / 255, blue: 128 / 255)
        case .amber: return Color(red: 1, green: 184 / 255, blue: 60 / 255)
        case .red: return Color(red: 1, green: 90 / 255, blue: 80 / 255)
        }
    }
}

/// A moving style as Core Animation layers (CornerLayers). SwiftUI hands it a config; the layers are made again only
/// when the config changes, and nothing else ever runs in the app for them.
private struct CornerAnimation: UIViewRepresentable {
    struct Config: Equatable {
        var style: CameraCorner.Style
        var size: CGSize
        var centre: CGPoint
        var lensRadius: CGFloat
        var animates: Bool
    }
    let config: Config

    func makeUIView(context: Context) -> CornerLayersView {
        let view = CornerLayersView()
        view.isUserInteractionEnabled = false
        view.clipsToBounds = true
        view.backgroundColor = .clear
        view.apply(config)
        return view
    }

    func updateUIView(_ view: CornerLayersView, context: Context) { view.apply(config) }

    static func dismantleUIView(_ view: CornerLayersView, coordinator: ()) { view.apply(nil) }
}

private final class CornerLayersView: UIView {
    private var shown: CornerAnimation.Config?
    private let root = CALayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        // The animations go with the layers whenever the config changes: the app put away (scenePhase), a panel over
        // the stream screen, Reduce Motion or Low Power Mode make them still (removed, never paused).
        layer.addSublayer(root)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// Builds the layers for `config` (nil: none), only when it differs from what shows.
    func apply(_ config: CornerAnimation.Config?) {
        guard config != shown else { return }
        shown = config
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        root.sublayers?.forEach { $0.removeFromSuperlayer() }
        if let config {
            root.frame = CGRect(origin: .zero, size: config.size)
            root.contentsScale = traitCollection.displayScale > 0 ? traitCollection.displayScale : 3
            switch config.style {
            case .ripples: ripples(config)
            case .dots: dots(config)
            case .sunRays: rays(config)
            case .none, .macBattery: break
            }
        }
        CATransaction.commit()
        #if DEBUG
        print("camera corner: layers \(config.map { "\($0.style.rawValue)\($0.animates ? ", moving" : ", still")" } ?? "none")")
        #endif
    }

    private static let blue = UIColor(red: 140 / 255, green: 165 / 255, blue: 1, alpha: 1)
    private static let amber = UIColor(red: 1, green: 184 / 255, blue: 90 / 255, alpha: 1)

    private static func circle(_ centre: CGPoint, _ r: CGFloat) -> CGPath {
        UIBezierPath(arcCenter: centre, radius: r, startAngle: -.pi / 2, endAngle: 1.5 * .pi, clockwise: true).cgPath
    }

    private static func repeating(_ animation: CAAnimation, duration: Double, offset: Double) -> CAAnimation {
        animation.duration = duration
        animation.repeatCount = .infinity
        animation.timeOffset = offset
        animation.isRemovedOnCompletion = false
        let r = CameraCorner.frameRate
        animation.preferredFrameRateRange = CAFrameRateRange(minimum: r.minimum, maximum: r.maximum, preferred: r.preferred)
        return animation
    }

    /// Ripples: one ring layer each, its path growing and its opacity falling, a period / count apart.
    private func ripples(_ c: CornerAnimation.Config) {
        let n = CameraCorner.rippleCount, period = CameraCorner.ripplePeriod
        let start = CameraCorner.rippleStart(lensRadius: c.lensRadius)
        for i in 0..<n {
            let ring = CAShapeLayer()
            ring.frame = root.bounds
            ring.fillColor = nil
            ring.strokeColor = Self.blue.cgColor
            ring.lineWidth = 1.2
            let still = CameraCorner.ripple(i, lensRadius: c.lensRadius)
            ring.path = Self.circle(c.centre, still.radius)
            ring.opacity = Float(still.alpha)
            if c.animates {
                let grow = CABasicAnimation(keyPath: "path")
                grow.fromValue = Self.circle(c.centre, start)
                grow.toValue = Self.circle(c.centre, start + CameraCorner.rippleTravel)
                let fade = CABasicAnimation(keyPath: "opacity")
                fade.fromValue = CameraCorner.rippleAlpha
                fade.toValue = 0
                let group = CAAnimationGroup()
                group.animations = [grow, fade]
                group.timingFunction = CAMediaTimingFunction(name: .linear)
                ring.add(Self.repeating(group, duration: period, offset: period * Double(i) / Double(n)), forKey: "ripple")
            }
            root.addSublayer(ring)
        }
    }

    /// Dots: one layer per ring of dots, drawn once into a bitmap (nothing drawn again per frame), its opacity running
    /// through the wave a little after the ring inside it.
    private func dots(_ c: CornerAnimation.Config) {
        let all = CameraCorner.dots(size: c.size, centre: c.centre, lensRadius: c.lensRadius)
        let bands = Dictionary(grouping: all, by: \.band)
        let format = UIGraphicsImageRendererFormat()
        format.scale = root.contentsScale
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: c.size, format: format)
        for (band, dots) in bands.sorted(by: { $0.key < $1.key }) {
            let layer = CALayer()
            layer.frame = root.bounds
            layer.contentsScale = root.contentsScale
            layer.contents = renderer.image { context in
                Self.blue.withAlphaComponent(CameraCorner.dotAlpha(band)).setFill()
                for dot in dots {
                    context.cgContext.fillEllipse(in: CGRect(x: dot.centre.x - dot.radius, y: dot.centre.y - dot.radius,
                                                             width: 2 * dot.radius, height: 2 * dot.radius))
                }
            }.cgImage
            let opacities = CameraCorner.dotOpacities(band)
            let phase = CameraCorner.dotPhase(band, lensRadius: c.lensRadius)
            let period = CameraCorner.dotPeriod
            // Still: where the wave is at the start.
            let at = Int((phase / period * Double(opacities.count - 1)).rounded()) % (opacities.count - 1)
            layer.opacity = Float(opacities[at])
            if c.animates {
                let wave = CAKeyframeAnimation(keyPath: "opacity")
                wave.values = opacities.map { Float($0) }
                wave.calculationMode = .cubic
                layer.add(Self.repeating(wave, duration: period, offset: phase), forKey: "wave")
            }
            root.addSublayer(layer)
        }
    }

    /// Sun Rays: each ray a plain rounded bar in a holder turned to its angle, its length swinging by its horizontal scale
    /// (a transform: nothing drawn again), all of them in one layer turning round the lens.
    private func rays(_ c: CornerAnimation.Config) {
        let n = CameraCorner.rayCount
        let inner = c.lensRadius + CameraCorner.rayGap
        let reach = inner + CameraCorner.rayMaximum(0) + 2
        let wheel = CALayer()
        wheel.frame = CGRect(x: c.centre.x - reach, y: c.centre.y - reach, width: 2 * reach, height: 2 * reach)
        let width: CGFloat = 1.6
        for i in 0..<n {
            let a = CGFloat(i) * 2 * .pi / CGFloat(n)
            let holder = CALayer()
            holder.bounds = CGRect(x: 0, y: 0, width: 1, height: 1)
            holder.position = CGPoint(x: reach, y: reach)
            holder.setAffineTransform(CGAffineTransform(rotationAngle: a))
            let ray = CALayer()
            ray.anchorPoint = CGPoint(x: 0, y: 0.5)
            ray.bounds = CGRect(x: 0, y: 0, width: CameraCorner.rayMaximum(i), height: width)
            ray.position = CGPoint(x: inner + 0.5, y: 0.5)
            ray.cornerRadius = width / 2
            ray.backgroundColor = Self.amber.withAlphaComponent(CameraCorner.rayAlpha(i)).cgColor
            let lengths = CameraCorner.rayLengths(i)
            let phase = CameraCorner.rayPhase(i)
            let at = Int((phase / CameraCorner.rayPeriod * Double(lengths.count - 1)).rounded()) % (lengths.count - 1)
            ray.setAffineTransform(CGAffineTransform(scaleX: lengths[at], y: 1))
            if c.animates {
                let swing = CAKeyframeAnimation(keyPath: "transform.scale.x")
                swing.values = lengths.map { Double($0) }
                swing.calculationMode = .cubic
                ray.add(Self.repeating(swing, duration: CameraCorner.rayPeriod, offset: phase), forKey: "swing")
            }
            holder.addSublayer(ray)
            wheel.addSublayer(holder)
        }
        if c.animates {
            let turn = CABasicAnimation(keyPath: "transform.rotation.z")
            turn.fromValue = 0
            turn.toValue = 2 * Double.pi
            turn.timingFunction = CAMediaTimingFunction(name: .linear)
            wheel.add(Self.repeating(turn, duration: CameraCorner.rayTurn, offset: 0), forKey: "turn")
        }
        root.addSublayer(wheel)
    }
}
